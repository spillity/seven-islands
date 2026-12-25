shader_type spatial;
// Shop signs: own atlas (art/sign_atlas.png), smooth filtering so lettering
// stays readable, tinted by vertex colour like the rest of the city.
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://src/art/city.gdshaderinc"
#include "res://src/art/soft_light.gdshaderinc"

void fragment() {
	vec4 c = atlas_sample(UV);
	ALBEDO = dabs(c.rgb * COLOR.rgb);
	ROUGHNESS = 0.9;
}
