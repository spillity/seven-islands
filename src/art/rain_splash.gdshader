shader_type spatial;
// Rings where drops land, on the road or on the flood. Same wrapping as rain.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float size = 18.0;
uniform float ground = 0.07;
uniform vec3 tint : source_color = vec3(0.86, 0.84, 0.92);
varying float age;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	float h = COLOR.r;
	float beat = TIME * 2.4 + h * 7.0;
	age = fract(beat);
	float n = floor(beat);
	vec2 at = vec2(hash(vec2(h, n)), hash(vec2(n, h * 3.0))) * size;
	at = mod(at - CAMERA_POSITION_WORLD.xz + size * 0.5, size) - size * 0.5;
	float r = (0.03 + 0.13 * age) * step(COLOR.g, amount);
	VERTEX = vec3(CAMERA_POSITION_WORLD.x + at.x + (UV.x - 0.5) * 2.0 * r, ground, CAMERA_POSITION_WORLD.z + at.y + (UV.y - 0.5) * 2.0 * r);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = tint;
	ALPHA = smoothstep(0.62, 0.8, d) * (1.0 - smoothstep(0.86, 1.0, d)) * (1.0 - age) * 0.55;
}
