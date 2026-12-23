shader_type spatial;
// Modelled people (PeopleMesh): realistic skin, eyes, hair and cloth on every
// renderer tier, including Compatibility and Mobile, which have no real
// subsurface scattering.
//
// Inputs from PeopleMesh:
//   COLOR    base colour (skin tone, cloth colour, hair colour), sRGB
//   UV, UV2  city atlas tile (cloth weave, denim, plaid), see city.gdshaderinc
//   CUSTOM0  xy = MakeHuman UV into skin_masks, z = kind (0 cloth, 1 skin,
//            2 eye, 3 hair), w = lip colour strength
//   CUSTOM1  rgb = hair colour (brows and stubble), a = beard amount
//
// Skin: masks from tools/art/people/face_masks.py (lips, brows, stubble,
// cavities, palms), wrap lighting with a warm terminator as a cheap
// subsurface fake, soft sheen. Eyes: wet highlight. Hair: banded anisotropic
// sheen. Cloth: matte with a soft fuzz rim.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#define ATLAS_OWN_VERTEX
#include "res://src/art/city.gdshaderinc"

uniform sampler2D skin_masks : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float wrap = 0.42;                      // how far light bleeds past the terminator
uniform vec3 scatter_tint : source_color = vec3(0.92, 0.36, 0.26);

// where the chin has gone, in the body's own space (Acting opens the mouth);
// each skin vertex follows by its jaw weight, kept in 1 - COLOR.a
instance uniform vec3 jaw = vec3(0.0);

varying float v_kind;
varying vec4 v_mh;
varying vec4 v_hair;
varying vec3 v_obj;

void vertex() {
	// COLOR stays sRGB, see city.gdshaderinc
	vec2 span = floor(UV2 / 64.0);
	v_tile = vec4(UV2 - span * 64.0, max(span, vec2(1.0)));
	v_kind = CUSTOM0.z;
	v_mh = CUSTOM0;
	v_hair = CUSTOM1;
	v_obj = VERTEX;
	VERTEX += jaw * (1.0 - COLOR.a);
	COLOR.a = 1.0;
}

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void fragment() {
	vec3 base = COLOR.rgb;
	float kind = v_kind;
	float rough = 0.85;
	float spec = 0.3;
	if (kind < 0.5) {
		// cloth: the atlas weave, a little darker in creases (normal facing down)
		vec4 c = atlas_sample(UV);
		base *= c.rgb;
		rough = 0.92;
		spec = 0.22;
	} else if (kind < 1.5) {
		vec4 m = texture(skin_masks, v_mh.xy);
		float tone = m.a * 2.0;                       // 1 = none
		vec3 skin = base * mix(0.82, 1.0, smoothstep(0.0, 1.0, tone)) * mix(1.0, 1.18, smoothstep(1.0, 1.7, tone));
		// lips: deeper and redder than the skin around them
		vec3 lip = base * vec3(0.78, 0.52, 0.52) * mix(1.0, 1.1, v_mh.w);
		lip = mix(lip, vec3(0.42, 0.10, 0.14), v_mh.w * 0.6);
		skin = mix(skin, lip, m.r);
		// stubble: broken by fine noise so it reads as hairs, not paint
		float grain = hash3(floor(v_obj * 900.0));
		float stub = m.b * v_hair.a * smoothstep(0.25, 0.9, grain + v_hair.a * 0.4);
		skin = mix(skin, v_hair.rgb * 0.6 + skin * 0.4, clamp(stub * 0.7, 0.0, 0.6));
		// brows: hair colour, feathered
		float brow = m.g * smoothstep(0.15, 0.6, grain * 0.5 + m.g * 0.8);
		skin = mix(skin, v_hair.rgb * 0.9, clamp(brow * 1.1, 0.0, 0.95));
		float lum = dot(skin, vec3(0.3, 0.55, 0.15));
		base = mix(vec3(lum), skin, 0.8) * 0.95;
		rough = mix(0.68, 0.45, m.r);                // lips are glossier
		spec = mix(0.18, 0.3, m.r);
	} else if (kind < 2.5) {
		rough = 0.08;                                // wet eye
		spec = 0.6;
	} else {
		// hair: strand bands along the head, darker at the roots
		float band = hash3(vec3(floor(v_obj.x * 420.0 + v_obj.z * 380.0), floor(v_obj.y * 12.0), 0.0));
		base = base * vec3(1.12, 1.0, 0.88) * mix(0.72, 1.12, band);
		// low specular: a dark head reflecting the pink sky turns purple
		rough = 0.75;
		spec = 0.08;
		// outer shells: strands thin out, so the edge of the cut is soft
		if (v_mh.w > 0.5) {
			float strand = hash3(vec3(floor(v_obj.x * 700.0 + v_obj.z * 650.0), floor(v_obj.y * 40.0), v_mh.w));
			if (strand < 0.25 + 0.3 * v_mh.w) {
				discard;
			}
		}
	}
	ALBEDO = dusk_tint(base * 0.94 + 0.06);      // painted blacks stay brown
	ROUGHNESS = rough;
	SPECULAR = spec;
	// fuzz rim on cloth and skin, picks up the warm sky at grazing angles
	RIM = (kind < 0.5) ? 0.35 : ((kind < 1.5) ? 0.25 : 0.0);
	RIM_TINT = 0.7;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float kind = v_kind;
	vec3 diff;
	if (kind > 0.5 && kind < 1.5) {
		// skin: wrap diffuse, the band around the terminator turns warm red
		float w = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
		float lam = clamp(ndl, 0.0, 1.0);
		float band = clamp(w - lam, 0.0, 1.0);
		diff = vec3(lam) + scatter_tint * band * 0.3;
	} else if (kind < 0.5) {
		// cloth: a little wrap too, so folds do not go black
		diff = vec3(clamp((ndl + 0.2) / 1.2, 0.0, 1.0));
	} else {
		diff = vec3(clamp(ndl, 0.0, 1.0));
	}
	DIFFUSE_LIGHT += diff * ATTENUATION * LIGHT_COLOR / PI;
	// specular: Blinn-Phong lobe sized by roughness
	vec3 h = normalize(VIEW + LIGHT);
	float r = kind > 1.5 && kind < 2.5 ? 0.08 : (kind > 2.5 ? 0.45 : (kind > 0.5 ? 0.5 : 0.9));
	float pw = 2.0 / max(r * r * r * r, 0.0005) - 2.0;
	float s = pow(clamp(dot(NORMAL, h), 0.0, 1.0), pw) * (pw + 8.0) / 25.13;
	float amt = kind > 1.5 && kind < 2.5 ? 0.9 : (kind > 2.5 ? 0.025 : (kind > 0.5 ? 0.05 : 0.01));
	if (kind > 2.5) {
		// hair: anisotropic highlight band across the strands (tangent ~ down the head)
		vec3 t = normalize(cross(NORMAL, vec3(1.0, 0.0, 0.0)) + vec3(0.0001));
		float th = dot(t, h);
		s = pow(sqrt(max(0.0, 1.0 - th * th)), 80.0) * 0.5;
	}
	vec3 stint = kind > 2.5 ? mix(vec3(1.0), ALBEDO, 0.5) : vec3(1.0);
	SPECULAR_LIGHT += stint * s * amt * clamp(ndl, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR;
}
