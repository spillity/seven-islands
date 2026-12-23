// Seven Islands master grade: one full-screen pass. Tuned so a daytime street lands near the
// reel's measured statistics: median luminance ~75/255, 95th percentile ~170, chroma ~65.
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec3 lift = vec3(0.035, 0.026, 0.024);   // blacks never go below ~#0D0A09
uniform vec3 gain = vec3(0.98, 0.93, 0.86);      // whites roll off to cream, never pure white
uniform float gamma = 1.0;
uniform float sat = 1.45;
uniform float contrast = 0.45;
uniform vec3 warm = vec3(1.03, 0.99, 0.94);
uniform float vignette = 0.2;
uniform float strength = 1.0;                    // LaneLight fades the grade out
void fragment() {
	vec3 src = texture(screen_tex, SCREEN_UV).rgb;
	vec3 c = src;
	c = c * warm;
	c = c / (1.0 + c * 0.18);                    // soft highlight shoulder
	c = pow(max(c, 0.0), vec3(gamma));
	c = mix(c, c * c * (3.0 - 2.0 * c), contrast);   // gentle S-curve: deeper shadows, brighter lights
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, sat);
	c = lift + c * (gain - lift);
	vec2 d = SCREEN_UV - 0.5;
	c *= 1.0 - vignette * dot(d, d) * 1.6;
	COLOR = vec4(mix(src, c, strength), 1.0);
}
