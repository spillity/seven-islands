class_name AutoPicture
extends Node
## Graphics on Auto: watches how long frames take and trades picture for
## speed a step at a time, then tries to win it back. A step that has to be
## taken back is not tried again for a good while, so the picture does not
## flicker between two of them. What each step costs was measured on a Mac
## (docs in ARCHITECTURE.md, "Auto picture"): people's bones first, because
## they cost most and show least.

## [people's detail near Adi, sharpness, presets below the computer's own]
const STEPS := [
	[1.0, 1.0, 0],
	[0.6, 1.0, 0],
	[0.6, 0.85, 0],
	[0.6, 0.85, 1],
	[0.4, 0.75, 1],
	[0.4, 0.7, 2],
]
const LOOK := 2.5               ## seconds watched before a verdict
const SLOW := 1.18              ## this much over the frame it should take is too slow
const FINE := 1.05
const HITCH := 0.12             ## s: a single stutter says nothing about the picture
const RAISE_AFTER := 25.0       ## s of smooth running before trying for more
const GIVE_UP := 240.0          ## s a step that failed is left alone

var cfg: Node
var step := 0
var _t := 0.0
var _n := 0
var _slow_looks := 0
var _fine_t := 0.0
var _ban := {}                  ## step -> seconds it stays off limits
var _raised_t := INF            ## since the last step up

## A slow processor gets no help from a plainer picture: under 45 frames a
## second it gets a quieter street, half the walkers and traffic. One way only,
## so people do not come and go.
const CROWDED := 1.0 / 44.0     ## s a frame: slower than this is too slow
const SETTLE := 15.0            ## s of play before judging, while streets load
const QUIET_LOOKS := 3
var quiet := false
var _q_t := 0.0
var _q_n := 0
var _q_slow := 0
var _played := 0.0


func _init() -> void:
	name = "AutoPicture"


## One frame. Returns -1, 0 or 1: the picture should get plainer, stay, or
## get better. `want`: seconds a frame should take.
func judge(delta: float, want: float) -> int:
	_raised_t += delta
	for s: int in _ban.keys():
		_ban[s] -= delta
		if _ban[s] <= 0.0:
			_ban.erase(s)
	if delta > HITCH:
		return 0
	_t += delta
	_n += 1
	if _t < LOOK:
		return 0
	var mean := _t / _n
	_t = 0.0
	_n = 0
	if mean > want * SLOW:
		_fine_t = 0.0
		_slow_looks += 1
		if _slow_looks >= 2 and step < STEPS.size() - 1:
			_slow_looks = 0
			if _raised_t < 20.0:
				_ban[step] = GIVE_UP
			step += 1
			return -1
		return 0
	_slow_looks = 0
	_fine_t = _fine_t + LOOK if mean < want * FINE else 0.0
	if _fine_t >= RAISE_AFTER and step > 0 and not _ban.has(step - 1):
		_fine_t = 0.0
		_raised_t = 0.0
		step -= 1
		return 1
	return 0


## One frame. True once: the street should be thinned now.
func judge_crowd(delta: float) -> bool:
	if quiet or delta > HITCH:
		return false
	_played += delta
	if _played < SETTLE:
		return false
	_q_t += delta
	_q_n += 1
	if _q_t < LOOK:
		return false
	_q_slow = _q_slow + 1 if _q_t / _q_n > CROWDED else 0
	_q_t = 0.0
	_q_n = 0
	quiet = _q_slow >= QUIET_LOOKS
	return quiet


func _process(delta: float) -> void:
	if not cfg.auto_picture or get_tree().paused or not get_window().has_focus():
		return
	if judge(delta, 1.0 / maxf(30.0, float(Engine.max_fps))) != 0:
		show_step()
	if judge_crowd(delta):
		(get_parent() as Node).call("_quieten_street")


func show_step() -> void:
	var s: Array = STEPS[step]
	PeopleRate.detail = s[0]
	cfg.sharp = s[1]
	var all: Array = cfg.QUALITIES
	cfg.set_quality(all[maxi(0, all.find(cfg.default_quality()) - int(s[2]))])
	(get_parent() as Node).call("_on_window_resized")


func _exit_tree() -> void:
	PeopleRate.detail = 1.0
