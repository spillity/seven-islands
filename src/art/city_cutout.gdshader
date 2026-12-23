shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://src/art/city.gdshaderinc"
#include "res://src/art/soft_light.gdshaderinc"

void fragment() {
	vec4 c = atlas_sample(UV);
	if (c.a < 0.5) {
		discard;
	}
	// leaves and railings right in front of the lens thin out to nothing
	float near_t = smoothstep(0.7, 2.6, -VERTEX.z);
	if (near_t < 1.0 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= near_t) {
		discard;
	}
	ALBEDO = dabs(c.rgb * COLOR.rgb);
	ROUGHNESS = 1.0;
}
