// Analytic environment for sharp reflections on cars, glass and wet road:
// the painted golden-hour sky (same colours as sky.gdshader), a city skyline
// band at the horizon and warm dark street below. Works on every renderer
// (Compatibility has no SSR and a 32 px sky radiance, far too blurry for car
// paint). Direction in world space.
uniform vec3 env_zenith : source_color = vec3(0.52, 0.36, 0.78);
uniform vec3 env_mid : source_color = vec3(0.92, 0.42, 0.55);
uniform vec3 env_horizon : source_color = vec3(1.0, 0.62, 0.32);
uniform vec3 env_city : source_color = vec3(0.30, 0.20, 0.20);
uniform vec3 env_ground : source_color = vec3(0.16, 0.11, 0.10);
// the sky is drawn as a plain colour, the lit scene runs at sun energy ~2.6:
// reflections are scaled to sit at the same brightness as what they mirror
uniform float env_energy = 2.4;

float env_hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

vec3 env_sample(vec3 r) {
	float y = r.y;
	float az = atan(r.z, r.x) * 9.549;              // ~60 slots around the horizon
	float slot = floor(az * 1.7);
	float h = 0.035 + 0.16 * env_hash(slot) * env_hash(slot * 0.37 + 3.0);
	vec3 sky = mix(env_horizon, env_mid, smoothstep(0.0, 0.18, y));
	sky = mix(sky, env_zenith, smoothstep(0.18, 0.7, y));
	// skyline: buildings with lit windows here and there
	float win = step(0.82, env_hash(floor(az * 14.0) + floor(y * 90.0) * 17.0));
	vec3 city = env_city * (0.8 + 0.4 * env_hash(slot + 9.0)) + vec3(1.0, 0.7, 0.4) * win * 0.25;
	vec3 c = (y < h && y > -0.02) ? city : sky;
	if (y <= -0.02) {
		c = mix(env_city * 0.8, env_ground, smoothstep(-0.02, -0.35, y));
	}
	return c * env_energy;
}

// Schlick Fresnel for a dielectric coat with reflectance f0.
float env_fresnel(float ndv, float f0) {
	float k = 1.0 - clamp(ndv, 0.0, 1.0);
	return f0 + (1.0 - f0) * k * k * k * k * k;
}
