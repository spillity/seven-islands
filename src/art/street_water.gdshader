shader_type spatial;
// Water lying in the street: puddles after a shower (cover < 1), or the whole
// road under brown flood water (cover 1). A flat sheet that follows the camera.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://src/art/env_reflect.gdshaderinc"
uniform float cover : hint_range(0.0, 1.0) = 0.4;
uniform float murk : hint_range(0.0, 1.0) = 0.0;
uniform float rain : hint_range(0.0, 1.0) = 1.0;
uniform float reach = 70.0;
uniform vec3 mud : source_color = vec3(0.30, 0.235, 0.19);
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = mod(wp.xz, 512.0);
	float shape = vn(p * 0.22) * 0.65 + vn(p * 0.71 + 5.0) * 0.35;
	float wet = smoothstep(1.0 - cover - 0.03, 1.0 - cover + 0.03, shape);
	wet = mix(wet, 1.0, step(0.99, cover));
	// slow swell plus the shiver of the rain
	vec2 e = vec2(0.06, 0.0);
	vec2 q = p * 1.1 + vec2(TIME * 0.5, TIME * 0.33);
	vec2 q2 = p * 5.0 - vec2(TIME * 1.1, TIME * 1.7);
	float k = 0.10 + 0.22 * murk;
	vec2 g = vec2(vn(q + e.xy) - vn(q - e.xy), vn(q + e.yx) - vn(q - e.yx)) * k * 4.0;
	g += vec2(vn(q2 + e.xy) - vn(q2 - e.xy), vn(q2 + e.yx) - vn(q2 - e.yx)) * rain * 0.35;
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	vec3 v = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 r = reflect(v, n);
	r.y = abs(r.y) + 0.2;                          // over the lit skyline: on ripples its windows read as litter
	float f = env_fresnel(max(dot(n, -v), 0.0), 0.10 + 0.08 * murk);
	vec3 sky = env_sample(r);
	ALBEDO = mix(mud * (0.85 + 0.3 * vn(p * 0.4 + TIME * 0.05)), sky, clamp(f * 1.25, 0.0, 0.9));
	float far = 1.0 - smoothstep(reach * 0.6, reach, length(wp.xz - CAMERA_POSITION_WORLD.xz));
	float near_only = mix(1.0 - smoothstep(26.0, 44.0, length(wp.xz - CAMERA_POSITION_WORLD.xz)), 1.0, murk);   // the depth buffer cannot tell 2 cm apart further out
	ALPHA = wet * near_only * far * mix(0.30 + 0.6 * f, 0.93, murk);
}
