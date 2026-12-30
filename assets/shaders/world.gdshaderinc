// Общее состояние мира. Значения ставит AtmosphereManager, объявлены в project.godot.
// Цвета линейные: source_color у глобальных параметров не срабатывает.

global uniform sampler2D world_noise : repeat_enable, filter_linear_mipmap;
global uniform vec3 sky_top;
global uniform vec3 sky_horizon;
global uniform vec3 sun_tint;
// Направление на солнце или луну.
global uniform vec3 sun_direction;
global uniform float cloud_cover;
global uniform vec2 cloud_offset;
global uniform float cloud_shadow;
global uniform float wetness;
global uniform float wind_strength;
global uniform float lamp_level;
global uniform vec3 player_position;

const float CLOUD_HEIGHT = 55.0;

// 1 под открытым небом, 0 внутри кузницы (стены в scenes/models/Building.tscn).
float outside(vec3 world) {
	vec3 d = abs(world - vec3(0.0, 1.2, 0.0)) - vec3(4.95, 2.3, 3.95);
	return smoothstep(-0.12, 0.05, max(d.x, max(d.y, d.z)));
}

// Плотность кучевых облаков в точке небесной плоскости.
float cloud_density(vec2 p) {
	vec2 q = p + cloud_offset;
	float bend = texture(world_noise, q * 0.09).g - 0.5;
	float shape = texture(world_noise, q * 0.043 + bend * 0.02).r * 0.62
			+ texture(world_noise, q * 0.12 - cloud_offset * 0.03).r * 0.28
			+ texture(world_noise, q * 0.31 + bend * 0.05).b * 0.16;
	float edge = mix(0.78, 0.3, cloud_cover);
	return smoothstep(edge, edge + 0.24, shape);
}

// Тень облака на земле: туда же, где облако видно на небе.
float sun_through_clouds(vec3 world) {
	vec2 toward = sun_direction.xz / max(sun_direction.y, 0.2);
	float shade = cloud_density((world.xz / CLOUD_HEIGHT + toward) * 1.6);
	return 1.0 - cloud_shadow * shade * outside(world);
}

// Небо без облаков, для отражений в воде и на мокром.
vec3 sky_reflection(vec3 direction) {
	float up = clamp(direction.y, 0.0, 1.0);
	vec3 color = mix(sky_horizon, sky_top, sqrt(up));
	float glint = pow(max(dot(direction, sun_direction), 0.0), 260.0);
	return mix(color, vec3(dot(color, vec3(0.33))), cloud_cover * 0.35) + sun_tint * glint * 3.0;
}

// Крупные пятна луга: земля и травинки меняют цвет вместе.
vec3 meadow_tint(vec2 place) {
	float dry = texture(world_noise, place * 0.021).r;
	float lush = texture(world_noise, place * 0.057 + 0.37).g;
	vec3 tint = mix(vec3(0.9, 1.02, 0.88), vec3(1.2, 1.08, 0.78), smoothstep(0.45, 0.78, dry));
	return tint * mix(0.84, 1.12, lush);
}

// Порывы ветра бегут по лугу полосами.
float gust(vec2 place, float time) {
	return texture(world_noise, place * 0.018 - vec2(time * 0.035, time * 0.012)).r * 1.6 - 0.35;
}

// Наклон поверхности от кругов дождевых капель.
vec2 rain_ripples(vec2 place, float time) {
	vec2 slope = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 p = place * (5.0 + float(i) * 2.3) + float(i) * 7.7;
		vec2 cell = floor(p);
		vec3 random = fract(sin(vec3(
			dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9))
		)) * 43758.5453);
		vec2 offset = fract(p) - 0.25 - random.xy * 0.5;
		float age = fract(time * 1.1 + random.z);
		float d = length(offset);
		float ring = sin((d - age * 0.45) * 42.0) * smoothstep(0.09, 0.0, abs(d - age * 0.45)) * (1.0 - age);
		slope += offset / max(d, 0.001) * ring;
	}
	return slope;
}

// Качание листвы. Чем выше, тем сильнее; у самой земли листья почти стоят.
vec3 leaf_sway(vec3 world, float time) {
	float reach = smoothstep(0.15, 4.0, world.y) * wind_strength;
	float push = gust(world.xz, time);
	float sway = sin(time * 1.1 + world.x * 0.35 + world.z * 0.2) * 0.5 + push;
	float flutter = sin(time * 5.3 + dot(world, vec3(3.1, 2.3, 4.7)));
	return vec3(sway * 0.085 + flutter * 0.012, flutter * 0.012, sway * 0.035) * reach;
}
