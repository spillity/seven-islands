shader_type spatial;
// Background crowd: one MultiMesh per look, walked in the vertex shader and
// painted like the people near Adi (people.gdshaderinc).
// `poses` holds the skinning matrices of every walk and habit of this body
// (Crowd._pose_texture): 3 texels per bone across, one row per key frame down.
// UV2.x = id of the carried thing this vertex belongs to (0 = the person).
// CUSTOM1 = four bone indices / 255, CUSTOM2 = their weights.
// Instance colour alpha = 1 - id / 16 of the thing this walker carries.
// INSTANCE_CUSTOM: r = place in the step 0..1, g = style A + 32 * style B,
// b = skin + 8 * top shade + 64 * bottom shade, a = blend from A to B.
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://src/art/people.gdshaderinc"

// eight shades of each thing (Wardrobe.colours)
uniform vec3 skin_dyes[8];
uniform vec3 top_dyes[8];
uniform vec3 bottom_dyes[8];
uniform vec3 hair_dyes[8];
uniform vec3 shoes_dyes[8];
uniform vec3 accent_dyes[8];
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
	v_kind = floor(CUSTOM0.g * 16.0 + 0.5);
	float carried = floor((1.0 - COLOR.a) * 16.0 + 0.5);
	int code = int(INSTANCE_CUSTOM.b + 0.5);
	v_up = VERTEX.y;            // the rest pose's height, before the skinning
	if (UV2.x > 0.5 && abs(UV2.x - carried) > 0.5) {
		VERTEX = vec3(0.0);     // somebody else's bag: collapse it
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
	int slot = int(CUSTOM0.r * 8.0 + 0.5);
	v_dye = vec3(1.0);
	if (slot == 1) v_dye = skin_dyes[code % 8];
	else if (slot == 2) v_dye = top_dyes[(code >> 3) % 8];
	else if (slot == 3) v_dye = bottom_dyes[(code >> 6) % 8];
	else if (slot == 4) v_dye = hair_dyes[code % 8];
	else if (slot == 5) v_dye = shoes_dyes[(code >> 6) % 8];
	else if (slot == 6) v_dye = accent_dyes[(code >> 3) % 8];
	// Somebody right by the lens (within a metre over the ground) would fill
	// the frame: not drawn at all.
	vec3 from_them = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	if (dot(from_them.xz, from_them.xz) < 1.0 && from_them.y > -0.5 && from_them.y < 2.6) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 alb = paint_person(COLOR.rgb, UV);
	v_rim = finish_person(alb, NORMAL, VIEW, VIEW_MATRIX[1].xyz);
	ALBEDO = alb;
	ROUGHNESS = 1.0;
}
