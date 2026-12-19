class_name VehicleAudio
extends Node3D
## A vehicle's horn (per profile) and, on siren vehicles, the two-tone
## siren loop. Sounds are synthesised by tools/audio/gen_horns.py.

static var _streams := {}

var _horn: AudioStreamPlayer3D
var _siren: AudioStreamPlayer3D
var siren_on := false


## The siren loops by its import settings (art/audio/siren.wav.import).
static func stream(id: String) -> AudioStreamWAV:
	if not _streams.has(id):
		var path := "res://art/audio/%s.wav" % id
		_streams[id] = load(path) if ResourceLoader.exists(path) else null
	return _streams[id]


func setup(horn_id: String, has_siren: bool) -> void:
	name = "Audio"
	_horn = AudioStreamPlayer3D.new()
	_horn.stream = stream(horn_id)
	_horn.unit_size = 8.0
	_horn.max_distance = 120.0
	add_child(_horn)
	if has_siren:
		_siren = AudioStreamPlayer3D.new()
		_siren.stream = stream("siren")
		_siren.unit_size = 14.0
		_siren.max_distance = 220.0
		add_child(_siren)


func honk() -> void:
	if _horn and _horn.stream and not _horn.playing:
		_horn.play()


func set_siren(on: bool) -> void:
	siren_on = on and _siren != null
	if _siren == null or not is_inside_tree():
		return
	if siren_on and not _siren.playing:
		_siren.play()
	elif not siren_on and _siren.playing:
		_siren.stop()
