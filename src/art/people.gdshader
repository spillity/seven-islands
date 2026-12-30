shader_type spatial;
// People near Adi, Adi himself and everybody in the scenes. See the include.
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://src/art/people.gdshaderinc"

instance uniform vec3 dye_skin : source_color = vec3(0.62, 0.47, 0.39);
instance uniform vec3 dye_top : source_color = vec3(0.80, 0.78, 0.72);
instance uniform vec3 dye_bottom : source_color = vec3(0.25, 0.25, 0.28);
instance uniform vec3 dye_hair : source_color = vec3(0.10, 0.08, 0.08);
instance uniform vec3 dye_shoes : source_color = vec3(0.25, 0.18, 0.12);
instance uniform vec3 dye_accent : source_color = vec3(0.12, 0.12, 0.14);
// where the chin has gone, in the body's own space (Acting opens the mouth)
instance uniform vec3 jaw = vec3(0.0);

void vertex() {
	int slot = int(CUSTOM0.r * 8.0 + 0.5);
	v_kind = floor(CUSTOM0.g * 16.0 + 0.5);
	v_dye = vec3(1.0);
	if (slot == 1) v_dye = dye_skin;
	else if (slot == 2) v_dye = dye_top;
	else if (slot == 3) v_dye = dye_bottom;
	else if (slot == 4) v_dye = dye_hair;
	else if (slot == 5) v_dye = dye_shoes;
	else if (slot == 6) v_dye = dye_accent;
	VERTEX += jaw * (1.0 - COLOR.a);
	// Skinned already, so a fallen body lies at its own feet's height: only the
	// shoes are shaded by height.
	v_up = slot == 5 ? VERTEX.y : 1.0;
}

void fragment() {
	vec3 alb = paint_person(COLOR.rgb, UV);
	v_rim = finish_person(alb, NORMAL, VIEW, VIEW_MATRIX[1].xyz);
	ALBEDO = alb;
	ROUGHNESS = 1.0;
}
