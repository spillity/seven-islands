class_name CombatHud
extends Control
## Combat HUD: crosshair while aiming (red over someone armed, cream
## otherwise), a hit tick (an X, larger for a kill), the gun and its rounds
## bottom right, Adi's health bar when hurt or armed, a red edge on the
## side a hit came from, and the reload ring. Touch: a BLOOD on/off
## button under LANG. Same palette as GameHud.

var combat: Combat
var _hit_t := 0.0
var _hit_kill := false
var _hurt_t := 0.0
var _hurt_dir := 0.0               ## screen angle of the last hit (0 = ahead)
var _font: Font
var _blood_rect := Rect2()


func _ready() -> void:
	name = "CombatHud"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()


func hit_marker(kill: bool) -> void:
	_hit_t = 0.25 if not kill else 0.45
	_hit_kill = kill


func hurt(from: Vector3) -> void:
	_hurt_t = 0.6
	if combat and combat.world:
		var cam: Camera3D = combat.world.cam.camera
		var to := from - cam.global_position
		var f := -cam.global_basis.z
		var r := cam.global_basis.x
		_hurt_dir = atan2(to.dot(r), to.dot(f))


func _process(delta: float) -> void:
	_hit_t = maxf(0.0, _hit_t - delta)
	_hurt_t = maxf(0.0, _hurt_t - delta)


func _input(event: InputEvent) -> void:
	if combat == null or not combat.world.cfg.is_touch():
		return
	if event is InputEventScreenTouch and event.pressed and _blood_rect.has_point(event.position):
		combat.toggle_blood()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	if combat == null:
		return
	var vs := get_viewport_rect().size
	var u := minf(vs.x / 1280.0, vs.y / 720.0)
	var c := vs * 0.5
	var ar := combat.arsenal
	# hurt: a red edge toward the shooter, the whole frame pinker when low
	if _hurt_t > 0.0:
		var a := _hurt_t / 0.6
		var dir := Vector2(sin(_hurt_dir), -cos(_hurt_dir))
		var p := c + dir * minf(vs.x, vs.y) * 0.42
		draw_circle(p, 120 * u, Color(0.75, 0.05, 0.03, 0.28 * a))
	if combat.hp < 40.0:
		var k := 1.0 - combat.hp / 40.0
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.55, 0.02, 0.02, 0.16 * k + 0.05 * k * sin(Time.get_ticks_msec() * 0.006)))
	if combat.aiming:
		var col := GameHud.CREAM
		if combat.aim_at:
			col = Color(0.95, 0.2, 0.15) if combat.aim_at.is_hostile() else Color(1, 1, 1)
		var g := WeaponDefs.get_def(ar.current)
		var gap := (5.0 + float(g.get("spread", 1.0)) * 4.0) * u
		var ln := 9.0 * u
		var w := maxf(2.0, 2.0 * u)
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + d * gap + Vector2(1, 1), c + d * (gap + ln) + Vector2(1, 1), Color(0, 0, 0, 0.5), w)
			draw_line(c + d * gap, c + d * (gap + ln), col, w)
		draw_circle(c, 1.6 * u, col)
		if ar.reloading():
			draw_arc(c, 22 * u, -PI * 0.5, -PI * 0.5 + TAU * ar.reload_frac(), 32, Color(GameHud.CREAM, 0.8), 3.0 * u)
	elif not combat.world.cfg.is_touch() and combat.world.runner.step_type() == "shoot" and combat.world.player.in_vehicle == null:
		var hint := "Hold the right mouse button to aim, left click to shoot"
		var hs := int(22 * u)
		var hw := _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x
		_text(Vector2(c.x - hw * 0.5, vs.y - 110 * u), hint, hs, GameHud.CREAM)
	if _hit_t > 0.0:
		var s := (10.0 if _hit_kill else 7.0) * u
		var col := Color(0.95, 0.2, 0.15) if _hit_kill else Color(1, 1, 1, 0.9)
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + d * s, c + d * s * 2.0, col, 2.5 * u)
	var player: Player = combat.world.player
	var on_foot := player.in_vehicle == null
	# gun and rounds, bottom right above the touch buttons
	if ar.current != "" and on_foot:
		var g := WeaponDefs.get_def(ar.current)
		var txt := "%s   %d / %d" % [g.name, ar.rounds(), ar.reserve()]
		if ar.reloading():
			txt = "%s   reloading" % g.name
		var fs := int(22 * u)
		var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var y := vs.y - (390.0 if combat.world.cfg.is_touch() else 40.0) * u
		var r := Rect2(Vector2(vs.x - tw - 52 * u, y - 30 * u), Vector2(tw + 30 * u, 40 * u))
		draw_rect(r, GameHud.INK)
		draw_rect(Rect2(r.position, Vector2(4 * u, r.size.y)), Color(0.85, 0.3, 0.2))
		_text(r.position + Vector2(16 * u, 28 * u), txt, fs, GameHud.CREAM if ar.rounds() > 0 else Color(0.95, 0.45, 0.25))
	# health: shown when hurt or armed
	if combat.hp < Combat.MAX_HP - 0.5 or ar.has_any():
		var w := 180.0 * u
		var r := Rect2(Vector2(16 * u, vs.y - (300.0 if combat.world.cfg.is_touch() else 40.0) * u), Vector2(w, 12 * u))
		draw_rect(r.grow(3 * u), GameHud.INK)
		var k := clampf(combat.hp / Combat.MAX_HP, 0.0, 1.0)
		var col := Color(0.35, 0.72, 0.42) if k > 0.4 else Color(0.9, 0.3, 0.2)
		draw_rect(Rect2(r.position, Vector2(w * k, r.size.y)), col)
	if combat.world.cfg.is_touch():
		var right := vs.x / u
		_blood_rect = Rect2(Vector2(right - 140, 449) * u, Vector2(110, 56) * u)
		draw_rect(_blood_rect, Color(0.07, 0.05, 0.04, 0.45))
		draw_rect(_blood_rect, Color(1, 1, 1, 0.35), false, 2.0)
		draw_string(_font, _blood_rect.position + Vector2(0, _blood_rect.size.y * 0.5 + 7 * u), "BLOOD: " + ("ON" if combat.blood else "OFF"),
			HORIZONTAL_ALIGNMENT_CENTER, _blood_rect.size.x, int(16 * u), Color(1, 0.95, 0.85, 0.9))


func _text(pos: Vector2, txt: String, size: int, col: Color) -> void:
	draw_string_outline(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, size / 6), Color(0.05, 0.03, 0.02, 0.85))
	draw_string(_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
