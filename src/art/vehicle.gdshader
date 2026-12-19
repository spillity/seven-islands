shader_type spatial;
// Vehicle paint: vertex colour (with baked AO) as albedo, per-material finish
// from the mesh: UV.x = roughness, UV.y = metallic, UV2.x = emission, UV2.y = rim.
// Soft clear-coat highlights and a painted rim light, no textures.
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	COLOR.rgb = srgb_to_linear(COLOR.rgb);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
	SPECULAR = mix(0.35, 0.6, 1.0 - UV.x);
	RIM = UV2.y;
	RIM_TINT = 0.6;
	EMISSION = COLOR.rgb * UV2.x;
}
