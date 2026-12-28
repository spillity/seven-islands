// What lifts a figure off the street behind it, with no extra light or pass:
// a soft painter's key from the upper left of the eye so the shade side still
// has a form, and a warm rim of sky round the head and shoulders.
global uniform float sky_day;                   // 1 in the afternoon (Weather)

// n, view and up (world up) are all in view space.
void figure_light(inout vec3 albedo, out vec3 rim, vec3 n, vec3 view, vec3 up) {
	float key = dot(n, vec3(-0.51, 0.52, 0.68));
	albedo *= 0.68 + 0.46 * smoothstep(-0.35, 0.95, key);
	float edge = 1.0 - clamp(dot(n, view), 0.0, 1.0);
	float above = smoothstep(-0.5, 0.8, dot(n, up));
	vec3 warm = mix(vec3(1.0, 0.56, 0.36), vec3(1.0, 0.86, 0.66), sky_day);
	rim = warm * (albedo * 1.1 + 0.30) * smoothstep(0.20, 0.92, edge) * above;
}
