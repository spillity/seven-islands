class_name UiFonts
extends RefCounted
## The UI font: Godot's default with Noto Sans Devanagari (OFL) as fallback,
## so Hindi lines in Devanagari draw instead of empty boxes.

static var _main: Font


static func main() -> Font:
	if _main == null:
		var base: Font = ThemeDB.fallback_font
		var dev: FontFile = load("res://art/fonts/NotoSansDevanagari.ttf")
		var fv := FontVariation.new()
		fv.base_font = base
		fv.fallbacks = [dev]
		_main = fv
	return _main
