extends GutTest
## The story's scenes: stage directions match the script, everyone who speaks
## has a body, and the director stages, films and cleans up after itself.

const SHOTS := ["wide", "master", "two", "high", "ots", "medium", "close", "tight", "low", "three", "full", "hands", "profile", "back", "up"]
const KEYS := ["at", "cast", "marks", "act", "acts", "pose", "hold", "shot", "to", "look", "enter", "go", "exit", "run", "before", "after",
	"sfx", "park", "mount", "drive"]


func _lines_of(id: String) -> Array:
	var out := []
	for s in MissionDefs.by_id(id).get("steps", []):
		out.append_array(s.get("lines", []))
		for sh in s.get("shots", []):
			out.append_array(sh.get("lines", []))
	return out


func _speakers() -> Dictionary:
	var out := {"Adi": true}
	for m in MissionDefs.all():
		for l in _lines_of(m.id):
			out[l[0]] = true
	return out


func _check_moves(what: Variant, where: String) -> void:
	for m in ([[0.0, what]] if what is String else what):
		assert_true(Acting.MOVES.has(m[1]), "%s: a move called '%s'" % [where, m[1]])


func test_every_direction_belongs_to_a_line():
	for id in SceneBook.all():
		var lines := _lines_of(id)
		assert_gt(lines.size(), 0, "a mission called %s" % id)
		for k: String in SceneBook.all()[id]:
			assert_true(lines.any(func(l): return String(l[1]).begins_with(k)), "%s has a line starting '%s'" % [id, k])


func test_directions_only_say_things_the_director_knows():
	var people := _speakers()
	var props := SceneProps.names()
	for id in SceneBook.all():
		for k: String in SceneBook.all()[id]:
			var n: Dictionary = SceneBook.all()[id][k]
			var where := "%s '%s'" % [id, k]
			for key in n:
				assert_true(KEYS.has(key), "%s: the key '%s'" % [where, key])
			if n.has("act"):
				_check_moves(n.act, where)
			for w in n.get("acts", {}):
				_check_moves(n.acts[w], where)
			for w in n.get("pose", {}):
				assert_true(Acting.POSES.has(n.pose[w]), "%s: pose '%s'" % [where, n.pose[w]])
			for w in n.get("hold", {}):
				assert_true(n.hold[w] == "" or props.has(n.hold[w]), "%s: prop '%s'" % [where, n.hold[w]])
			for c in ([[0.0, n.shot]] if n.get("shot") is String else n.get("shot", [])):
				var p := String(c[1]).split(" ", true, 1)
				assert_true(SHOTS.has(p[0]), "%s: shot '%s'" % [where, p[0]])
				assert_true(p.size() < 2 or people.has(p[1]), "%s: shot of '%s'" % [where, p[-1]])
			for key in ["marks", "acts", "pose", "hold", "look", "enter", "go", "exit", "mount"]:
				for w in n.get(key, {}):
					assert_true(people.has(w), "%s: %s of '%s'" % [where, key, w])
			for w in n.get("cast", []):
				assert_true(people.has(w), "%s: cast '%s'" % [where, w])
			for v in n.get("park", {}):
				assert_not_null(VehicleMeshes.get_mesh(n.park[v][0]), "%s: vehicle '%s'" % [where, n.park[v][0]])
			if n.has("sfx"):
				assert_true(ResourceLoader.exists("res://art/audio/sfx/%s.ogg" % n.sfx), "%s: sound '%s'" % [where, n.sfx])
			if n.has("at"):
				assert_true(MapData.get_map().is_land_at(MissionDefs.at(n.at[0], n.at[1], n.at[2])), "%s: on land" % where)


func test_everyone_who_speaks_has_a_look_of_their_own():
	var seen := {}
	for who in _speakers():
		if who in SceneCast.MACHINES or who in ["Adi", "Builder's boy"]:   # the same boy as Builder's son
			continue
		var o := SceneCast.outfit(who)
		assert_false(o.is_empty(), "%s is dressed" % who)
		var look := str(o)
		assert_false(seen.has(look), "%s looks different from %s" % [who, seen.get(look, "")])
		seen[look] = who


func _director() -> CutscenePlayer:
	var c := CutscenePlayer.new()
	add_child_autofree(c)
	return c


func test_a_talk_puts_both_people_on_stage_face_to_face():
	var c := _director()
	var box := DialogueBox.new()
	add_child_autofree(box)
	var ends := []
	c.finished.connect(func(ch): ends.append(ch))
	c.play({"type": "talk", "speaker": "Aai", "lines": [["Aai", "One."], ["Adi", "Two."]]}, box, "")
	await wait_physics_frames(3)
	var adi := c.stage.get_actor("Adi")
	var aai := c.stage.get_actor("Aai")
	assert_not_null(adi)
	assert_not_null(aai)
	var d := (aai.global_position - adi.global_position).normalized()
	assert_gt(d.dot(adi.forward()), 0.9, "Adi faces her")
	assert_lt(d.dot(aai.forward()), -0.9, "and she faces him")
	assert_gt(c.shot_log.size(), 0, "a camera is on them")
	c.skip()
	await wait_physics_frames(3)
	assert_eq(ends, [-1], "a skipped talk still finishes, once")
	assert_eq(c.stage.present().size(), 0, "and the set is struck")


func test_a_hand_gesture_moves_the_hand_and_then_lets_go():
	var h := SceneCast.create("Raju")
	add_child_autofree(h)
	await wait_physics_frames(3)
	# modifiers only show in the pose while the skeleton is being updated
	var at := {"y": 0.0}
	h.skeleton.skeleton_updated.connect(func(): at.y = h.skeleton.get_bone_global_pose(h.skeleton.find_bone("L_Hand")).origin.y)
	await wait_physics_frames(3)
	var rest: float = at.y
	h.acting().act("wave")
	await wait_seconds(0.5)
	assert_gt(at.y, rest + 0.4, "the right hand goes up")
	await wait_seconds(2.0)
	assert_almost_eq(at.y, rest, 0.08, "and comes down")


func test_the_camera_knows_about_leaves_and_cloth():
	var root := Node3D.new()
	add_child_autofree(root)
	var hedge := MeshInstance3D.new()
	hedge.mesh = QuadMesh.new()          # a card of leaves with no collision
	(hedge.mesh as QuadMesh).size = Vector2(2, 2)
	hedge.position = Vector3(500, 1, 500)
	root.add_child(hedge)
	var far := hedge.duplicate()
	far.position.x += 60.0
	root.add_child(far)
	var stage := SceneStage.new()
	add_child_autofree(stage)
	stage.look_round(Vector3(500, 0, 503), [root] as Array[Node])
	await wait_physics_frames(2)
	assert_eq(stage._sight.triangles, 2, "only what is near")
	var q := PhysicsRayQueryParameters3D.create(Vector3(500, 1.5, 503), Vector3(500, 1.5, 497), SceneStage.SOLID)
	assert_false(stage.get_world_3d().direct_space_state.intersect_ray(q).is_empty(), "leaves are in the way")
	assert_true(stage.cramped(Vector3(500, 1.5, 500.1)))
	assert_false(stage.cramped(Vector3(500, 1.5, 503)))


func test_marks_stand_outside_garden_walls():
	var map := MapData.get_map()
	for m in MissionDefs.all():
		var p: Vector3 = m.start
		assert_lt(map.out_of_yard(p).distance_to(p), 1.15, "%s starts on the street side" % m.id)


func test_garden_walls_and_awnings_have_bodies():
	var bd := BlockGenerator.Building.new()
	bd.xf = Transform3D.IDENTITY
	bd.width = 16.0
	bd.depth = 10.0
	bd.floors = 4
	bd.style = "tower"
	bd.yard = 5.0
	var rng := RandomNumberGenerator.new()
	var none := MeshBuilder.new()
	var f := Facade.make(bd, Areas.at(1700, 1900), rng, none, none, none, none, none, [])
	f.compound(1.6)
	f.awning(0.0, 2.6, 3.0, 1.5)
	assert_eq(bd.walls.size(), 2, "either side of the gate")
	assert_eq(bd.shades.size(), 1)
	assert_true(Facades.solids(bd).has(bd.walls[0]), "the wall stops people")
	var rig := ShoulderCamera.new()
	add_child_autofree(rig)
	assert_true(rig.arm.collision_mask & CityCell.SHADE_LAYER != 0, "and the camera stays out of awnings")


func test_nobody_stands_inside_somebody_else():
	var stage := SceneStage.new()
	add_child_autofree(stage)
	stage.bring("Captain", Vector2(0.6, 0.0))
	stage.bring("Pandu-kaka", Vector2(0.6, 0.0))
	assert_gt((stage._taken["Captain"] as Vector2).distance_to(stage._taken["Pandu-kaka"]), 0.44, "the second one stands aside")
	stage.drop("Pandu-kaka")
	assert_null(stage.get_actor("Pandu-kaka"))
	stage.put("Captain", Vector2(-0.6, 0.0))
	assert_false(stage.get_actor("Captain").walking(), "over a cut nobody walks")
	stage.clear()
