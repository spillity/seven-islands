class_name ReelDance
extends RefCounted
## PLACEHOLDER dance for Tanvi's reels. The real moves will be picked later
## from whatever is trending: replace pose() (or point it at a real clip) and
## nothing else has to change.

const BPM := 100.0


## Where she is and what she is doing `t` seconds into a take. `home` is her
## mark, facing the camera.
static func pose(h: Humanoid, home: Transform3D, t: float) -> void:
	var beat := t * BPM / 60.0
	var side := sin(t * 1.5) * 0.9 + sin(t * 0.55) * 0.5
	var hop := absf(sin(beat * PI)) * 0.14
	var spin := 0.0
	var turn := fmod(t, 5.0)
	if turn > 4.0:
		spin = (turn - 4.0) * TAU
	h.global_transform = Transform3D(home.basis * Basis(Vector3.UP, spin), home.origin + home.basis.x * side + Vector3(0, hop, 0))
	h.set_state("wave" if int(beat / 4.0) % 2 == 0 else "talk")


static func rest(h: Humanoid) -> void:
	h.set_state("loco")
	h.set_speed(0.0)
