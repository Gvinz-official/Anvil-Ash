shader_type spatial;
// Металл изделия: каление, следы работы, полировка, узор и клеймо.
// Свечение слабее на склонах и под окалиной, поэтому форма читается и при ярком
// жаре, когда обычный свет уже не виден.

uniform vec3 albedo : source_color = vec3(0.4);
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
// Вдоль длины: сколько уже отполировано, 8 участков.
uniform float polish[8];
// Изъяны 0..1: царапины, пятна, грубая поверхность.
uniform float flaw = 0.0;
// Длина и ширина готового изделия, м.
uniform vec2 surface_size = vec2(0.3, 0.04);

uniform sampler2D engraving_map : source_color, filter_linear_mipmap, repeat_enable;
// Строка узора (0..2), доля нарезанного, точность руки.
uniform int engraving = -1;
uniform float engraving_progress = 0.0;
uniform float engraving_quality = 1.0;
uniform vec2 engraving_range = vec2(0.3, 0.8);

uniform sampler2D mark_map : source_color, filter_linear_mipmap, repeat_disable;
uniform int mark = -1;
uniform vec2 mark_at = vec2(0.5, 0.5);
uniform float mark_size = 0.014;

uniform bool is_mail = false;

varying vec3 local_position;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(
		mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

float polish_at(float u) {
	float x = clamp(u * 8.0 - 0.5, 0.0, 7.0);
	int i = int(x);
	return mix(polish[i], polish[min(i + 1, 7)], x - float(i));
}

// Кольца кольчуги: ряды со сдвигом на половину шага.
float mail_ring(vec2 p, out float height) {
	height = 0.0;
	float solid = 0.0;
	for (int k = 0; k < 2; k++) {
		vec2 cell = p + vec2(float(k) * 0.5);
		vec2 q = fract(cell) - 0.5;
		float ring = 1.0 - smoothstep(0.08, 0.13, abs(length(q) - 0.46));
		// Каждое кольцо одной стороной лежит поверх соседей.
		height = max(height, ring * (0.6 + 0.4 * q.y * (k == 0 ? 2.0 : -2.0)));
		solid = max(solid, ring);
	}
	return solid;
}

void vertex() {
	local_position = VERTEX;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 normal = normalize(world_normal);
	float slope = max(dot(normal, normalize(vec3(-0.45, 0.8, 0.4))), 0.0);
	float crust = smoothstep(0.52, 0.86, noise(local_position.xz * 75.0 + local_position.y * 40.0));
	float heat = mix(0.16, 1.0, slope * slope) * (1.0 - 0.35 * crust);
	// Холодный металл: следы шлифовки вдоль, пятна окалины, светлая заточенная кромка.
	float brush = noise(local_position.xz * vec2(18.0, 420.0));
	float patina = noise(local_position.xz * 42.0 + 7.0) * 0.6 + noise(local_position.xz * 130.0) * 0.4;
	float keen = COLOR.r;
	float side = COLOR.g;
	float shine = polish_at(UV.x);
	float clean = max(0.35 + 0.65 * keen, shine);
	vec3 tone = albedo * mix(0.72 + 0.4 * patina, 1.0 + 0.25 * brush * (1.0 - shine), clean) * (1.0 + 0.55 * keen);
	float rough = mix(mix(0.5 + 0.25 * patina, 0.28 + 0.15 * brush, keen), 0.1 + 0.05 * brush, shine);

	// Плохая работа: рябая поверхность, ржавые пятна, поперечные царапины.
	float pits = smoothstep(0.55, 0.9, noise(local_position.xz * 160.0 + 3.0));
	float blotch = smoothstep(0.45, 0.8, noise(local_position.xz * 30.0 + 11.0));
	float scratch = smoothstep(0.86, 0.98, noise(vec2(dot(local_position.xz, vec2(0.8, 0.6)) * 30.0, dot(local_position.xz, vec2(-0.6, 0.8)) * 900.0)));
	float dirt = flaw * (1.0 - 0.6 * shine);
	tone *= 1.0 - dirt * (0.45 * pits + 0.3 * blotch);
	tone = mix(tone, tone * vec3(1.15, 0.72, 0.5), dirt * blotch * 0.6);
	tone += 0.12 * scratch * flaw;
	rough = clamp(rough + dirt * (0.3 * pits + 0.2 * blotch), 0.05, 0.95);

	float cut = 0.0;
	if (engraving >= 0 && side > 0.5 && engraving_progress > 0.0) {
		float along = (UV.x - engraving_range.x) / (engraving_range.y - engraving_range.x);
		float band = min(surface_size.y * 0.55, 0.05);
		float x = (UV.x - engraving_range.x) * surface_size.x / (band * 4.0);
		float slip = (1.0 - engraving_quality) * 0.3 * (noise(vec2(x * 9.0, 2.0)) - 0.5);
		float y = (UV.y - 0.5) * surface_size.y / band + 0.5 + slip;
		if (along > 0.0 && along < engraving_progress && y > 0.02 && y < 0.98) {
			cut = texture(engraving_map, vec2(x, (float(engraving) + y) / 3.0)).r;
		}
	}
	if (mark >= 0 && side > 0.5) {
		vec2 q = (UV - mark_at) * surface_size / mark_size + 0.5;
		if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
			cut = max(cut, texture(mark_map, (vec2(float(mark % 3), float(mark / 3)) + q) / vec2(3.0, 2.0)).r);
		}
	}
	// В резах темнеет чернь, а края ловят свет.
	tone *= 1.0 - 0.82 * cut;
	rough = mix(rough, 0.7, cut);

	float seam = smoothstep(0.55, 1.0, COLOR.b);
	tone *= 1.0 - 0.85 * seam;

	ALBEDO = tone * 1.35;
	METALLIC = mix(0.72, 0.82, shine) * (1.0 - 0.5 * cut);
	// Ручная полировка блестит, но зеркалом не становится.
	ROUGHNESS = max(rough, 0.24);
	EMISSION = emission * emission_energy * heat * 1.6 * (1.0 - 0.8 * seam);
	if (is_mail) {
		float height;
		float solid = mail_ring(UV * surface_size / 0.011, height);
		if (side > 0.5 && solid < 0.5) {
			discard;
		}
		ALBEDO *= 0.35 + 0.85 * height;
	}
}
