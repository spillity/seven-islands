// Shared city surface: atlas tile x vertex colour, brush dabs, matte.
// Compatibility renderer: ALBEDO, vertex colours and textures are all sRGB here
// and the engine converts. Converting again crushes the darks.
// UV = repeat coordinates, UV2 = tile rect encoded as (tx + 64 * tw, ty + 64 * th).
#include "res://src/art/dusk.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D strokes : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float dab = 0.26;            // strength of the brush dabs
uniform float dab_scale = 0.55;      // dab tiles per metre
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;   // art/lane/weather.png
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
#ifdef ATLAS_VERTEX_MORE
	ATLAS_VERTEX_MORE      // a shader that moves some of its vertices
#endif
}
#endif

float atlas_lod(vec2 uv) {
	vec2 texel = uv * v_tile.zw * texel_per_tile;
	vec2 dx = dFdx(texel);
	vec2 dy = dFdy(texel);
	return clamp(0.5 * log2(max(dot(dx, dx), dot(dy, dy))), 0.0, max_lod);
}

vec4 atlas_at(vec2 uv, float lod) {
	// half a texel of this mip inside the edge, or the next tile shows as a line
	vec2 edge = 0.5 * exp2(ceil(lod)) / (texel_per_tile * v_tile.zw);
	vec2 auv = (v_tile.xy + clamp(fract(uv), edge, 1.0 - edge) * v_tile.zw) / grid;
	return textureLod(atlas, auv, lod);
}

vec4 atlas_sample(vec2 uv) {
	return atlas_at(uv, atlas_lod(uv));
}

// How far the sight line slides across the tile (in repeats) for each metre it
// goes in behind the face; per_m is repeats for a metre along u and v. Both are
// zero where the face is seen too edge-on. `p` is the view position, n the normal.
vec2 sight_slide(vec3 p, vec3 n, vec2 uv, out vec2 per_m) {
	vec3 px = dFdx(p);
	vec3 py = dFdy(p);
	vec2 ux = dFdx(uv);
	vec2 uy = dFdy(uv);
	float det = ux.x * uy.y - uy.x * ux.y;
	per_m = vec2(0.0);
	float facing = -dot(n, normalize(p));
	if (abs(det) < 1e-12 || facing < 0.08) {
		return vec2(0.0);
	}
	vec3 t = (px * uy.y - py * ux.y) / det;
	vec3 b = (py * ux.x - px * uy.x) / det;
	per_m = vec2(1.0 / length(t), 1.0 / length(b));
	vec3 v = normalize(p) / facing;
	return vec2(dot(v, t) / dot(t, t), dot(v, b) / dot(b, b));
}

#ifndef ATLAS_OWN_VERTEX
// Dusk tint, then square brush dabs as in painted.gdshaderinc.
vec3 dabs(vec3 base) {
	vec3 an = abs(normalize(v_objn));
	vec2 p = an.y > max(an.x, an.z) ? v_obj.xz : (an.x > an.z ? v_obj.zy : v_obj.xy);
	vec3 s = texture(strokes, p * dab_scale).rgb;
	base = dusk_tint(base);
	if (grime > 0.001 && an.y >= 0.5) {
		// trodden, oily patches on the ground
		float g = texture(strokes, p * 0.05 + 0.13).r * 0.6 + texture(strokes, p * 0.17).g * 0.45;
		base *= mix(vec3(1.0), vec3(0.80, 0.76, 0.80), smoothstep(0.46, 0.74, g) * grime);
		base = mix(base, vec3(dot(base, vec3(0.33))) * vec3(0.94, 0.88, 0.98), 0.55 * grime);   // mauve grey
	}
	if (grime > 0.001 && an.y < 0.5) {
		// limewash keeps its colour in the evening sun
		base = max(mix(vec3(dot(base, vec3(0.3, 0.6, 0.1))), base, 1.0 + 0.3 * grime), vec3(0.0));
		// the painted lane's own mould, worn lime and rain runs; a second, wider
		// reading of the mould keeps the tile from repeating down a street
		vec3 w = texture(weather, p * vec2(1.0, -1.0) / 12.0).rgb;
		float wide = texture(weather, p * vec2(1.0, -1.0) / 41.0 + 0.31).g;
		// lime laid on in coats: broad, soft patches, some warmer and some cooler
		base *= mix(0.93, 1.09, w.g) * mix(vec3(1.02, 0.98, 0.94), vec3(1.09, 1.0, 0.88), smoothstep(0.3, 0.7, wide));
		// kerb faces (the kerb tiles) take half of the foot shading, walls all of it
		bool kerb = (v_tile.y == 6.0 && v_tile.x > 0.5 && v_tile.x < 3.5) || (v_tile.y == 3.0 && v_tile.x == 5.0);
		float lift = kerb ? 0.5 : 1.0;
		// the splash zone, ragged at its top
		float foot = (1.0 - smoothstep(0.3, 1.2 + 2.0 * w.g, v_obj.y)) * lift;
		// mould gathers low down and only here and there above; rain runs everywhere
		float d = w.r * smoothstep(0.34, 0.66, wide) * (0.5 + 0.5 * foot) + w.b * 0.38 + foot * 0.35;
		// towers and glass are newer than the monsoon
		d *= mix(1.0, 0.25, smoothstep(24.0, 34.0, v_obj.y)) * (1.0 - smoothstep(0.0, 0.12, base.b - base.r));
		base *= mix(vec3(1.0), vec3(0.56, 0.49, 0.45), clamp(d * grime * 1.1, 0.0, 0.8));
		// painted shade where the wall meets the ground
		base *= mix(vec3(1.0), vec3(0.74, 0.68, 0.67), (1.0 - smoothstep(0.15, 0.9, v_obj.y)) * lift);
	}
	return base * clamp(1.0 + ((s.r - 0.5) * 0.7 + (s.g - 0.5) * 0.3) * dab * 1.5, 0.3, 1.9);
}
#endif
