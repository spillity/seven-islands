class_name SceneBook
extends RefCounted
## Stage directions for the story's scenes, kept apart from the mission data:
## a line is found by how it begins, so nothing here has to change when a
## mission's steps do. A line with no notes still plays as a proper scene;
## the director picks its shots and gestures by itself (see Director).
##
## The notes themselves are in src/cutscene/notes/, one file per act, each a
## `const NOTES := {mission id: {"start of a line": {note}}}`. ARCHITECTURE.md
## "Scenes" lists everything a note can say.

const FILES := ["june", "act1", "act2", "act3", "act4", "finale"]

static var _notes := {}


static func _load() -> void:
	for f in FILES:
		var path := "res://src/cutscene/notes/%s.gd" % f
		if ResourceLoader.exists(path):
			var scr: GDScript = load(path)
			for id in scr.NOTES:
				if not _notes.has(id):
					_notes[id] = {}
				_notes[id].merge(scr.NOTES[id], true)


static func note(mission: String, text: String) -> Dictionary:
	if _notes.is_empty():
		_load()
	var m: Dictionary = _notes.get(mission, {})
	for k: String in m:
		if text.begins_with(k):
			return m[k]
	return {}


static func all() -> Dictionary:
	if _notes.is_empty():
		_load()
	return _notes
