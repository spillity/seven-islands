shader_type spatial;
// Landmark windows and pools: vertex colour with a soft sky reflection.
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.18;
	METALLIC = 0.0;
	SPECULAR = 0.7;
	RIM = 0.3;
}
