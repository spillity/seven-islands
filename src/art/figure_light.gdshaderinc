// What lifts a figure off the street behind it, with no extra light or pass:
// a soft painter's key from the upper left of the eye so the shade side still
// has a form, a warm fill where the sun does not reach, and a warm rim round
// the head and shoulders. Fill and rim are the sun's own light, so they go
// down with it in rain and at night.

const float RIM_GAIN = 0.75;
const float RIM_FLAT = 0.16;

varying float v_rim;          // how much of the rim this pixel takes

// Call in fragment() and put what it gives into v_rim. n, view and up (world up) are all in view space.
float figure_light(inout vec3 albedo, vec3 n, vec3 view, vec3 up) {
	float key = dot(n, vec3(-0.51, 0.52, 0.68));
	albedo *= 0.74 + 0.40 * smoothstep(-0.35, 0.95, key);
	float edge = 1.0 - clamp(dot(n, view), 0.0, 1.0);
	return smoothstep(0.30, 0.92, edge) * smoothstep(-0.5, 0.8, dot(n, up));
}

// Call in light() for the sun only. `lit` is how much of it already lands here.
// The rim is divided by the albedo in part so that dark hair and cloth get one.
vec3 figure_sun(vec3 albedo, vec3 lit, float fill) {
	return fill * (vec3(1.0) - clamp(lit, 0.0, 1.0)) + v_rim * (RIM_GAIN + RIM_FLAT / (albedo + 0.25));
}
