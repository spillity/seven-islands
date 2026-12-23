shader_type spatial;
// Open shop fronts: own atlas (art/shop_atlas.png), tinted by vertex colour,
// a little lit from inside so a row of shops glows at dusk. The painted room
// stands behind the opening: the sight line is followed to its back wall, its
// sides, ceiling or floor, so passing by shows real depth without triangles.
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://src/art/city.gdshaderinc"
#include "res://src/art/soft_light.gdshaderinc"

uniform float glow = 0.46;
uniform float room = 1.1;            // metres to the back wall
uniform float counter = 0.35;        // metres to the counter, the lower part
uniform float counter_top = 0.60;    // where the counter ends, from the top

void fragment() {
	float lod = atlas_lod(UV);
	vec2 per_m;
	vec2 slide = sight_slide(VERTEX, NORMAL, UV, per_m);
	float k = smoothstep(70.0, 45.0, length(VERTEX));
	float light = 1.0;
	vec2 uv = UV;
	vec2 q = UV + slide * counter * k;
	if (q.y > counter_top) {
		uv = q;                       // the counter and what stands before it
	} else {
		uv = UV + slide * room * k;
		if (uv.y > counter_top) {
			// over the counter's top, on the way to the back
			uv.y = counter_top;
			light = 0.8;
		}
	}
	// outside the back wall: the room's side, ceiling or floor, darker inwards
	vec2 over = max(max(-uv, uv - 1.0), vec2(0.0)) / max(per_m, vec2(1e-4)) * step(1e-5, per_m);
	if (over.x + over.y > 0.0) {
		light *= mix(0.80, 0.46, clamp((over.x + over.y) * 1.6, 0.0, 1.0));
	}
	vec4 c = atlas_at(clamp(uv, 0.012, 0.988), lod);
	c.rgb *= light;
	ALBEDO = dabs(c.rgb * COLOR.rgb);
	EMISSION = c.rgb * c.rgb * glow;
	ROUGHNESS = 0.9;
}
