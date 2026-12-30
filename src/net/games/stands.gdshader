shader_type spatial;
// The crowd in the stadium's stands: one mesh, many places. INSTANCE_CUSTOM
// is the shirt's colour, and in its last part when each person jumps.
render_mode cull_disabled;

uniform float cheer = 0.0;

varying vec3 tint;

void vertex() {
	float beat = TIME * (5.0 + INSTANCE_CUSTOM.a * 2.0) + INSTANCE_CUSTOM.a * 40.0;
	float up = COLOR.a;                       // 0 at the feet, 1 at the hands
	VERTEX.y += abs(sin(beat)) * 0.32 * cheer * step(0.25, INSTANCE_CUSTOM.a);
	VERTEX.x += sin(TIME * 1.1 + INSTANCE_CUSTOM.a * 40.0) * 0.04 * up;
	// a shirt is marked by being pure white
	float shirt = step(2.9, COLOR.r + COLOR.g + COLOR.b);
	tint = mix(COLOR.rgb, INSTANCE_CUSTOM.rgb, shirt);
}

void fragment() {
	ALBEDO = pow(tint, vec3(2.2));
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
