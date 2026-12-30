shader_type spatial;
// The open sea, painted as in the reel: deep blue-green near the wall, the sky
// lying in it further out, slow ripples and the low sun's broken gold path.
// One texture read; Weather hands it the hour's sky (env_reflect's colours).
render_mode unshaded, cull_back, shadows_disabled;
#include "res://src/art/env_reflect.gdshaderinc"
uniform sampler2D strokes : filter_linear_mipmap, repeat_enable;   // art/lane/strokes.png
uniform vec3 to_sun = vec3(-0.78, 0.42, 0.46);
uniform float wet = 0.0;       // 1 in the rain
uniform float light = 1.0;     // less under a night of cloud
uniform vec3 deep_dusk : source_color = vec3(0.13, 0.21, 0.29);
uniform vec3 deep_day : source_color = vec3(0.13, 0.33, 0.42);
uniform vec3 deep_wet : source_color = vec3(0.23, 0.24, 0.27);

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = wp - CAMERA_POSITION_WORLD;
	vec3 v = normalize(d);
	float down = max(-v.y, 0.0);                     // 0 at the horizon
	// long ripples lying north and south, wobbling as they come in
	vec2 uv = vec2(wp.x / 17.0 + TIME * 0.022, wp.z / 46.0 + TIME * 0.006);
	uv.x += 0.035 * sin(wp.z * 0.23 + TIME * 0.7) + 0.02 * sin(wp.x * 0.41 - TIME * 1.1);
	vec3 t = texture(strokes, uv).rgb;
	float ripple = t.r - 0.5;
	float swell = t.g - 0.5;
	// the sky the water mirrors, tipped up and down by the ripples
	float y = clamp(down * 2.0 + ripple * 0.5, 0.0, 1.0);
	vec3 sky = mix(env_horizon, env_mid, smoothstep(0.0, 0.22, y));
	sky = mix(sky, env_zenith, smoothstep(0.2, 0.7, y));
	sky = mix(sky, mix(vec3(0.76, 0.81, 0.87), vec3(0.40, 0.60, 0.86), smoothstep(0.0, 0.5, y)), sky_day);
	vec3 deep = mix(mix(deep_dusk, deep_day, sky_day), deep_wet, wet) * light;
	float mirror = 0.16 + 0.66 * exp(-down * 9.0);   // more of the sky further out
	vec3 col = mix(deep * (1.0 + swell * 0.55), sky * 0.93, clamp(mirror + ripple * 0.75, 0.0, 1.0));
	col += sky * smoothstep(0.16, 0.34, ripple) * 0.22;
	col *= 1.0 + wet * (swell * 0.3 + ripple * 0.25);  // a grey, broken sea in the rain
	// the path of the sun: warm, broken into strokes, widest under the sun
	float toward = max(dot(normalize(v.xz), normalize(to_sun.xz)), 0.0);
	float clear = smoothstep(0.02, 0.2, env_horizon.r - env_horizon.b);   // none under a rain cloud
	float a2 = toward * toward;
	float a8 = a2 * a2 * a2 * a2;
	float path = a8 * a8 * a8;                        // toward^24
	float glint = smoothstep(0.54, 0.72, t.r + swell * 0.4);
	vec3 gold = mix(vec3(1.0, 0.72, 0.34), vec3(1.0, 0.95, 0.84), sky_day);
	float amount = path * (0.16 + 0.95 * glint) * mix(1.0, 0.6, sky_day) + a8 * 0.07;
	col = mix(col, gold * 1.12, clamp(amount * clear * (1.0 - smoothstep(0.25, 0.55, down)), 0.0, 1.0));
	ALBEDO = col;
}
