extends SceneTree
## Measures how every drivable vehicle handles on a flat pad and prints one
## row each, to compare with how the real class behaves (targets in
## ARCHITECTURE.md, "How vehicles should drive"). All vehicles run at once.
##   godot --headless --path . --fixed-fps 30 -s res://tools/handling_lab.gd [-- --only=scooter,taxi]
##
## t30/t50: seconds to 30 and 50 km/h; top: km/h after 25 s; b40: metres to
## stop from 40; coast: m/s² lost off the throttle at 40; r15/r40: turning
## radius in metres at full lock at 15 and 40; lag: seconds from pressing the
## key to 80% of the steady turn at 30; back: seconds to run straight after
## letting go; slip: worst sideways slide, % of speed; lean: degrees at 40.

const GAP := 90.0
const TICK := 1.0 / 30.0

var row: Array = []        # [Vehicle, {results}]
var phase := -1
var t := 0.0
var steer: Array[float] = []
var mem: Array = []


func _initialize() -> void:
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	var pad := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5000, 2, 5000)
	cs.shape = box
	cs.position.y = -1.0
	pad.add_child(cs)
	root.add_child(pad)
	for k in VehicleProfile.kinds():
		if only.is_empty() or k in only:
			var v := Vehicle.create(k)
			root.add_child(v)
			row.append([v, {}])
			steer.append(0.0)
			mem.append({})
	physics_frame.connect(_tick)
	_next.call_deferred()


func _next() -> void:
	phase += 1
	t = 0.0
	if phase >= 6:
		_report()
		quit()
		return
	for i in row.size():
		var v: Vehicle = row[i][0]
		v.place(Vector3((i - row.size() * 0.5) * GAP, 0.3, 0), Vector3.FORWARD)
		v.set_occupied(true)
		steer[i] = 0.0
		mem[i] = {}


## Hold a speed with the pedals the way a driver would.
func _hold(v: Vehicle, kmh: float) -> void:
	var err := kmh / 3.6 - v.speed()
	v.input.throttle = clampf(0.15 + err * 1.2, 0.0, 1.0)
	v.input.brake = clampf(-err * 0.6 - 0.2, 0.0, 1.0)


func _tick() -> void:
	if phase < 0 or phase >= 6:
		return
	t += TICK
	var done := t > 30.0
	for i in row.size():
		var v: Vehicle = row[i][0]
		var r: Dictionary = row[i][1]
		var m: Dictionary = mem[i]
		var want := 0.0
		var kmh := v.speed() * 3.6
		var cap := minf(40.0, v.profile.top_speed * 3.6 * 0.9)
		var tt := t - 1.0
		if tt < 0.0:
			continue
		match phase:
			0:      # flat out
				v.input.throttle = 1.0
				for k: int in [30, 50]:
					if kmh >= k and not r.has("t%d" % k):
						r["t%d" % k] = tt
				if t > 24.9:
					r.top = kmh
				done = t > 25.0
			1:      # up to 40, then full brakes
				if not m.has("at"):
					_hold(v, cap)
					if tt > 14.0:
						m.at = v.global_position
						m.v = v.speed()
				else:
					v.input.throttle = 0.0
					v.input.brake = 1.0 if v.speed() > 0.3 else 0.0
					if v.speed() <= 0.3 and not r.has("b40"):
						r.b40 = v.global_position.distance_to(m.at)
				done = t > 24.0
			2:      # up to 40, then let go
				v.input.brake = 0.0
				if tt < 14.0:
					_hold(v, cap)
					m.v = v.speed()
				else:
					v.input.throttle = 0.0
					v.input.brake = 0.0
					if tt > 16.0 and not r.has("coast"):
						r.coast = (float(m.v) - v.speed()) / 2.0
				done = t > 17.5
			3, 4:   # full lock at 15 and 40
				_hold(v, 15.0 if phase == 3 else cap)
				if tt > 13.0:
					want = 1.0
				if tt > 17.0:
					var key := "r15" if phase == 3 else "r40"
					r[key] = v.speed() / maxf(absf(v.angular_velocity.y), 0.001)
					if phase == 4:
						r.lean = absf(rad_to_deg(v.lean))
						r.slip = maxf(r.get("slip", 0.0), 100.0 * absf(v.linear_velocity.dot(v.global_basis.x)) / maxf(v.speed(), 1.0))
				done = t > 19.0
			5:      # key press and release at 30
				_hold(v, minf(30.0, cap))
				var w := absf(v.angular_velocity.y)
				if tt > 13.0 and tt < 16.0:
					want = 1.0
					if not m.has("log"):
						m.log = []
					m.log.append(w)
				elif tt >= 16.0:
					if not m.has("steady"):
						m.steady = w
						var n := 0
						while n < m.log.size() and m.log[n] < 0.8 * w:
							n += 1
						r.lag = n * TICK
					if w < 0.1 * float(m.steady) and not r.has("back"):
						r.back = tt - 16.0
				done = t > 19.0
		steer[i] = v.ramp_steer(steer[i], want, TICK)
		v.input.steer = steer[i]
	if done:
		_next()


func _report() -> void:
	var cols := ["t30", "t50", "top", "b40", "coast", "r15", "r40", "lag", "back", "slip", "lean"]
	print("LAB %-13s" % "kind" + "".join(cols.map(func(c: String) -> String: return "%7s" % c)))
	for e in row:
		var line := "LAB %-13s" % e[0].kind
		for c: String in cols:
			line += "%7.1f" % e[1][c] if e[1].has(c) else "%7s" % "-"
		print(line)
