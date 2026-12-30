shader_type sky;
uniform vec3 zenith = vec3(0.52, 0.36, 0.78);
uniform vec3 mid = vec3(0.92, 0.42, 0.55);
uniform vec3 horizon = vec3(1.0, 0.62, 0.32);
uniform vec3 cloud_col = vec3(1.0, 0.66, 0.36);
float hash(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p){ vec2 i=floor(p); vec2 f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x), mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x), f.y); }
void sky() {
	float y = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 c = mix(horizon, mid, smoothstep(0.0, 0.18, y));
	c = mix(c, zenith, smoothstep(0.18, 0.7, y));
	// painted cloud streaks: stretched, quantised noise
	vec2 uv = EYEDIR.xz / max(EYEDIR.y + 0.12, 0.05);
	float n = vnoise(uv * vec2(0.5, 3.5)) * 0.6 + vnoise(uv * vec2(1.6, 9.0)) * 0.4;
	n = floor(n * 6.0) / 6.0;
	float cl = smoothstep(0.55, 0.8, n) * smoothstep(0.02, 0.12, y) * (1.0 - smoothstep(0.35, 0.6, y));
	c = mix(c, cloud_col, cl * 0.8);
	// sun disc + halo
	float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += vec3(1.0, 0.6, 0.25) * pow(s, 40.0) * 0.6 + vec3(1.0, 0.85, 0.6) * smoothstep(0.9993, 0.9996, s) * 2.0;
	if (EYEDIR.y < 0.0) c = horizon * 0.8;
	COLOR = c;
}
