class_name CombatHud
extends Control
## Combat HUD: a crosshair as wide as the next shot can stray (red over
## somebody who can be fought), a hit tick (an X, gold for a head, red for a
## kill), the damage jumping off whoever was hit, the telescope, the gun, its
## rounds and the six number keys bottom right, Adi's health bar when hurt or armed, a red edge on the
## side a hit came from, and the reload ring. Touch: a BLOOD on/off
## button under LANG. Same palette as GameHud.

var combat: Combat
var _hit_t := 0.0
var _hit_kill := false
var _hit_head := false
var _numbers: Array = []           ## [who, dmg, at, age, head, kill, sideways]
var _key_t := 0.0                  ## the row of guns shows a while after a change
var _shown := ""
const NUMBER_TIME := 0.8
const GOLD := Color(1.0, 0.83, 0.25)
const HOT := Color(0.95, 0.2, 0.15)
var _hurt_t := 0.0
var _hurt_dir := 0.0               ## screen angle of the last hit (0 = ahead)
var _font: Font
var _blood_rect := Rect2()


func _ready() -> void:
	name = "CombatHud"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiFonts.main()


func hit_marker(kill: bool, head := false) -> void:
	_hit_t = 0.22 if not kill else 0.45
	_hit_kill = kill
	_hit_head = head


## Damage done to `who`, shown at `at`. A shotgun's pellets, and anything else
## within a moment, add up to one number.
func number(who: Object, dmg: float, at: Vector3, head: bool, kill: bool) -> void:
	for n: Array in _numbers:
		if n[0] == who.get_instance_id() and n[3] < 0.12:
			n[1] += dmg
			n[4] = n[4] or head
			n[5] = n[5] or kill
			return
	if _numbers.size() > 24:
		_numbers.pop_front()
	_numbers.append([who.get_instance_id(), dmg, at, 0.0, head, kill, randf_range(-1.0, 1.0)])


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
	_key_t = maxf(0.0, _key_t - delta)
	for n: Array in _numbers:
		n[3] += delta
	_numbers = _numbers.filter(func(n: Array) -> bool: return n[3] < NUMBER_TIME)
	if combat != null and combat.arsenal.current != _shown:
		_shown = combat.arsenal.current
		_key_t = 3.0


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
	if combat.world.cam.scoped() and combat.world.cam.camera.fov < 35.0:
		_draw_scope(vs, c, u)
	elif combat.aiming and not combat.wheel.is_open():
		_draw_crosshair(vs, c, u)
	elif not combat.world.cfg.is_touch() and combat.world.runner.step_type() == "shoot" and combat.world.player.in_vehicle == null:
		var hint := "1 takes the gun out, left mouse fires, right mouse zooms"
		var hs := int(22 * u)
		var hw := _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x
		_text(Vector2(c.x - hw * 0.5, vs.y - 110 * u), hint, hs, GameHud.CREAM)
	if _hit_t > 0.0:
		# opens as it fades
		var k := 1.0 - _hit_t / (0.45 if _hit_kill else 0.22)
		var s := (11.0 if _hit_kill else 8.0) * u * (1.0 + 0.5 * k)
		var col := Color(HOT if _hit_kill else (GOLD if _hit_head else Color.WHITE), 1.0 - k * k)
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + d * s, c + d * s * 1.9, Color(0, 0, 0, 0.5 * col.a), 5.0 * u)
			draw_line(c + d * s, c + d * s * 1.9, col, 3.0 * u)
	_draw_numbers(u)
	var player: Player = combat.world.player
	var on_foot := player.in_vehicle == null
	if on_foot and (ar.current != "" or _key_t > 0.0 and ar.has_any()):
		_draw_gun(vs, u)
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


## As wide as the shot can stray, so it says when to wait and when not to.
func _draw_crosshair(vs: Vector2, c: Vector2, u: float) -> void:
	var ar := combat.arsenal
	var col := GameHud.CREAM
	if combat.aim_at != null:
		var v := combat.aim_at as Victim
		col = HOT if v == null or v.is_hostile() else Color.WHITE
	var half := tan(deg_to_rad(combat.world.cam.camera.fov) * 0.5)
	var gap := maxf(4.0 * u, tan(deg_to_rad(combat.spread_now())) / half * vs.y * 0.5 + 2.0 * u)
	var w := maxf(2.0, 2.5 * u)
	var g := WeaponDefs.get_def(ar.current)
	if int(g.get("pellets", 1)) > 1:
		for k in 4:
			var a := PI * 0.5 * k + PI * 0.25
			draw_arc(c, gap, a - 0.45, a + 0.45, 12, Color(0, 0, 0, 0.5), w + 2.0 * u)
			draw_arc(c, gap, a - 0.45, a + 0.45, 12, col, w)
	else:
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + d * gap, c + d * (gap + 10.0 * u), Color(0, 0, 0, 0.5), w + 2.0 * u)
			draw_line(c + d * gap, c + d * (gap + 10.0 * u), col, w)
	draw_circle(c, 2.8 * u, Color(0, 0, 0, 0.5))
	draw_circle(c, 1.8 * u, col)
	var ring := ar.reload_frac() if ar.reloading() else ar.spinning()
	if ring > 0.0 and ring < 1.0:
		draw_arc(c, gap + 18.0 * u, -PI * 0.5, -PI * 0.5 + TAU * ring, 40, Color(GameHud.CREAM, 0.85), 3.5 * u)


func _draw_scope(vs: Vector2, c: Vector2, u: float) -> void:
	var r := vs.y * 0.44
	var black := Color(0.02, 0.02, 0.03)
	# a black sheet with a round hole: one wide ring and the bars beside it
	draw_arc(c, r + vs.y * 0.25, 0, TAU, 72, black, vs.y * 0.5)
	for side: float in [-1.0, 1.0]:
		var x := c.x + side * (r + vs.y * 0.35)
		draw_rect(Rect2(Vector2(minf(x, x + side * vs.x), 0), Vector2(vs.x, vs.y)), black)
	draw_arc(c, r, 0, TAU, 72, Color(0.25, 0.42, 0.5, 0.55), 4.0 * u)
	var col := HOT if combat.aim_at != null else Color(0.05, 0.05, 0.06, 0.9)
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), col, maxf(1.0, 1.5 * u))
	draw_line(c - Vector2(0, r), c + Vector2(0, r), col, maxf(1.0, 1.5 * u))
	for k in range(1, 5):
		draw_line(c + Vector2(-6 * u, k * r * 0.12), c + Vector2(6 * u, k * r * 0.12), col, maxf(1.0, 1.5 * u))
	draw_circle(c, 2.5 * u, HOT)


func _draw_numbers(u: float) -> void:
	var cam: Camera3D = combat.world.cam.camera
	for n: Array in _numbers:
		var k: float = n[3] / NUMBER_TIME
		var at: Vector3 = n[2]
		if cam.is_position_behind(at):
			continue
		var pop := 1.0 + 0.7 * maxf(0.0, 1.0 - n[3] / 0.1)          # lands large, settles at once
		var fs := int((38.0 if n[5] else (32.0 if n[4] else 25.0)) * u * pop)
		var p := cam.unproject_position(at) + Vector2(n[6] * 34.0 * k + 26.0, -52.0 * (1.0 - (1.0 - k) * (1.0 - k)) - 12.0) * u
		var col := Color(HOT if n[5] else (GOLD if n[4] else Color.WHITE), clampf((1.0 - k) * 2.5, 0.0, 1.0))
		var txt := str(roundi(n[1]))
		draw_string_outline(_font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(3, fs / 5), Color(0.05, 0.03, 0.02, col.a))
		draw_string(_font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## Bottom right: the gun in hand with its rounds, and over it the number keys.
func _draw_gun(vs: Vector2, u: float) -> void:
	var ar := combat.arsenal
	var touch: bool = combat.world.cfg.is_touch()
	var y := vs.y - (490.0 if touch else 96.0) * u
	var r := Rect2(Vector2(vs.x - 316 * u, y), Vector2(300, 80) * u)
	if ar.current != "":
		var g := WeaponDefs.get_def(ar.current)
		var dry := ar.rounds() == 0
		draw_rect(r, GameHud.INK)
		draw_rect(Rect2(r.position, Vector2(4 * u, r.size.y)), Color(0.85, 0.3, 0.2))
		GunMesh.paint(self, ar.current, Rect2(r.position + Vector2(14, 26) * u, Vector2(150, 46) * u))
		_text(r.position + Vector2(14, 20) * u, str(g.name), int(16 * u), Color(GameHud.CREAM, 0.85))
		var big := str(ar.rounds())
		var fs := int(40 * u)
		var tw := _font.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text(r.position + Vector2(236 * u - tw, 56 * u), big, fs, HOT if dry else (GOLD if ar.rounds() * 4 <= int(g.mag) and int(g.mag) > 3 else GameHud.CREAM))
		if ar.endless:
			_draw_endless(r.position + Vector2(264, 46) * u, u)
		else:
			_text(r.position + Vector2(242, 56) * u, "/ %d" % ar.reserve(), int(18 * u), Color(GameHud.CREAM, 0.8))
		if ar.reloading():
			draw_rect(Rect2(r.position + Vector2(0, r.size.y - 5 * u), Vector2(r.size.x * ar.reload_frac(), 5 * u)), GOLD)
	if touch:
		return
	var a := clampf(_key_t, 0.0, 1.0) if ar.current != "" else 1.0
	if a <= 0.0:
		return
	var all := ar.carried()
	var x := vs.x - 16 * u
	for slot in range(6, 0, -1):
		var here := all.filter(func(id: String) -> bool: return int(WeaponDefs.get_def(id).slot) == slot)
		if here.is_empty():
			continue
		var on: bool = ar.current in here
		var id: String = ar.current if on else here[0]
		var box := Rect2(Vector2(x - 74 * u, y - 52 * u), Vector2(70, 44) * u)
		draw_rect(box, Color(0.80, 0.42, 0.10, 0.9 * a) if on else Color(GameHud.INK, GameHud.INK.a * a))
		GunMesh.paint(self, id, Rect2(box.position + Vector2(8, 12) * u, Vector2(56, 28) * u), Color(1, 1, 1, a))
		_text(box.position + Vector2(4, 14) * u, str(slot), int(13 * u), Color(GameHud.CREAM if not on else Color.WHITE, a))
		x -= 76 * u


## Two loops: there is no end to these.
func _draw_endless(c: Vector2, u: float) -> void:
	for side: float in [-1.0, 1.0]:
		draw_arc(c + Vector2(side * 8.0 * u, 0), 7.0 * u, 0, TAU, 20, Color(GameHud.CREAM, 0.85), 2.5 * u)
