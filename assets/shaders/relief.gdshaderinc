// Объёмный рельеф: луч взгляда идёт сквозь карту высот (синий канал ORM), пока не упрётся.

// 0 — выключен, 1 — высокое качество, 2 — ультра.
global uniform float relief_quality;

// Сдвинутая развёртка. eye — взгляд в осях поверхности, depth — глубина в долях плитки.
vec2 trace_relief(sampler2D orm, vec2 uv, vec3 eye, float depth, vec2 dx, vec2 dy) {
	float layers = mix(28.0, 10.0, clamp(eye.z, 0.0, 1.0)) * (0.2 + 0.5 * relief_quality);
	float step_ = 1.0 / layers;
	// У самого края взгляд почти касается поверхности: сдвиг ограничен.
	vec2 pace = eye.xy / max(eye.z, 0.35) * depth * step_;
	float level = 0.0;
	float hollow = 1.0 - textureGrad(orm, uv, dx, dy).b;
	float before = hollow;
	for (int i = 0; i < 44 && level < hollow; i++) {
		uv -= pace;
		level += step_;
		before = hollow;
		hollow = 1.0 - textureGrad(orm, uv, dx, dy).b;
	}
	float after = hollow - level;
	float over = before - level + step_;
	return uv + pace * clamp(after / min(after - over, -0.0001), 0.0, 1.0);
}

// Тень, которую бугры бросают друг на друга; sun — направление на солнце в осях поверхности.
float relief_shadow(sampler2D orm, vec2 uv, vec3 sun, float depth, vec2 dx, vec2 dy) {
	if (sun.z <= 0.05) {
		return 1.0;
	}
	float start = textureGrad(orm, uv, dx, dy).b;
	vec2 pace = sun.xy / max(sun.z, 0.3) * depth;
	float shade = 0.0;
	for (int i = 1; i <= 6; i++) {
		float k = float(i) / 6.0 * (1.0 - start);
		shade = max(shade, textureGrad(orm, uv + pace * k, dx, dy).b - start - k);
	}
	return 1.0 - clamp(shade * 5.0, 0.0, 1.0);
}
