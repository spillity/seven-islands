class_name Daylight
extends RefCounted
## What time it looks like. The city was painted at dusk (LaneLight); by day
## the same streets get a higher, whiter sun, blue sky with clouds and cool
## shade. `share` is 1 in the afternoon and 0 at dusk. Weather puts it on
## screen, rain included.
##
## Out on the street a clock runs: a long afternoon, a slow change, some dusk.
## A story mission is by day unless it says "light": "dusk".

const AFTERNOON := 960.0           ## seconds
const DUSK := 420.0
const TURN := 90.0                 ## from one to the other
const ASKED := 6.0                 ## seconds to change for a mission

const TO_SUN := Vector3(-0.62, 0.95, 0.42)
const SUN := {"light_color": Color(1.0, 0.90, 0.74), "light_energy": 1.55, "shadow_blur": 1.2}
const ENV := {"ambient_light_color": Color(0.83, 0.83, 0.94), "ambient_light_energy": 0.95,
	"adjustment_contrast": 1.1, "adjustment_brightness": 1.0, "adjustment_saturation": 1.08,
	"fog_light_color": Color(0.83, 0.77, 0.73), "fog_depth_begin": 40.0, "fog_depth_curve": 1.2}

var share := 1.0
var clock := 0.0
var _asked := -1.0                 ## what a mission wants, or -1


## Where the clock stands: 1 afternoon, 0 dusk.
static func share_at(t: float) -> float:
	t = fposmod(t, AFTERNOON + DUSK + 2.0 * TURN)
	if t < AFTERNOON:
		return 1.0
	t -= AFTERNOON
	if t < TURN:
		return 1.0 - smoothstep(0.0, TURN, t)
	return smoothstep(0.0, TURN, t - TURN - DUSK)


## "day", "dusk" or "" for the clock.
func ask(what: String, now := false) -> void:
	_asked = {"day": 1.0, "dusk": 0.0}.get(what, -1.0)
	if now and _asked >= 0.0:
		share = _asked


func tick(delta: float) -> void:
	if _asked < 0.0:
		clock += delta
	var want := _asked if _asked >= 0.0 else share_at(clock)
	share = move_toward(share, want, delta / (ASKED if _asked >= 0.0 else TURN * 0.5))
