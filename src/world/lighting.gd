class_name Lighting
extends RefCounted
## The painted dusk over the whole city: LaneLight's sun, fill, haze and sky,
## with the sun low over the sea in the west. No screen-wide grade: the colours
## in the data are the colours on screen. Weather and Daylight change it from here.

## Where the sun stands: low over the sea.
const TO_SUN := Vector3(-0.78, 0.42, 0.46)


static func golden_hour(parent: Node, cfg: Node) -> DirectionalLight3D:
	var sun := LaneLight.apply(parent, cfg.shadow_distance)
	sun.basis = Basis.looking_at(-TO_SUN.normalized(), Vector3.UP)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if cfg.shadow_splits >= 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_fade_start = 0.8
	var env := (parent.get_node("WorldEnvironment") as WorldEnvironment).environment
	env.fog_depth_begin = 60.0      # longer streets than the lane's
	env.fog_depth_end = cfg.far_plane
	env.fog_depth_curve = 1.5
	return sun
