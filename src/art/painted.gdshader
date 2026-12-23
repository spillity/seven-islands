shader_type spatial;
// The painted look: a surface is base colour (vertex colour x painted texture,
// with ambient occlusion already in the vertex colour) broken up by square
// brush dabs, lit softly. No mirror-like highlights anywhere: `sheen` is a
// broad, dull glow for metal, plastic and hair.
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D strokes : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float use_tex = 0.0;
uniform vec2 tex_scale = vec2(1.0);
uniform float tex_gain = 1.0;
uniform float dab = 0.26;            // strength of the brush dabs
uniform float dab_scale = 1.0;      // dab tiles per metre
uniform float wrap = 0.25;          // light carried past the terminator
uniform float warm_edge = 0.0;      // skin: the terminator goes warm red
uniform float sheen = 0.0;
uniform float sheen_pow = 16.0;
uniform float glow = 0.0;

varying vec3 v_obj;
varying vec3 v_objn;

// Compatibility renderer: ALBEDO, vertex colours and textures are all in sRGB
// here and the engine does the conversion. Converting again crushes the darks.
void vertex() {
	v_obj = VERTEX;
	v_objn = NORMAL;
}

void fragment() {
	vec3 base = COLOR.rgb;
	if (use_tex > 0.5) {
		vec3 t = texture(tex, UV * tex_scale).rgb;
		base *= tex_gain > 1.5 ? t * 1.96 : t;      // cloth tiles are neutral at 0.51
	}
	if (dab > 0.001) {
		vec3 an = abs(normalize(v_objn));
		vec2 p = an.y > max(an.x, an.z) ? v_obj.xz : (an.x > an.z ? v_obj.zy : v_obj.xy);
		vec3 s = texture(strokes, p * dab_scale).rgb;
		float k = (s.r - 0.5) * 0.7 + (s.g - 0.5) * 0.3;
		base *= clamp(1.0 + k * dab * 1.5, 0.3, 1.9);
	}
	ALBEDO = base;
	ROUGHNESS = 1.0;
	EMISSION = base * glow;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float w = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	vec3 d = vec3(w * w * (1.5 - 0.5 * w));
	float band = clamp(w - max(ndl, 0.0), 0.0, 1.0);
	d += vec3(0.9, 0.25, 0.1) * band * warm_edge;
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	if (sheen > 0.0) {
		float s = pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), sheen_pow);
		DIFFUSE_LIGHT += vec3(1.0, 0.85, 0.7) * s * sheen * 3.0 * ATTENUATION * LIGHT_COLOR / PI;
	}
}
