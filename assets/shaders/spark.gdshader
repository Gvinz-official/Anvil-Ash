shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Искра, капля или звёздочка: мягкое пятно света без жёсткого края.
// Вытянута вдоль оси Y частицы; квадратный меш даёт круглый огонёк.

uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.25, 1.0);
uniform float brightness = 1.6;
// Ближе этого расстояния тает, чтобы не мелькать перед глазами.
uniform float near_fade = 0.3;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 along = normalize(MODEL_MATRIX[1].xyz + vec3(0.0, 0.0001, 0.0));
	vec3 side = normalize(cross(along, INV_VIEW_MATRIX[3].xyz - centre) + 0.00001);
	vec3 at = centre + side * VERTEX.x * length(MODEL_MATRIX[0].xyz) + along * VERTEX.y * length(MODEL_MATRIX[1].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
}

void fragment() {
	float reach = length(UV * 2.0 - 1.0);
	float glow = pow(max(1.0 - reach, 0.0), 2.0);
	float core = smoothstep(0.45, 0.0, reach);
	ALBEDO = mix(tint.rgb, vec3(1.0), core * 0.35) * COLOR.rgb * brightness;
	ALPHA = (glow * 0.65 + core * 0.35) * tint.a * COLOR.a * smoothstep(near_fade * 0.3, near_fade, length(VERTEX));
}
