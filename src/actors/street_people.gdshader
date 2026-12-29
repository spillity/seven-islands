shader_type spatial;
// Static posed people baked into city cells (StreetPeople).
// COLOR.rgb = body colour, clothes in grey (sRGB); COLOR.a = slot: 1 skin and
// hair, 0.5 shirt, 0 trousers. UV.x = head sway weight, UV.y = waving-hand
// weight. UV2 = per-person code: x = shirt colour (4 bits a channel, r g b)
// + 4096 * skin tone index, y = trouser colour + 4096 * phase step.
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://src/art/dusk.gdshaderinc"
#include "res://src/art/figure_light.gdshaderinc"

const float TONES[4] = float[](0.86, 0.94, 1.0, 1.08);

varying vec3 v_tint;

vec3 rgb444(float c) {
	float r = floor(c / 256.0 + 0.001);
	float g = floor(mod(c, 256.0) / 16.0 + 0.001);
	float b = c - r * 256.0 - g * 16.0;
	return vec3(r, g, b) / 15.0;
}

void vertex() {
	float tone_i = floor(UV2.x / 4096.0 + 0.0001);
	float top = UV2.x - tone_i * 4096.0;
	float ph_i = floor(UV2.y / 4096.0 + 0.0001);
	float bottom = UV2.y - ph_i * 4096.0;
	float tone = TONES[int(clamp(tone_i, 0.0, 3.0))];
	vec3 tint = COLOR.a > 0.75 ? vec3(1.0) : (COLOR.a > 0.25 ? rgb444(top) : rgb444(bottom));
	v_tint = tint * tone;
	float t = TIME + ph_i * 0.587;
	VERTEX.x += UV.x * sin(t * 0.8) * 0.022;
	VERTEX.z += UV.x * cos(t * 0.6) * 0.014;
	VERTEX.x += UV.y * sin(t * 6.0) * 0.07;
	VERTEX.y += UV.y * abs(cos(t * 6.0)) * 0.03;
}

void fragment() {
	// one standing right at the lens would fill the frame (VERTEX is in view space)
	if (dot(VERTEX, VERTEX) < 0.81) {
		discard;
	}
	vec3 alb = dusk_tint(COLOR.rgb * v_tint);
	v_rim = figure_light(alb, NORMAL, VIEW, VIEW_MATRIX[1].xyz);
	ALBEDO = alb;
	ROUGHNESS = 0.85;
}

// The painted look's soft wrap (soft_light.gdshaderinc), with the figure's own.
void light() {
	float w = clamp((dot(NORMAL, LIGHT) + 0.25) / 1.25, 0.0, 1.0);
	float d = w * w * (1.5 - 0.5 * w);
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += figure_sun(ALBEDO, d * vec3(ATTENUATION), 0.22) * LIGHT_COLOR / PI;
	}
}
