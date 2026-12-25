shader_type spatial;
// Skyline stand-ins for landmarks past the far plane. LandmarkLayer draws a
// scaled copy closer to the camera along the same ray (same size on screen),
// so the engine fog must not touch it: this shader blends to the painted
// haze itself by the landmark's true distance (`haze`, set per proxy).
render_mode cull_disabled, diffuse_lambert, specular_disabled, fog_disabled, shadows_disabled;
#include "res://src/art/landmark.gdshaderinc"
#include "res://src/art/dusk.gdshaderinc"
#include "res://src/art/soft_light.gdshaderinc"
instance uniform float haze = 0.4;
uniform vec3 haze_col : source_color = vec3(0.84, 0.58, 0.57);
instance uniform float lift = 1.0;   // proxies are scaled, so the grime band uses this

void fragment() {
	vec3 c = dusk_tint(painted(COLOR.rgb, w_pos / lift, w_nrm, (w_pos.y) / lift));
	ALBEDO = mix(c, haze_col * 0.75, haze);
	EMISSION = haze_col * 0.08 * haze;
	ROUGHNESS = 1.0;
}
