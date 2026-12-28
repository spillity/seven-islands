shader_type sky;
// Dusk sky as painted in the reel: violet overhead, pink in the middle, peach
// at the roofs, long brushed clouds and a warm glow round the low sun. By day,
// blue with broken white cloud. At both hours the far city stands in the haze.
uniform sampler2D strokes : filter_linear_mipmap, repeat_enable;
uniform vec3 top : source_color = vec3(0.56, 0.50, 0.86);
uniform vec3 upper : source_color = vec3(0.80, 0.58, 0.84);
uniform vec3 mid : source_color = vec3(0.95, 0.62, 0.70);
uniform vec3 low : source_color = vec3(1.0, 0.68, 0.48);
uniform vec3 haze : source_color = vec3(0.81, 0.54, 0.53);      // the fog's colour, below the horizon
uniform vec3 cloud : source_color = vec3(1.0, 0.68, 0.42);

uniform float day : hint_range(0.0, 1.0) = 0.0;                 // 1: a blue afternoon with clouds
uniform vec3 to_sun = vec3(-0.5, 0.8, 0.35);
uniform vec3 day_top : source_color = vec3(0.25, 0.43, 0.77);
uniform vec3 day_upper : source_color = vec3(0.45, 0.64, 0.90);
uniform vec3 day_low : source_color = vec3(0.80, 0.83, 0.88);
uniform vec3 day_haze : source_color = vec3(0.85, 0.80, 0.77);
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

// The far city, two flat layers of towers standing in the haze: x is how much
// of the far layer covers this spot, y of the near one. Seamless all round.
vec2 skyline(float az, float el) {
	float turn = az / 6.2831853 + 0.5;
	vec2 cover = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		float n = i == 0 ? 210.0 : 120.0;
		float cell = floor(turn * n);
		float h = hash(vec2(cell, float(i) * 7.0 + 1.0));
		float town = vn(vec2(cell * 0.09, float(i) * 3.0));          // busy and empty stretches
		float roof = (0.010 + h * h * h * (i == 0 ? 0.075 : 0.040)) * smoothstep(0.28, 0.62, town) * (i == 0 ? 1.0 : 0.75);
		// a narrower upper storey or tank on some roofs
		roof += step(0.6, fract(h * 13.0)) * step(abs(fract(turn * n) - 0.45), 0.2) * roof * 0.16;
		float gap = step(0.08, fract(turn * n));
		cover[i] = smoothstep(roof + 0.0012, roof - 0.0012, el) * gap * step(0.004, roof);
	}
	return cover;
}

vec3 afternoon(vec3 dir, float el) {
	vec3 c = mix(day_low, day_upper, smoothstep(0.0, 0.38, el));
	c = mix(c, day_top, smoothstep(0.3, 1.0, el));
	if (el < -0.02)
		return day_haze;
	vec2 p = dir.xz / (max(dir.y, 0.0) + 0.22) * 1.5 + 4.0;
	float brush = texture(strokes, p * 0.55).r - 0.5;
	float n = puffs(p) + brush * 0.07;
	float lit = clamp(0.55 + (n - puffs(p + to_sun.xz * 0.16)) * 4.5, 0.0, 1.0);
	c = mix(c, mix(cloud_shade, cloud_lit, lit), smoothstep(0.47, 0.60, n) * smoothstep(0.02, 0.16, el) * 0.95);
	c = mix(c, day_haze, exp(-max(el, 0.0) * 9.0) * 0.75);
	float s = max(dot(dir, to_sun), 0.0);
	c += vec3(1.0, 0.90, 0.74) * (pow(s, 40.0) * 0.10 + pow(s, 500.0) * 0.5);
	return mix(c, day_haze, smoothstep(0.02, -0.02, el));
}

void sky() {
	float el = asin(clamp(EYEDIR.y, -1.0, 1.0));
	float az = atan(EYEDIR.x, -EYEDIR.z);
	vec3 c = vec3(0.0);
	if (day < 1.0) {                 // the afternoon covers all of it
		c = mix(low, mid, smoothstep(0.17, 0.30, el));
		c = mix(c, upper, smoothstep(0.28, 0.42, el));
		c = mix(c, top, smoothstep(0.35, 0.50, el));
		// long brushed clouds, lit gold from below and mauve on top
		if (el > 0.08) {
			vec2 flat_p = EYEDIR.xz / (max(EYEDIR.y, 0.0) + 0.16);
			vec2 uv = vec2(dot(flat_p, vec2(0.89, 0.45)) * 0.9, dot(flat_p, vec2(-0.45, 0.89)) * 3.6);
			float brush = texture(strokes, uv * vec2(0.22, 0.12)).r - 0.5;
			float body = vn(uv + 3.0);
			float n = body * 0.52 + vn(uv * 2.3 + 9.0) * 0.31 + vn(uv * 5.1) * 0.17 + brush * 0.10;
			float m = smoothstep(0.50, 0.68, n) * smoothstep(0.08, 0.2, el) * (1.0 - smoothstep(0.55, 0.95, el));
			float lit = clamp(0.5 + (body - vn(uv + vec2(3.0, 3.45))) * 2.0, 0.0, 1.0);
			c = mix(c, mix(cloud * vec3(0.80, 0.66, 1.02), cloud * vec3(1.08, 1.06, 0.95), lit), m * 0.9);
		}
		// the warm side of the sky, round the low sun
		float sun = max(dot(EYEDIR, to_sun), 0.0);
		float clear = smoothstep(0.02, 0.2, low.r - low.b);          // none under a rain cloud
		c += vec3(0.20, 0.09, 0.0) * pow(sun, 6.0) * clear + vec3(0.30, 0.20, 0.08) * pow(sun, 90.0) * clear;
		float s = texture(strokes, vec2(az * 1.2, el * 1.6)).r;
		c *= 0.985 + 0.03 * s;
		c = mix(c, haze, smoothstep(0.03, -0.02, el));
	}
	if (day > 0.0)
		c = mix(c, afternoon(EYEDIR, el), day);
	if (el < 0.09 && el > -0.02) {
		vec3 air = mix(haze, day_haze, day);
		vec3 deep = mix(upper, day_top, day) * 0.72;
		// open sea lies to the west (-x): no far city out there
		vec2 far = skyline(az, el) * smoothstep(-0.45, 0.2, EYEDIR.x);
		c = mix(c, mix(air, deep, 0.16), far.x);
		c = mix(c, mix(air, deep, 0.32), far.y);
		c = mix(c, air, smoothstep(0.018, -0.015, el));      // their feet are lost in the haze
	}
	COLOR = c;
}
