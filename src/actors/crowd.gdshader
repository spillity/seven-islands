shader_type spatial;
// Background crowd: one MultiMesh per body, walked in the vertex shader.
// `poses` holds the skinning matrices of every walk and habit of this body
// (Crowd._pose_texture): 3 texels per bone across, one row per key frame down.
// UV.x = id of the carried thing this vertex belongs to (0 = the person).
// UV.y = outfits that wear this vertex, one bit each (0 = every outfit).
// UV2.x = which of the outfit's colours it takes (Wardrobe.Tint).
// CUSTOM1 = four bone indices / 255, CUSTOM2 = their weights.
// Instance colour alpha = 1 - id / 16 of the thing this walker carries.
// INSTANCE_CUSTOM: r = place in the step 0..1, g = style A + 32 * style B,
// b = outfit + 8 * top shade + 64 * bottom shade, a = blend from A to B.
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://src/art/dusk.gdshaderinc"
#include "res://src/art/soft_light.gdshaderinc"

// eight outfits of eight shades each (Wardrobe)
uniform vec3 tops[64];
uniform vec3 bottoms[64];
uniform vec3 accents[64];
uniform int arms[8];          // 0 bare, 1 short sleeves, 2 long, 3 long in the accent colour
uniform int bare_legs[8];
uniform vec3 skin;
// PC tier: CUSTOM0 = MakeHuman UV (xy) into the shared skin masks, z = kind
// (1 skin, 3 hair); lips, brows and cavities as on the full people shader
uniform sampler2D skin_masks : hint_default_white, filter_linear_mipmap, repeat_disable;
varying vec3 v_mh;
uniform sampler2D poses : filter_linear, repeat_disable;
uniform float pose_keys = 32.0;
uniform float pose_rows = 33.0;

// one bone's matrix rows, eased between key frames by the texture filter
void bone_rows(float bone, float v, out vec4 r0, out vec4 r1, out vec4 r2) {
	r0 = textureLod(poses, vec2((bone * 3.0 + 0.5) / 60.0, v), 0.0);
	r1 = textureLod(poses, vec2((bone * 3.0 + 1.5) / 60.0, v), 0.0);
	r2 = textureLod(poses, vec2((bone * 3.0 + 2.5) / 60.0, v), 0.0);
}

void vertex() {
	v_mh = CUSTOM0.xyz;
	float carried = floor((1.0 - COLOR.a) * 16.0 + 0.5);
	int code = int(INSTANCE_CUSTOM.b + 0.5);
	int worn = code % 8;
	if ((UV.x > 0.5 && abs(UV.x - carried) > 0.5) || (UV.y > 0.5 && ((int(UV.y + 0.5) >> worn) & 1) == 0)) {
		VERTEX = vec3(0.0);     // somebody else's bag or saree: collapse it
	} else {
		float ga = mod(INSTANCE_CUSTOM.g + 0.5, 32.0) - 0.5;
		float gb = floor((INSTANCE_CUSTOM.g + 0.5) / 32.0);
		float key = fract(INSTANCE_CUSTOM.r) * pose_keys + 0.5;
		float va = (ga * (pose_keys + 1.0) + key) / pose_rows;
		float vb = (gb * (pose_keys + 1.0) + key) / pose_rows;
		float bl = INSTANCE_CUSTOM.a;
		vec4 m0 = vec4(0.0);
		vec4 m1 = vec4(0.0);
		vec4 m2 = vec4(0.0);
		for (int i = 0; i < 4; i++) {
			float w = CUSTOM2[i];
			if (w < 0.01) {
				continue;
			}
			float bone = floor(CUSTOM1[i] * 255.0 + 0.5);
			vec4 r0;
			vec4 r1;
			vec4 r2;
			if (bl < 0.995) {
				bone_rows(bone, va, r0, r1, r2);
				m0 += r0 * w * (1.0 - bl);
				m1 += r1 * w * (1.0 - bl);
				m2 += r2 * w * (1.0 - bl);
			}
			if (bl > 0.005) {
				bone_rows(bone, vb, r0, r1, r2);
				m0 += r0 * w * bl;
				m1 += r1 * w * bl;
				m2 += r2 * w * bl;
			}
		}
		vec4 p = vec4(VERTEX, 1.0);
		VERTEX = vec3(dot(m0, p), dot(m1, p), dot(m2, p));
		NORMAL = normalize(vec3(dot(m0.xyz, NORMAL), dot(m1.xyz, NORMAL), dot(m2.xyz, NORMAL)));
	}
	int tint = int(UV2.x + 0.5);
	if (tint > 0) {
		vec3 top = tops[worn * 8 + (code >> 3) % 8];
		vec3 bottom = bottoms[worn * 8 + (code >> 6) % 8];
		vec3 accent = accents[worn * 8 + (code >> 3) % 8];
		vec3 dye = top;
		if (tint == 2) dye = bottom;
		else if (tint == 3) dye = arms[worn] < 2 ? skin : (arms[worn] == 3 ? accent : top);
		else if (tint == 4) dye = arms[worn] == 0 ? skin : (arms[worn] == 3 ? accent : top);
		else if (tint == 5) dye = bare_legs[worn] == 1 ? skin : bottom;
		else if (tint == 6) dye = accent;
		COLOR.rgb *= dye;
	}
}

void fragment() {
	vec3 c = COLOR.rgb;
	if (v_mh.z > 0.5 && v_mh.z < 1.5) {
		vec4 m = texture(skin_masks, v_mh.xy);
		c *= mix(0.82, 1.0, clamp(m.a * 2.0, 0.0, 1.0)) * mix(1.0, 1.15, clamp(m.a * 2.0 - 1.0, 0.0, 1.0));
		c = mix(c, c * vec3(0.75, 0.5, 0.5), m.r);
		c = mix(c, vec3(0.17, 0.15, 0.15), m.g * 0.85);
	}
	ALBEDO = dusk_tint(c);
	ROUGHNESS = v_mh.z > 0.5 && v_mh.z < 1.5 ? 0.6 : 0.85;
}
