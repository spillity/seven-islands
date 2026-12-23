shader_type sky;
// Dusk sky as painted in the reel: violet overhead, pink in the middle, peach
// at the roofs, with a few long orange clouds. The warm side follows the view,
// not the sun, so every street gets a good sky.
uniform sampler2D strokes : filter_linear_mipmap, repeat_enable;
uniform vec3 top : source_color = vec3(0.56, 0.50, 0.86);
uniform vec3 upper : source_color = vec3(0.80, 0.58, 0.84);
uniform vec3 mid : source_color = vec3(0.95, 0.62, 0.70);
uniform vec3 low : source_color = vec3(1.0, 0.68, 0.48);
uniform vec3 haze : source_color = vec3(0.80, 0.53, 0.52);      // the fog's colour, below the horizon
uniform vec3 cloud : source_color = vec3(1.0, 0.68, 0.42);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void sky() {
	float el = asin(clamp(EYEDIR.y, -1.0, 1.0));
	float az = atan(EYEDIR.x, -EYEDIR.z);
	vec3 c = mix(low, mid, smoothstep(0.17, 0.30, el));
	c = mix(c, upper, smoothstep(0.28, 0.42, el));
	c = mix(c, top, smoothstep(0.35, 0.50, el));
	vec2 uv = vec2(az * 3.4, (el - 0.33 * az) * 15.0);
	float n = vn(uv * 1.3 + 3.0) * 0.46 + vn(uv * 3.1 + 9.0) * 0.32 + vn(uv * 7.0) * 0.22;
	float m = smoothstep(0.52, 0.80, n) * smoothstep(0.10, 0.2, el) * (1.0 - smoothstep(0.42, 0.7, el));
	c = mix(c, cloud, m * 0.85);
	float s = texture(strokes, vec2(az * 1.2, el * 1.6)).r;
	c *= 0.985 + 0.03 * s;
	c = mix(c, haze, smoothstep(0.03, -0.02, el));
	COLOR = c;
}
