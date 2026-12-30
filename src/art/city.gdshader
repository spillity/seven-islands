shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://src/art/city.gdshaderinc"
#include "res://src/art/soft_light.gdshaderinc"

// Windows sit back in the wall without any triangles: tiles mark their panes
// with an alpha near 0.63 (see `sunk` in tools/art/gen_atlas.py) and the sight
// line is followed into the hole. Where it meets the edge first, the wall's
// own thickness shows.
uniform float window_depth = 0.24;      // metres
uniform float window_range = 60.0;      // flat again beyond this

bool sunk(float a) {
	return a > 0.45 && a < 0.82;
}

void fragment() {
	float lod = atlas_lod(UV);
	vec4 c = atlas_at(UV, lod);
	vec3 tint = COLOR.rgb;
	vec2 per_m;
	vec2 slide = sight_slide(VERTEX, NORMAL, UV, per_m);
	float depth = window_depth * smoothstep(window_range, window_range * 0.6, length(VERTEX));
	if (sunk(c.a) && depth > 0.01 && abs(v_objn.y) < 0.5) {
		vec2 hit = UV + slide * depth;
		bool side = false;
		for (int i = 1; i <= 6; i++) {
			vec2 q = UV + slide * depth * float(i) / 6.0;
			if (!sunk(atlas_at(q, 0.0).a)) {
				hit = q;
				side = true;
				break;
			}
		}
		if (side) {
			// lintel in shade, sill in light, jambs between
			vec2 run = slide / max(length(slide), 1e-5);
			c.rgb = vec3(0.86, 0.82, 0.78) * mix(0.62, mix(0.34, 0.95, step(0.0, run.y)), abs(run.y));
		} else {
			c = atlas_at(hit, lod);
			// the lintel throws its shadow over the top of the pane
			if (!sunk(atlas_at(hit - vec2(0.0, per_m.y * depth * 0.9), 0.0).a)) {
				c.rgb *= 0.58;
			}
		}
	}
	ALBEDO = dabs(c.rgb * tint);
	ROUGHNESS = 1.0;
}
