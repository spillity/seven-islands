// Shared landmark surface (see landmark.gdshader). Vertex colour = palette x
// baked AO (linear, from the GLB, turned to sRGB here as ALBEDO wants it); paint grain from art/landmarks/paint_grain.png
// in world space: R brush strokes, G weathering wash, B rain streaks.
uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float stroke = 0.16;
uniform float wash = 0.12;
uniform float streak = 0.22;
uniform float grime_h = 1.6;
uniform float scale = 0.42;     // grain tiles per metre

vec3 to_srgb(vec3 c) {
	return mix(1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}

varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	COLOR.rgb = to_srgb(COLOR.rgb);
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 painted(vec3 col, vec3 p, vec3 nrm, float ground_y) {
	vec3 n = abs(nrm);
	vec2 uv = n.y > 0.7 ? p.xz : (n.x > n.z ? p.zy : p.xy);
	vec3 g = texture(grain, uv * scale * vec2(1.0, -1.0)).rgb - 0.5;
	vec3 g2 = texture(grain, uv * scale * 0.23).rgb - 0.5;
	float k = 1.0 + g.r * stroke * 2.0 + g2.g * wash * 2.0;
	if (n.y < 0.7) {
		k += g.b * streak * 2.0 * smoothstep(0.0, 1.0, g2.g + 0.6);
	}
	k *= mix(0.78, 1.0, smoothstep(0.0, grime_h, ground_y + 0.2));
	return col * clamp(k, 0.5, 1.35);
}
