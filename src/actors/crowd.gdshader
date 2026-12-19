shader_type spatial;
// Background crowd: one MultiMesh, limbs swung in the vertex shader.
// UV.x = swing sign and amount (0 = rigid), UV.y = pivot height.
// UV2.x = 1 on parts tinted per instance (the shirt).
// UV2.x = 2 on parts tinted per instance with the trouser colour.
// INSTANCE_CUSTOM: r = gait phase, g = speed (0 = standing), b = top tint index / 8,
// a = trouser tint index / 8.
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform vec3 tints[8];
uniform vec3 bottom_tints[8];

void vertex() {
	float phase = INSTANCE_CUSTOM.r * 6.2831;
	float speed = INSTANCE_CUSTOM.g;
	float swing = UV.x * sin(TIME * (4.0 + speed * 2.0) + phase) * 0.55 * clamp(speed, 0.0, 1.5);
	if (abs(UV.x) > 0.001) {
		float py = UV.y;
		float y = VERTEX.y - py;
		float z = VERTEX.z;
		float c = cos(swing);
		float s = sin(swing);
		VERTEX.y = py + y * c - z * s;
		VERTEX.z = y * s + z * c;
	}
	VERTEX.y += abs(sin(TIME * (4.0 + speed * 2.0) + phase)) * 0.03 * speed;
	if (UV2.x > 1.5) {
		int bi = int(INSTANCE_CUSTOM.a * 8.0) % 8;
		COLOR.rgb *= bottom_tints[bi];
	} else if (UV2.x > 0.5) {
		int ti = int(INSTANCE_CUSTOM.b * 8.0) % 8;
		COLOR.rgb *= tints[ti];
	}
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.85;
}
