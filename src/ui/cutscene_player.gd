class_name CutscenePlayer
extends Node3D
## Directs the story's scenes. Every talk and cutscene step comes here as
## lines of dialogue; this puts the people who speak on a stage (SceneStage)
## near the step's place, has them face each other, act (Acting) and move
## their lips to the recorded voice, and cuts the camera with the talk: a
## two-shot to begin, over the shoulder of whoever is listening, closer as it
## heats up, a look at the listener in long lines. The camera only ever frames
## people. Notes in SceneBook override any of it, line by line.
##
## Lines turn over by themselves when the voice ends; E moves on early,
## holding E skips to the choice or the end.

signal finished(choice: int)

const OFF_MARKS := ["(on the radio", "(voice note", "(text", "(call", "(phone", "(missed", "(on a borrowed phone", "(from ", "(in the background"]
const READ_MARKS := ["(text", "(missed"]
## What to try, in order, when a shot has no clear view.
const INSTEAD := {"wide": ["master", "ots", "medium"], "master": ["wide", "ots", "medium"], "two": ["master", "profile", "medium"], "high": ["master"],
	"ots": ["medium", "close", "profile"], "medium": ["close", "ots", "profile", "two"], "close": ["profile", "ots", "two"], "tight": ["close", "profile", "two"],
	"low": ["medium", "close", "two"], "three": ["medium", "two"], "full": ["three", "two"], "hands": ["medium", "close"], "profile": ["close", "two"], "back": ["medium"]}
const SAME_PLACE := 22.0        ## a shot this close to the stage plays on it
const SKIP_HOLD := 0.7
const FILL := 2.0              ## soft light from the camera, so faces read at dusk

var active := false
var auto_lines := true          ## the lines turn over by themselves
var dialogue: DialogueBox
var world: Node                 ## GameWorld (null in tests)
var stage: SceneStage
var follow_voice := true        ## a line lasts as long as its recording
var shot_count := 0
var shot_log: Array = []        ## [[kind, who, seconds]...] of this scene, for checks
var _i := -1                    ## beat (one shot entry of the step, or the whole talk)
var _cam: Camera3D
var _fill: OmniLight3D
var _on_phone := false
var _on_line_from_afar := {}
var _clear := 0.0               ## how clear the last framed shot's view is, 0 = nothing in the way
var _bars: Letterbox
var _black: ColorRect
var _prev_cam: Camera3D
var _mission := ""
var _step := {}
var _beats: Array = []
var _staged := false            ## actors are up and the world is held back for them
var _loading := false
var _t := 0.0                   ## in this line
var _dur := 0.0
var _hold := 0.0                ## a silent beat: seconds left
var _cuts: Array = []           ## [[second, kind, who]...] still to come in this line
var _moves: Array = []          ## [[second, who, move]...]
var _speaker := ""
var _listener := ""
var _line_n := 0
var _recast_beat := -1           ## beat whose people have been put on their marks
var _same := 0                  ## lines in a row by the same person
var _shot := {}
var _shot_t := 0.0
var _pos := Vector3.ZERO
var _aim := Vector3.ZERO
var _thought := false
var _muted := false             ## the speaker is not in the picture
var _asked := false
var _coda := false
var _choice := -1
var _skip_t := 0.0
var _remote_beat := false
var _hidden: Array = []
var _rng := RandomNumberGenerator.new()
var _bus := -1
var _spec_seed := 0.0
var _stage_at := Vector3.INF    ## the place the current stage was asked for
var _turn := 0
var road_blocks: Array = []     ## traffic waits here while a scene plays


func _ready() -> void:
	name = "Cutscene"
	_cam = Camera3D.new()
	_cam.name = "CutsceneCamera"
	_cam.fov = 40.0
	_cam.near = 0.05
	_cam.far = 400.0
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_cam)
	_fill = OmniLight3D.new()
	_fill.light_color = Color(1.0, 0.86, 0.72)
	_fill.light_energy = 0.0
	_fill.omni_range = 9.0
	_fill.omni_attenuation = 0.5
	_fill.light_specular = 0.0
	_fill.position = Vector3(-0.5, 0.5, 0.2)
	_cam.add_child(_fill)
	stage = SceneStage.new()
	stage.name = "Stage"
	add_child(stage)
	_bars = Letterbox.new()
	_bars.visible = false
	var layer := CanvasLayer.new()
	layer.layer = -1            # over the world and its grade, under the subtitles
	layer.add_child(_bars)
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_black)
	add_child(layer)


# ------------------------------------------------------------------ the step

## Play a talk or cutscene step of `mission`. Emits finished(choice).
func play(step: Dictionary, box: DialogueBox, mission := "") -> void:
	dialogue = box
	_step = step
	_mission = mission
	_beats = _beats_of(step)
	_find_callers()
	_i = -1
	_choice = -1
	_coda = false
	_asked = false
	_line_n = 0
	_recast_beat = -1
	_speaker = ""
	_same = 0
	if not _staged:
		shot_log.clear()
	_rng.seed = (mission + str(step.get("speaker", ""))).hash()
	active = true
	RenderingServer.global_shader_parameter_set("leaf_clear", 0.0)
	if _prev_cam == null:
		_prev_cam = get_viewport().get_camera_3d()
	_bars.visible = true
	if not dialogue.finished.is_connected(_on_lines_done):
		dialogue.finished.connect(_on_lines_done)
		dialogue.line_started.connect(_on_line)
	dialogue.cinema = true
	_next_beat()


## One entry per shot of the step: {lines, choices, time, place}. `place` is
## INF for a talk, which happens where Adi and the speaker are.
func _beats_of(step: Dictionary) -> Array:
	var out := []
	if step.has("shots"):
		for sh in step.shots:
			out.append({"lines": sh.get("lines", []), "choices": [], "time": float(sh.get("time", 0.0)),
				"place": _ground_of(sh), "cam": sh.get("cam"), "look": sh.get("look")})
	else:
		out.append({"lines": step.get("lines", []), "choices": step.get("choices", []), "time": 0.0, "place": Vector3.INF})
	for b in out:
		for l in b.lines:
			var n := SceneBook.note(_mission, String(l[1]))
			if n.has("at"):
				b.place = MissionDefs.at(n.at[0], n.at[1], n.at[2])
				b["pinned"] = true
				break
	return out


## Where on land an old-style shot was looking (or standing, if it looked out to sea).
static func _ground_of(sh: Dictionary) -> Vector3:
	var map := MapData.get_map()
	for k in ["look", "cam"]:
		if sh.has(k):
			var p: Vector3 = sh[k]
			p.y = MapData.KERB_H
			if map.is_land_at(p):
				return p
	return Vector3.INF


func _next_beat() -> void:
	_i += 1
	if _i >= _beats.size():
		_finish()
		return
	var b: Dictionary = _beats[_i]
	var where := MapData.get_map().out_of_yard(_where(b))
	_remote_beat = _all_remote(b.lines)
	if not _staged or stage.seated != _seated() or _far(where, b):
		await _set_stage(where, b)
		if not active or not is_inside_tree():
			return
	if b.lines.is_empty():
		_hold = maxf(1.2, b.time)
		_cut("wide", "")
		return
	_hold = 0.0
	dialogue.open({"lines": b.lines, "choices": b.choices, "timer": _step.get("timer", 0.0), "slow": _step.get("slow", b.choices.size() - 1)})
	dialogue.nerve = world.runner.suspicion if world else 0.0


func _far(where: Vector3, b: Dictionary) -> bool:
	if stage.seated:
		return false
	var d := Vector2(where.x - _stage_at.x, where.z - _stage_at.z).length()
	return d > (2.0 if b.has("pinned") else SAME_PLACE)


func _where(b: Dictionary) -> Vector3:
	var adi := _adi_pos()
	if b.place != Vector3.INF:
		return b.place
	if _staged:
		var d := Vector2(adi.x - _stage_at.x, adi.z - _stage_at.z).length()
		if d < SAME_PLACE or _stage_far_from_adi():
			return _stage_at
	if world:
		for l in b.lines:
			var g = world.giver_npcs.get(l[0])
			if g != null and is_instance_valid(g) and g.visible and g.global_position.distance_to(adi) < 12.0:
				return g.global_position.lerp(adi, 0.3)
	return adi


## A cutscene elsewhere in the city leaves its stage behind when it ends.
func _stage_far_from_adi() -> bool:
	return false


func _adi_pos() -> Vector3:
	return world.adi_spot() if world else Vector3.ZERO


## Adi and someone he has with him are in or on a vehicle and stay there.
func _seated() -> bool:
	if _staged and not stage.seated:
		return false               # a scene that is under way on foot stays on foot
	return world != null and not _step.has("shots") and world.seated_talk(_step)


# ------------------------------------------------------------------ who is where

static func remote(who: String, text: String) -> bool:
	if who in SceneCast.MACHINES:
		return true
	for m in OFF_MARKS:
		if text.begins_with(m):
			return true
	return false


## Not here for this line. Somebody who rings up stays on the phone for the
## rest of the step, also on lines that do not say so.
func _away(who: String, text: String) -> bool:
	return remote(who, text) or _on_line_from_afar.has(who)


func _find_callers() -> void:
	_on_line_from_afar.clear()
	var met := {}
	for b in _beats:
		for l in b.lines:
			if not met.has(l[0]) and remote(l[0], l[1]):
				_on_line_from_afar[l[0]] = true
			if SceneBook.note(_mission, String(l[1])).get("enter", {}).has(l[0]):
				_on_line_from_afar.erase(l[0])
			met[l[0]] = true


func _all_remote(lines: Array) -> bool:
	for l in lines:
		if l[0] != "Adi" and not _away(l[0], l[1]):
			return false
	return not lines.is_empty()


## A call cut away to: we see the caller where they are, on the phone.
func _caller_beat(b: Dictionary, where: Vector3) -> bool:
	if not _step.has("shots") or not _remote_beat:
		return false
	for l in b.lines:
		if l[0] == "Adi" or l[0] in SceneCast.MACHINES or String(l[1]).begins_with("(text") or String(l[1]).begins_with("(missed"):
			return false
	return where.distance_to(_adi_pos()) > 30.0


func _cast_of(where: Vector3) -> Array[String]:
	var out: Array[String] = []
	var noted := {}
	for l in _beats[_i].lines:
		var n := SceneBook.note(_mission, String(l[1]))
		if n.has("cast"):
			noted = n
			break
	if not noted.is_empty():
		for w in noted.cast:
			out.append(w)
		return out
	if not _caller_beat(_beats[_i], where):
		out.append("Adi")
	else:
		for l in _beats[_i].lines:
			if not out.has(l[0]):
				out.append(l[0])
		return out
	# everyone who speaks before the scene moves somewhere else
	for j in range(_i, _beats.size()):
		var b: Dictionary = _beats[j]
		if j > _i and b.place != Vector3.INF and b.place.distance_to(where) > SAME_PLACE:
			break
		for l in b.lines:
			var n := SceneBook.note(_mission, String(l[1]))
			if not _away(l[0], l[1]) and not out.has(l[0]) and not n.has("enter"):
				out.append(l[0])
	return out


func _set_stage(where: Vector3, b: Dictionary) -> void:
	_loading = true
	var was_far := world != null and where.distance_to(world.scene_focus_now()) > 60.0
	if was_far:
		await _fade(1.0, 0.25)
	stage.clear()
	_restore_hidden()
	_stage_at = where
	if world:
		_take_world(where)
	if was_far:
		BlockStreamer.update_focus(where)
	if was_far or (world and not BlockStreamer.is_ready_at(BlockStreamer.cell_for(where))):
		BlockStreamer.flush()          # the street must stand before the camera is placed
	if world:
		# the screen is black after a jump; otherwise play goes on behind this
		# (a quarter of a frame at a time, so a slow computer does not wait long)
		var slice := maxf(4.0, get_process_delta_time() * 250.0)
		await stage.look_round(where, [world, BlockStreamer] as Array[Node], 0.0 if was_far else slice)
	if world or was_far:
		for k in 3 if was_far else 1:
			await get_tree().physics_frame
	if _seated():
		stage.seated = true
		if world.companion:
			world.companion._physics_process(0.0)   # in her seat before the first shot
		var seats: Dictionary = world.seated_people(_step)
		for who in seats:
			stage.bring_borrowed(who, seats[who])
		stage.center = _adi_pos()
		var f: Vector3 = stage.get_actor("Adi").forward()
		stage.axis = f
		stage.cam_side = Vector3(f.z, 0, -f.x)     # from the kerb side
	else:
		var who_all := _cast_of(where)
		var ignore: Array[RID] = []
		if world:
			ignore = _see_through()
		stage.find(where, maxi(2, who_all.size()), ignore)
		if world:
			world.clear_set(stage.center)
			_block_road()
		for who in who_all:
			var a := stage.bring(who, _note_mark(who))
			if _caller_beat(b, where) and who != "Adi":
				a.act.pose = "call"
				a.hold("phone")
	_staged = true
	_on_phone = false
	_pair_up()
	_shot = {}
	_loading = false
	if was_far:
		_fade(0.0, 0.35)


func _note_mark(who: String) -> Variant:
	for l in _beats[_i].lines:
		var n := SceneBook.note(_mission, String(l[1]))
		if n.has("marks") and n.marks.has(who):
			return Vector2(n.marks[who][0], n.marks[who][1])
	return null


## Before anyone speaks: everybody faces the middle, Adi his opposite number.
func _pair_up() -> void:
	var ps := stage.present()
	for a in ps:
		var other := _opposite(a.who)
		if other != "":
			a.look_at_what = stage.get_actor(other)
			a.face_to = stage.get_actor(other)
	if ps.size() == 1:
		ps[0].face_to = stage.center + stage.cam_side * 4.0 + stage.axis * 1.6
	for a in ps:
		if not a.borrowed and not a.walking() and a.face_to != null:
			var d: Vector3 = SceneActor._point(a.face_to) - a.global_position
			a.rotation.y = atan2(-d.x, -d.z)


## Who `who` is talking to unless a note says otherwise.
func _opposite(who: String) -> String:
	if who != "Adi" and stage.get_actor("Adi"):
		return "Adi"
	for a in stage.present():
		if a.who != who:
			return a.who
	return ""


# ------------------------------------------------------------------ a line

func _on_line(index: int) -> void:
	if not active or _i < 0 or _i >= _beats.size():
		return
	var line: Array = dialogue.lines[index]
	_begin(String(line[0]), String(line[1]))


func _begin(who: String, text: String) -> void:
	var n := SceneBook.note(_mission, text)
	var before := _speaker
	_t = -float(n.get("before", 0.0))
	_cuts.clear()
	_moves.clear()
	_line_n += 1
	_same = _same + 1 if who == before else 0
	_speaker = who
	_thought = text.begins_with("(") and text.ends_with(")")
	_muted = _away(who, text) and not _seen_calling(who)
	_dur = _seconds(text) + float(n.get("after", 0.25))
	_blocking(n)
	var sp := stage.get_actor(who)
	if sp == null and not _muted:
		# someone new: they come in from the side
		sp = stage.bring(who, _pt(n.get("marks", {}).get(who)), Vector2(3.4, -2.2) if _line_n > 1 else null)
	_listener = str(n.get("to", ""))
	if _listener == "" or stage.get_actor(_listener) == null:
		_listener = before if before != who and before != "" and stage.get_actor(before) else _opposite(who)
	for a in stage.present():
		a.speaking = a.who == who and not _thought
		var target: Variant = stage.get_actor(_listener) if a.who == who else sp
		if _muted or target == a:
			target = null if a.who != "Adi" or stage.present().size() < 2 else stage.get_actor(_opposite("Adi"))
		a.look_at_what = target
		if target != null and not (a.borrowed):
			a.face_to = target
	if _muted:
		_hear(who, text)
	elif _on_phone and who != "Adi":
		_on_phone = false                          # somebody here is talking: phone away
		var me := stage.get_actor("Adi")
		if me:
			me.hold("")
			me.act.pose = me.rest
	for w in n.get("look", {}):
		var a := stage.get_actor(w)
		if a:
			var to = n.look[w]
			a.look_at_what = stage.get_actor(to) if to is String else stage.at(to[0], to[1]) + Vector3(0, float(to[2]) if to.size() > 2 else 1.5, 0)
	_plan_moves(sp, text, n)
	_plan_cuts(sp, text, n, before)
	_tick_plans()


func _seen_calling(who: String) -> bool:
	return stage.get_actor(who) != null and stage.get_actor(who).act.pose == "call"


## The voice's length when there is one, else a comfortable reading time.
func _seconds(text: String) -> float:
	var audio := get_node_or_null("/root/Audio")
	if audio and audio.is_speaking():
		return maxf(0.8, audio.voice_length())
	return clampf(0.9 + text.length() / 15.0, 1.4, 9.0)


static func _pt(v: Variant) -> Variant:
	return Vector2(v[0], v[1]) if v is Array else v


## A new part of the story on the same ground: over the cut, the people it
## names are on their marks and nobody is left standing from before.
func _recast(n: Dictionary) -> void:
	_recast_beat = _i
	for a in stage.present():
		if a.borrowed or n.get("enter", {}).has(a.who) or n.get("exit", {}).has(a.who):
			continue
		if not n.cast.has(a.who):
			stage.drop(a.who)
	for w: String in n.cast:
		if n.get("enter", {}).has(w):
			continue
		var m = _pt(n.get("marks", {}).get(w))
		if stage.get_actor(w) == null:
			stage.bring(w, m)
		elif m != null and not stage.get_actor(w).borrowed:
			stage.put(w, m)


## Moves around the stage, things in hands, held poses.
func _blocking(n: Dictionary) -> void:
	if n.has("cast") and _recast_beat != _i and n == SceneBook.note(_mission, String(_beats[_i].lines[0][1])):
		_recast(n)
	for v in n.get("park", {}):
		var p: Array = n.park[v]
		stage.park(v, p[0], p[1], p[2], p[3] if p.size() > 3 else 0.0)
	for w in n.get("enter", {}):
		stage.bring(w, _pt(n.get("marks", {}).get(w)), _pt(n.enter[w]), n.get("run", false))
	for w in n.get("go", {}):
		var a := stage.get_actor(w)
		if a:
			var p: Array = n.go[w]
			a.go(stage.reach(a.global_position, p[0], p[1]), n.get("run", false))
	for w in n.get("mount", {}):
		stage.mount(w, n.mount[w])
	for v in n.get("drive", {}):
		var p: Array = n.drive[v]
		stage.drive(v, p[0], p[1], p[2] if p.size() > 2 else 6.0, p.size() > 3 and p[3])
	for w in n.get("exit", {}):
		stage.send_off(w, _pt(n.exit[w]), n.get("run", false))
	for w in n.get("pose", {}):
		var a := stage.get_actor(w)
		if a:
			a.rest = n.pose[w]
			a.act.pose = n.pose[w]
	for w in n.get("hold", {}):
		var a := stage.get_actor(w)
		if a:
			a.hold(n.hold[w])
	if n.has("sfx"):
		var audio := get_node_or_null("/root/Audio")
		if audio:
			audio.sfx(n.sfx, stage.center + Vector3(0, 1.2, 0))


## A message or a voice from somewhere else: Adi reads or listens.
func _hear(who: String, text: String) -> void:
	var a := stage.get_actor("Adi")
	if text.begins_with("(from ") or text.begins_with("(in the background"):
		for b in stage.present():
			if not b.borrowed:
				b.act.act("look_up" if "balcony" in text else "look_round")
		return
	if a == null or a.borrowed:
		return
	var read := who in ["ZipZap"]
	for m in READ_MARKS:
		read = read or text.begins_with(m)
	if who == "Radio" or text.begins_with("(on the radio"):
		return
	_on_phone = true
	a.hold("phone")
	a.act.pose = "phone" if read else "call"


# ------------------------------------------------------------------ gestures

const WORDS := [["namaste", "namaste"], ["(laugh", "laugh"], ["haha", "laugh"], ["हाहा", "laugh"], ["(pant", "pant"], ["sorry", "heart"], ["(hug", "hug"], ["(whisper", "tilt"],
	["i swear", "heart"], ["come, come", "come"], ["here.", "give"], ["here,", "give"], ["take it", "give"], ["look at", "point_away"], ["over there", "point_away"],
	["thank", "heart"], ["bye", "wave"], ["listen", "finger"], ["one more time", "finger"], ["don't", "wave_off"], ["stop", "stop"], ["wait", "stop"], ["ruko", "stop"],
	["no!", "shake"], ["no.", "shake"], ["not ", "shake"], ["never", "chop"], ["nobody", "wave_off"], ["thousand", "count"], ["₹", "count"], ["percent", "count"],
	["my ", "point_self"], ["i'm ", "point_self"], ["you ", "point"], ["okay", "open"], ["simple", "open"], ["forty", "count"], ["phone", "open_l"]]
const TALK := ["open", "beat", "open_l", "both", "beat", "open"]
const HEAD_ONLY := ["nod", "tilt", "shake", "wobble"]


func _plan_moves(sp: SceneActor, text: String, n: Dictionary) -> void:
	for w in n.get("acts", {}):
		_add_moves(w, n.acts[w])
	if n.has("act"):
		_add_moves(_speaker, n.act)
	elif sp and not _thought and not sp.borrowed:
		var low := text.to_lower()
		var t := 0.12
		var used := ""
		for pair in WORDS:
			if pair[0] in low and _rng.randf() < 0.75:
				used = pair[1]
				break
		if used == "" and "?" in text:
			used = "shrug" if _rng.randf() < 0.5 else "both"
		if used == "" and "!" in text:
			used = "chop"
		var e := SceneCast.energy(_speaker)
		var hands := not sp._props.has("r")
		while t < _dur - 0.7:
			if used == "":
				used = TALK[_rng.randi() % TALK.size()] if _rng.randf() < e else HEAD_ONLY[_rng.randi() % HEAD_ONLY.size()]
			if not hands and not HEAD_ONLY.has(used):
				used = "open_l" if _rng.randf() < 0.5 else "nod"
			_moves.append([t, _speaker, used])
			t += Acting.length_of(used) + _rng.randf_range(0.25, 1.2) + (1.0 - e)
			used = ""
	if _listener != "" and _dur > 2.4 and not n.get("acts", {}).has(_listener) and _rng.randf() < 0.6:
		_moves.append([_dur * 0.6, _listener, "recoil" if text.count("!") > 1 else ("tilt" if "?" in text else "nod")])


func _add_moves(who: String, what: Variant) -> void:
	if what is String:
		_moves.append([0.1, who, what])
	else:
		for m in what:
			_moves.append([float(m[0]), who, m[1]])


# ------------------------------------------------------------------ the camera

## Which shots this line gets and when.
func _plan_cuts(sp: SceneActor, text: String, n: Dictionary, before: String) -> void:
	if n.has("shot"):
		if n.shot is String:
			_add_cut(0.0, n.shot)
		else:
			for c in n.shot:
				_add_cut(float(c[0]), c[1])
		return
	var people := stage.present().size()
	if sp == null:
		# a voice from elsewhere: watch it land
		var on := "Adi" if stage.get_actor("Adi") else (stage.present()[0].who if people > 0 else "")
		_cuts.append([0.0, "medium" if _line_n % 2 == 1 else "close", on])
		return
	if people < 2 or _listener == "":
		_cuts.append([0.0, ["medium", "close", "three"][(_line_n - 1) % 3], _speaker])
		return
	var hot := "!" in text or "..." in text
	if _shot.is_empty():
		# open wide enough to see who is here, then go in
		var open_for := clampf(_dur * 0.45, 1.6, 3.4)
		_cuts.append([0.0, "master", ""])
		if _dur > open_for + 1.2:
			_cuts.append([open_for, "ots", _speaker])
		return
	if before != _speaker:
		_turn += 1
		if _turn % 6 == 5 and _dur > 1.8:
			_cuts.append([0.0, "two" if people == 2 else "master", ""])
		else:
			_cuts.append([0.0, "close" if (hot and _turn % 2 == 0) or _turn % 3 == 0 else "ots", _speaker])
	elif _shot_t > 2.2:
		_cuts.append([0.0, ["close", "medium", "low", "ots"][_same % 4], _speaker])
	if _dur > 5.2:
		# a long line: see how it lands, then back
		var t := _dur * 0.5
		_cuts.append([t, "close", _listener])
		if _dur - t > 3.2:
			_cuts.append([t + 1.7, "medium" if _shot.get("kind", "") != "medium" else "close", _speaker])


func _add_cut(t: float, spec: String) -> void:
	var p := spec.split(" ", true, 1)
	_cuts.append([t, p[0], p[1] if p.size() > 1 else _speaker])


func _tick_plans() -> void:
	while not _cuts.is_empty() and _t >= float(_cuts[0][0]):
		var c: Array = _cuts.pop_front()
		_cut(c[1], c[2])
	for m in _moves.duplicate():
		if _t >= float(m[0]):
			_moves.erase(m)
			var a := stage.get_actor(m[1])
			if a:
				a.act.act(m[2])


func _cut(kind: String, who: String) -> void:
	var a := stage.get_actor(who)
	if a == null and kind not in ["wide", "master", "two", "high"]:
		kind = "master"
	# nowhere to see them from: another set-up rather than film a back or a wall
	var best := -INF
	for k: String in [kind] + INSTEAD.get(kind, []):
		var on := a if a else stage.get_actor(_speaker)
		if on == null and k not in ["wide", "master", "two", "high"]:
			continue
		var f := _frame(k, a if k == kind else on)
		if _clear > best + 0.5:
			best = _clear
			_shot = f
		if best > -1.2:
			break
	_shot["kind"] = kind
	_shot["who"] = who
	_shot_t = 0.0
	_spec_seed = _rng.randf() * 100.0
	_pos = _shot.pos
	_aim = _shot.aim
	_cam.fov = _shot.fov
	_cam.current = true
	_cam.global_transform = Transform3D(Basis.looking_at((_aim - _pos).normalized(), Vector3.UP), _pos)
	_cam.reset_physics_interpolation()
	_fill.light_energy = _fill_for(a if a else stage.get_actor(_speaker))
	shot_count += 1
	shot_log.append([kind, who, _t])
	if OS.get_cmdline_user_args().size() > 0 and "--shot-log" in OS.get_cmdline_user_args():
		print("SHOT %s %s beat %d line %d %s" % [kind, who, _i, _line_n, _speaker])


## Faces in the shade need the light from the camera; ones in the sun hardly.
func _fill_for(a: SceneActor) -> float:
	if a == null or world == null or world.sun == null or not is_inside_tree():
		return FILL * 0.5
	var to_sun: Vector3 = world.sun.global_basis.z
	var lit := to_sun.dot(a.forward()) > 0.1
	if lit:
		var q := PhysicsRayQueryParameters3D.create(a.head() + to_sun * 0.3, a.head() + to_sun * 60.0, 1)
		lit = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	return FILL * 0.1 if lit else FILL


## Camera place, aim point and lens for a shot. Tries the textbook place
## first, then nearby ones, and takes the first with a clear view.
func _frame(kind: String, s: SceneActor) -> Dictionary:
	var c := stage.cam_side
	var mid := Vector3.ZERO
	var ps := stage.present()
	for a in ps:
		mid += a.head() if not a.walking() else a._path_to + Vector3(0, 1.55, 0)
	mid = mid / maxf(ps.size(), 1) if not ps.is_empty() else stage.center + Vector3(0, 1.5, 0)
	var half := 0.5
	for a in ps:
		half = maxf(half, absf((a.head() - mid).dot(stage.axis)) + 0.35)
	if kind in ["wide", "master", "two", "high"] or s == null:
		var fov := 34.0
		var back := {"wide": 6.8, "master": 3.4, "two": 2.5, "high": 5.0}.get(kind, 3.4) as float
		var up := {"wide": 1.0, "master": 0.12, "two": 0.0, "high": 2.6}.get(kind, 0.1) as float
		# far enough back that everyone fits
		back = maxf(back, half / tan(deg_to_rad(fov * 0.5)) / 1.55)
		var aim := mid + Vector3(0, {"wide": -0.35, "master": -0.22, "two": -0.12, "high": -0.5}.get(kind, -0.2), 0)
		var spots := []
		for deg: float in [14.0, -14.0, 28.0, -28.0, 0.0, 45.0, -45.0, 65.0, -65.0]:
			for k: float in [1.0, 0.82]:
				spots.append(mid + c.rotated(Vector3.UP, deg_to_rad(deg)) * back * k + Vector3(0, up, 0))
		return {"pos": _first_clear(spots, ps, [] as Array[SceneActor]), "aim": aim, "fov": fov, "push": 0.035 if kind != "wide" else 0.06}
	var h := s.head()
	if s.walking():
		# frame where they are going, and let them walk into the shot
		h = Vector3(s._path_to.x, s._path_to.y + h.y - s.global_position.y, s._path_to.z)
	var l := stage.get_actor(_listener if _listener != s.who else _speaker)
	if l == s:
		l = null
	var d := s.forward()
	if l != null and not s.borrowed:
		d = l.head() - h
		d.y = 0.0
		d = d.normalized() if d.length() > 0.05 else s.forward()
	var way := Vector3(s._path_to.x - s.global_position.x, 0.0, s._path_to.z - s.global_position.z)
	if s.walking() and way.length() > 0.5:
		d = way.normalized()     # still on the way in: meet them, don't film their back
	# the camera side of the line between them
	var side := c - d * c.dot(d)
	side = side.normalized() if side.length() > 0.05 else c
	var one: Array[SceneActor] = [s]
	if kind == "ots" and l != null and not s.borrowed:
		var spots := []
		for o: Array in [[0.95, 0.44], [0.85, 0.50], [1.1, 0.55], [0.75, 0.42], [0.7, 0.6]]:
			spots.append(l.head() - (h - l.head()).normalized() * o[0] + side * o[1] + Vector3(0, 0.07, 0))
		return {"pos": _first_clear(spots, one, [l] as Array[SceneActor]), "aim": h + Vector3(0, -0.10, 0) - side * 0.02, "fov": 28.0, "push": 0.02, "on": s}
	var dist := 1.25
	var fov2 := 27.0
	var lift := 0.02
	var drop := -0.07
	var angles: Array[float] = [34.0, 24.0, 46.0, 14.0, 60.0, 4.0, 78.0, -14.0]
	match kind:
		"close":
			dist = 1.05
			fov2 = 24.0
			drop = -0.035
			angles = [26.0, 36.0, 16.0, 48.0, 6.0, 62.0, -10.0, 80.0]
		"tight":
			dist = 0.95
			fov2 = 19.0
			drop = -0.02
			angles = [20.0, 30.0, 10.0, 42.0, 0.0, 60.0]
		"low":
			dist = 1.5
			fov2 = 32.0
			lift = -0.5
			drop = -0.14
		"three":           # three-quarter figure
			dist = 2.3
			fov2 = 34.0
			drop = -0.32
		"full":
			dist = 3.6
			fov2 = 36.0
			lift = -0.3
			drop = -0.72
		"hands":           # what they hold, with the face still in the top of the frame
			dist = 1.4
			fov2 = 31.0
			drop = -0.24
			lift = 0.0
		"profile":
			dist = 1.5
			angles = [84.0, 70.0, 100.0, 55.0]
		"back":            # from behind them, at what they see
			dist = 1.6
			angles = [160.0, 150.0, 172.0]
		"up":              # looking down on somebody, from a balcony
			dist = 3.0
			lift = 2.2
			fov2 = 32.0
	var spots := []
	for deg in angles:
		var v := d * cos(deg_to_rad(deg)) + side * sin(deg_to_rad(deg))
		for k: float in [1.0, 0.8]:
			spots.append(h + v * dist * k + Vector3(0, lift, 0))
	var no: Array[SceneActor] = []
	# leave room in front of the face, the way they look
	var room := d * 0.05 * dist if kind not in ["tight", "back"] else Vector3.ZERO
	return {"pos": _first_clear(spots, one, no), "aim": h + Vector3(0, drop, 0) + room, "fov": fov2, "push": 0.03, "on": s, "drop": Vector3(0, drop, 0) + room}


## The first camera place that sees everyone in `see`, stands in nobody and
## has nobody (but `over`, whose shoulder is meant to show) in the way.
func _first_clear(spots: Array, see: Array[SceneActor], over: Array[SceneActor]) -> Vector3:
	var best: Vector3 = spots[0]
	var best_s := -INF
	if not is_inside_tree():
		return best
	var space := get_world_3d().direct_space_state
	var mask := 1 | SightWalls.LAYER if stage.seated else SceneStage.SOLID
	for i in spots.size():
		var p: Vector3 = spots[i]
		var s := -0.05 * i
		for a in see:
			var h := a.head()
			if a.walking():
				h = Vector3(a._path_to.x, a._path_to.y + h.y - a.global_position.y, a._path_to.z)
			var q := PhysicsRayQueryParameters3D.create(h, p, mask)
			if world:
				q.exclude = _see_through()
			if not space.intersect_ray(q).is_empty():
				s -= 3.0
			# a wall or a car up to their chest
			q.from = h - Vector3(0, 0.38, 0)
			if not space.intersect_ray(q).is_empty():
				s -= 0.8
			for b in stage.present():
				if b == a:
					continue
				if over.has(b):
					# over a shoulder is fine, through the back of the head is not
					var nh := b.head()
					var on_line := Geometry2D.get_closest_point_to_segment(Vector2(nh.x, nh.z), Vector2(h.x, h.z), Vector2(p.x, p.z))
					if on_line.distance_to(Vector2(nh.x, nh.z)) < 0.24:
						s -= 1.5
					continue
				# a head or a shoulder between the lens and the face, or filling the edge of the frame
				var bh := b.chest()
				var near := Geometry2D.get_closest_point_to_segment(Vector2(bh.x, bh.z), Vector2(h.x, h.z), Vector2(p.x, p.z))
				if see.size() == 1 and near.distance_to(Vector2(bh.x, bh.z)) < 0.42 and near.distance_to(Vector2(h.x, h.z)) > 0.15:
					s -= 1.5
		if not see.is_empty():
			# a pillar or a branch across the side of the frame
			var to := see[0].head() - p
			for deg: float in [-19.0, -10.0, 10.0, 19.0]:
				var q := PhysicsRayQueryParameters3D.create(p, p + to.rotated(Vector3.UP, deg_to_rad(deg)) * 0.75, 1 | SightWalls.LAYER)
				if not space.intersect_ray(q).is_empty():
					s -= 0.45
		if MapData.get_map().in_building(p, 0.3) or stage.cramped(p):
			s -= 3.0
		for b in stage.present():
			# nobody up against the lens, nor walking past it on their way in
			var at_b := Vector2(b.head().x, b.head().z)
			var to_b := Vector2(b._path_to.x, b._path_to.z) if b.walking() else at_b
			if Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), at_b, to_b).distance_to(Vector2(p.x, p.z)) < 0.6:
				s -= 2.0
		if s > -0.05 * i - 0.01:
			_clear = 0.0
			return p
		if s > best_s:
			best_s = s
			best = p
	_clear = best_s
	return best


func _drive_camera(delta: float) -> void:
	if _shot.is_empty():
		return
	_shot_t += delta
	var on: SceneActor = _shot.get("on")
	var aim: Vector3 = _shot.aim
	if on != null and is_instance_valid(on) and not on.gone:
		aim = on.head() + _shot.get("drop", Vector3(0, -0.10, 0))
	_aim = _aim.lerp(aim, 1.0 - exp(-(4.5 if on != null and on.walking() else 2.0) * delta))
	# a slow push in, and a hand on the camera
	var base: Vector3 = _shot.pos
	_pos = base + (_aim - base) * minf(float(_shot.push) * _shot_t * 0.35, 0.12)
	var n := _shot_t + _spec_seed
	var sway := Vector3(sin(n * 0.9) + sin(n * 2.1) * 0.4, sin(n * 1.3) + sin(n * 2.7) * 0.4, 0.0) * 0.0035
	if stage.seated:
		sway *= 2.0
	_cam.global_transform = Transform3D(Basis.looking_at((_aim - _pos).normalized() + _cam.basis * sway, Vector3.UP), _pos)


# ------------------------------------------------------------------ running

func _process(delta: float) -> void:
	if not active and not _staged:
		return
	for a in stage.present():
		a.tick(delta)
	if not active or _loading:
		return
	_drive_camera(delta)
	_lips()
	if _hold > 0.0:
		_hold -= delta
		if _hold <= 0.0:
			_next_beat()
		return
	_t += delta
	_tick_plans()
	if _coda:
		if _t > _dur:
			_coda = false
			dialogue.hush()
			_next_beat()
		return
	if dialogue == null or not dialogue.is_open():
		return
	if dialogue.showing_choices:
		if not _asked:
			_asked = true
			_quiet()
			if stage.get_actor("Adi"):
				_listener = _opposite("Adi")
				_cut("close", "Adi")
		return
	_watch_skip(delta)
	if auto_lines and _t > _dur and not _still_talking():
		dialogue.next_line()


func _still_talking() -> bool:
	var audio := get_node_or_null("/root/Audio")
	return follow_voice and audio != null and audio.is_speaking() and _t < _dur + 2.0


func _watch_skip(delta: float) -> void:
	var down := Input.is_physical_key_pressed(KEY_E) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_skip_t = _skip_t + delta if down else 0.0
	dialogue.skip_part = clampf((_skip_t - 0.2) / (SKIP_HOLD - 0.2), 0.0, 1.0)
	if _skip_t > SKIP_HOLD:
		_skip_t = 0.0
		skip()


## On to the choice, or out of the scene.
func skip() -> void:
	dialogue.skip_part = 0.0
	for a in stage.present():
		a.finish_walk()
	stage.finish_drives()
	if not _beats.is_empty() and _i < _beats.size() - 1:
		_i = _beats.size() - 2 if not _beats[_beats.size() - 1].choices.is_empty() else _beats.size() - 1
	dialogue.skip_lines()


func _quiet() -> void:
	for a in stage.present():
		a.speaking = false
		a.act.talking = 0.0


## The speaker's mouth follows how loud their recorded line is.
func _lips() -> void:
	for a in stage.present():
		if not a.speaking or _t < 0.0:
			a.act.talking = 0.0
			continue
		var loud := -1.0
		var audio := get_node_or_null("/root/Audio")
		if audio and audio.is_speaking():
			if _bus < 0:
				_bus = AudioServer.get_bus_index("Dialogue")
			var db := AudioServer.get_bus_peak_volume_left_db(_bus, 0) - AudioServer.get_bus_volume_db(_bus)
			if db > -60.0:
				loud = clampf(inverse_lerp(-34.0, -8.0, db), 0.0, 1.0)
		if loud < 0.0:
			# no voice to follow: syllables at a talking pace, with breaths
			loud = maxf(0.0, sin(_t * 17.0)) * (0.55 + 0.45 * sin(_t * 5.1)) if _t < _dur - 0.3 and fmod(_t, 2.3) < 2.0 else 0.0
		a.act.talking = loud


func _on_lines_done(choice: int) -> void:
	if not active or _i < 0 or _coda:
		return
	_quiet()
	_choice = choice
	var said := ""
	if choice >= 0 and choice < dialogue.choices.size():
		said = String(dialogue.choices[choice].get("text", ""))
	var q := said.find("\"")
	if q >= 0 and stage.get_actor("Adi") != null and not said.contains("%"):
		# he says what was picked (and does it), before the scene moves on
		_coda = true
		var line := said.substr(q + 1).get_slice("\"", 0)
		dialogue.show_line("Adi", line)
		_begin("Adi", line)
		for a in stage.present():
			if a.who in said and a.who != "Adi":
				_listener = a.who            # "Hug Tanvi: ..."
		if said.begins_with("Hug") and stage.get_actor(_listener) and not stage.seated:
			_hug(stage.get_actor("Adi"), stage.get_actor(_listener))
			_cuts = [[0.0, "three", _listener], [1.8, "two", ""]]
			_dur = maxf(_dur, 3.6)
			_tick_plans()
			return
		_cuts = [[0.0, "close", "Adi"]]
		if _dur > 2.6 and _listener != "":
			_cuts.append([_dur * 0.7, "close", _listener])
		_tick_plans()
		return
	_next_beat()


func _hug(a: SceneActor, b: SceneActor) -> void:
	var d := (a.global_position - b.global_position).normalized()
	a.go(b.global_position + d * 0.44)
	_moves = [[0.5, a.who, "hug"], [0.8, b.who, "hug"]]


func _finish() -> void:
	active = false
	_quiet()
	dialogue.cinema = false
	finished.emit(_choice)
	# the next step may be another scene, which carries on with this stage
	if not active:
		_strike()


## Take the set down and give the street back.
func _strike() -> void:
	_bars.visible = false
	_fill.light_energy = 0.0
	road_blocks.clear()
	var adi := stage.get_actor("Adi")
	if world and _staged:
		world.after_scene(adi.global_position if adi and not adi.borrowed else Vector3.INF, adi.rotation.y if adi and not adi.borrowed else 0.0)
	stage.clear()
	_restore_hidden()
	_staged = false
	_stage_at = Vector3.INF
	_black.color.a = 0.0
	if _prev_cam and is_instance_valid(_prev_cam):
		_prev_cam.current = true
	_prev_cam = null
	_shot = {}


## Leaving mid-scene (mission failed, scene reload).
func abort() -> void:
	if not active and not _staged:
		return
	active = false
	if dialogue:
		dialogue.cinema = false
		dialogue.hush()
	_strike()


func _fade(to: float, secs: float) -> void:
	var tw := create_tween()
	tw.tween_property(_black, "color:a", to, secs)
	await tw.finished


## Keep the real Adi and anybody the actors stand in for out of the picture.
func _take_world(where: Vector3) -> void:
	world.scene_focus = where
	if _seated():
		return
	_hide(world.player)
	if _big_ride() and _big_ride().global_position.distance_to(where) < 9.0:
		_hide(_big_ride())
	for g in world.giver_npcs:
		var h: Humanoid = world.giver_npcs[g]
		if h.visible and h.global_position.distance_to(where) < 40.0:
			_hide(h)
	if world.companion:
		_hide(world.companion.body)


## A car or tempo Adi has just pulled up in: too big to film round.
func _big_ride() -> Vehicle:
	var v: Vehicle = world.player.in_vehicle
	return v if v != null and not v.is_two_wheeler() else null


func _see_through() -> Array[RID]:
	var out: Array[RID] = [world.player.get_rid()]
	if _big_ride():
		out.append(_big_ride().get_rid())
	return out


func _hide(n: Node3D) -> void:
	if n.visible:
		n.visible = false
		_hidden.append(n)


func _restore_hidden() -> void:
	var rider: Node3D = null       # whoever is riding along does not also wait at their marker
	if world and world.companion:
		rider = world.giver_npcs.get(str(world.runner.mission.get("companion", "")))
	for n in _hidden:
		if is_instance_valid(n) and n != rider:
			n.visible = true
	_hidden.clear()


## Traffic on the street beside the scene waits a little way off both ends.
func _block_road() -> void:
	road_blocks.clear()
	var map := MapData.get_map()
	var r := map.nearest_road(stage.center, 16.0)
	if r.is_empty():
		return
	for s: float in [-17.0, 17.0]:
		road_blocks.append({"pos": r.pos + (r.dir as Vector3) * s, "vel": Vector3.ZERO, "radius": map.e_w[r.e] * 0.5})


## Two black bars, top and bottom.
class Letterbox:
	extends Control
	const PART := 0.11

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_d: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		var vs := get_viewport_rect().size
		var h := vs.y * PART
		draw_rect(Rect2(0, 0, vs.x, h), Color.BLACK)
		draw_rect(Rect2(0, vs.y - h, vs.x, h), Color.BLACK)
