class_name SceneBot
extends Node
## Plays only the scenes (talk and cutscene steps) of one mission, without the
## riding in between, for review films and checks:
##   godot --path . --write-movie /tmp/a.avi --fixed-fps 30 -- --new-game --scene=a1_debt:0-3
## or, much quicker, one contact sheet with a picture of every camera set-up:
##   godot --path . --audio-driver Dummy --fixed-fps 10 -- --new-game --scene=a1_debt:0-3 --sheet=/tmp/a.jpg
## Steps that are not scenes are jumped over: Adi is put where they would have
## taken him. Prints one line per camera set-up and quits at the end.

var world: Node
var mission_id := ""
var from := 0
var to := 999
var flags: Array = []
var _t := 0.0
var _started := false
var _last := -1
var _quiet := 0.0
var sheet := ""                 ## contact sheet to write instead of being filmed
var _pics: Array[Image] = []
var _shots := 0
var _shot_t := 0.0
var _busy := false
const PIC := Vector2i(480, 270)


static func parse(arg: String) -> SceneBot:
	var b := SceneBot.new()
	b.name = "SceneBot"
	var p := arg.split(":")
	b.mission_id = p[0]
	if p.size() > 1:
		var r := p[1].split("-")
		b.from = int(r[0])
		b.to = int(r[r.size() - 1])
	if p.size() > 2:
		b.flags = p[2].split(",")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sheet="):
			b.sheet = a.substr(8)
	return b


## Draw only the frames that go on the sheet: one shortly after every cut, and
## another when a shot runs on.
func _snap(delta: float) -> void:
	var c: CutscenePlayer = world.cutscene
	c.follow_voice = false
	RenderingServer.render_loop_enabled = _busy
	if _busy or not c.active:
		return
	if c.shot_count != _shots:
		_shots = c.shot_count
		_shot_t = 0.0
	var was := _shot_t
	_shot_t += delta
	for k: float in [0.8, 3.6, 6.4]:
		if was < k and _shot_t >= k:
			_busy = true
			RenderingServer.render_loop_enabled = true
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.resize(PIC.x, PIC.y, Image.INTERPOLATE_BILINEAR)
			_pics.append(im)
			_busy = false


func _save_sheet() -> void:
	var cols := 5
	var out := Image.create(PIC.x * cols, PIC.y * maxi(1, ceili(_pics.size() / float(cols))), false, Image.FORMAT_RGB8)
	for i in _pics.size():
		out.blit_rect(_pics[i], Rect2i(Vector2i.ZERO, PIC), Vector2i(i % cols, i / cols) * PIC)
	out.save_jpg(sheet, 0.85)


func _process(delta: float) -> void:
	if sheet != "":
		_snap(delta)
	_t += delta
	var r: MissionRunner = world.runner
	if not _started:
		if _t < 0.6:
			return
		_started = true
		for f in flags:
			world.state.flags[f] = true
		var m := MissionDefs.by_id(mission_id)
		world.hud.big_t = 0.0
		for k in world.giver_markers:
			world.giver_markers[k].visible = false
		_stand_at(_where(m, from))
		r.global_flags = world.state.flags
		r.mission = m
		r.flags.clear()
		r.reps.clear()
		r.state = MissionRunner.State.RUNNING
		r.step_index = from - 1
		r.call("_next")
		return
	if not r.is_running() or r.step_index > to:
		_end()
		return
	var s := r.step()
	if s.type not in ["talk", "cutscene"]:
		if s.has("pos"):
			_stand_at(s.pos)
		elif s.has("path"):
			_stand_at(s.path[mini(6, s.path.size() - 1)])
		if world.chase:
			world.chase.queue_free()
			world.chase = null
		world.heat.clear()
		world.rhythm.visible = false
		world.extras.rhythm_closed()
		world.reel.visible = false
		# arrive the way the mission has him travel, so ride-along talks are seated
		var need := str(s.get("need", "any"))
		if need == "vehicle" and world.player.in_vehicle == null:
			var v: Vehicle = world._vehicle_of(str(s.get("vehicle", "scooter")))
			if v:
				v.freeze = false
				v.place(world.player.global_position + Vector3(0, 0.2, 0), Vector3.FORWARD)
				world.player.enter(v)
			if r.mission.has("companion"):
				world._ensure_companion()
		elif need == "foot" and world.player.in_vehicle:
			world.player.exit_vehicle()
		r.call("_next")
		return
	var d: DialogueBox = world.dialogue
	if not d.is_open():
		_quiet = 0.0
		return
	var audio := get_node_or_null("/root/Audio")
	if d.showing_choices:
		_quiet += delta
		if _quiet > 1.6:
			_quiet = 0.0
			# a bluff goes back to the start on a wrong answer: give the best one
			var ch: Array = r.step().get("choices", [])
			var pick := 0
			for i in ch.size():
				if float(ch[i].get("sus", 0.0)) < float(ch[pick].get("sus", 0.0)):
					pick = i
			d.advance(pick)
		return
	if world.cutscene.get("auto_lines"):
		return                      # the director turns the lines itself
	if d.index != _last:
		_last = d.index
		_quiet = 0.0
	_quiet += delta
	if d._reveal >= 1.0 and _quiet > 1.0 and not (audio and audio.is_speaking()):
		_quiet = 0.0
		d.advance()


## Where Adi is when step k starts: the last place the mission sent him.
func _where(m: Dictionary, k: int) -> Vector3:
	var p: Vector3 = m.start + Vector3(0.0, 0.0, 1.2)
	for i in mini(k, m.steps.size()):
		if m.steps[i].has("pos"):
			p = m.steps[i].pos
	return p


func _stand_at(p: Vector3) -> void:
	BlockStreamer.update_focus(p)
	BlockStreamer.flush()
	world._teleport(p + Vector3(0, 0.2, 0))


func _end() -> void:
	set_process(false)
	await get_tree().create_timer(1.0).timeout
	if sheet != "":
		_save_sheet()
	print("SCENE DONE ", mission_id)
	get_tree().quit()
