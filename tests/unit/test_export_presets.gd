extends GutTest
## Exports only carry imported resources by themselves. A raw file the game
## reads (vehicle models, landmark lists, barks) must be named in every
## preset's include filter, or it is silently missing from that build.

const DIRS := ["res://art", "res://data"]
const RAW := ["gz", "json", "bin"]


func _raw_files(dir: String, out: Array[String]) -> void:
	for d in DirAccess.get_directories_at(dir):
		if dir + "/" + d != "res://data/osm":      # the source extract, not read by the game
			_raw_files(dir + "/" + d, out)
	for f in DirAccess.get_files_at(dir):
		if RAW.has(f.get_extension()):
			out.append((dir + "/" + f).trim_prefix("res://"))


func test_every_preset_includes_the_raw_files() -> void:
	var files: Array[String] = []
	for d in DIRS:
		_raw_files(d, files)
	assert_gt(files.size(), 90)
	var cf := ConfigFile.new()
	assert_eq(cf.load("res://export_presets.cfg"), OK)
	for section in cf.get_sections():
		if not cf.has_section_key(section, "include_filter"):
			continue
		var filters := str(cf.get_value(section, "include_filter")).split(",")
		var missing := files.filter(func(f: String) -> bool:
			return not Array(filters).any(func(p: String) -> bool: return f.matchn(p.strip_edges())))
		assert_eq(missing.slice(0, 5), [], "%s leaves out %d files" % [cf.get_value(section, "name"), missing.size()])
