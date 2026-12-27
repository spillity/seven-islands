class_name PoliceChase
extends Node3D
## Police jeeps that come after Adi while he is wanted.
##
## They act on what the police know (`heat`), never on where he really is.
## CHASE: some cop has him in sight, so they drive the road graph to him
## (A* on MapData, re-planned every few seconds) and hang on his tail, a
## little slower than what he rides and slower round corners. SEARCH: they
## have lost him, so they go where he was last seen and then nose about
## inside the search circle, siren off, each looking out of its own front.
## Jeeps keep to the road: where he goes on foot, the havaldar gets out and
## runs after him until he is out of breath. Staying close to a stopped Adi,
## or grabbing him on foot, fills `hold`; when it is full he is caught.
## When it is over they switch the lights off and drive away. A jeep that has
## stopped next to him can be stolen at heat 2 or more.
##
## Pinto's men use the same driving with `ram` and no `heat`: they always
## know where he is.

const SPEED := 15.0
const TURN_RATE := 2.2           ## rad/s
const CORNER := 6.0               ## m/s round a right-angled bend
const JEEPS := [0, 1, 2, 2, 3, 4]   ## at three they get clever (roadblocks) instead of many
const TOP := [12.0, 12.5, 13.5, 14.5, 16.0, 17.5]  ## m/s close behind him, by level
const CATCH_UP := 17.0           ## m/s when they know where he is but are far off
const PROWL := 8.0               ## m/s looking for him
const SEE_CHASE := 65.0          ## m a crew sees while it is after him
const SEE_SEARCH := 42.0         ## and while it has to look for him
const SEE_FOOT := 32.0           ## a havaldar on foot
const SEE_DISGUISED := 13.0      ## when he is not on what they look for
const SEE_HIDDEN := 5.0          ## when he is lost in a crowd
const KEEP_SEEN := 0.9           ## s they still have him after he slips behind something
const CATCH_R := 7.0
const CATCH_HOLD := 2.2          ## seconds stopped near a jeep before he is caught
const GRAB_R := 1.9
const GRAB_HOLD := 1.1           ## seconds within a havaldar's reach
const TIRING := [9.0, 24.0]     ## s on his tail before the jeeps start to flag, and until they have
const TIRED := 0.52              ## the speed they have left then
const SEE_TIRED := 28.0          ## m, and how far off they can still pick him out
const DIRECT_R := 28.0
const VISITS := 450              ## junctions looked at per route: ~2 ms at the very worst
const LEAVE_AFTER := 12.0
const CUT_LEVEL := 2             ## from here one jeep tries to get in front of him
const CUT_FAR := 32.0            ## m behind him before that is worth it
const CUT_EVERY := 20.0          ## s between one try and the next
const CUT_LEAD := 7.0            ## s of his driving ahead it aims for
const BLOCK_LEVEL := 3           ## from here they close a street ahead
const BLOCK_FIRST := 18.0        ## s into the chase, and between one and the next
const BLOCK_EVERY := 45.0
const BLOCK_AHEAD := 135.0       ## m
const BLOCK_STAYS := 22.0        ## s
const SEE_BLOCK := 26.0          ## m the men at a roadblock see
const BLOCK_TIRES := 9.0         ## s of chasing that getting through one is worth: the others have to stop for it
const BLOCK_GAP := 3.6           ## m left open: a car just fits
const BOX_IN := 12.0             ## s stopped with a goon's car across his nose before the job is lost
const WIND := 9.0                ## s a havaldar can sprint
const SPRINT := 5.4              ## Adi does 6.0
const PUFFED := 3.3

signal caught
signal radio(what: String)          ## "spot", "cut", "block" or "lost": said over the wireless
signal ran_block                    ## he got through a roadblock
signal rammed(heading: Vector3)     ## a car with `ram` has just hit him

## Pinto's men drive the same way in their own cars, without lights: while he
## moves they ram and drop back, once he stops they box him in (StoryPlay).
var car := "police_jeep"
var ram := false

class Unit:
	var body: AnimatableBody3D
	var lights: PoliceLights
	var heading := Vector3.FORWARD
	var speed := 0.0
	var path := PackedVector3Array()
	var wi := 0
	var replan := 0.0
	var leaving := false
	var leave_t := 0.0
	var back_off := 0.0
	var audio: VehicleAudio
	var post := Vector3.INF      ## searching: the spot it is driving to look at
	var look_t := 0.0            ## and seconds it still stands there
	var plan_for := Vector3.INF
	var crew: Victim             ## the havaldar who got out
	var crew_t := 0.0            ## until another one can
	var moved := 0.0             ## s since it last got anywhere (backs up then)
	var corner := INF            ## m/s for the bend coming up
	var aim := Vector3.ZERO
	var jam := 0.0               ## how long it has been stuck in traffic, on and off
	var reverse_t := 0.0
	var no_way := false          ## no streets lead there
	var away_t := 0.0            ## until it may turn up somewhere else again


## Two jeeps across a street with a gap between them. They belong to the
## crews already after him, so there is one jeep fewer on his tail meanwhile.
class Block:
	var bodies: Array[AnimatableBody3D] = []
	var at := Vector3.ZERO
	var dir := Vector3.FORWARD   ## the way he comes through
	var gap := Vector3.ZERO      ## the middle of the opening
	var age := 0.0
	var passed := false


var block: Block
var units: Array[Unit] = []
var _block_t := BLOCK_FIRST
var _cutter: Unit                ## the jeep on its way round to the front
var _cut_t := 0.0
var _said_t := 0.0
var _knew := false
var target := Vector3.ZERO       ## Adi (or his vehicle)
var target_speed := 0.0
var target_len := 2.0            ## of what he drives, for ramming
var view_dir := Vector3.ZERO
var month := 12
var seen := false                ## some cop can see him
var hold := 0.0                  ## 0..1, how nearly he is caught
var heat: Heat                   ## what they know; null = they always know
var world: Node                  ## the game, for people on foot (null in tests)
var on_foot := false
var hidden := false              ## lost in a crowd: only seen from close by
var blind := false               ## nobody can see him at all (on a train)
var target_top := 0.0            ## top speed of what he drives
var movers: Array = []           ## [{pos, fwd, speed, hw, hl}] other vehicles to steer round
var _seen_t := 0.0
var _stun_t := 0.0
var _tail_t := 0.0               ## s the police have been close behind him
var _tailing := false
var _short_t := 0.0
var _last_dir := Vector3.ZERO    ## the way he was going when last seen
var _last_pos := Vector3.ZERO
var _map: MapData
var _rng := RandomNumberGenerator.new()
var _wanted := 0
var _ray_t := 0.0


func _ready() -> void:
	name = "Police"
	_map = MapData.get_map()
	_rng.seed = 77
	# the first jeep's model and sounds load now, not as the chase starts
	VehicleMeshes.get_mesh(car, 0)
	var warm := VehicleAudio.new()
	warm.setup("horn_air", true)
	add_child(warm)
	warm.queue_free()


## Heat level changed: bring in or send away jeeps so there is one per level.
func set_level(level: int) -> void:
	_wanted = level
	level = mini(level, 4) if ram else _jeeps()
	var active := units.filter(func(u): return not u.leaving)
	while active.size() < level:
		var u := _spawn()
		if u == null:
			break
		active.append(u)
	if level == 0:
		_block_t = BLOCK_FIRST
		for u in units:
			_leave(u)
		hold = 0.0
		seen = false
		_seen_t = 0.0
	else:
		while active.size() > level:
			_leave(active.pop_back())


## How many should be after him: one is away while a street is closed.
func _jeeps() -> int:
	return maxi(1, int(JEEPS[clampi(_wanted, 0, 5)]) - int(block != null)) if _wanted > 0 else 0


func stand_down() -> void:
	set_level(0)


func chasing() -> int:
	return units.filter(func(u): return not u.leaving).size()


## Too surprised to move for a moment: he has just bolted.
func stun(seconds: float) -> void:
	_stun_t = seconds
	hold = 0.0


## Do they know where he is right now?
func knows() -> bool:
	return heat == null or heat.mode == Heat.Mode.CHASE


## Where they think he is.
func believed() -> Vector3:
	return target if knows() else heat.center


func _leave(u: Unit) -> void:
	if u.leaving:
		return
	u.leaving = true
	u.leave_t = 0.0
	u.post = Vector3.INF
	_recall(u)
	u.lights.on = false
	u.audio.set_siren(false)


func _spawn() -> Unit:
	var at := _spawn_point()
	if at.is_empty():
		return null
	var u := Unit.new()
	u.body = AnimatableBody3D.new()
	u.body.name = "PoliceJeep%d" % units.size()
	u.body.sync_to_physics = false
	u.body.collision_layer = 2
	u.body.collision_mask = 0
	u.body.set_meta("goon" if ram else "police", true)
	var size := VehicleMeshes.size_of(car) if ram else Vector3(1.7, 1.9, 4.2)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	u.body.add_child(cs)
	RoadTraffic.join_rail(u.body, size)     # solid to the street, and it to them
	var mi := MeshInstance3D.new()
	mi.mesh = VehicleMeshes.get_mesh(car, 0)
	u.body.add_child(mi)
	var roof := mi.mesh.get_aabb().end.y if mi.mesh != null and mi.mesh.get_surface_count() > 0 else 1.6
	u.lights = PoliceLights.make(roof, -0.2)
	u.lights.visible = not ram
	u.body.add_child(u.lights)
	var au := VehicleAudio.new()
	au.setup("horn_air", true)
	u.body.add_child(au)
	u.audio = au
	add_child(u.body)
	if not ram:
		au.set_siren(true)
	u.heading = at.dir
	_put(u, at.pos)
	u.body.reset_physics_interpolation()
	units.append(u)
	return u


## A lane point 70-190 m from where they think he is, out of his sight.
func _spawn_point() -> Dictionary:
	var r := 190.0
	var about := believed()
	var edges := _map.edges_in_rect(Rect2(about.x - r, about.z - r, r * 2.0, r * 2.0))
	if edges.is_empty():
		return {}
	var fallback := {}
	for attempt in 60:
		var e: int = edges[_rng.randi() % edges.size()]
		if _map.e_rank[e] > 3:
			continue
		var s := _rng.randf_range(0.0, _map.edge_length(e))
		var dir := 1 if _map.e_oneway[e] or _rng.randf() < 0.5 else -1
		var p := _map.lane_point(e, dir, 0, s)
		if not _map.is_land_at(p) or not _map.district_open(p, month):
			continue
		var d := p.distance_to(Vector3(about.x, 0, about.z))
		var off := p.distance_to(Vector3(target.x, 0, target.z))
		if d > ((150.0 if ram else 130.0) if attempt < 40 else r) or off < (110.0 if ram else 70.0) or (off < 115.0 and _in_view(p)):
			continue
		if units.any(func(o: Unit) -> bool: return o.body.global_position.distance_to(p) < 25.0):
			continue
		if movers.any(func(m: Dictionary) -> bool: return _flat(m.pos, p) < float(m.hl) + 4.0):
			continue
		var f: Vector2 = _map.edge_frame(e, s)[1] * float(dir)
		var res := {"pos": p, "dir": Vector3(f.x, 0, f.y)}
		var to := (p - target)
		to.y = 0.0
		if view_dir != Vector3.ZERO and to.normalized().dot(view_dir) > 0.2:
			fallback = res
			continue
		return res
	return fallback


func _put(u: Unit, p: Vector3) -> void:
	u.body.global_transform = _xf(u, p)


func _xf(u: Unit, p: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(u.heading, Vector3.UP), Vector3(p.x, 0.0, p.z))


## Along the street the jeep is on to its end, the shortest way over, and
## along his street to him: never off the tarmac. False when it is not that easy.
func _plan_streets(u: Unit, to: Vector3) -> bool:
	var p := u.body.global_position
	var mine := _map.nearest_road(p, 40.0)
	var his := _map.nearest_road(to, 60.0)
	if mine.is_empty() or his.is_empty() or _map.e_rank[his.e] > 3:
		return false
	u.no_way = false
	var end_s: float = his.s
	if mine.e == his.e:
		_lay(u, mine.e, mine.s, end_s)
		u.path.append(to)
		return true
	var start := _ends(mine, his.pos, u.heading)
	for a: int in start:
		var from := _map.e_b[mine.e] if a > 0 else _map.e_a[mine.e]
		for b: int in _ends(his, _at(from), Vector3.ZERO):
			var last := _map.e_b[his.e] if b > 0 else _map.e_a[his.e]
			var steps := _map.route(from, last, month, 3000 if ram else VISITS, true)
			if steps.is_empty() and from != last:
				continue
			# out by the other end when the way doubles back over the first or last street
			if not steps.is_empty() and steps[0].x == mine.e:
				a = -a
				steps.pop_front()
			if not steps.is_empty() and steps[-1].x == his.e:
				b = -b
				steps.pop_back()
			_lay(u, mine.e, mine.s, _map.edge_length(mine.e) if a > 0 else 0.0)
			for st in steps:
				var l := _map.edge_length(st.x)
				_lay(u, st.x, 0.0 if st.y > 0 else l, l if st.y > 0 else 0.0)
			_lay(u, his.e, _map.edge_length(his.e) if b > 0 else 0.0, end_s)
			u.path.append(to)
			return true
	u.no_way = true
	u.path.append(to)
	return true


func _at(n: int) -> Vector3:
	return Vector3(_map.node_pos[n].x, 0.0, _map.node_pos[n].y)


## Both ends of a street (1 = its far end), the better one to go by first.
func _ends(on: Dictionary, to: Vector3, heading: Vector3) -> Array[int]:
	var l := _map.edge_length(on.e)
	var way := (on.dir as Vector3).dot(heading)
	var fore := l - float(on.s) + _flat(_at(_map.e_b[on.e]), to) + maxf(0.0, -way) * 25.0
	var back := float(on.s) + _flat(_at(_map.e_a[on.e]), to) + maxf(0.0, way) * 25.0
	var first := 1 if fore <= back else -1
	return [first, -first]


## Lane points every 8 m along street `e`, from `s0` (left out) to `s1`.
func _lay(u: Unit, e: int, s0: float, s1: float) -> void:
	var dir := 1 if s1 >= s0 else -1
	var n := maxi(1, int(absf(s1 - s0) / 8.0))
	for i in range(1, n + 1):
		u.path.append(_map.lane_point(e, dir, 0, lerpf(s0, s1, float(i) / float(n))))


func _plan(u: Unit, target: Vector3) -> void:
	u.plan_for = target
	u.path = PackedVector3Array()
	u.wi = 0
	if _plan_streets(u, target):
		return
	var a := _map.node_near(u.body.global_position)
	# the nearest node can be on a divided road with no way across; try a
	# few around Adi and take the shortest drive
	var steps: Array[Vector2i] = []
	var best := INF
	for b in _map.nodes_near(target, 90.0, 4):
		# a street with no way in would otherwise be searched for all over town
		var r := _map.route(a, b, month, 3000 if ram else VISITS, true)
		if r.is_empty() and a != b:
			continue
		var cost := _map.route_length(r) + Vector2(target.x, target.z).distance_to(_map.node_pos[b]) * 2.0
		if cost < best:
			best = cost
			steps = r
		if not ram and best < INF:
			break                    # near enough: this runs in the middle of a chase
	u.no_way = best == INF
	for st: Vector2i in steps:
		var L := _map.edge_length(st.x)
		var n := maxi(1, int(L / 8.0))
		for i in range(1, n + 1):
			var s := L * float(i) / float(n)
			u.path.append(_map.lane_point(st.x, st.y, 0, s if st.y > 0 else L - s))
	u.path.append(target)
	# start from the path point nearest the jeep, then aim one past it, so a
	# re-plan never sends it back to a junction it already passed
	var p := u.body.global_position
	var bi := 0
	var bd := INF
	for i in mini(u.path.size(), 12):
		var d := Vector2(u.path[i].x - p.x, u.path[i].z - p.z).length()
		if d < bd:
			bd = d
			bi = i
	u.wi = mini(bi + 1, u.path.size() - 1)


func _physics_process(delta: float) -> void:
	if _map == null:
		return
	if ram:
		_chase_ram(delta)
		return
	_stun_t = maxf(0.0, _stun_t - delta)
	_look(delta)
	_tail_t = _tail_t + delta if _tailing else maxf(0.0, _tail_t - delta * 0.35)
	_tailing = false
	# a jeep was wrecked or stolen, or there was no street to send one from
	_short_t = _short_t + delta if chasing() < _jeeps() else 0.0
	if _short_t > 6.0:
		_short_t = 0.0
		set_level(_wanted)
	_tactics(delta)
	var near := 0.0                  # how fast he is being caught, per second
	for u in units.duplicate():
		var p: Vector3 = u.body.global_position
		var d := _flat(p, target)
		u.crew_t = maxf(0.0, u.crew_t - delta)
		u.away_t = maxf(0.0, u.away_t - delta)
		if u.leaving:
			u.leave_t += delta
			if d > 120.0 or u.leave_t > LEAVE_AFTER and not _in_view(p):
				units.erase(u)
				u.body.queue_free()
				continue
			_leave_street(u, delta)
			continue
		if (_too_far(u, p) or _jammed(u, p, d)) and u.away_t <= 0.0:
			_come_round(u)
			continue
		if _stun_t > 0.0:
			_drive(u, delta, p + u.heading * 10.0, 0.0)
			continue
		if knows():
			_chase(u, delta, p, d)
			if d < CATCH_R and u.speed < 3.5 and target_speed < (2.0 if on_foot else 3.0) and seen:
				near = maxf(near, 1.0 / CATCH_HOLD)
		else:
			_search(u, delta, p)
		near = maxf(near, _on_foot(u, delta, d))
	if near > 0.0 and _wanted > 0:
		hold += delta * near
		if hold >= 1.0:
			hold = 0.0
			caught.emit()
	else:
		hold = maxf(0.0, hold - delta * 1.2)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _in_view(p: Vector3) -> bool:
	var to := p - target
	to.y = 0.0
	return to.length() < 15.0 or (to.length() < 120.0 and view_dir != Vector3.ZERO and to.normalized().dot(view_dir) > 0.3)


# ------------------------------------------------------------------ eyes

func _look(delta: float) -> void:
	_seen_t = maxf(0.0, _seen_t - delta)
	_ray_t -= delta
	if _ray_t <= 0.0:
		_ray_t = 0.2
		for w: Array in _watchers():
			if can_see(w[0], w[1], w[2], w[3]):
				_seen_t = KEEP_SEEN
				break
	seen = _seen_t > 0.0 and not blind
	if knows():
		var step := target - _last_pos
		step.y = 0.0
		if step.length() > 0.02 and step.length() < 3.0:
			_last_dir = step.normalized()
		_last_pos = target


## 0 fresh, 1 worn out: the longer they hang on, the better his chances.
func tiredness() -> float:
	return clampf((_tail_t - TIRING[0]) / (TIRING[1] - TIRING[0]), 0.0, 1.0)


## Everyone on duty near him: [eye, facing, range, cone].
func _watchers() -> Array:
	var out := []
	var hot := knows()
	var far := lerpf(SEE_CHASE, SEE_TIRED, tiredness())
	for u in units:
		if not u.leaving:
			out.append([u.body.global_position, u.heading, far if hot else SEE_SEARCH, 0.0 if hot else 0.45])
	if block != null:
		out.append([block.at, -block.dir, SEE_BLOCK, 0.0])
	if world != null:
		for v: Victim in world.combat.hostiles:
			if v.is_police() and v.is_alive():
				out.append([v.global_position, -v.global_basis.z, far if v.armed != "" and hot else SEE_FOOT * lerpf(1.0, 0.65, tiredness()), 0.0 if hot else 0.35])
	return out


## Could a cop at `from`, facing `fwd`, make him out? `cone` is the cosine of
## how far to the side he still looks.
func can_see(from: Vector3, fwd: Vector3, reach: float, cone: float) -> bool:
	if blind:
		return false
	if hidden:
		reach = minf(reach, SEE_HIDDEN)
	elif heat != null and not heat.known:
		reach = minf(reach, SEE_DISGUISED)
	var to := target - from
	to.y = 0.0
	var d := to.length()
	if d > reach:
		return false
	if d > 4.0 and Vector3(fwd.x, 0, fwd.z).normalized().dot(to / d) < cone:
		return false
	return _clear(from, target)


# ------------------------------------------------------------------ driving

func _too_far(u: Unit, p: Vector3) -> bool:
	return _flat(p, believed()) > (230.0 if knows() else 150.0 + heat.radius()) and not _in_view(p)


## Stuck behind traffic somewhere he can't see: that crew is out of it.
func _jammed(u: Unit, p: Vector3, d: float) -> bool:
	return u.jam > 3.0 and d > (90.0 if ram else 45.0) and not _in_view(p)


## Another crew joins in from nearer by.
func _come_round(u: Unit) -> void:
	u.away_t = 7.0
	u.jam = 0.0
	var at := _spawn_point()
	if at.is_empty():
		return
	u.heading = at.dir
	u.speed = 6.0
	_put(u, at.pos)
	u.body.reset_physics_interpolation()
	u.path = PackedVector3Array()
	u.post = Vector3.INF


## The road point nearest to `p` when he is somewhere a jeep can't go.
func _kerb(p: Vector3) -> Vector3:
	var r := _map.nearest_road(p, 60.0)
	if r.is_empty() or float(r.dist) < _map.e_w[r.e] * 0.5 + 1.0:
		return p
	var side: Vector3 = p - r.pos
	side.y = 0.0
	return r.pos + side.normalized() * maxf(0.0, _map.e_w[r.e] * 0.5 - 1.2)


func _chase(u: Unit, delta: float, p: Vector3, d: float) -> void:
	u.post = Vector3.INF
	var goal := _kerb(target)
	if u == _cutter:
		goal = _front(d)
	var gd := _flat(p, goal)
	var aim := goal
	if gd > DIRECT_R or not _clear(p, goal):
		aim = _follow_path(u, delta, p, goal)
	var level := clampi(_wanted, 0, 5)
	var want: float = CATCH_UP
	if u.crew != null and on_foot and d < 60.0:
		_drive(u, delta, p + u.heading * 10.0, 0.0)      # the driver waits for his havaldar
		return
	if u == _cutter and target_top > 0.0:
		want = minf(want, target_top)      # on a scooter he still has a chance
	if d < 45.0:
		_tailing = true
	if d < 60.0 and u != _cutter:
		var top: float = TOP[level] * lerpf(1.0, TIRED, tiredness())
		if on_foot:                  # nosing along behind a runner: they lose patience
			top = lerpf(9.0, 3.6, tiredness())
		if not on_foot and target_top > 0.0:
			top = minf(top, target_top * 0.94 * top / float(TOP[level]))
		var gap := 8.0 + target_len * 0.5 + 7.0 * units.find(u)
		if target_speed < (2.0 if on_foot else 3.0):
			gap = 5.0 + target_len * 0.5 if gd >= d - 1.0 else 1.5      # draw up beside him
		want = clampf(target_speed + (d - gap) * 0.5, 0.0, top) if gd >= d - 1.0 else clampf((gd - 1.5) * 0.8, 0.0, top)
	_drive(u, delta, aim, want)


func _follow_path(u: Unit, delta: float, p: Vector3, goal: Vector3) -> Vector3:
	u.replan -= delta
	if u.replan <= 0.0 or u.path.is_empty() or _flat(goal, u.plan_for) > 45.0:
		u.replan = 3.0
		_plan(u, goal)
	while u.wi < u.path.size() - 1 and (_flat(u.path[u.wi], p) < 4.0 or _passed(u, p)):
		u.wi += 1
	u.corner = _corner_speed(u, p)
	if u.no_way and not ram and _flat(p, goal) > 30.0:
		if not _in_view(p) and u.away_t <= 0.0:
			_come_round(u)           # another crew tries from another street
		return p + u.heading * 0.4   # never straight through the houses
	return u.path[u.wi] if u.wi < u.path.size() else goal


## Whether the jeep is already past the path point it is aiming at.
func _passed(u: Unit, p: Vector3) -> bool:
	var leg := u.path[u.wi + 1] - u.path[u.wi]
	leg.y = 0.0
	return _flat(u.path[u.wi], p) < 9.0 and (p - u.path[u.wi]).dot(leg) > 0.0


## How fast it may go now to make the bends in the next 30 m without swinging
## off the road.
func _corner_speed(u: Unit, p: Vector3) -> float:
	var top := INF
	var way := _flat(p, u.path[u.wi]) if u.wi < u.path.size() else 0.0
	var i := u.wi
	var into := u.heading
	while i < u.path.size() - 1 and way < 30.0:
		var leg := u.path[i + 1] - u.path[i]
		leg.y = 0.0
		if leg.length() > 0.5:
			var bend := absf(into.signed_angle_to(leg, Vector3.UP))
			if bend > 0.35:
				var v := lerpf(14.0 if ram else 11.0, CORNER * (1.6 if ram else 1.0), clampf((bend - 0.35) / 0.9, 0.0, 1.0))
				top = minf(top, sqrt(v * v + 14.0 * maxf(way - 3.0, 0.0)))
			into = leg.normalized()
		way += leg.length()
		i += 1
	return top


## Lost him: first the way he was heading, then any street in the circle.
func _search(u: Unit, delta: float, p: Vector3) -> void:
	if u.look_t > 0.0:
		u.look_t -= delta
		_drive(u, delta, p + u.heading * 10.0, 0.0)
		return
	if u.post == Vector3.INF:
		u.post = _next_post(u)
		u.path = PackedVector3Array()
	var left := _flat(p, u.post)
	if left < 7.0:
		u.post = Vector3.INF
		u.look_t = _rng.randf_range(0.6, 2.0)
		return
	var outside := _flat(p, heat.center) > heat.radius() + 25.0
	_drive(u, delta, _follow_path(u, delta, p, u.post), minf(SPEED if outside else PROWL, 2.0 + left * 0.6))


func _next_post(u: Unit) -> Vector3:
	var c := heat.center
	var first := units.all(func(o: Unit) -> bool: return o == u or o.post == Vector3.INF)
	if first and _flat(u.body.global_position, c) > 25.0:
		var guess := _map.nearest_road(c + _last_dir * 14.0, 40.0)
		if not guess.is_empty():
			return guess.pos
	var r := maxf(heat.radius(), 40.0) * 0.9
	var edges := _map.edges_in_rect(Rect2(c.x - r, c.z - r, r * 2.0, r * 2.0))
	for attempt in 12:
		if edges.is_empty():
			break
		var e: int = edges[_rng.randi() % edges.size()]
		var q := _map.edge_point(e, _rng.randf() * _map.edge_length(e))
		if _map.e_rank[e] <= 3 and _flat(q, c) < r and _flat(q, u.body.global_position) > 15.0 and _map.district_open(q, month):
			return Vector3(q.x, 0, q.z)
	return c


## Off he goes, down the road he is on, with the lights out.
func _leave_street(u: Unit, delta: float) -> void:
	var p := u.body.global_position
	if u.post == Vector3.INF or _flat(p, u.post) < 8.0:
		var far := p + (p - target).normalized() * 160.0
		var r := _map.nearest_road(far, 120.0)
		u.post = r.pos if not r.is_empty() else p + u.heading * 100.0
		u.replan = 0.0
	_drive(u, delta, _follow_path(u, delta, p, u.post), SPEED * 0.6)


# ------------------------------------------------------------------ cutting him off

func _say(what: String) -> void:
	if _said_t <= 0.0:
		_said_t = 6.0
		radio.emit(what)


## Who goes round to the front, and when a street gets closed.
func _tactics(delta: float) -> void:
	_said_t = maxf(0.0, _said_t - delta)
	if _wanted > 0 and knows() != _knew:
		_say("spot" if knows() else "lost")
	_knew = knows()
	_tend_block(delta)
	var driving := knows() and not on_foot and not blind and target_speed > 6.0
	if _cutter != null and (not units.has(_cutter) or _cutter.leaving or not driving or _wanted < CUT_LEVEL):
		_cutter = null
	if not driving:
		return
	_cut_t = maxf(0.0, _cut_t - delta)
	if _cutter == null and _wanted >= CUT_LEVEL and _cut_t <= 0.0:
		var active := units.filter(func(u: Unit) -> bool: return not u.leaving and u.crew == null)
		if active.size() >= 2:       # somebody stays behind him
			active.sort_custom(func(a: Unit, b: Unit) -> bool: return _flat(a.body.global_position, target) < _flat(b.body.global_position, target))
			if _flat(active[-1].body.global_position, target) > CUT_FAR:
				_cutter = active[-1]
				_cutter.replan = 0.0
				_say("cut")
	if _wanted >= BLOCK_LEVEL and block == null:
		_block_t -= delta
		if _block_t <= 0.0:
			_block_t = 3.0           # no good street: look again soon
			_close_street()


## Where the cutter drives to: on his road, some way in front of him. Close
## to him it turns in from there like the others.
func _front(d: float) -> Vector3:
	if d < 16.0:
		_cutter = null
		_cut_t = CUT_EVERY
		return _kerb(target)
	var on := ahead(clampf(target_speed * CUT_LEAD, 40.0, 110.0))
	return on.pos if not on.is_empty() else _kerb(target)


## The street `dist` metres further on if he keeps going as straight as he
## can: {pos, dir, e, s}, or {} when he is off the road.
func ahead(dist: float) -> Dictionary:
	var on := _map.nearest_road(target, 18.0)
	if on.is_empty() or _last_dir == Vector3.ZERO:
		return {}
	var e: int = on.e
	var way := 1 if (on.dir as Vector3).dot(_last_dir) >= 0.0 else -1
	var s: float = on.s
	for hop in 12:
		var l := _map.edge_length(e)
		var room := l - s if way > 0 else s
		if room >= dist:
			s += dist * way
			var f: Vector2 = _map.edge_frame(e, s)[1] * float(way)
			var p := _map.edge_point(e, s)
			return {"pos": Vector3(p.x, 0, p.z), "dir": Vector3(f.x, 0, f.y), "e": e, "s": s}
		dist -= room
		var node := _map.e_b[e] if way > 0 else _map.e_a[e]
		var here: Vector2 = _map.edge_frame(e, l if way > 0 else 0.0)[1] * float(way)
		var best := Vector2i(-1, 0)
		var straight := -INF
		for n: Vector2i in _map.node_out[node]:
			if n.x == e or _map.e_rank[n.x] > 3 or not _map.district_open(_map.edge_point(n.x, _map.edge_length(n.x) * 0.5), month):
				continue
			var out: Vector2 = _map.edge_frame(n.x, 0.0 if n.y > 0 else _map.edge_length(n.x))[1] * float(n.y)
			if here.dot(out) > straight:
				straight = here.dot(out)
				best = n
		if best.x < 0:
			return {}
		e = best.x
		way = best.y
		s = 0.0 if way > 0 else _map.edge_length(e)
	return {}


## Two jeeps side on over the street he is heading down, if he can't see them
## being put there.
func _close_street() -> bool:
	var on := ahead(BLOCK_AHEAD)
	if on.is_empty() or _flat(on.pos, target) < 80.0:
		return false
	var w: float = _map.e_w[on.e]
	if w < 6.0 or w > 15.0 or on.s < 12.0 or on.s > _map.edge_length(on.e) - 12.0:
		return false
	if _clear(on.pos, target) and _in_view(on.pos) and _flat(on.pos, target) < 110.0:
		return false
	if movers.any(func(m: Dictionary) -> bool: return _flat(m.pos, on.pos) < float(m.hl) + 7.0):
		return false
	var b := Block.new()
	b.at = on.pos
	b.dir = on.dir
	var right := b.dir.cross(Vector3.UP).normalized()
	# the opening is nearer one side, so it has to be looked for
	var open_at := (w * 0.5 - BLOCK_GAP * 0.5 - 0.3) * (1.0 if _rng.randf() < 0.5 else -1.0) * _rng.randf_range(0.3, 1.0)
	b.gap = on.pos + right * open_at
	for side: float in [1.0, -1.0]:
		var edge := w * 0.5 * side
		var from := open_at + BLOCK_GAP * 0.5 * side
		if (edge - from) * side < 0.9:
			continue                 # no room for one here, and no way past either
		var jeep := _parked_jeep()
		# slanted, nose towards the opening, its near end on the line
		var turn := b.dir.rotated(Vector3.UP, 1.15 * side)
		var reach := absf(turn.dot(right)) * 2.1 + absf(turn.dot(b.dir)) * 0.85
		jeep.global_transform = Transform3D(Basis.looking_at(turn, Vector3.UP), on.pos + right * (from + reach * side))
		jeep.reset_physics_interpolation()
		b.bodies.append(jeep)
	block = b
	if OS.get_cmdline_user_args().has("--cops-trace"):
		print("BLOCK up at %.0f m, road %.1f m, gap %.1f m off" % [_flat(b.at, target), w, open_at])
	var active := units.filter(func(u: Unit) -> bool: return not u.leaving and u != _cutter)
	if active.size() > 1:
		active.sort_custom(func(a: Unit, c: Unit) -> bool: return _flat(a.body.global_position, target) < _flat(c.body.global_position, target))
		_leave(active[-1])
	_said_t = 0.0
	_say("block")
	return true


func _parked_jeep() -> AnimatableBody3D:
	var size := Vector3(1.7, 1.9, 4.2)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("police", true)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	RoadTraffic.join_rail(body, size)
	var mi := MeshInstance3D.new()
	mi.mesh = VehicleMeshes.get_mesh("police_jeep", 0)
	body.add_child(mi)
	var lights := PoliceLights.make(mi.mesh.get_aabb().end.y if mi.mesh != null and mi.mesh.get_surface_count() > 0 else 1.6, -0.2)
	body.add_child(lights)
	add_child(body)
	return body


func _tend_block(delta: float) -> void:
	if block == null:
		return
	block.age += delta
	var gone := (target - block.at).dot(block.dir)
	if not block.passed and gone > 3.0 and gone < 14.0 and _flat(target, block.at) < 16.0:
		block.passed = true
		_tail_t += BLOCK_TIRES
		if not on_foot:
			ran_block.emit()
	if (block.passed or block.age > BLOCK_STAYS or _wanted < BLOCK_LEVEL) \
			and (not _in_view(block.at) and _flat(block.at, target) > 30.0 or _flat(block.at, target) > 170.0):
		open_street()


func open_street() -> void:
	if block == null:
		return
	for b in block.bodies:
		b.queue_free()
	block = null
	_block_t = BLOCK_EVERY


# ------------------------------------------------------------------ on foot

## The havaldar of this jeep. Returns how fast he is catching Adi, per second.
func _on_foot(u: Unit, delta: float, d: float) -> float:
	if world == null or _wanted > Heat.STREET_MAX:
		return 0.0
	var v := u.crew
	if v != null and (not is_instance_valid(v) or not v.in_use or not v.is_alive()):
		u.crew = null
		u.crew_t = 14.0
		return 0.0
	if v == null:
		if on_foot and knows() and seen and d < 24.0 and u.speed < 4.0 and u.crew_t <= 0.0 \
				and units.reduce(func(n: int, o: Unit) -> int: return n + int(o.crew != null), 0) < (1 if _wanted < 3 else 2):
			var side := u.body.global_basis.x * 1.7
			if _map.in_building(u.body.global_position + side, 0.4):
				side = -side
			v = world.combat.spawn_hostile("constable", u.body.global_position + side + Vector3(0, 0.2, 0))
			v.wind = WIND
			u.crew = v
			_whistle(v.global_position)
		return 0.0
	var gap := _flat(v.global_position, target)
	# he drove off, or they have been out here long enough: back to the jeep
	if (not on_foot and gap > 22.0) or gap > 38.0:
		_recall(u)
		return 0.0
	if _stun_t > 0.0:
		v.pace = 0.0
		return 0.0
	if knows():
		v.goal = target
		var close := gap < 14.0
		if gap < 30.0:
			_tailing = true
		if v.wind > 0.0:
			v.pace = SPRINT
			v.wind -= delta
			if v.wind <= 0.0:
				world.hud.toast("हाफ़... हाफ़... The havaldar is out of breath.", 2.0)
				v.wind = -7.0
		else:
			v.pace = PUFFED if close or v.wind > -6.5 else SPRINT * 0.8
			v.wind += delta
			if v.wind >= 0.0:
				v.wind = WIND * 0.6
	else:
		v.pace = 2.0
		if _flat(v.global_position, v.goal) < 2.5 or v.age > v.goal_until:
			var a := _rng.randf() * TAU
			v.goal = heat.center + _last_dir * 10.0 + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(4.0, 26.0)
			v.goal_until = v.age + 9.0
	return 1.0 / GRAB_HOLD if on_foot and seen and gap < (GRAB_R if target_speed > 1.0 else 3.0) and v.age > 1.0 else 0.0


func _recall(u: Unit) -> void:
	if u.crew != null and is_instance_valid(u.crew):
		world.combat.walk_off(u.crew)
	u.crew = null
	u.crew_t = 5.0


func _whistle(at: Vector3) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.sfx("whistle_police", at + Vector3(0, 1.5, 0))
		audio.bark("cop_chase", at + Vector3(0, 1.4, 0), 2.0)


# ------------------------------------------------------------------ Pinto's cars

func _chase_ram(delta: float) -> void:
	seen = false
	_ray_t -= delta
	var check_rays := _ray_t <= 0.0
	if check_rays:
		_ray_t = 0.25
	var near_stopped := false
	for u in units.duplicate():
		var p: Vector3 = u.body.global_position
		var d := _flat(p, target)
		u.away_t = maxf(0.0, u.away_t - delta)
		if u.leaving:
			u.leave_t += delta
			if d > 120.0 or u.leave_t > LEAVE_AFTER:
				units.erase(u)
				u.body.queue_free()
				continue
			_drive(u, delta, p + u.heading * 20.0, SPEED * 0.6)
			continue
		if (d > 155.0 and not _in_view(p) or d > 280.0 or _jammed(u, p, d)) and u.away_t <= 0.0:
			_come_round(u)
			continue
		var sees := d < 100.0 and (_clear(p, target) if check_rays else _was_seen)
		seen = seen or sees
		var goal := target if d < DIRECT_R and sees else _follow_path(u, delta, p, target)
		# room to turn round in when he has stopped
		var want := _ram_speed(u, d, delta) if target_speed > 2.5 else (SPEED if d > 30.0 else clampf((d - 10.0 - target_len * 0.5) * 0.8, -3.0, SPEED))
		_drive(u, delta, goal, want)
		if d < 14.0 and u.speed < 1.0:
			near_stopped = true
	if check_rays:
		_was_seen = seen
	if near_stopped and target_speed < 2.0 and _wanted > 0:
		hold += delta / BOX_IN
		if hold >= 1.0:
			hold = 0.0
			caught.emit()
	else:
		hold = maxf(0.0, hold - delta / 4.0)


## Quick when far, a few m/s faster than him when near until it touches, then
## some seconds of dropping back so he gets a chance to swing away.
func _ram_speed(u: Unit, d: float, delta: float) -> float:
	u.back_off = maxf(0.0, u.back_off - delta)
	if u.back_off > 0.0:
		return target_speed * 0.55
	if d < target_len * 0.5 + 2.9:
		u.back_off = 3.0
		rammed.emit(u.heading)
	return minf(target_speed + 4.5, SPEED * 1.35) if d < 40.0 else SPEED * 1.35


var _was_seen := false


func _clear(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.3, 0), to + Vector3(0, 1.0, 0), 1)
	return space.intersect_ray(q).is_empty()


func _drive(u: Unit, delta: float, goal: Vector3, want: float) -> void:
	var p := u.body.global_position
	if u.reverse_t > 0.0:
		u.reverse_t -= delta
		u.speed = move_toward(u.speed, -3.0, 8.0 * delta)
		if not ram and u.speed < -0.5:         # swinging the nose round as it goes
			u.heading = u.heading.rotated(Vector3.UP, clampf(u.heading.signed_angle_to((u.aim - p) * Vector3(1, 0, 1), Vector3.UP), -0.9 * delta, 0.9 * delta)).normalized()
		_step(u, delta, p)
		return
	var asked := want
	want = minf(want, u.corner)
	u.corner = INF
	u.aim = goal
	var round := _round_others(u, p, goal, want)
	goal = round[0]
	want = round[1]
	var to := goal - p
	to.y = 0.0
	if to.length() > 0.5:
		var ang := u.heading.signed_angle_to(to.normalized(), Vector3.UP)
		# no turning on the spot: the wheels have to roll
		var rate := TURN_RATE * (1.0 if ram else clampf(absf(u.speed) / 4.0, 0.15, 1.0))
		u.heading = u.heading.rotated(Vector3.UP, clampf(ang, -rate * delta, rate * delta)).normalized()
		if absf(ang) > 1.2:
			want = minf(want, 5.0)
		elif absf(ang) > 0.4 and not ram:
			want = minf(want, 8.0)
	u.speed = move_toward(u.speed, want, (4.0 if want > u.speed else 9.0) * delta)
	_step(u, delta, p)
	# nose against something for a while: back off and think again
	u.moved = u.moved + delta if asked > 3.0 and absf(u.speed) < 0.7 else 0.0
	u.jam = u.jam + delta if asked > 3.0 and absf(u.speed) < 0.7 else maxf(0.0, u.jam - delta * maxf(u.speed, 0.0) * 0.25)
	if u.moved > 2.5:
		u.moved = 0.0
		u.reverse_t = 1.2
		u.replan = 0.0


func _step(u: Unit, delta: float, p: Vector3) -> void:
	var q := p + u.heading * u.speed * delta
	if not ram:
		if _map.in_building(q, 0.7) and not _map.in_building(p, 0.7):
			u.speed = 0.0            # cut the corner too fine: back up and go round
			q = p
	var xf := _xf(u, q)
	if not RoadTraffic.may_move(u.body, xf):      # never through anybody else
		# scrape past if there is room to one side
		var old := u.heading
		for a: float in [0.35, -0.35, 0.8, -0.8]:
			var way := old.rotated(Vector3.UP, a)
			var by := p + way * u.speed * 0.6 * delta
			u.heading = old.rotated(Vector3.UP, signf(a) * 1.5 * delta)
			if absf(u.speed) > 0.3 and not (not ram and _map.in_building(by, 0.7)) and RoadTraffic.may_move(u.body, _xf(u, by)):
				u.speed = move_toward(u.speed, 0.0, 14.0 * delta) if absf(u.speed) > 3.0 else u.speed
				u.body.global_transform = _xf(u, by)
				return
		u.heading = old
		u.speed = 0.0
		xf = _xf(u, p)
		if not RoadTraffic.may_move(u.body, xf):  # no room even to turn
			u.heading = -u.body.global_basis.z
			return
	u.body.global_transform = xf


## Swing out round the slowest thing in the way, or fall in behind it.
func _round_others(u: Unit, p: Vector3, goal: Vector3, want: float) -> Array:
	var fwd := u.heading
	var right := fwd.cross(Vector3.UP)
	var reach := 9.0 + maxf(u.speed, 0.0) * 1.1
	var best := {}
	var best_a := reach
	for m: Dictionary in movers:
		var rel: Vector3 = m.pos - p
		var ahead := rel.dot(fwd)
		if ahead < 1.0 or ahead - m.hl > best_a or absf(rel.y) > 3.0:
			continue
		var across := absf((m.fwd as Vector3).dot(right))
		var half: float = lerpf(m.hw, m.hl, across) + 0.95
		if absf(rel.dot(right)) < half:
			best_a = ahead - lerpf(m.hl, m.hw, across)
			best = {"m": m, "lat": rel.dot(right), "half": half, "ahead": ahead}
	for o in units:
		if o == u:
			continue
		var rel := o.body.global_position - p
		var ahead := rel.dot(fwd)
		if ahead > 0.0 and ahead - 2.1 < best_a and absf(rel.dot(right)) < 1.9:
			want = minf(want, maxf(0.0, o.speed + (ahead - 7.0) * 0.6))
	if best.is_empty():
		return [goal, want]
	var pace: float = (best.m.fwd as Vector3).dot(fwd) * float(best.m.speed)
	for side: float in ([1.0, -1.0] if best.lat < 0.6 else [-1.0, 1.0]):
		var lat: float = best.lat + side * (best.half + 0.35)
		var q: Vector3 = p + fwd * best.ahead + right * lat
		var r := _map.nearest_road(q, 14.0)
		if r.is_empty() or float(r.dist) > _map.e_w[r.e] * 0.5 + (2.4 if ram else 0.8):      # goons take the pavement
			continue
		if movers.any(func(m: Dictionary) -> bool: return m != best.m and _flat(m.pos, q) < float(m.hl) + 1.6):
			continue
		if best_a < 4.5:             # too close to swing out at speed
			want = minf(want, maxf(2.5, pace + 1.0))
		return [q, minf(want, maxf(9.0, pace + 5.0))]
	return [goal, minf(want, maxf(0.0, pace + (best_a - 4.5) * 0.8))]


## The jeep Adi could jump into: stopped, within `r`.
func stealable(p: Vector3, r := 3.5) -> Unit:
	for u in units:
		if not u.leaving and u.speed < 1.5 and u.body.global_position.distance_to(p) < r:
			return u
	return null


## Takes a jeep off the road for a drivable police_jeep to stand in for it.
func take(u: Unit) -> Transform3D:
	var xf := u.body.global_transform
	_recall(u)
	units.erase(u)
	u.body.queue_free()
	return xf


## Jeeps with the siren on, for traffic to pull over: [{pos, fwd}].
func siren_list() -> Array:
	var out := []
	for u in units:
		if not u.leaving and (ram or knows()):
			out.append({"pos": u.body.global_position, "fwd": u.heading})
	return out


func is_police(body: Node) -> bool:
	return body != null and body.has_meta("police")
