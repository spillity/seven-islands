shader_type spatial;
// Background crowd: one MultiMesh, limbs swung in the vertex shader.
// UV.x = swing sign and amount (0 = rigid), UV.y = pivot height.
// UV2.x = 1 on parts tinted per instance (the shirt).
// UV2.x = 2 on parts tinted per instance with the trouser colour.
// INSTANCE_CUSTOM: r = gait phase, g = speed (0 = standing), b = top tint index / 8,
// a = trouser tint index / 8.
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform vec3 tints[8];
// PC tier: CUSTOM0 = MakeHuman UV (xy) into the shared skin masks, z = kind
// (1 skin, 3 hair); lips, brows and cavities as on the full people shader
uniform sampler2D skin_masks : hint_default_white, filter_linear_mipmap, repeat_disable;
varying vec3 v_mh;
uniform vec3 bottom_tints[8];

void vertex() {
	v_mh = CUSTOM0.xyz;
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
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	if (v_mh.z > 0.5 && v_mh.z < 1.5) {
		vec4 m = texture(skin_masks, v_mh.xy);
		c *= mix(0.82, 1.0, clamp(m.a * 2.0, 0.0, 1.0)) * mix(1.0, 1.15, clamp(m.a * 2.0 - 1.0, 0.0, 1.0));
		c = mix(c, c * vec3(0.75, 0.5, 0.5), m.r);
		c = mix(c, vec3(0.025, 0.02, 0.02), m.g * 0.85);
	}
	ALBEDO = c;
	ROUGHNESS = v_mh.z > 0.5 && v_mh.z < 1.5 ? 0.6 : 0.85;
}
