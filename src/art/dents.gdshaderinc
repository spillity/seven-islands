// Dents for damaged vehicles, in model space (VehicleDamage fills them in).
// dents[i]: where the blow landed (xyz) and how wide it is (w).
// pushes[i]: how far the metal went (xyz, metres) and how bad it was (w, 0..1).
const int MAX_DENTS = 10;
uniform int dent_count = 0;
uniform vec4 dents[10];
uniform vec4 pushes[10];

float dent_h(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.23, 0.37));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Smooth value noise, -0.5..0.5: the crumple of folded sheet metal.
float dent_n(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(dent_h(i), dent_h(i + vec3(1, 0, 0)), f.x), mix(dent_h(i + vec3(0, 1, 0)), dent_h(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(dent_h(i + vec3(0, 0, 1)), dent_h(i + vec3(1, 0, 1)), f.x), mix(dent_h(i + vec3(0, 1, 1)), dent_h(i + vec3(1, 1, 1)), f.x), f.y), f.z) - 0.5;
}

vec3 dent(vec3 p, out float hurt) {
	vec3 move = vec3(0.0);
	hurt = 0.0;
	for (int i = 0; i < dent_count; i++) {
		float k = 1.0 - smoothstep(0.1, 1.0, distance(p, dents[i].xyz) / dents[i].w);
		move += pushes[i].xyz * k;
		hurt += pushes[i].w * k;
	}
	hurt = min(hurt, 1.0);
	float far = length(move);
	if (far > 0.5) {
		move *= 0.5 / far;
	}
	vec3 crease = vec3(dent_n(p * 5.0), dent_n(p * 5.0 + 7.3), dent_n(p * 5.0 + 13.1));
	return p + move + crease * 0.22 * hurt;
}

// Glass goes further out than the metal bends.
float glass_hurt(vec3 p) {
	float h = 0.0;
	for (int i = 0; i < dent_count; i++) {
		h += pushes[i].w * (1.0 - smoothstep(0.2, 1.0, distance(p, dents[i].xyz) / (dents[i].w * 1.9)));
	}
	return min(h, 1.0);
}

// x: distance to the nearest crack, y: a random number for the shard.
vec2 shatter(vec3 p, float scale) {
	p *= scale;
	vec3 c = floor(p);
	float d1 = 9.0;
	float d2 = 9.0;
	float id = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 g = c + vec3(float(x), float(y), float(z));
				float h = dent_h(g);
				float d = distance(p, g + vec3(h, dent_h(g + 3.7), dent_h(g + 9.1)));
				if (d < d1) {
					d2 = d1;
					d1 = d;
					id = h;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	return vec2(d2 - d1, id);
}
