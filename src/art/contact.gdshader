shader_type spatial;
// A soft patch of shade under a foot.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.07, 0.045, 0.045);
uniform float strength = 0.62;

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	ALBEDO = tint;
	ALPHA = strength * smoothstep(1.0, 0.25, d);
}
