extends MatchHud
## The kite match's own drawing for a phone-shaped frame: the strings, the
## sparks and the calls, without the score list, clock and key help.


func _draw() -> void:
	var m := games.mine()
	if m != null:
		m.paint(self, get_viewport_rect().size.x / 500.0)


func table(_u: float, _head: String, _rows: Array) -> void:
	pass


func keys(_rows: Array, _u: float) -> void:
	pass


func power(_v: float, _u: float, _lo: float, _hi: float) -> void:
	pass


func mid(_t: String, _u: float, _col: Color) -> void:
	pass


func centred(p: Vector2, t: String, fs: int, col: Color) -> void:
	if p.y > get_viewport_rect().size.y * 0.1:
		super(p, t, fs, col)
