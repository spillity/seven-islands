// The painted people (tools/art/people): one mesh, one material, any colours.
//   COLOR.rgb  painting on the piece (folds, blush, strands), stored at GAIN
//   COLOR.a    1 - how far the vertex goes with the jaw
//   UV         cloth repeats for woven kinds, else metres round the body
//   CUSTOM0.r  outfit slot / 8:  0 fixed colour, 1 skin, 2 top, 3 bottom, 4 hair, 5 shoes, 6 accent
//   CUSTOM0.g  kind / 16: 0 cloth, 1 denim, 2 plaid, 3 skin, 4 hair, 5 leather, 6 eye, 7 metal, 8 brow, 9 strap
#include "res://src/art/dusk.gdshaderinc"
#include "res://src/art/figure_light.gdshaderinc"
uniform sampler2D cloth_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D denim_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D plaid_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D strokes : filter_linear_mipmap, repeat_enable, hint_default_white;

const float GAIN = 1.0 / 0.70;

varying flat float v_kind;
varying vec3 v_dye;
varying float v_up;           // metres above the soles, as far as the shader can tell

vec3 paint_person(vec3 paint, vec2 uv) {
	vec3 base = paint * GAIN * v_dye;
	float k = v_kind;
	if (k > 5.5 && k < 6.5) {             // an eye: uv runs from its middle, 1 = the ball's edge
		float d = length(uv);
		vec3 iris = paint * GAIN * (0.75 + 1.1 * smoothstep(0.20, 0.46, d));
		vec3 e = mix(iris, vec3(0.78, 0.72, 0.67) * (1.0 - 0.25 * smoothstep(0.55, 1.0, d)), smoothstep(0.47, 0.55, d));
		e = mix(e, vec3(0.05, 0.035, 0.03), (1.0 - smoothstep(0.17, 0.23, d)) + 0.7 * smoothstep(0.40, 0.48, d) * (1.0 - smoothstep(0.48, 0.55, d)));
		e *= 1.0 - 0.60 * smoothstep(0.05, 0.42, uv.y);                 // the lid's shadow
		e += vec3(0.75) * (1.0 - smoothstep(0.05, 0.10, length(uv - vec2(-0.14, 0.15))));
		return dusk_tint(e);
	}
	if (k < 2.5) {
		vec3 t = k < 0.5 ? texture(cloth_tex, uv).rgb : (k < 1.5 ? texture(denim_tex, uv).rgb : texture(plaid_tex, uv).rgb);
		base *= t * 1.96;                 // the weaves are neutral at 0.51
	} else if (k < 5.5 || k > 7.5) {
		float scale = k < 3.5 ? 5.0 : (k < 4.5 ? 9.0 : 4.0);
		float dab = k < 3.5 ? 0.09 : (k < 4.5 ? 0.45 : 0.26);
		vec3 s = texture(strokes, uv * scale).rgb;
		base *= clamp(1.0 + ((s.r - 0.5) * 0.7 + (s.g - 0.5) * 0.3) * dab * 1.5, 0.3, 1.9);
	}
	if (k > 2.5 && k < 3.5) base = mix(vec3(dot(base, vec3(0.35, 0.45, 0.20))), base, 0.80);   // dusk alone would turn skin orange
	return dusk_tint(base);
}

// The last of the paint: the shade that gathers round the feet and seats them
// on the ground, then the key and rim. Gives back the rim for v_rim.
float finish_person(inout vec3 albedo, vec3 n, vec3 view, vec3 up) {
	albedo *= 0.52 + 0.48 * smoothstep(0.0, 0.50, v_up);
	if (v_kind > 5.5 && v_kind < 6.5) return 0.0;          // never the eyes
	return figure_light(albedo, n, view, up);
}

// Soft light past the terminator, warm on skin. Only eyes and metal shine.
void light() {
	float ndl = dot(NORMAL, LIGHT);
	bool skin = v_kind > 2.5 && v_kind < 3.5;
	float wrap = skin ? 0.42 : 0.35;
	float w = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	vec3 d = vec3(w * w * (1.5 - 0.5 * w));
	if (skin) {
		d += vec3(0.9, 0.25, 0.1) * clamp(w - max(ndl, 0.0), 0.0, 1.0) * 0.08;
	}
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL && (v_kind < 5.5 || v_kind > 6.5)) {
		DIFFUSE_LIGHT += figure_sun(ALBEDO, d * vec3(ATTENUATION), skin ? 0.36 : 0.22) * LIGHT_COLOR / PI;
	}
	if (v_kind > 3.5 && v_kind < 4.5) {      // the sheen on oiled hair
		float s = pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 9.0);
		DIFFUSE_LIGHT += s * 1.6 * ATTENUATION * LIGHT_COLOR / PI;
	}
	if (v_kind > 5.5 && v_kind < 7.5) {
		float s = pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 40.0);
		DIFFUSE_LIGHT += vec3(1.0, 0.85, 0.7) * s * 1.2 * ATTENUATION * LIGHT_COLOR / PI;
	}
}
