class_name ServeGame
extends MiniGame
## The chai rush: customers at the counter, each with an order of three to
## five taps. Tap it in order before their patience runs out; the right
## rhythm of a full street is that there is always somebody waiting.
## Step: {orders, seconds (patience), who: [names]}.

const KEYS := [KEY_W, KEY_A, KEY_S, KEY_D]
const LABEL := {KEY_W: "CHAI", KEY_A: "ADRAK", KEY_S: "SUGAR", KEY_D: "ELAICHI"}
const CAP := {KEY_W: "W", KEY_A: "A", KEY_S: "S", KEY_D: "D"}
const COL := {KEY_W: Color(0.72, 0.42, 0.20), KEY_A: Color(0.86, 0.70, 0.36), KEY_S: Color(0.93, 0.92, 0.88), KEY_D: Color(0.50, 0.70, 0.36)}
const FACES := ["Uncle", "Rider", "Auntie", "Banker", "Constable", "Peon", "Old Lady", "Spot boy", "Ramesh", "Fruitwala"]
const SPOT_X := [1.05, 0.0, -1.05]

var served := 0
var lost := 0
var total := 8
var combo := 0
var best := 0
var _slots := [null, null, null]     ## {body, order, at, patience, max, leaving}
var _sent := 0
var _next_in := 0.0
var _glass: Node3D
var _fill: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _bot_t := 0.0


func _begin() -> void:
	served = 0
	lost = 0
	combo = 0
	best = 0
	_sent = 0
	_next_in = 0.0
	_slots = [null, null, null]
	total = int(step.get("orders", 8))
	_rng.seed = 40 + total
	stage.box(Vector3(0, 0.42, -0.35), Vector3(3.6, 0.84, 0.7), Color(0.16, 0.40, 0.44))
	stage.box(Vector3(0, 0.86, -0.35), Vector3(3.7, 0.05, 0.8), Color(0.62, 0.63, 0.64), null, 0.25)
	# the stove, the kettle and a row of glasses
	stage.box(Vector3(0.95, 0.95, -0.52), Vector3(0.42, 0.13, 0.34), Color(0.16, 0.15, 0.15))
	stage.rod(Vector3(0.95, 1.12, -0.52), 0.15, 0.2, Color(0.72, 0.71, 0.70), null, 0.25, 0.11)
	stage.ball(Vector3(0.95, 1.235, -0.52), Vector3(0.10, 0.05, 0.10), Color(0.16, 0.15, 0.15))
	for i in 5:
		stage.rod(Vector3(-0.62 - i * 0.10, 0.925, -0.20 - (i % 2) * 0.1), 0.026, 0.085, Color(0.66, 0.36, 0.17), null, 0.12, 0.034)
	for i in 3:
		stage.rod(Vector3(1.45, 0.98, -0.65 + i * 0.17), 0.06, 0.19, [Color(0.80, 0.66, 0.36), Color(0.92, 0.90, 0.86), Color(0.45, 0.62, 0.34)][i], null, 0.3)
	_glass = Node3D.new()
	stage.add_child(_glass)
	stage.rod(Vector3(0, 0.065, 0), 0.036, 0.13, Color(0.85, 0.92, 0.95, 0.35), _glass, 0.1, 0.048)
	_fill = stage.rod(Vector3(0, 0.02, 0), 0.032, 0.02, Color(0.66, 0.36, 0.17), _glass, 0.3, 0.040)
	_glass.position = Vector3(0.0, 0.89, -0.62)
	stage.look(Vector3(0.0, 1.78, -1.75), Vector3(0, 1.18, 0.5), 58.0)


func _arrive(i: int) -> void:
	var pool: Array = step.get("who", FACES)
	var h := stage.person(pool[_sent % pool.size()], Vector3(SPOT_X[i], 0, 0.55))
	h.scale = Vector3.ONE
	var n := mini(3 + _sent / 3, 5)
	var order: Array = [KEY_W]
	while order.size() < n:
		order.append(KEYS[1 + _rng.randi() % 3])
	var most: float = maxf(4.5, float(step.get("seconds", 9.0)) - _sent * 0.35)
	_slots[i] = {"body": h, "order": order, "at": 0, "patience": most, "max": most, "leaving": -1.0}
	_sent += 1
	h.acting().act("namaste" if _rng.randf() < 0.4 else "point")
	sound("ui_tap", -4.0)


## Whoever has waited longest is the one being served.
func current() -> int:
	var out := -1
	var least := INF
	for i in 3:
		var s = _slots[i]
		if s != null and s.leaving < 0.0:
			if s.at > 0:
				return i
			if s.patience < least:
				least = s.patience
				out = i
	return out


func _tick(delta: float) -> void:
	_next_in -= delta
	if _sent < total and _next_in <= 0.0:
		for i: int in [1, 0, 2]:
			if _slots[i] == null:
				_arrive(i)
				_next_in = maxf(1.3, 3.0 - _sent * 0.16)
				break
	var waiting := false
	for i in 3:
		var s = _slots[i]
		if s == null:
			continue
		waiting = true
		if s.leaving >= 0.0:
			s.leaving += delta
			s.body.position.z += delta * 1.6
			s.body.set_speed(1.6)
			s.body.rotation.y = PI
			if s.leaving > 1.1:
				s.body.queue_free()
				_slots[i] = null
			continue
		s.patience -= delta
		if s.patience <= 0.0:
			lost += 1
			combo = 0
			s.leaving = 0.0
			s.body.acting().act("wave_off")
			shout(["\"Forget it!\"", "\"Too slow!\"", "\"I'll have coffee.\""][lost % 3], RED, 0.9)
			sound("ui_back")
	if not waiting and _sent >= total:
		var sc := float(served) / total
		end(sc, "%d OF %d SERVED" % [served, total], TEAL if sc >= step.get("pass", 0.6) else RED)
	var c := current()
	var full := 0.0
	if c >= 0:
		full = float(_slots[c].at) / _slots[c].order.size()
	_fill.scale.y = lerpf(_fill.scale.y, 1.0 + full * 4.6, clampf(delta * 14.0, 0.0, 1.0))
	_fill.position.y = 0.012 + 0.010 * _fill.scale.y


func _key(k: int, down: bool) -> void:
	if not down or k == KEY_SPACE:
		return
	var i := current()
	if i < 0:
		return
	var s: Dictionary = _slots[i]
	if s.order[s.at] == k:
		s.at += 1
		sound("splash_small" if k == KEY_W else "ui_tap", -6.0 if k == KEY_W else 0.0)
		if s.at >= s.order.size():
			served += 1
			combo += 1
			best = maxi(best, combo)
			s.leaving = 0.0
			s.body.acting().act("nod")
			sound("coins")
			shout("+₹%d" % (15 + 5 * combo) if combo < 3 else "x%d  GARAM CHAI!" % combo, TEAL.lightened(0.35) if combo < 3 else ORANGE, 0.6)
	else:
		s.at = 0
		s.patience -= 1.2
		combo = 0
		stage.shake(0.7)
		sound("splash_small")
		shout("Spilled. Start that glass again", RED, 0.6)


func _auto(delta: float) -> void:
	_bot_t -= delta
	var i := current()
	if i >= 0 and _bot_t <= 0.0:
		_bot_t = 0.25
		_key(_slots[i].order[_slots[i].at], true)


func _touch_key(p: Vector2) -> int:
	return KEYS[clampi(int(p.x / get_viewport_rect().size.x * 4.0), 0, 3)]


func _paint(vs: Vector2, u: float) -> void:
	var cur := current()
	var hot := -1
	for i in 3:
		var s = _slots[i]
		if s == null or s.leaving >= 0.0:
			continue
		var p := stage.on_screen(s.body.position + Vector3(0, 1.98, 0))
		var n: int = s.order.size()
		var w := (n * 44.0 + 14.0) * u
		p.y = maxf(p.y, 172.0 * u)
		var r := Rect2(p - Vector2(w * 0.5, 62 * u), Vector2(w, 56 * u))
		draw_rect(r, Color(0.96, 0.92, 0.82, 0.95 if i == cur else 0.55))
		if i == cur:
			draw_rect(r, ORANGE, false, 4 * u)
			hot = s.order[s.at]
		for k in n:
			var c := r.position + Vector2((29.0 + k * 44.0) * u, 26 * u)
			var key: int = s.order[k]
			draw_circle(c, 17 * u, Color(COL[key], 0.25 if k < s.at else 1.0))
			var fs := int(18 * u)
			var tw := _font.get_string_size(CAP[key], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(_font, c + Vector2(-tw * 0.5, 7 * u), CAP[key] if k >= s.at else "", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.10, 0.06, 0.03))
		var left: float = s.patience / s.max
		draw_rect(Rect2(r.position + Vector2(5 * u, 48 * u), Vector2((w - 10 * u) * left, 5 * u)), TEAL if left > 0.4 else RED)
	for k in 4:
		var c := Vector2(vs.x * 0.5 + (k - 1.5) * 180 * u, vs.y - 74 * u)
		cap(c, CAP[KEYS[k]], KEYS[k] == hot)
		put(c + Vector2(0, 48 * u), LABEL[KEYS[k]], 16.0, COL[KEYS[k]].lightened(0.25))
	put(Vector2(vs.x * 0.5, 84 * u), "%d served   %d to go%s" % [served, total - served - lost, "   %d walked off" % lost if lost else ""], 19.0)
