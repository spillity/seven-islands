shader_type spatial;
// Vehicle glass: tinted and see-through head on, a sharp reflection of the
// sky and skyline (env_reflect) that takes over at grazing angles, and a film
// of dust towards the bottom edge on older vehicles.
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx;
#include "res://src/art/env_reflect.gdshaderinc"
#ifdef DAMAGED
#include "res://src/art/dents.gdshaderinc"
varying float v_dmg;
#endif

instance uniform float wear = 0.45;

varying vec3 v_obj;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	COLOR.rgb = srgb_to_linear(COLOR.rgb);
	v_obj = VERTEX;
#ifdef DAMAGED
	float hurt_here;
	VERTEX = dent(VERTEX, hurt_here);
	v_dmg = hurt_here;
#endif
}

void fragment() {
	float ndv = abs(dot(NORMAL, VIEW));
	float f = env_fresnel(ndv, 0.05);
	vec3 n = NORMAL * (FRONT_FACING ? 1.0 : -1.0);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 wv = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 refl = env_sample(reflect(-wv, wn));
	float dust = clamp(wear, 0.0, 1.0) * 0.35 * (1.0 - smoothstep(0.9, 1.4, v_obj.y));
	ALBEDO = mix(COLOR.rgb * 0.6, vec3(0.55, 0.48, 0.40), dust);
	ROUGHNESS = mix(0.06, 0.5, dust);
	METALLIC = 0.0;
	SPECULAR = 0.8;
	EMISSION = refl * mix(0.25, 1.0, f) * (1.0 - dust);
	ALPHA = clamp(mix(0.38, 0.95, f) + dust, 0.0, 1.0);
#ifdef DAMAGED
	// crazed round the blow, and a jagged hole where it was worst
	float near = glass_hurt(v_obj);
	vec2 cell = shatter(v_obj, 9.0);
	if (near > 0.62 + cell.y * 0.3) {
		discard;
	}
	float line = (1.0 - smoothstep(0.02, 0.09, cell.x)) * smoothstep(0.08, 0.3, near);
	float haze = smoothstep(0.15, 0.7, near) * 0.35;
	ALBEDO = mix(ALBEDO, vec3(0.86, 0.9, 0.9), max(line, haze));
	EMISSION *= 1.0 - max(line, haze);
	ROUGHNESS = mix(ROUGHNESS, 0.8, max(line, haze));
	ALPHA = clamp(ALPHA + line * 0.6 + haze, 0.0, 1.0);
#endif
}
