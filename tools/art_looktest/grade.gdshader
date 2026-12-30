// Seven Islands master grade: one full-screen pass. Values come from measuring the reference reel.
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec3 lift = vec3(0.035, 0.026, 0.024);   // blacks never go below ~#0D0A09
uniform vec3 gain = vec3(0.86, 0.79, 0.70);      // whites roll off near #CCBAA3, never pure white
uniform float gamma = 1.0;
uniform float sat = 1.18;
uniform vec3 warm = vec3(1.06, 0.98, 0.88);
uniform float vignette = 0.28;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	c = c * warm;
	c = c / (1.0 + c * 0.35);                    // soft highlight shoulder
	c = pow(max(c, 0.0), vec3(gamma));
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, sat);
	c = lift + c * (gain - lift);
	vec2 d = SCREEN_UV - 0.5;
	c *= 1.0 - vignette * dot(d, d) * 1.6;
	COLOR = vec4(c, 1.0);
}
