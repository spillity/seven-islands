shader_type spatial;
// Colour thrown on somebody: four blotchy layers over whatever they wear.
render_mode blend_mix, depth_draw_never, cull_back;

uniform vec4 amt = vec4(0.0);      // how much of each colour, 0..1
uniform vec3 c0 : source_color = vec3(0.98, 0.10, 0.45);
uniform vec3 c1 : source_color = vec3(1.0, 0.78, 0.02);
uniform vec3 c2 : source_color = vec3(0.08, 0.72, 0.30);
uniform vec3 c3 : source_color = vec3(0.10, 0.42, 0.95);

varying vec3 p;

float h(vec3 q) {
	return fract(sin(dot(q, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 q) {
	vec3 i = floor(q);
	vec3 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1, 0, 0)), f.x), mix(h(i + vec3(0, 1, 0)), h(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h(i + vec3(0, 0, 1)), h(i + vec3(1, 0, 1)), f.x), mix(h(i + vec3(0, 1, 1)), h(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	p = VERTEX;
	VERTEX += NORMAL * 0.008;
}

float layer(float a, vec3 off) {
	float n = noise(p * 6.5 + off) * 0.75 + noise(p * 19.0 + off) * 0.25;
	float edge = 0.86 - a * 0.42;
	return a > 0.001 ? smoothstep(edge, edge + 0.05, n) : 0.0;
}

void fragment() {
	vec3 col = vec3(0.0);
	float a = 0.0;
	float k = layer(amt.x, vec3(0.0));
	col = mix(col, c0, k); a = max(a, k);
	k = layer(amt.y, vec3(13.1, 3.7, 9.2));
	col = mix(col, c1, k); a = max(a, k);
	k = layer(amt.z, vec3(5.9, 17.3, 2.8));
	col = mix(col, c2, k); a = max(a, k);
	k = layer(amt.w, vec3(21.4, 8.1, 15.6));
	col = mix(col, c3, k); a = max(a, k);
	if (a < 0.02) discard;
	ALBEDO = col;
	ROUGHNESS = 1.0;
	EMISSION = col * 0.12;
	ALPHA = a * 0.94;
}
