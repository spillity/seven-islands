shader_type spatial;
// Open shop fronts: own atlas (art/shop_atlas.png), tinted by vertex colour,
// a little lit from inside so a row of shops glows at dusk.
render_mode cull_back, diffuse_lambert, specular_disabled;
#define SMOOTH_ATLAS
#include "res://src/art/city.gdshaderinc"

uniform float glow = 0.32;

void fragment() {
	vec4 c = atlas_sample(UV);
	ALBEDO = c.rgb * COLOR.rgb;
	EMISSION = c.rgb * c.rgb * glow;
	ROUGHNESS = 0.9;
}
