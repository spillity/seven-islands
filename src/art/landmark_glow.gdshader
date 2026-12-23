shader_type spatial;
// Landmark lamps and lit windows: unshaded vertex colour, a little brighter
// than albedo so the grade's glow picks them up at dusk and night.
render_mode unshaded, cull_disabled;
uniform float boost = 1.4;
void fragment() {
	ALBEDO = COLOR.rgb * boost;
}
