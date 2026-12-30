shader_type sky;
// Небо целиком: градиент, солнце и луна, облака, звёзды, метеоры, сияние, зарево осады.

#include "world.gdshaderinc"

global uniform vec3 cloud_light;
global uniform vec3 cloud_dark;
global uniform float stars;
// 0 — солнце, 1 — луна.
global uniform float moon;
global uniform float aurora;
global uniform float meteors;
global uniform float fire_glow;
global uniform float lightning;
// 0 — простые облака, 1 — с освещением и перистыми.
global uniform float sky_detail;
// 1 в режиме Compatibility: там небо ждёт готовый sRGB.
global uniform float sky_srgb;

const vec3 CASTLE = vec3(0.03, 0.12, 0.99);

// TIME в режиме Compatibility виден только внутри sky(), поэтому время передаётся в функции.
float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

// Звёзды на гранях куба: у каждой ячейки одна звезда со своим цветом и мерцанием.
vec3 star_layer(vec3 dir, float size, float share, float time) {
	vec3 a = abs(dir);
	vec3 face = a.x > a.y && a.x > a.z ? dir.yzx : (a.y > a.z ? dir.zxy : dir.xyz);
	float side = sign(face.z) + (a.x > a.y && a.x > a.z ? 3.0 : (a.y > a.z ? 6.0 : 9.0));
	vec2 uv = face.xy / abs(face.z) * size;
	vec3 id = vec3(floor(uv), side);
	float luck = hash(id);
	if (luck > share) {
		return vec3(0.0);
	}
	vec2 center = 0.2 + 0.6 * vec2(hash(id + 3.1), hash(id + 7.7));
	float d = length(fract(uv) - center);
	float weight = pow(hash(id + 1.9), 5.0);
	float radius = mix(0.035, 0.11, weight);
	float twinkle = 0.72 + 0.28 * sin(time * mix(1.5, 5.0, hash(id + 5.3)) + luck * 900.0);
	vec3 tint = mix(vec3(0.7, 0.82, 1.0), vec3(1.0, 0.83, 0.62), hash(id + 2.4));
	return tint * mix(0.35, 2.6, weight) * twinkle * smoothstep(radius, radius * 0.15, d);
}

vec3 night_sky(vec3 dir, float time) {
	vec3 color = star_layer(dir, 38.0, 0.45, time) + star_layer(dir.yzx, 80.0, 0.4, time) * 0.6;
	// Млечный Путь: полоса поперёк неба с тёмными прожилками.
	vec3 pole = normalize(vec3(0.75, -0.35, 0.42));
	vec3 side = normalize(cross(pole, vec3(0.0, 0.0, 1.0)));
	float band = dot(dir, pole);
	// Развёртка вдоль самой полосы, чтобы узор нигде не вытягивался.
	vec2 place = vec2(atan(dot(dir, side), dot(dir, cross(pole, side))), band);
	float dust = texture(world_noise, place * 0.42 + 0.1).r;
	float grain = texture(world_noise, place * 1.1 + 0.2).g;
	float milk = exp(-band * band * 26.0) * smoothstep(0.25, 0.85, dust * 0.7 + grain * 0.35);
	color += mix(vec3(0.16, 0.2, 0.42), vec3(0.42, 0.3, 0.42), dust) * milk * 0.3;
	return color;
}

vec3 meteor(vec3 dir, float seed, float time) {
	float clock = time * 0.22 + seed * 0.37;
	float turn = floor(clock);
	float age = fract(clock) * 3.2;
	if (age > 1.0) {
		return vec3(0.0);
	}
	vec3 id = vec3(seed, turn, 1.7);
	vec3 start = normalize(vec3(mix(-0.8, 1.0, hash(id)), mix(0.35, 0.85, hash(id + 1.0)), 1.0));
	vec3 path = normalize(vec3(-1.0, mix(-0.75, -0.3, hash(id + 2.0)), 0.0));
	path = normalize(path - start * dot(path, start));
	vec3 across = cross(start, path);
	float along = dot(dir, path) - (age * 0.75 - 0.1);
	float off = abs(dot(dir, across));
	float length_ = mix(0.12, 0.3, hash(id + 4.0));
	float tail = smoothstep(-length_, 0.0, along) * step(along, 0.0) * step(0.0, dot(dir, start));
	float width = 0.0011 + 0.0016 * tail;
	float line = smoothstep(width, 0.0, off) * tail * tail;
	float head = smoothstep(0.006, 0.0, length(vec2(along, off)));
	float fade = sin(age * PI);
	return (mix(vec3(0.35, 0.55, 1.0), vec3(1.0, 0.95, 0.85), tail) * line * 2.5 + vec3(1.0, 0.95, 0.9) * head * 3.0) * fade;
}

vec3 aurora_light(vec3 dir, float time) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float height = 0.55 + float(i) * 0.1;
		vec2 p = dir.xz / max(dir.y, 0.08) * height;
		float fold = texture(world_noise, vec2(p.x * 0.055 + time * 0.0035, p.y * 0.022)).r;
		float ribbon = smoothstep(0.055, 0.0, abs(fold - 0.52));
		float rays = 0.55 + 0.45 * texture(world_noise, vec2(p.x * 0.6 + time * 0.01, 0.3)).g;
		sum += mix(vec3(0.1, 0.75, 0.5), vec3(0.45, 0.25, 0.9), float(i) / 5.0) * ribbon * rays;
	}
	return sum / 6.0 * smoothstep(0.05, 0.3, dir.y) * smoothstep(0.95, 0.55, dir.y);
}

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	float toward = max(dot(dir, sun_direction), 0.0);
	vec3 color = mix(sky_horizon, sky_top, pow(up, 0.52));
	if (AT_CUBEMAP_PASS) {
		COLOR = color;
	} else {
		// Свет солнца рассеивается у горизонта.
		float low = pow(1.0 - up, 5.0);
		color += sun_tint * (pow(toward, 5.0) * 0.32 * low + pow(toward, 48.0) * 0.3) * (1.0 - 0.75 * moon);

		vec3 behind = vec3(0.0);
		if (stars > 0.001) {
			behind += night_sky(dir, TIME) * stars * smoothstep(0.0, 0.22, dir.y);
		}
		if (aurora > 0.001) {
			behind += aurora_light(dir, TIME) * aurora;
		}
		if (meteors > 0.001) {
			for (int i = 0; i < 5; i++) {
				behind += meteor(dir, float(i) + 0.5, TIME) * meteors;
			}
		}

		// Диск: у солнца мягкий край, у луны — моря и кратеры.
		float angle = acos(clamp(dot(dir, sun_direction), -1.0, 1.0));
		float sun_disc = smoothstep(0.036, 0.03, angle);
		vec3 disc = sun_tint * sun_disc * 7.0 * (1.0 - moon);
		float moon_disc = smoothstep(0.0475, 0.0455, angle) * moon;
		if (moon_disc > 0.0) {
			vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), sun_direction));
			vec2 face = vec2(dot(dir, right), dot(dir, cross(sun_direction, right))) / 0.047;
			float seas = texture(world_noise, face * 0.13 + 0.31).r;
			float craters = texture(world_noise, face * 0.42 + 0.12).b;
			float ball = sqrt(max(1.0 - dot(face, face), 0.0));
			float phase = smoothstep(-0.1, 0.5, dot(vec3(face, ball), normalize(vec3(0.55, 0.3, 0.75))));
			vec3 rock = mix(vec3(0.62, 0.68, 0.82), vec3(1.15, 1.12, 1.02), smoothstep(0.36, 0.62, seas)) * mix(0.8, 1.1, craters);
			disc = rock * mix(0.04, 0.8, phase);
			behind *= 1.0 - moon_disc;
		}
		color += behind;
		color = mix(color, disc, moon_disc) + disc * (1.0 - moon);
		color += sun_tint * moon * (exp(-angle * 9.0) * 0.16 + exp(-angle * 34.0) * 0.3) * (1.0 - moon_disc);

		// Облака.
		if (dir.y > 0.012) {
			vec2 plane = dir.xz / (dir.y + 0.09) * 1.6;
			float haze = smoothstep(0.012, 0.2, dir.y);
			vec3 glow = vec3(lightning) * vec3(0.75, 0.8, 1.0);
			if (sky_detail > 0.5) {
				vec2 streak = mat2(vec2(0.88, 0.47), vec2(-0.47, 0.88)) * (plane + cloud_offset * 0.35);
				float veil = texture(world_noise, streak * vec2(0.05, 0.13)).g * texture(world_noise, streak * vec2(0.07, 0.04) + 0.6).r;
				veil = smoothstep(0.24, 0.6, veil) * 0.42 * haze * (1.0 - 0.6 * moon);
				color = mix(color, mix(cloud_light, color, 0.25), veil);
			}
			float density = cloud_density(plane);
			if (density > 0.002) {
				float depth = 0.0;
				if (sky_detail > 0.5) {
					vec2 pace = sun_direction.xz / max(sun_direction.y, 0.35) * 0.2 + 0.0001;
					for (int i = 1; i <= 4; i++) {
						depth += cloud_density(plane + pace * float(i));
					}
					depth *= 0.25;
				} else {
					depth = density * 0.6;
				}
				float lit = exp(-depth * 2.3) * mix(1.0, 0.72, density);
				vec3 cloud = mix(cloud_dark, cloud_light, lit);
				cloud += sun_tint * pow(toward, 9.0) * (1.0 - density) * 1.3 * (1.0 - 0.6 * moon);
				float spot = texture(world_noise, plane * 0.05 + floor(TIME * 0.7) * 0.37).r;
				cloud += glow * smoothstep(0.35, 0.8, spot) * (1.0 - 0.4 * density);
				color = mix(color, cloud, density * haze * 0.97);
			}
		}

		// Зарево над замком дрожит.
		if (fire_glow > 0.001) {
			float near_fire = max(dot(dir, normalize(CASTLE)), 0.0);
			float flicker = 0.82 + 0.18 * texture(world_noise, vec2(TIME * 0.11, 0.4)).r + 0.08 * sin(TIME * 7.0);
			color += vec3(1.0, 0.32, 0.07) * pow(near_fire, 7.0) * exp(-up * 3.2) * 0.5 * fire_glow * flicker;
		}
		color += lightning * vec3(0.10, 0.11, 0.15);
		color = mix(color, sky_horizon * 0.55, smoothstep(0.0, -0.12, dir.y));
		// Лёгкий шум прячет полосы на плавных переходах.
		COLOR = max(color + (hash(vec3(SCREEN_UV * 917.0, 1.0)) - 0.5) * sqrt(max(color, 0.0)) / 255.0, 0.0);
		COLOR = mix(COLOR, pow(COLOR, vec3(1.0 / 2.2)), sky_srgb);
	}
}
