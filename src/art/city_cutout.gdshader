shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://src/art/city.gdshaderinc"
#include "res://src/art/soft_light.gdshaderinc"

void fragment() {
	vec4 c = atlas_sample(UV);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = dabs(c.rgb * COLOR.rgb);
	ROUGHNESS = 1.0;
}
