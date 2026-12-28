shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://src/art/city.gdshaderinc"
global uniform float leaf_clear;    // metres of leaves cleared round the crosshair while a gun is up
#include "res://src/art/soft_light.gdshaderinc"

// Shop awnings are drawn here too, marked in the vertex alpha (Facade.awning):
// below 0.6 sloping cloth, saying how far out the hem is ((a - 0.1) * 4 m);
// 0.65 the hanging valance, whose foot is cut into scallops. The struts are
// marked as cloth. Everything else has alpha 1. On an awning UV.x is metres from the
// awning's middle, and UV.y carries 4 * (rib spacing in cm) on top.

void fragment() {
	// the big leaf tiles (4 x 4) can go further down the mips than the 32 px ones
	float lod = clamp(atlas_lod(UV), 0.0, max_lod + log2(v_tile.z));
	vec4 c = atlas_at(UV, lod);
	if (c.a < 0.5) {
		discard;
	}
	vec3 col = c.rgb * COLOR.rgb;
	float kind = COLOR.a;
	float depth = -VERTEX.z;
	if (kind < 0.7) {
		float code = floor((UV.y + 3.0) / 4.0);
		float seg = code * 0.01;
		// An awning goes, whole, when the camera is under it or at its hem: it
		// would fill the screen with one flat sheet. Everything here is the same
		// all over one awning, so it is never half there.
		vec3 to_cam = CAMERA_POSITION_WORLD - (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec2 out_dir = normalize(v_objn.xz + vec2(1e-5));
		float hem = kind < 0.6 ? (kind - 0.1) * 4.0 : 0.0;
		float beyond = dot(to_cam.xz, out_dir) - hem;                        // past the hem, outward
		float aside = dot(to_cam.xz, vec2(out_dir.y, -out_dir.x)) + UV.x;    // from its middle
		if (beyond < 0.9 && beyond > -3.0 && abs(aside) < seg * 1.5 + 0.8 && CAMERA_POSITION_WORLD.y < 3.2) {
			discard;
		}
		float ribs = UV.x / seg + 1.5;      // 0..3, whole numbers on the ribs
		if (kind < 0.6) {
			// the cloth bellies between its ribs
			col *= 0.84 + 0.24 * sin(fract(ribs) * PI);
		} else {
			// round tongues along the foot (four to a rib), a pale braid above
			float s = fract(ribs * 4.0) * 2.0 - 1.0;
			float above = -(UV.y - code * 4.0) * 1.2 - 0.09 * (1.0 - sqrt(max(1.0 - s * s, 0.0)));
			if (above < 0.0) {
				discard;
			}
			col = mix(col, vec3(0.86, 0.76, 0.55), 0.6 * step(above, 0.035));
			col *= 0.9 + 0.16 * sin(fract(ribs) * PI);
		}
	} else {
		// leaves and railings right in front of the lens thin out to nothing
		vec2 off = (SCREEN_UV - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float reach = 2.6 + leaf_clear * (1.0 - smoothstep(0.22, 0.45, length(off)));
		float near_t = smoothstep(reach * 0.27, reach, depth);
		near_t *= mix(1.0, step(reach * 0.6, depth), step(2.7, reach));
		if (near_t < 1.0 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= near_t) {
			discard;
		}
	}
	ALBEDO = dabs(col);
	ROUGHNESS = 1.0;
}
