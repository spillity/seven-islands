// Shared city surface: atlas tile x vertex colour, nearest texels, matte.
// UV = repeat coordinates, UV2 = tile rect encoded as (tx + 64 * tw, ty + 64 * th).
#ifdef SMOOTH_ATLAS
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
#else
uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
#endif
uniform float grid = 16.0;
uniform float max_lod = 2.0;
uniform float texel_per_tile = 32.0;   // stop mips before neighbouring tiles bleed in

varying vec4 v_tile;           // xy = tile origin, zw = tile span (in tiles)

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

#ifndef ATLAS_OWN_VERTEX
void vertex() {
	COLOR.rgb = srgb_to_linear(COLOR.rgb);
	vec2 span = floor(UV2 / 64.0);
	v_tile = vec4(UV2 - span * 64.0, max(span, vec2(1.0)));
}
#endif

vec4 atlas_sample(vec2 uv) {
	vec2 local = clamp(fract(uv), 0.002, 0.998);
	vec2 auv = (v_tile.xy + local * v_tile.zw) / grid;
	vec2 texel = uv * v_tile.zw * texel_per_tile;
	vec2 dx = dFdx(texel);
	vec2 dy = dFdy(texel);
	float lod = clamp(0.5 * log2(max(dot(dx, dx), dot(dy, dy))), 0.0, max_lod);
	return textureLod(atlas, auv, lod);
}
