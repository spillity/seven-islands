shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://src/art/city.gdshaderinc"

void fragment() {
	vec4 c = atlas_sample(UV);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
}
