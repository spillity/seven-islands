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

uniform float day : hint_range(0.0, 1.0) = 0.0;                 // 1: a blue afternoon with clouds
uniform vec3 to_sun = vec3(-0.5, 0.8, 0.35);
uniform vec3 day_top : source_color = vec3(0.30, 0.47, 0.78);
uniform vec3 day_upper : source_color = vec3(0.47, 0.64, 0.88);
uniform vec3 day_low : source_color = vec3(0.80, 0.83, 0.86);
uniform vec3 day_haze : source_color = vec3(0.84, 0.81, 0.76);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 cloud_shade : source_color = vec3(0.68, 0.70, 0.78);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float puffs(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * vn(p);
		p = p * 2.07 + vec2(3.1, 7.7);
		a *= 0.5;
	}
	return s;
}

vec3 afternoon(vec3 dir, float el) {
	vec3 c = mix(day_low, day_upper, smoothstep(0.0, 0.38, el));
	c = mix(c, day_top, smoothstep(0.3, 1.0, el));
	if (el < -0.02)
		return day_haze;
	vec2 p = dir.xz / (max(dir.y, 0.0) + 0.22) * 1.5 + 4.0;
	float n = puffs(p);
	float lit = clamp(0.55 + (n - puffs(p + to_sun.xz * 0.16)) * 4.5, 0.0, 1.0);
	c = mix(c, mix(cloud_shade, cloud_lit, lit), smoothstep(0.47, 0.63, n) * smoothstep(0.02, 0.16, el) * 0.92);
	c = mix(c, day_haze, exp(-max(el, 0.0) * 9.0) * 0.75);
	float s = max(dot(dir, to_sun), 0.0);
	c += vec3(1.0, 0.90, 0.74) * (pow(s, 40.0) * 0.10 + pow(s, 500.0) * 0.5);
	return mix(c, day_haze, smoothstep(0.02, -0.02, el));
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
	if (day > 0.0)
		c = mix(c, afternoon(EYEDIR, el), day);
	COLOR = c;
}
