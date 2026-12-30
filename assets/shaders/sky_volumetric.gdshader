shader_type sky;
render_mode use_half_res_pass;
// Небо с объёмными облаками; их рисует отдельный проход в половинном разрешении.

#define VOLUMETRIC
#include "sky.gdshaderinc"
