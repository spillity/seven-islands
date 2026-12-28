shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://src/art/city.gdshaderinc"
global uniform float leaf_clear;    // metres of leaves cleared round the crosshair while a gun is up
#include "res://src/art/soft_light.gdshaderinc"

// Shop awnings are drawn here too, marked in the vertex alpha (Facade.awning):
// below 0.6 sloping cloth, saying how far out the hem is ((a - 0.1) * 4 m);
// 0.65 the hanging valance, whose foot is cut into scallops; 0.72 the struts.
// Everything else has alpha 1.

void fragment() {
	// the big leaf tiles (4 x 4) can go further down the mips than the 32 px ones
	float lod = clamp(atlas_lod(UV), 0.0, max_lod + log2(v_tile.z));
	vec4 c = atlas_at(UV, lod);
	if (c.a < 0.5) {
		discard;
	}
	vec3 col = c.rgb * COLOR.rgb;
	float kind = COLOR.a;
	float near_t = 1.0;
	float depth = -VERTEX.z;
	if (kind < 0.9) {
		// An awning clears away whole when the camera is behind its hem line
		// (under it or between it and the wall) and close: it would fill the
		// screen with one flat sheet. Seen from the street it stays.
		float gone = 1.0 - smoothstep(3.4, 4.2, depth);
		if (kind < 0.7) {
			vec3 to_cam = CAMERA_POSITION_WORLD - (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
			float hem = kind < 0.6 ? (kind - 0.1) * 4.0 : 0.0;
			float beyond = dot(to_cam.xz, normalize(v_objn.xz + vec2(1e-5))) - hem;
			gone *= 1.0 - smoothstep(0.1, 0.7, beyond);
			gone *= 1.0 - smoothstep(0.7, 1.2, to_cam.y);      // from above it stays
		}
		near_t = min(1.0 - gone, smoothstep(0.5, 1.2, depth));
		if (kind < 0.6) {
			// the cloth bellies between its ribs (UV.x runs 0..1 from rib to rib)
			col *= 0.84 + 0.24 * sin(fract(UV.x) * PI);
		} else if (kind < 0.7) {
			// round tongues along the foot (four to a rib), a pale braid above
			float s = fract(UV.x * 4.0) * 2.0 - 1.0;
			float above = -UV.y * 1.2 - 0.09 * (1.0 - sqrt(1.0 - s * s));
			if (above < 0.0) {
				discard;
			}
			col = mix(col, vec3(0.86, 0.76, 0.55), 0.6 * step(above, 0.035));
			col *= 0.9 + 0.16 * sin(fract(UV.x) * PI);
		}
	} else {
		// leaves and railings right in front of the lens thin out to nothing
		vec2 off = (SCREEN_UV - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float reach = 2.6 + leaf_clear * (1.0 - smoothstep(0.22, 0.45, length(off)));
		near_t = smoothstep(reach * 0.27, reach, depth);
		near_t *= mix(1.0, step(reach * 0.6, depth), step(2.7, reach));
	}
	if (near_t < 1.0 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= near_t) {
		discard;
	}
	ALBEDO = dabs(col);
	ROUGHNESS = 1.0;
}
