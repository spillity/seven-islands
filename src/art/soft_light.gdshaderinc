// The painted look's light: soft wrap past the terminator, no highlights.
// Include at the end of a matte shader. Needs `soft_wrap` in 0..1.
uniform float soft_wrap = 0.25;

void light() {
	float w = clamp((dot(NORMAL, LIGHT) + soft_wrap) / (1.0 + soft_wrap), 0.0, 1.0);
	DIFFUSE_LIGHT += w * w * (1.5 - 0.5 * w) * ATTENUATION * LIGHT_COLOR / PI;
}
