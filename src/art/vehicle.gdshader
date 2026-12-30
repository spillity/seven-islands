shader_type spatial;
// Vehicle surfaces: vertex colour (with baked AO) as albedo, per-material
// finish from the mesh: UV.x = roughness, UV.y = metallic, UV2.x = emission,
// UV2.y = rim (see VehicleMeshes._finish).
//
// Realism pass (no textures, same mesh format):
//  - paint: a clear coat with a sharp reflection of the sky and the city
//    skyline (env_reflect), under a softer base coat
//  - chrome: mirror of the same environment, tinted
//  - wear (instance uniform, 0 showroom .. 1 old kaali-peeli): road grime up
//    the lower body, dust settling on roof and bonnet, rain streaks under the
//    windows, chipped paint and rust near the sills, all in model space so it
//    sticks to the car as it drives
//  - tyres: dusty sidewalls, a rubber sheen
//  - DAMAGED (VehicleDamage compiles this same file with it defined, only for
//    vehicles that have been hit): dents, crumpled panels, scraped paint,
//    dead lights and soot
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
#include "res://src/art/env_reflect.gdshaderinc"
#ifdef DAMAGED
#include "res://src/art/dents.gdshaderinc"
uniform float soot = 0.0;           // 0..1, burnt paint over the engine
uniform vec3 engine_at = vec3(0.0, 0.8, -1.4);
varying float v_dmg;
#endif

instance uniform float wear = 0.45;
uniform float coat = 0.85;
uniform float lift = 0.85;          // paint brightness under the painted light; 0 = as for the old strong sun

varying vec3 v_obj;
varying vec3 v_obj_n;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

float h3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vn3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	COLOR.rgb = mix(srgb_to_linear(COLOR.rgb), COLOR.rgb, lift);
	v_obj = VERTEX;
	v_obj_n = NORMAL;
#ifdef DAMAGED
	float hurt_here;
	VERTEX = dent(VERTEX, hurt_here);
	v_dmg = hurt_here;
#endif
}

void fragment() {
	vec3 alb = COLOR.rgb;
	float rough = UV.x;
	float metal = UV.y;
	bool paint = metal < 0.05 && abs(rough - 0.3) < 0.02;
	bool chrome = metal > 0.9;
	bool tyre = rough > 0.88 && dot(alb, vec3(0.33)) < 0.08;
	float w = clamp(wear, 0.0, 1.0);
	vec3 p = v_obj;
	vec3 on = normalize(v_obj_n);
	float ao = clamp(dot(alb, vec3(0.33)) * 3.0, 0.4, 1.0);   // dark crevices keep less shine

	// --- wear, in model space ---
	float n1 = vn3(p * vec3(3.0, 6.0, 3.0));
	float n2 = vn3(p * 18.0);
	// grime splashed up from the road, thickest behind the wheels
	float grime = smoothstep(0.85, 0.1, p.y + n1 * 0.3) * (0.4 + 0.6 * w);
	// dust settles on upward faces (roof, bonnet, boot)
	float dust = smoothstep(0.55, 0.95, on.y) * smoothstep(0.3, 0.7, n1) * w * 0.7;
	// rain streaks: thin vertical runs on the sides
	float streak = smoothstep(0.62, 0.9, vn3(vec3(p.x * 40.0, p.y * 1.5, p.z * 40.0))) * (1.0 - abs(on.y)) * w * 0.5;
	// chips and rust along the sills and arches of old cars
	float chip = step(0.78 - 0.18 * w, n2) * smoothstep(0.55, 0.2, p.y) * step(0.55, w);
	vec3 grime_col = vec3(0.17, 0.14, 0.11);
	vec3 dust_col = vec3(0.62, 0.55, 0.46);
	vec3 rust_col = vec3(0.30, 0.12, 0.05);

	float coat_amt = 0.0;
	if (paint) {
		alb = mix(alb, grime_col, grime * 0.75);
		alb = mix(alb, dust_col * (0.7 + 0.3 * n2), dust);
		alb = mix(alb, alb * 0.75, streak);
		alb = mix(alb, rust_col * (0.7 + 0.6 * n2), chip);
		rough = mix(0.42, 0.85, clamp(grime + dust + chip, 0.0, 1.0));
		coat_amt = coat * (1.0 - clamp(grime * 0.8 + dust * 1.2 + chip, 0.0, 1.0)) * mix(1.0, 0.55, w);
	} else if (tyre) {
		alb = mix(alb, dust_col * 0.35, smoothstep(0.2, 0.9, n1) * (0.3 + 0.5 * w));
		rough = 0.8;
	} else if (!chrome) {
		alb = mix(alb, grime_col, grime * 0.4);
		rough = mix(rough, 0.9, grime * 0.5);
	}
	float glow = UV2.x;
#ifdef DAMAGED
	float hurt = clamp(v_dmg, 0.0, 1.0);
	// bent sheet metal catches the light in flat facets
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = normalize(mix(NORMAL, facet, smoothstep(0.05, 0.5, hurt) * 0.65));
	if (UV2.x > 0.01) {
		glow *= 1.0 - smoothstep(0.12, 0.25, hurt);            // smashed lamp
		alb *= mix(1.0, 0.22, smoothstep(0.12, 0.25, hurt));
	} else if (paint) {
		// paint scraped to primer and bare metal, darkest in the creases
		float sc = vn3(vec3(p.x * 9.0, p.y * 34.0, p.z * 9.0)) * 0.6 + n2 * 0.4;
		float bare = smoothstep(0.84 - hurt * 0.34, 0.96 - hurt * 0.34, sc) * smoothstep(0.08, 0.3, hurt) * 0.8;
		alb = mix(alb, mix(vec3(0.27, 0.26, 0.25), rust_col, 0.3 * n1), bare);
		alb *= 1.0 - 0.35 * hurt * (1.0 - bare);
		rough = mix(rough, 0.6, max(bare, hurt * 0.6));
		coat_amt *= 1.0 - min(1.0, bare + hurt * 1.3);
	} else {
		alb *= 1.0 - 0.4 * hurt;
	}
	float burnt = soot * smoothstep(1.5, 0.3, distance(p, engine_at) + n1 * 0.5);
	alb = mix(alb, vec3(0.025, 0.022, 0.02), burnt * 0.85);
	coat_amt *= 1.0 - burnt;
#endif
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = paint ? 0.5 : mix(0.35, 0.6, 1.0 - rough);
	RIM = UV2.y * 0.6;
	RIM_TINT = 0.6;

	float shine = 1.0;
#ifdef DAMAGED
	shine = 1.0 - 0.8 * clamp(v_dmg, 0.0, 1.0);      // torn chrome mirrors nothing
#endif
	// --- sharp environment reflection: clear coat and chrome ---
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wv = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 r = reflect(-wv, wn);
	float ndv = dot(NORMAL, VIEW);
	vec3 refl = vec3(0.0);
	if (paint) {
		float fr = max(env_fresnel(ndv, 0.08), 0.16);
		refl = env_sample(r) * fr * coat_amt * ao * 1.6;
		// the bright line a painter draws along the flanks and wings, where
		// the coat mirrors the glow just over the rooftops
		float line = smoothstep(0.02, 0.17, r.y) * smoothstep(0.42, 0.19, r.y);
		vec3 glow_sky = mix(vec3(1.0, 0.62, 0.42), vec3(0.85, 0.90, 1.0), sky_day);
		refl += glow_sky * (alb * 0.55 + 0.17) * line * coat_amt;
		// a thin rim of sky round the body lifts it off the street
		float edge = 1.0 - clamp(ndv, 0.0, 1.0);
		refl += glow_sky * edge * edge * smoothstep(-0.3, 0.6, wn.y) * coat_amt * 0.5;
		// the sills sit in the car's own shade
		ALBEDO = alb * (1.0 - fr * coat_amt * 0.6) * (0.55 + 0.45 * smoothstep(0.25, 0.95, v_obj.y));
	} else if (chrome) {
		refl = env_sample(r) * mix(vec3(0.75), alb, 0.3) * (1.0 - grime * 0.6) * ao * 0.8 * shine;
	} else if (rough < 0.5 && UV2.x < 0.01) {
		refl = env_sample(r) * env_fresnel(ndv, 0.04) * 0.5 * ao * shine;     // plastics, lenses
	}
	EMISSION = alb * glow + refl;
}
