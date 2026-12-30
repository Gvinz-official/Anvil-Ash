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
// 0 — простые облака, 1 — с освещением и перистыми, 2 и 3 — объёмные, лучом сквозь слой.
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

// Сияние: занавеси света над северным горизонтом. Нижняя кромка вьётся и видна чётко,
// вверх уходят мягкие лучи: снизу зелёные, выше бирюзовые и фиолетовые.
vec3 aurora_light(vec3 dir, float time) {
	// 0 — на замок; за спиной игрока сияния нет, там же прячется шов развёртки.
	float turn = atan(dir.x, dir.z);
	float height = asin(clamp(dir.y, -1.0, 1.0));
	float open_side = smoothstep(2.3, 1.1, abs(turn + 0.15));
	if (open_side < 0.001 || height < 0.02) {
		return vec3(0.0);
	}
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float drift = time * (0.0016 + 0.0007 * k);
		// Крупный изгиб полосы, на нём — складки ткани.
		float bend = texture(world_noise, vec2(turn * 0.11 + k * 0.31 + drift, 0.17 + k * 0.23)).r - 0.5;
		float folds = sin(turn * (7.0 + 2.0 * k) + bend * 16.0 + time * 0.11 + k * 2.0);
		float hem = 0.3 + 0.2 * k + bend * 0.32 + folds * 0.016;
		float tall = 0.34 + 0.16 * (texture(world_noise, vec2(turn * 0.16 - drift, 0.61 + k * 0.13)).g - 0.5) * 2.0;
		float level = (height - hem) / tall;
		float veil = smoothstep(-0.07, 0.05, level) * exp(-max(level, 0.0) * 2.3) * smoothstep(1.7, 0.5, level);
		if (veil < 0.002) {
			continue;
		}
		// Лучи тонкие у кромки и расплываются кверху.
		float across = turn + folds * 0.012;
		float fine = texture(world_noise, vec2(across * 0.9 + drift * 3.0, 0.37 + k * 0.2 + level * 0.012)).g;
		float broad = texture(world_noise, vec2(across * 0.31 - drift * 2.0, 0.83 - k * 0.2)).r;
		float rays = mix(smoothstep(0.25, 0.8, fine), 0.5, clamp(level * 0.6, 0.0, 0.7)) * smoothstep(0.36, 0.7, broad);
		// Там, где складка повёрнута ребром, света на пути больше.
		rays *= 0.75 + 0.35 * folds;
		vec3 tint = mix(vec3(0.16, 0.95, 0.5), vec3(0.12, 0.6, 0.72), smoothstep(0.05, 0.4, level));
		tint = mix(tint, vec3(0.62, 0.22, 0.95), smoothstep(0.28, 0.85, level));
		sum += tint * veil * rays * (1.0 - 0.25 * k);
	}
	// Рассеянное свечение связывает занавеси.
	float blush = exp(-pow((height - 0.5) * 2.6, 2.0));
	sum += vec3(0.02, 0.05, 0.06) * blush;
	return sum * open_side * smoothstep(0.03, 0.16, height) * 0.95;
}

#ifdef VOLUMETRIC
// Плотность объёмного облака: xz — место на небесной плоскости, y — высота внутри слоя, 0..1.
float cloud_body(vec3 p) {
	vec2 q = p.xz + cloud_offset;
	float bend = texture(world_noise, q * 0.09).g - 0.5;
	float shape = texture(world_noise, q * 0.043 + bend * 0.02).r * 0.62
			+ texture(world_noise, q * 0.12 - cloud_offset * 0.03).r * 0.28 + 0.08;
	// Дно плоское, макушки круглятся: чем выше, тем меньше облака остаётся.
	float body = shape - mix(0.78, 0.3, cloud_cover) - p.y * p.y * 0.2 - (1.0 - smoothstep(0.0, 0.16, p.y)) * 0.09;
	if (body < -0.12) {
		return 0.0;
	}
	float puff = texture(world_noise, q * 0.33 + p.y * vec2(0.13, 0.08) + bend * 0.05).b * 0.6
			+ texture(world_noise, q * 0.9 + p.y * vec2(-0.2, 0.16)).r * 0.4;
	return smoothstep(0.0, 0.2, body + (puff - 0.5) * 0.26);
}

const float CLOUD_DEPTH = 0.56;

// Луч идёт сквозь слой облаков; из каждой точки второй луч ищет солнце. Цвет уже умножен на непрозрачность.
vec4 march_clouds(vec3 dir, float seed, float time) {
	int steps = sky_detail > 2.5 ? 36 : 20;
	float dk = 1.0 / float(steps);
	float slant = 1.0 / (dir.y + 0.09);
	float reach = min(CLOUD_DEPTH * slant, 2.6) * dk;
	float toward = dot(dir, sun_direction);
	// Свет рассеивается вперёд: край облака у солнца горит.
	float phase = 0.35 / pow(1.42 - 1.18 * toward, 1.5) + 0.35;
	vec3 to_sun = vec3(sun_direction.x, max(sun_direction.y, 0.12) / CLOUD_DEPTH, sun_direction.z) * 0.075;
	vec3 light = vec3(0.0);
	float clear = 1.0;
	for (int i = 0; i < steps; i++) {
		float k = (float(i) + seed) * dk;
		vec3 p = vec3(dir.xz * slant * (1.6 + CLOUD_DEPTH * k), k).xzy;
		float density = cloud_body(p);
		if (density < 0.004) {
			continue;
		}
		float shade = 0.0;
		for (int j = 1; j <= 4; j++) {
			vec3 q = p + to_sun * float(j) * (0.6 + 0.4 * float(j));
			if (q.y < 1.0) {
				shade += cloud_body(q) * (0.6 + 0.4 * float(j));
			}
		}
		float beam = max(exp(-shade * 0.95), 0.3 * exp(-shade * 0.22));
		float powder = 1.0 - 0.45 * exp(-density * 3.0);
		vec3 lit = mix(cloud_dark * (0.75 + 0.4 * k), cloud_light * 1.12, beam * powder);
		lit += sun_tint * beam * (phase - 0.5) * 0.5 * (1.0 - 0.6 * moon);
		lit += lightning * vec3(0.75, 0.8, 1.0) * smoothstep(0.35, 0.8, texture(world_noise, p.xz * 0.05 + floor(time * 0.7) * 0.37).r);
		float pass_ = exp(-density * reach * 15.0);
		light += lit * clear * (1.0 - pass_);
		clear *= pass_;
		if (clear < 0.02) {
			break;
		}
	}
	return vec4(light, 1.0 - clear) * smoothstep(0.012, 0.2, dir.y);
}
#endif

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	float toward = max(dot(dir, sun_direction), 0.0);
	vec3 color = mix(sky_horizon, sky_top, pow(up, 0.52));
#ifdef VOLUMETRIC
	if (AT_HALF_RES_PASS) {
		vec4 clouds = vec4(0.0);
		if (dir.y > 0.012) {
			clouds = march_clouds(dir, fract(52.98 * fract(dot(SKY_COORDS * vec2(9123.0, 4567.0), vec2(0.0671, 0.00584)))), TIME);
		}
		COLOR = clouds.rgb;
		ALPHA = clouds.a;
	} else
#endif
	if (AT_CUBEMAP_PASS) {
		// Этим небом освещён весь мир: рассеянный свет и отражения. Солнце светит отдельно.
		color += sun_tint * (pow(toward, 5.0) * 0.3 * pow(max(1.0 - up, 0.0), 5.0) + pow(toward, 24.0) * 0.3) * (1.0 - 0.75 * moon);
		if (dir.y > 0.012) {
			float cover = cloud_density(dir.xz / (dir.y + 0.09) * 1.6) * smoothstep(0.012, 0.2, dir.y);
			color = mix(color, mix(cloud_dark, cloud_light, 0.65), cover * 0.95);
		}
		vec3 soil = (sky_horizon * 0.5 + sky_top * 0.5) * vec3(0.3, 0.34, 0.2) + sun_tint * vec3(0.05, 0.06, 0.03);
		COLOR = mix(color, soil, smoothstep(0.02, -0.08, dir.y)) + lightning * vec3(0.10, 0.11, 0.15);
	} else {
		// Свет солнца рассеивается у горизонта.
		float low = pow(max(1.0 - up, 0.0), 5.0);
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
#ifdef VOLUMETRIC
			float density = 0.0;
#else
			float density = cloud_density(plane);
#endif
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

#ifdef VOLUMETRIC
		color = color * (1.0 - HALF_RES_COLOR.a) + HALF_RES_COLOR.rgb;
#endif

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
