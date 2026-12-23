// Shared city surface: atlas tile x vertex colour, brush dabs, matte.
// Compatibility renderer: ALBEDO, vertex colours and textures are all sRGB here
// and the engine converts. Converting again crushes the darks.
// UV = repeat coordinates, UV2 = tile rect encoded as (tx + 64 * tw, ty + 64 * th).
#include "res://src/art/dusk.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D strokes : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float dab = 0.26;            // strength of the brush dabs
uniform float dab_scale = 0.55;      // dab tiles per metre
uniform float grime = 0.0;           // monsoon mould and rain marks on walls
uniform float grid = 16.0;
uniform float max_lod = 2.0;
uniform float texel_per_tile = 32.0;   // stop mips before neighbouring tiles bleed in

varying vec4 v_tile;           // xy = tile origin, zw = tile span (in tiles)
#ifndef ATLAS_OWN_VERTEX
varying vec3 v_obj;
varying vec3 v_objn;
#endif

#ifndef ATLAS_OWN_VERTEX
void vertex() {
	v_obj = VERTEX;
	v_objn = NORMAL;
	vec2 span = floor(UV2 / 64.0);
	v_tile = vec4(UV2 - span * 64.0, max(span, vec2(1.0)));
}
#endif

vec4 atlas_sample(vec2 uv) {
	vec2 texel = uv * v_tile.zw * texel_per_tile;
	vec2 dx = dFdx(texel);
	vec2 dy = dFdy(texel);
	float lod = clamp(0.5 * log2(max(dot(dx, dx), dot(dy, dy))), 0.0, max_lod);
	// half a texel of this mip inside the edge, or the next tile shows as a line
	vec2 edge = 0.5 * exp2(ceil(lod)) / (texel_per_tile * v_tile.zw);
	vec2 auv = (v_tile.xy + clamp(fract(uv), edge, 1.0 - edge) * v_tile.zw) / grid;
	return textureLod(atlas, auv, lod);
}

#ifndef ATLAS_OWN_VERTEX
// Dusk tint, then square brush dabs as in painted.gdshaderinc.
vec3 dabs(vec3 base) {
	vec3 an = abs(normalize(v_objn));
	vec2 p = an.y > max(an.x, an.z) ? v_obj.xz : (an.x > an.z ? v_obj.zy : v_obj.xy);
	vec3 s = texture(strokes, p * dab_scale).rgb;
	base = dusk_tint(base);
	if (grime > 0.001 && an.y < 0.5) {
		// big soft patches, and marks drawn out by the rain
		float m = texture(strokes, p * 0.045 + 0.37).r * 0.6 + texture(strokes, p * vec2(0.21, 0.035)).g * 0.55;
		float st = texture(strokes, p * vec2(0.55, 0.045) + 0.11).r;
		float d = smoothstep(0.58, 0.84, m) * 0.8 + smoothstep(0.60, 0.95, st) * 0.45;
		base = mix(base, base * vec3(0.40, 0.33, 0.31), clamp(d * grime, 0.0, 0.85));
	}
	return base * clamp(1.0 + ((s.r - 0.5) * 0.7 + (s.g - 0.5) * 0.3) * dab * 1.5, 0.3, 1.9);
}
#endif
