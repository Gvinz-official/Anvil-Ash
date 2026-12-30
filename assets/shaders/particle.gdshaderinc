#include "world.gdshaderinc"

// Возраст частицы 0..1 и её случайное число.
varying float age;
varying float seed;

// Квадрат частицы лицом к камере; размер и место берутся из неё.
mat4 face_camera(mat4 view, mat4 model, mat4 inv_view) {
	mat4 board = mat4(inv_view[0], inv_view[1], inv_view[2], model[3]);
	return view * board * mat4(
		vec4(length(model[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(model[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(model[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

float instance_seed(int id) {
	return fract(sin(float(id) * 78.233 + 3.7) * 43758.5453);
}
