class_name PeopleRate
extends Node
## Saves work on people with bones (cast, shoppers near Adi, drivers, riders,
## passengers). Every pose change sends a whole skeleton to the graphics card,
## which costs far more than the sums behind it. Close by they move every
## frame; further off, or out of sight, their pose is brought up to date less
## often, always by the full time that has passed, so nobody slows down.

const NEAR := 12.0                ## m, every frame inside this
const STEPS := [[28.0, 0.033], [60.0, 0.066], [INF, 0.125]]   ## [up to m, seconds between poses]
const UNSEEN := 0.25              ## seconds between poses out of the picture
const TALL := 2.4                 ## m round a person that still counts as in the picture

static var detail := 1.0           ## AutoPicture: less = poses thin out closer to the camera

var _due := {}                    ## Humanoid -> seconds since its last pose
var _last_delta := 0.0
var _odd := 0                     ## half of them are seen to each frame


func _init() -> void:
	name = "PeopleRate"


## Seconds between poses for someone `d` metres away; 0 = every frame.
static func gap(d: float, seen: bool) -> float:
	d /= detail
	if d < NEAR and (seen or d < TALL * 2.0):
		return 0.0
	if not seen:
		return UNSEEN
	for s: Array in STEPS:
		if d < s[0]:
			return s[1]
	return UNSEEN


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var planes := cam.get_frustum()
	var both := delta + _last_delta
	_last_delta = delta
	_odd = 1 - _odd
	var now := {}
	for h: Humanoid in get_tree().get_nodes_in_group("humanoids"):
		if (h.get_instance_id() >> 1) & 1 != _odd:
			if _due.has(h):
				now[h] = _due[h]
			continue
		var tree := h.anim_tree
		if tree == null or not tree.active or not h.can_process():
			_let_go(tree)
			continue
		var at := h.global_position + Vector3.UP
		var shown := h.is_visible_in_tree()
		var g := gap(at.distance_to(eye), shown and _in(planes, at)) if shown else INF
		if g == 0.0:
			var owed: float = _due.get(h, 0.0)
			if owed > 0.0:
				tree.advance(owed)
			_let_go(tree)
			continue
		if tree.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
			tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			tree.advance(delta)
			now[h] = 0.0
			continue
		var t: float = _due.get(h, 0.0) + both
		if t >= g:
			tree.advance(t)
			t = 0.0
		now[h] = minf(t, 2.0)
	_due = now


func _let_go(tree: AnimationTree) -> void:
	if tree != null and tree.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE


static func _in(planes: Array[Plane], p: Vector3) -> bool:
	for pl in planes:
		if pl.distance_to(p) > TALL:
			return false
	return true
