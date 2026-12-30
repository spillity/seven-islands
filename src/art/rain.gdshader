shader_type spatial;
// Falling rain round the camera in one draw call. Every quad lives in a unit
// box (VERTEX) that wraps round the camera, so the drops stay put in the world
// while you move. COLOR.r is a hash: lighter rain drops the quads above `amount`.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform vec3 box = vec3(22.0, 13.0, 22.0);
uniform vec2 wind = vec2(0.16, 0.07);
uniform float fall = 13.0;
uniform vec3 tint : source_color = vec3(0.86, 0.86, 0.95);
uniform float floor_y = 0.05;
varying float fade;

void vertex() {
	vec3 dir = normalize(vec3(wind.x, -1.0, wind.y));
	float h = COLOR.r;
	vec3 p = VERTEX * box + dir * fall * (0.85 + 0.3 * h) * TIME;
	vec3 half_box = box * 0.5;
	p = mod(p - CAMERA_POSITION_WORLD + half_box, box) - half_box;
	float d = length(p);
	vec3 side = normalize(cross(dir, p));
	vec3 w = CAMERA_POSITION_WORLD + p;
	fade = smoothstep(0.9, 2.2, d) * (1.0 - smoothstep(half_box.x * 0.7, half_box.x, length(p.xz)));
	float live = step(h, amount) * step(floor_y, w.y);
	w += (dir * (UV.y - 0.5) * (0.42 + 0.3 * h) + side * (UV.x - 0.5) * (0.008 + 0.0014 * d)) * live;
	VERTEX = w;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = tint;
	ALPHA = 0.46 * fade * sin(UV.y * PI);
}
