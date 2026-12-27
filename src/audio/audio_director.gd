extends Node
## Autoload "Audio": every non-vehicle sound in the game. Buses (Music,
## Radio, Dialogue, SFX, Ambience, UI), voiced dialogue (VoiceBank keys),
## NPC barks with the language filter, music and stings that follow the
## mission state, ambience beds that crossfade by place, random city one-shots
## (crows, koels, far horns, dogs, temple bells, trains), the car radio, and
## Adi's footsteps. Inert until a GameWorld calls attach_game(), so the
## bench scenes and tests stay silent.
##
## Sounds: art/audio/{sfx,amb,music,voice,barks}, made by tools/audio/;
## real recordings in art/audio/{real,human} replace them by name.

signal subtitle(who: String, text: String)

const BUSES := {"Music": -6.0, "Radio": -4.0, "Dialogue": 0.0, "SFX": -2.0, "Ambience": -4.0, "UI": -6.0}
## Takes by real people (tools/audio/booth); they replace the generated voice.
const HUMAN := "res://art/audio/human"
const SETTINGS := "user://audio.cfg"
## 0 Clean, 1 Mild (साला, अबे), 2 Full street swearing. Default Mild.
const SWEAR_NAMES := ["Clean", "Mild", "Full"]
const STATIONS := [
	{"id": "bambai", "name": "Bambai Beat 98.3", "tracks": ["radio_bambai_1", "radio_bambai_2", "radio_bambai_3"]},
	{"id": "gully", "name": "Gully Signal 91.1", "tracks": ["radio_gully_1", "radio_gully_2", "radio_gully_3"]},
	{"id": "koli", "name": "Koliwada FM 104", "tracks": ["radio_koli_1", "radio_koli_2", "radio_koli_3"]},
]
const RADIO_KINDS := ["taxi", "hatch", "auto", "tempo", "police_jeep", "car", "suv", "bus"]
const LOOPING := ["title_theme", "loop_chase", "loop_tension", "loop_explore_day", "loop_explore_night",
	"loop_festival", "dhol_practice_100"]
## Places whose bed wins near them: [place id, bed, radius m]
const ZONES := [["adi_chawl", "bed_chawl", 70.0], ["tanvi", "bed_chawl", 50.0],
	["zipzap_hub", "bed_market_crowd", 90.0], ["kalbadevi", "bed_market_crowd", 90.0],
	["market_hall", "bed_market_crowd", 90.0], ["colaba_causeway", "bed_causeway", 80.0],
	["the_terminus", "bed_station", 110.0], ["grant_road", "bed_station", 60.0]]
## Real people heard around Adi (art/audio/real/call_<place>_<n>), five to a
## place. Stations, markets, the causeway and the sea go by the street bed;
## elsewhere by the area (areas.json).
const CALLS_A_PLACE := 5
const CALL_REST := 120.0         ## seconds before the same voice may be heard again
const BED_CALLS := {"bed_station": "station", "bed_market_crowd": "market",
	"bed_causeway": "causeway", "bed_sea": "seafront"}
const AREA_CALLS := {"girgaon": "lanes", "marine_drive": "seafront", "kalbadevi": "market",
	"bhendi_bazaar": "bazaar", "fort": "taxi", "ballard": "taxi", "churchgate": "station",
	"nariman_point": "seafront", "colaba": "causeway", "causeway": "causeway", "cuffe_parade": "seafront",
	"malabar_hill": "lanes", "breach_candy": "seafront", "tardeo": "taxi", "byculla": "bazaar",
	"mahalaxmi": "taxi", "lower_parel": "taxi", "worli_edge": "seafront", "worli_seaface": "seafront",
	"worli_blocks": "lanes", "worli_village": "lanes", "prabhadevi": "lanes", "dadar": "bazaar"}
## Street beds with a second take; it changes while Adi stays put.
const BEDS_WITH_B := ["bed_city_traffic", "bed_market_crowd", "bed_station", "bed_chawl", "bed_sea"]
const BED_TAKE_SECONDS := 110.0
const ONE_SHOTS := {
	"city": ["crow_1", "crow_2", "crow_3", "crow_4", "horn_distant_1", "horn_distant_2", "horn_distant_3",
		"horn_distant_4", "auto_pass", "pigeon_coo_1", "dog_bark_1", "koel_1", "temple_bell_1"],
	"bed_sea": ["wave_crash_1", "wave_crash_2", "crow_2", "horn_distant_1"],
	"bed_chawl": ["pressure_cooker_whistle", "crow_1", "pigeon_coo_2", "dog_bark_2", "temple_bell_2"],
	"bed_market_crowd": ["horn_distant_4", "auto_pass", "crow_3", "kettle_whistle_tapri", "pigeon_coo_1"],
	"bed_causeway": ["horn_distant_2", "auto_pass", "crow_1", "kettle_whistle_tapri"],
	"bed_station": ["train_horn", "train_brake_squeal", "train_pass", "crow_4"],
}

var swear_level := 1
var radio_station := -1          ## -1 off
var enabled := false             ## a game world is attached

var world: Node = null
var _streams := {}
var _music: AudioStreamPlayer
var _music_name := ""
var _sting: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _radio: AudioStreamPlayer
var _radio_track := 0
var _beds: Array[AudioStreamPlayer] = []    ## A/B crossfade
var _bed_name := ""
var _bed_slot := 0
var _bed_take := ""              ## the file playing for _bed_name
var _bed_age := 0.0
var _call_t := 6.0
var _call_bags := {}             ## place -> numbers not yet heard this round
var _call_rest := {}             ## call id -> seconds left before it may play again
var _rain: AudioStreamPlayer
var _ui: Array[AudioStreamPlayer] = []
var _pool: Array[AudioStreamPlayer3D] = []
var _pool_i := 0
var _barks := {}
var _human_barks := {}           ## "<category>_<line>" -> paths of real takes
var _bark_cool := {}             ## category -> seconds left
var _bark_global := 0.0
## How fed up the street is with Adi: 0 calm, 1 angry, 2 furious. Each
## provocation raises it, and it cools down by itself.
var rage := 0.0
const RAGE_MAX := 2.6
const RAGE_COOLS := 0.07         ## per second
var _zone_pos := []              ## [Vector3, bed, radius]
var _zone_t := 0.0
var _shot_t := 4.0
var _air_t := 0.0
var _step_t := 0.0
var _step_i := 0
var _scan_t := 0.0
var _duck := 0.0                 ## 0..1, dialogue ducking
var _last_month := -1
var _last_heat := 0
var _music_want := ""
var _in_radio_vehicle: Vehicle = null
var _rng := RandomNumberGenerator.new()
var _buttons: AudioButtons = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_make_buses()
	_load_settings()
	_music = _player("Music")
	_sting = _player("Music")
	_voice = _player("Dialogue")
	_radio = _player("Radio")
	_radio.finished.connect(_radio_next)
	_rain = _player("Ambience")
	for i in 2:
		_beds.append(_player("Ambience"))
	for i in 4:
		_ui.append(_player("UI"))
	for i in 12:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 6.0
		p.max_distance = 90.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 0.8
		add_child(p)
		_pool.append(p)
	_load_barks()
	if OS.has_feature("web"):
		var late := preload("res://src/audio/late_sounds.gd").new()
		late.audio = self
		add_child(late)


## The browser's late sounds are here: forget what was found missing, and ask
## again for whatever should be playing.
func sounds_arrived() -> void:
	for id in _streams.keys():
		_streams.erase(id)      # a field recording may now beat a made sound
	_bed_name = ""
	_call_bags.clear()
	_call_rest.clear()
	var playing := _music_name
	if playing != "" and not _music.playing:
		_music_name = ""
		music(playing)


func _make_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, b)
		AudioServer.set_bus_send(i, "Master")
		AudioServer.set_bus_volume_db(i, BUSES[b])
	# the car interior muffles the city a little
	var amb := AudioServer.get_bus_index("Ambience")
	if AudioServer.get_bus_effect_count(amb) == 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(amb, lp)


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS) == OK:
		swear_level = clampi(int(c.get_value("audio", "swear_level", 1)), 0, 2)
		for b in BUSES:
			var i := AudioServer.get_bus_index(b)
			AudioServer.set_bus_volume_db(i, float(c.get_value("audio", b, BUSES[b])))


func set_swear_level(level: int) -> void:
	swear_level = clampi(level, 0, 2)
	var c := ConfigFile.new()
	c.load(SETTINGS)
	c.set_value("audio", "swear_level", swear_level)
	c.save(SETTINGS)


func cycle_swear_level() -> String:
	set_swear_level((swear_level + 1) % 3)
	return SWEAR_NAMES[swear_level]


## A sound by name from real/ (field recordings, which win), sfx/, amb/, music/. Cached; null if missing.
func stream(id: String) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	var s: AudioStream = null
	for dir in ["real", "sfx", "amb", "music"]:
		var path := "res://art/audio/%s/%s.ogg" % [dir, id]
		if ResourceLoader.exists(path):
			s = load(path)
			break
	if s is AudioStreamOggVorbis:
		var ogg := s as AudioStreamOggVorbis
		if id.begins_with("bed_") or id.begins_with("engine_") or id in LOOPING \
				or id in ["tyre_skid", "crash_metal_scrape", "train_clatter_loop"]:
			ogg.loop = true
			if id == "dhol_practice_100":
				ogg.loop_offset = 2.0
	_streams[id] = s
	return s


# --- one-shots -------------------------------------------------------------

func ui(id: String) -> void:
	var s := stream("ui_" + id) if not id.begins_with("ui_") else stream(id)
	if s == null:
		s = stream(id)
	if s == null:
		return
	for p in _ui:
		if not p.playing:
			p.stream = s
			p.play()
			return
	_ui[0].stream = s
	_ui[0].play()


## A one-shot. With a position it plays in 3D from the 12-voice pool.
func sfx(id: String, pos = null, volume_db := 0.0, pitch_jitter := 0.06) -> void:
	var s := stream(id)
	if s == null:
		return
	if pos == null:
		ui(id)
		return
	play_at(s, pos, volume_db, pitch_jitter)


func play_at(s: AudioStream, pos: Vector3, volume_db := 0.0, pitch_jitter := 0.06, bus := "SFX") -> AudioStreamPlayer3D:
	if s == null or not is_inside_tree():
		return null
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stop()
	p.stream = s
	p.bus = bus
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	p.global_position = pos
	p.play()
	return p


# --- dialogue voice ----------------------------------------------------------

static func voice_key(who: String, text: String) -> String:
	return ("%s|%s" % [who, text]).md5_text().substr(0, 12)


## Voices a dialogue line if it was generated (tools/audio/voice/gen_voices.py).
## Returns false when there is no recording (format-coded lines, new lines).
func say(who: String, text: String) -> bool:
	subtitle.emit(who, text)
	var path := "%s/%s.ogg" % [HUMAN, voice_key(who, text)]
	if not ResourceLoader.exists(path):
		path = "res://art/audio/voice/%s.ogg" % voice_key(who, text)
	if not ResourceLoader.exists(path):
		_voice.stop()
		return false
	_voice.stream = load(path)
	_voice.play()
	return true


func stop_voice() -> void:
	if _voice:
		_voice.stop()


## Seconds the line now playing lasts.
func voice_length() -> float:
	return _voice.stream.get_length() if _voice and _voice.stream else 0.0


func is_speaking() -> bool:
	return _voice != null and _voice.playing


# --- barks -----------------------------------------------------------------

func _load_barks() -> void:
	var f := FileAccess.open("res://data/audio/barks.json", FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		_barks = d
	_find_human_barks()


## bark_<category>_<line>_<speaker>.ogg in HUMAN, by "<category>_<line>".
func _find_human_barks() -> void:
	_human_barks.clear()
	for f in ResourceLoader.list_directory(HUMAN):
		if f.begins_with("bark_") and f.ends_with(".ogg"):
			var line := f.trim_prefix("bark_").get_basename().rsplit("_", true, 1)[0]
			if not _human_barks.has(line):
				_human_barks[line] = []
			_human_barks[line].append(HUMAN + "/" + f)


## A street reaction from data/audio/barks.json at pos, respecting the
## language filter and per-category cooldowns. Returns the line's text ("" if
## nothing played) so callers can show it as a subtitle. A line with tones is
## said annoyed, angry or furious, by how far `provoke` has pushed `rage`.
func bark(category: String, pos: Vector3, cooldown := 3.0, provoke := 0.0) -> String:
	if not _barks.has(category) or _bark_global > 0.0 or _bark_cool.get(category, 0.0) > 0.0:
		return ""
	rage = minf(rage + provoke, RAGE_MAX)
	var pool: Array = []
	for e in _barks[category]:
		if int(e.level) <= swear_level:
			pool.append(e)
	if pool.is_empty():
		return ""
	var tone := clampi(int(rage), 0, 2)
	if _barks[category][0].has("tones") and _rng.randf() < 0.75:
		# the angrier, the stronger the language, up to what the filter allows
		var fits := pool.filter(func(x: Dictionary) -> bool: return int(x.level) == mini(tone, swear_level))
		if not fits.is_empty():
			pool = fits
	var e: Dictionary = pool[_rng.randi() % pool.size()]
	var files: Array = e.files
	var fn: String = files[tone] if e.has("tones") else files[_rng.randi() % files.size()]
	var path := "res://art/audio/barks/" + fn
	var human: Array = _human_barks.get("%s_%02d" % [category, _barks[category].find(e)], [])
	if not human.is_empty():
		path = human[_rng.randi() % human.size()]
	if not ResourceLoader.exists(path):
		return ""
	play_at(load(path), pos, 2.0 + (tone * 1.5 if e.has("tones") else 0.0), 0.03, "Dialogue")
	_bark_cool[category] = cooldown
	_bark_global = 1.2
	return e.text


# --- music -------------------------------------------------------------------

func music(id: String, fade := 1.5) -> void:
	if id == _music_name:
		return
	_music_name = id
	var tw := create_tween()
	if _music.playing:
		tw.tween_property(_music, "volume_db", -40.0, fade)
	tw.tween_callback(func() -> void:
		if id == "":
			_music.stop()
			return
		_music.stream = stream(id)
		_music.volume_db = -40.0
		_music.pitch_scale = 1.0
		_music.play()
	)
	if id != "":
		tw.tween_property(_music, "volume_db", 0.0, fade)


func sting(id: String) -> void:
	var s := stream(id)
	if s == null:
		return
	_sting.stream = s
	_sting.volume_db = 0.0
	_sting.play()


# --- radio -----------------------------------------------------------------

func radio_name() -> String:
	return "Radio off" if radio_station < 0 else STATIONS[radio_station].name


func cycle_radio() -> String:
	radio_station += 1
	if radio_station >= STATIONS.size():
		radio_station = -1
	_radio_start()
	return radio_name()


func _radio_start() -> void:
	if radio_station < 0 or _in_radio_vehicle == null:
		_radio.stop()
		return
	_radio_track = _rng.randi() % 3
	_radio.stream = stream("ident_" + STATIONS[radio_station].id)
	_radio.play()


func _radio_next() -> void:
	if radio_station < 0 or _in_radio_vehicle == null:
		return
	var st: Dictionary = STATIONS[radio_station]
	var was_ident := _radio.stream == stream("ident_" + st.id)
	if not was_ident and _rng.randf() < 0.5:
		_radio.stream = stream("ident_" + st.id)
	else:
		_radio_track = (_radio_track + 1) % st.tracks.size()
		_radio.stream = stream(st.tracks[_radio_track])
	_radio.play()


# --- game hookup -----------------------------------------------------------

## Called once by GameWorld._ready. Connects to the mission runner, heat and
## rhythm overlay; everything else is polled in _process.
func attach_game(w: Node) -> void:
	world = w
	enabled = true
	_zone_pos.clear()
	for z in ZONES:
		_zone_pos.append([Places.pos(z[0]), z[1], z[2]])
	if w.get("runner"):
		w.runner.completed.connect(func(_m: Dictionary) -> void: sting("sting_mission_pass"))
		w.runner.failed.connect(func(_m: Dictionary, _r: String) -> void: sting("sting_mission_fail"))
		w.runner.step_started.connect(_on_step)
		w.runner.objective.connect(func(_t: String, _p: Vector3, has_pos: bool) -> void:
			if has_pos:
				ui("objective_ping"))
		w.runner.pay_requested.connect(func(_a: int) -> void: ui("cash_register"))
	if w.get("heat"):
		w.heat.changed.connect(_on_heat)
		w.heat.mode_changed.connect(_on_heat_mode)
	var crowd = w.get("crowd")
	if crowd and crowd.has_signal("startled"):
		crowd.startled.connect(func(p: Vector3) -> void: bark("near_miss", p + Vector3(0, 1.6, 0), 2.5, 0.6))
		crowd.bumped.connect(func(p: Vector3) -> void:
			sfx("punch_%d" % (_rng.randi() % 3 + 1), p + Vector3(0, 1.0, 0), -4.0)
			bark("hit", p + Vector3(0, 1.4, 0), 2.0))
		crowd.jostled.connect(func(p: Vector3) -> void: bark("bump", p + Vector3(0, 1.6, 0), 2.0, 0.6))
		crowd.greeted.connect(func(p: Vector3) -> void: bark("greet", p + Vector3(0, 1.6, 0), 12.0))
	var people = w.get("npcs")
	if people and people.has_signal("jostled"):
		people.jostled.connect(func(p: Vector3) -> void: bark("bump", p + Vector3(0, 1.6, 0), 2.0, 0.6))
	if w.get("state"):
		_last_month = int(w.state.month())
	w.tree_exiting.connect(detach_game)
	var cfg = w.get("cfg")
	if cfg and cfg.has_method("is_touch") and cfg.is_touch():
		var layer := CanvasLayer.new()
		layer.layer = 5
		w.add_child(layer)
		_buttons = AudioButtons.new()
		_buttons.audio = self
		layer.add_child(_buttons)
	music("title_theme", 0.5)
	_music_want = "title_theme"
	get_tree().create_timer(75.0).timeout.connect(func() -> void:
		if _music_name == "title_theme":
			music("", 4.0))


func detach_game() -> void:
	enabled = false
	_buttons = null
	world = null
	_in_radio_vehicle = null
	for p in [_music, _voice, _radio, _rain, _sting]:
		p.stop()
	for b in _beds:
		b.stop()
	_bed_name = ""
	_music_name = ""


func _on_step(s: Dictionary) -> void:
	var t: String = s.get("type", "")
	if world and int(world.runner.step_index) == 0:
		sting("sting_mission_start")
	match t:
		"chase", "run", "escape", "haul", "serve":
			music("loop_chase", 0.6)
		"rhythm":
			music("", 0.3)
			_music_name = ""
			_music.stream = stream("dhol_practice_100")
			_music.volume_db = 0.0
			_music.pitch_scale = float(s.get("bpm", 100.0)) / 100.0
			_music.play()
			_music_name = "dhol_practice_100"
		"tail", "sneak", "stall":
			music("loop_tension", 1.0)
		"talk", "cutscene":
			if _music_name == "loop_chase":
				music("loop_tension", 1.0)
		_:
			if _music_name in ["loop_chase", "dhol_practice_100"] and (world == null or int(world.heat.level) == 0):
				music("loop_explore_day" if _rng.randf() < 0.5 else "", 2.0)
	var mid := ""
	if world and world.runner.get("mission") is Dictionary:
		mid = String(world.runner.mission.get("id", ""))
	if "visarjan" in mid or "finale" in mid:
		music("loop_festival", 1.5)


func _on_heat(level: int) -> void:
	if level > _last_heat:
		sting("sting_wanted")
		sfx("whistle_police", _listener_pos() + Vector3(8, 0, 8))
		music("loop_chase", 0.8)
	elif level == 0 and _last_heat > 0:
		sting("sting_cleared")
		music("", 3.0)
	_last_heat = level


## They have lost him (hold your breath) or found him again.
func _on_heat_mode(mode: Heat.Mode) -> void:
	if world == null or int(world.heat.level) == 0 or _last_heat == 0:
		return
	if mode == Heat.Mode.SEARCH:
		music("loop_tension", 1.2)
	elif mode == Heat.Mode.CHASE and _music_name == "loop_tension":
		sfx("whistle_police", _listener_pos() + Vector3(8, 0, 8))
		music("loop_chase", 0.4)


func radio_button() -> void:
	_toast(cycle_radio())


func lang_button() -> void:
	_toast("Street language: " + cycle_swear_level())


func _toast(t: String) -> void:
	if world and world.get("hud") and world.hud.has_method("toast"):
		world.hud.toast(t)


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R and _in_radio_vehicle != null:
			radio_button()
		elif event.keycode == KEY_F7:
			lang_button()


## How hard it is raining on screen, 0..1.
func _raining() -> float:
	return world.weather.rain if world and world.get("weather") else 0.0


func _month() -> int:
	return int(world.state.month()) if world and world.get("state") else 6


func _listener_pos() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam else Vector3.ZERO


func _process(delta: float) -> void:
	_bark_global = maxf(0.0, _bark_global - delta)
	rage = maxf(0.0, rage - RAGE_COOLS * delta)
	for k in _bark_cool:
		_bark_cool[k] = maxf(0.0, _bark_cool[k] - delta)
	if not enabled or world == null or not is_instance_valid(world):
		return
	var player: Node3D = world.get("player")
	if player == null:
		return
	var at := player.global_position
	_update_duck(delta)
	_update_vehicle_state(player)
	_zone_t -= delta
	if _zone_t <= 0.0:
		_zone_t = 1.0
		_update_zone(at)
	_shot_t -= delta
	if _shot_t <= 0.0:
		_shot_t = _rng.randf_range(4.0, 11.0)
		_random_one_shot(at)
	for id in _call_rest.keys():
		_call_rest[id] -= delta
		if _call_rest[id] <= 0.0:
			_call_rest.erase(id)
	_call_t -= delta
	if _call_t <= 0.0:
		_call_t = _rng.randf_range(9.0, 20.0)
		_street_call(at)
	_footsteps(delta, player)
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.4
		_scan_reactions(player)
	if world.get("state"):
		var m := _month()
		if _last_month >= 0 and m != _last_month:
			sting("sting_chapter")
		_last_month = m


func _update_duck(delta: float) -> void:
	var want := 1.0 if _voice.playing else 0.0
	_duck = move_toward(_duck, want, delta * 3.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambience"), BUSES.Ambience - 8.0 * _duck)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), BUSES.Music - 8.0 * _duck)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Radio"), BUSES.Radio - 10.0 * _duck)


func _update_vehicle_state(player: Node) -> void:
	var v: Vehicle = player.get("in_vehicle")
	var amb := AudioServer.get_bus_index("Ambience")
	var lp := AudioServer.get_bus_effect(amb, 0) as AudioEffectLowPassFilter
	var closed := v != null and (v.kind in ["taxi", "hatch", "police_jeep", "car", "suv", "bus"] or (VehicleRoster.role(v.kind) in ["car", "taxi", "cab", "luxury", "goods", "truck", "police"] and not v.is_two_wheeler() and not v.profile.is_three_wheeler()))
	if lp:
		lp.cutoff_hz = lerpf(lp.cutoff_hz, 2600.0 if closed else 20000.0, 0.1)
	var radio_v: Vehicle = v if v != null and (v.kind in RADIO_KINDS or (VehicleRoster.role(v.kind) in ["car", "taxi", "cab", "luxury", "goods", "truck"] and not v.is_two_wheeler())) else null
	if _buttons and is_instance_valid(_buttons):
		var busy: bool = world.get("dialogue") != null and world.dialogue.is_open()
		_buttons.visible = not busy
		if _buttons.radio_visible != (radio_v != null):
			_buttons.radio_visible = radio_v != null
			_buttons.queue_redraw()
	if radio_v != _in_radio_vehicle:
		_in_radio_vehicle = radio_v
		if radio_v != null:
			if radio_station < 0:
				radio_station = _rng.randi() % STATIONS.size()
			_radio_start()
			_toast(radio_name() + ("  (RADIO to change)" if _buttons else "  (R to change)"))
		else:
			_radio.stop()


func _update_zone(at: Vector3) -> void:
	var bed := "bed_city_traffic"
	var best := INF
	for z in _zone_pos:
		var d := Vector2(at.x - z[0].x, at.z - z[0].z).length()
		if d < z[2] and d < best:
			best = d
			bed = z[1]
	if best == INF and _near_sea(at):
		bed = "bed_sea"
	_bed_age += 1.0              # asked once a second
	if bed != _bed_name:
		_bed_name = bed
		_play_bed(bed)
	elif _bed_age >= BED_TAKE_SECONDS and bed in BEDS_WITH_B:
		_play_bed(bed if _bed_take.ends_with("_b") else bed + "_b")
	# the rain is as loud as it looks (Weather)
	var falling := _raining()
	var rain_db := linear_to_db(clampf(falling, 0.05, 1.0)) if falling > 0.05 else -80.0
	if rain_db > -60.0:
		if not _rain.playing:
			_rain.stream = stream("bed_rain_tin" if bed == "bed_chawl" else "bed_rain")
			_rain.volume_db = -40.0
			_rain.play()
		_rain.volume_db = move_toward(_rain.volume_db, rain_db, 6.0)
	elif _rain.playing:
		_rain.stop()


## Fades from the bed that is playing to another.
func _play_bed(take: String) -> void:
	_bed_take = take
	_bed_age = 0.0
	var next := stream(take)
	if next == null:
		return                  # a browser's sounds may not be here yet
	var old := _beds[_bed_slot]
	_bed_slot = 1 - _bed_slot
	var nw := _beds[_bed_slot]
	nw.stream = next
	nw.volume_db = -40.0
	nw.play(_rng.randf_range(0.0, 20.0))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(nw, "volume_db", 0.0, 2.5)
	tw.tween_property(old, "volume_db", -40.0, 2.5)
	tw.chain().tween_callback(old.stop)


func call_place(at: Vector3) -> String:
	if BED_CALLS.has(_bed_name):
		return BED_CALLS[_bed_name]
	var map := MapData.get_map()
	return "lanes" if map == null else AREA_CALLS.get(map.area_id(at.x, at.z), "lanes")


## The next voice for a place: each of the five once, in any order, before one
## comes round again, and never one heard in the last CALL_REST seconds.
## "" when they are all resting: quiet beats a repeat.
func next_call(place: String) -> String:
	var bag: Array = _call_bags.get(place, [])
	if bag.is_empty():
		bag = range(1, CALLS_A_PLACE + 1)
	var ready := bag.filter(func(n: int) -> bool: return not _call_rest.has("call_%s_%d" % [place, n]))
	if ready.is_empty():
		return ""
	var pick: int = ready[_rng.randi() % ready.size()]
	bag.erase(pick)
	_call_bags[place] = bag
	var id := "call_%s_%d" % [place, pick]
	_call_rest[id] = CALL_REST
	return id


func _street_call(at: Vector3) -> void:
	var id := next_call(call_place(at))
	if id == "":
		return
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(7.0, 16.0)
	play_at(stream(id), at + Vector3(cos(a) * r, 1.6, sin(a) * r), 3.0, 0.02, "Ambience")


func _near_sea(at: Vector3) -> bool:
	var map := MapData.get_map()
	if map == null:
		return false
	for i in 8:
		var a := TAU * i / 8.0
		var p := at + Vector3(cos(a), 0, sin(a)) * 70.0
		if map.in_map(p) and not map.is_land_at(p):
			return true
	return false


func _random_one_shot(at: Vector3) -> void:
	var list: Array = ONE_SHOTS.get(_bed_name, ONE_SHOTS.city)
	if _rng.randf() < 0.35:
		list = ONE_SHOTS.city
	var id: String = list[_rng.randi() % list.size()]
	if _raining() > 0.5 and _rng.randf() < 0.15:
		id = "thunder_2" if _rng.randf() < 0.7 else "thunder_1"
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(18.0, 45.0)
	play_at(stream(id), at + Vector3(cos(a) * r, _rng.randf_range(0.0, 8.0), sin(a) * r), -4.0, 0.08, "Ambience")


func _footsteps(delta: float, player: Node) -> void:
	if player.get("in_vehicle") != null or not (player is CharacterBody3D):
		return
	var body := player as CharacterBody3D
	var sp := Vector2(body.velocity.x, body.velocity.z).length()
	var down := (player as Player).on_ground() if player is Player else body.is_on_floor()
	var thud := down and _air_t > 0.2             # both feet at once after a jump
	_air_t = 0.0 if down else _air_t + delta
	if not down or (sp < 0.6 and not thud):
		_step_t = 0.0
		return
	_step_t -= delta
	if _step_t <= 0.0 or thud:
		_step_t = clampf((player as Player).body.step_time(), 0.22, 0.7) if player is Player else clampf(1.6 / sp, 0.26, 0.6)
		_step_i = (_step_i + 1) % 4
		var wet := _raining() > 0.15
		play_at(stream("footstep_%s_%d" % ["wet" if wet else "concrete", _step_i + 1]),
			body.global_position, 1.0 if thud else -6.0 if sp < 3.0 else -2.0, 0.1)


## Street reactions: walkers near a speeding vehicle shout, the crowd panics
## during a chase. Positions come from the crowd MultiMeshes and NPCs.
func _scan_reactions(player: Node) -> void:
	var v: Vehicle = player.get("in_vehicle")
	var focus: Vector3 = (player as Node3D).global_position
	if v != null:
		var sp := v.linear_velocity.length()
		if sp > 5.0:
			var near := _nearest_person(v.global_position + v.linear_velocity * 0.3, 3.5)
			if near != Vector3.INF:
				bark("near_miss", near + Vector3(0, 1.6, 0), 2.5, 0.3)
		if v.input.horn:
			var n2 := _nearest_person(v.global_position - v.global_transform.basis.z * 6.0, 7.0)
			if n2 != Vector3.INF:
				bark("honked_at", n2 + Vector3(0, 1.6, 0), 5.0, 0.4)
			else:
				var c = world.traffic.nearest_car(v.global_position, 12.0) if world.get("traffic") else null
				if c != null:
					bark("road_rage", c.at + Vector3(0, 1.4, 0), 5.0, 0.4)
	if world.get("heat") and int(world.heat.level) >= 2 and _rng.randf() < 0.25:
		var n3 := _nearest_person(focus, 20.0)
		if n3 != Vector3.INF:
			bark("panic", n3 + Vector3(0, 1.6, 0), 8.0)
	if world.get("heat") and int(world.heat.level) >= 1 and world.get("police") and _rng.randf() < 0.3:
		var cop := _nearest_cop(focus)
		if cop != Vector3.INF:
			bark("cop_chase", cop + Vector3(0, 1.4, 0), 6.0)


func _nearest_person(p: Vector3, r: float) -> Vector3:
	var best := Vector3.INF
	var bd := r * r
	var npcs = world.get("npcs")
	if npcs and npcs.get("npcs"):
		for n in npcs.npcs:
			if is_instance_valid(n) and (n as Node3D).visible:
				var d := (n as Node3D).global_position.distance_squared_to(p)
				if d < bd:
					bd = d
					best = (n as Node3D).global_position
	var crowd = world.get("crowd")
	if crowd is Crowd:
		var cx: Transform3D = (crowd as Node3D).global_transform
		for i in (crowd as Crowd).instance_total():
			var q := cx * (crowd as Crowd).walker_xf(i).origin
			var d := q.distance_squared_to(p)
			if d < bd:
				bd = d
				best = q
	return best


func _nearest_cop(p: Vector3) -> Vector3:
	var pol = world.get("police")
	if pol == null or not pol.get("units"):
		return Vector3.INF
	var best := Vector3.INF
	var bd := 60.0 * 60.0
	for u in pol.units:
		var node: Node3D = u.body
		if node and is_instance_valid(node):
			var d := node.global_position.distance_squared_to(p)
			if d < bd:
				bd = d
				best = node.global_position
	return best
