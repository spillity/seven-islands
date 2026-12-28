// The painted look's light: soft wrap past the terminator, no highlights, and
// shade lifted a little towards warm violet, so a wall turned from the sun
// reads as painted rather than dirty. Include at the end of a matte shader. Needs
// `soft_wrap` in 0..1.
uniform float soft_wrap = 0.25;
uniform vec3 shade_fill = vec3(0.055, 0.050, 0.085);   // per unit of sun

void light() {
	float w = clamp((dot(NORMAL, LIGHT) + soft_wrap) / (1.0 + soft_wrap), 0.0, 1.0);
	float lit = w * w * (1.5 - 0.5 * w) * ATTENUATION;
	DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		// scaled by the sun itself, so it goes with the rain and the night
		DIFFUSE_LIGHT += shade_fill * (1.0 - min(lit, 1.0)) * (LIGHT_COLOR.r / PI);
	}
}
