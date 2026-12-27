extends Node
## A browser starts without most of the sound (voices, barks, radio, street
## beds): that is a third of the download. It arrives as sound.pck while the
## game is already on screen; until then those are quiet.
## Built by tools/web/sound_pack.gd.

const FILE := "/tmp/sound.pck"

var audio: Node


func _ready() -> void:
	var page := str(JavaScriptBridge.eval("location.origin + location.pathname", true))
	var url := page.substr(0, page.rfind("/") + 1) + "sound.pck"
	var http := HTTPRequest.new()
	http.accept_gzip = false
	http.download_file = FILE
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
		if result == HTTPRequest.RESULT_SUCCESS and code == 200 and ProjectSettings.load_resource_pack(FILE, false):
			audio.sounds_arrived()
			print("LATE SOUNDS in %d s" % (Time.get_ticks_msec() / 1000))
		else:
			push_warning("sound.pck did not arrive (%d, %d): playing without it" % [result, code])
		queue_free())
	if http.request(url) != OK:
		push_warning("sound.pck could not be asked for")
