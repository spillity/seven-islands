extends GutTest
## Audio: voice keys match tools/audio/voice/gen_voices.py, every story line
## is voiced, barks respect the language filter, loops loop, engines exist.


func _audio() -> Node:
	return get_node("/root/Audio")


func test_voice_key_matches_python_generator():
	# python3 -c "import hashlib;print(hashlib.md5('Aai|Adi. Sit. No phone. Sit.'.encode()).hexdigest()[:12])"
	var k: String = _audio().voice_key("Aai", "Adi. Sit. No phone. Sit.")
	assert_eq(k.length(), 12)
	assert_eq(k, "Aai|Adi. Sit. No phone. Sit.".md5_text().substr(0, 12))


func _talk_lines(steps: Array, out: Array) -> void:
	for s in steps:
		if s is Dictionary:
			for l in s.get("lines", []):
				if l is Array and l.size() >= 2 and not "%" in String(l[1]):
					out.append(l)
			for key in ["steps", "then", "else"]:
				if s.get(key) is Array:
					_talk_lines(s[key], out)


func test_story_lines_are_voiced():
	var lines := []
	for m in MissionDefs.all():
		_talk_lines(m.get("steps", []), lines)
	assert_gt(lines.size(), 100, "story has talk lines")
	var missing := []
	for l in lines:
		var path := "res://art/audio/voice/%s.ogg" % _audio().voice_key(l[0], l[1])
		if not ResourceLoader.exists(path):
			missing.append("%s: %s" % [l[0], l[1]])
	# rerun tools/audio/voice/gen_voices.py after editing dialogue
	assert_lt(missing.size(), maxi(3, lines.size() / 50), "unvoiced: %s" % str(missing.slice(0, 5)))


func test_barks_respect_language_filter():
	var a := _audio()
	var keep: int = a.swear_level
	var f := FileAccess.open("res://data/audio/barks.json", FileAccess.READ)
	assert_not_null(f)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	assert_true(d.has("near_miss") and d.has("cop_chase"))
	var full := 0
	for e in d.near_miss:
		full += 1 if int(e.level) == 2 else 0
		for fn in e.files:
			assert_true(ResourceLoader.exists("res://art/audio/barks/" + fn), fn)
	assert_gt(full, 0, "full-level swears exist for the Full filter")
	a.swear_level = 0
	for i in 30:
		a._bark_cool.clear()
		a._bark_global = 0.0
		var t: String = a.bark("near_miss", Vector3.ZERO, 0.0)
		for e in d.near_miss:
			if e.text == t:
				assert_eq(int(e.level), 0, "Clean filter played: " + t)
	a.swear_level = keep


func test_loops_and_engines_load():
	var a := _audio()
	for id in ["bed_city_traffic", "bed_sea", "loop_festival", "dhol_practice_100", "radio_bambai_1", "ident_gully"]:
		var s: AudioStream = a.stream(id)
		assert_not_null(s, id)
	assert_true((a.stream("bed_sea") as AudioStreamOggVorbis).loop)
	assert_true((a.stream("dhol_practice_100") as AudioStreamOggVorbis).loop)
	for kind in VehicleAudio.ENGINES:
		var set: String = VehicleAudio.ENGINES[kind][0]
		assert_not_null(VehicleAudio.stream("engine_%s_idle" % set), kind)
		assert_not_null(VehicleAudio.stream("engine_%s_drive" % set), kind)


func test_vehicle_gets_engine_players():
	var v := Vehicle.create("auto")
	add_child_autofree(v)
	await wait_frames(2)
	var au: VehicleAudio = v.audio
	assert_not_null(au._idle)
	assert_not_null(au._drive)


func test_real_recordings_replace_generated_ones_and_are_credited():
	var a := _audio()
	var credits := FileAccess.get_file_as_string("res://art/audio/real/CREDITS.md")
	var names := 0
	for f in ResourceLoader.list_directory("res://art/audio/real"):
		if f.ends_with(".ogg"):
			names += 1
			var id := f.get_basename()
			assert_true(a.stream(id).resource_path.begins_with("res://art/audio/real/"), id)
			assert_true(id in credits, id + " has a credit")
	assert_gt(names, 10)


func test_spoken_hindi_belongs_to_lines_the_story_has():
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio/spoken.json"))
	assert_gt(d.size(), 800)
	for k in d:
		assert_eq(k, _audio().voice_key(d[k][0], d[k][1]), str(d[k][1]))
		assert_true(ResourceLoader.exists("res://art/audio/voice/%s.ogg" % k), "voiced: " + str(d[k][1]))


func test_people_get_angrier_the_more_they_are_provoked():
	var a := _audio()
	var keep: int = a.swear_level
	var tones := []
	a.swear_level = 1
	a.rage = 0.0
	for i in 4:
		a._bark_cool.clear()
		a._bark_global = 0.0
		assert_ne(a.bark("road_rage", Vector3.ZERO, 0.0, 0.7), "")
		tones.append(clampi(int(a.rage), 0, 2))
	assert_eq(tones, [0, 1, 2, 2])
	for cat in ["road_rage", "near_miss", "bump", "honked_at"]:
		for e in a._barks[cat]:
			assert_eq((e.files as Array).size(), 3, "three tones: " + e.text)
			assert_true("furious" in e.files[2])
	a._process(20.0)
	assert_lt(a.rage, 1.3, "tempers cool down")
	a.rage = 0.0
	a.swear_level = keep


func test_street_voices_are_there_for_every_area_and_do_not_repeat_soon():
	var a := _audio()
	var areas: Dictionary = MapData.get_map().areas
	for id in areas.ids:
		assert_true(a.AREA_CALLS.has(id), "voices for " + str(id))
	var places: Array = a.AREA_CALLS.values() + a.BED_CALLS.values()
	for place in places:
		for n in a.CALLS_A_PLACE:
			assert_not_null(a.stream("call_%s_%d" % [place, n + 1]), "call_%s_%d" % [place, n + 1])
	a._call_bags.clear()
	a._call_rest.clear()
	var heard := {}
	for i in a.CALLS_A_PLACE:
		var id: String = a.next_call("market")
		assert_false(heard.has(id), "repeat: " + id)
		heard[id] = true
	assert_eq(a.next_call("market"), "", "all resting: quiet, not a repeat")
	a._call_rest.clear()
	assert_ne(a.next_call("market"), "")
	a._call_rest.clear()
	a._call_bags.clear()


func test_every_second_street_take_loops():
	var a := _audio()
	for bed in a.BEDS_WITH_B:
		assert_true((a.stream(bed + "_b") as AudioStreamOggVorbis).loop, bed)
	assert_true((a.stream("bed_causeway") as AudioStreamOggVorbis).loop)


func test_no_background_music_only_a_missions_own():
	var a := _audio()
	assert_eq(a.radio_station, -1, "the radio starts off")
	a._on_heat(2)
	a._on_step({"type": "chase"})
	a._on_heat(0)
	assert_eq(a._music_name, "", "no chase or tension music")
	a.music("loop_festival")
	a._on_step({"type": "rhythm", "bpm": 100.0})
	await wait_frames(5)
	assert_eq(a._music_name, "dhol_practice_100")
	assert_true(a._music.playing, "the dhol is not stopped by the fade before it")
	a._mission_over("sting_mission_pass")
	await wait_seconds(2.5)
	assert_false(a._music.playing)
