shader_type spatial;
// Landmarks: painted stone and plaster, matte like the rest of the city.
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://src/art/landmark.gdshaderinc"
#include "res://src/art/dusk.gdshaderinc"
#include "res://src/art/soft_light.gdshaderinc"

void fragment() {
	ALBEDO = dusk_tint(painted(COLOR.rgb, w_pos, w_nrm, w_pos.y));
	ROUGHNESS = 1.0;
}
