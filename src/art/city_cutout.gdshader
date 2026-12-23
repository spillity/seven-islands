shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://src/art/city.gdshaderinc"
global uniform float leaf_clear;    // metres of leaves cleared round the crosshair while a gun is up
#include "res://src/art/soft_light.gdshaderinc"

void fragment() {
	vec4 c = atlas_sample(UV);
	if (c.a < 0.5) {
		discard;
	}
	// leaves and railings right in front of the lens thin out to nothing
	vec2 off = (SCREEN_UV - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	float reach = 2.6 + leaf_clear * (1.0 - smoothstep(0.22, 0.45, length(off)));
	float near_t = smoothstep(reach * 0.27, reach, -VERTEX.z);
	near_t *= mix(1.0, step(reach * 0.6, -VERTEX.z), step(2.7, reach));
	if (near_t < 1.0 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= near_t) {
		discard;
	}
	ALBEDO = dabs(c.rgb * COLOR.rgb);
	ROUGHNESS = 1.0;
}
