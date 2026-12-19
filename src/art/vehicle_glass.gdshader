shader_type spatial;
// Vehicle glass: tinted, see-through head on, reflective at grazing angles.
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	COLOR.rgb = srgb_to_linear(COLOR.rgb);
}

void fragment() {
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.08;
	METALLIC = 0.3;
	SPECULAR = 0.9;
	ALPHA = mix(0.32, 0.9, f);
}
