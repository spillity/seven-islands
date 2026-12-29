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
// the fog's colours (LaneLight at dusk, Daylight by day)
uniform vec3 haze_col : source_color = vec3(0.80, 0.52, 0.50);
uniform vec3 day_haze_col : source_color = vec3(0.83, 0.77, 0.73);
global uniform float sky_day;                   // 1 in the afternoon (Weather)
instance uniform float lift = 1.0;   // proxies are scaled, so the grime band uses this

void fragment() {
	vec3 c = dusk_tint(painted(COLOR.rgb, w_pos / lift, w_nrm, (w_pos.y) / lift));
	vec3 air = mix(haze_col, day_haze_col, sky_day);
	ALBEDO = mix(c, air * 0.75, haze);
	EMISSION = air * 0.08 * haze;
	ROUGHNESS = 1.0;
}
