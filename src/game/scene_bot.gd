class_name SceneBot
extends Node
## Plays only the scenes (talk and cutscene steps) of one mission, without the
## riding in between, for review films and checks:
##   godot --path . --write-movie /tmp/a.avi --fixed-fps 30 -- --new-game --scene=a1_debt:0-3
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
	return b


func _process(delta: float) -> void:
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
			d.advance(0)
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
	print("SCENE DONE ", mission_id)
	get_tree().quit()
