class_name TempoDeliveries
extends Node3D
## Bail deliveries: in the delivery tempo outside missions, four crates are
## roped on top and there is a drop somewhere in the district. The crates
## are loose physics bodies: brake hard or take a corner too fast and they
## slide off. Pay is a base fee plus a share per crate that arrives.

const CRATES := 4
const CRATE := Vector3(0.55, 0.45, 0.55)
const CRATE_KG := 12.0
const DROP_R := 12.0
const BASE_PAY := 60
const PER_CRATE := 35
const LOST_R := 2.6              ## a crate this far off the roof is gone

signal delivered(pay: int, kept: int)

var month := 6
var dest := Vector3.ZERO
var active := false
var crates: Array[RigidBody3D] = []
var lost := 0
var toast_fn: Callable = Callable()
var _seed := 3
var _v: Vehicle
var _mat: StandardMaterial3D
var _wait := 0.0
var _resting := false            ## no new load until he has been out of the tempo


## A mission has started: the side job is over without a word, and stays away
## until Adi next climbs into a tempo.
func put_away() -> void:
	if active:
		_finish(false)
	_resting = true


func _ready() -> void:
	name = "TempoDeliveries"
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.62, 0.45, 0.26)


func objective_text() -> String:
	return "Bail delivery: %d of %d crates aboard. Drive gently." % [kept(), CRATES] if active else ""


func update(delta: float, v: Vehicle, allowed: bool) -> void:
	var in_tempo := v != null and v.kind == "tempo" and allowed
	if v == null or v.kind != "tempo":
		_resting = false
	if _resting:
		return
	if not in_tempo:
		if active and (v == null or v != _v):
			_say("Crates abandoned. Seth won't be happy.")
			_finish(false)
		return
	_wait -= delta
	if not active:
		if _wait <= 0.0:
			_load(v)
		return
	for c in crates:
		if c.has_meta("lost"):
			continue
		var local := _v.to_local(c.global_position)
		if Vector2(local.x, local.z).length() > LOST_R or local.y < 0.6:
			c.set_meta("lost", true)
			lost += 1
			_say(["गया! एक क्रेट गिर गया।", "Arre, maal gir gaya!", "ब्रेक धीरे, भाई!"][lost % 3])
	if Vector2(v.global_position.x - dest.x, v.global_position.z - dest.z).length() < DROP_R and absf(v.speed()) < 1.5:
		var k := kept()
		var pay := BASE_PAY + PER_CRATE * k if k > 0 else 0
		delivered.emit(pay, k)
		_finish(true)


func kept() -> int:
	return crates.size() - lost


func _load(v: Vehicle) -> void:
	_v = v
	_seed += 1
	dest = Places.random_drop(v.global_position, 400.0, 1100.0, month, _seed * 13 + 1)
	if dest.distance_to(v.global_position) < 100.0:
		_wait = 3.0               # nowhere to go from here: try again shortly
		return
	_load_at(v, dest)


func _load_at(v: Vehicle, to: Vector3) -> void:
	_v = v
	dest = to
	lost = 0
	var top := v.profile.box.y + 0.4 * (v.profile.rest / 0.45)
	var xf := v.global_transform
	for i in CRATES:
		var rb := RigidBody3D.new()
		rb.name = "Crate%d" % i
		rb.mass = CRATE_KG
		rb.collision_layer = 64
		rb.collision_mask = 1 | 8 | 64
		var pm := PhysicsMaterial.new()
		pm.friction = 0.28
		pm.rough = true              # grips the roof although the bodywork itself is slippery
		rb.physics_material_override = pm
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = CRATE
		cs.shape = bs
		rb.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = CRATE
		bm.material = _mat
		mi.mesh = bm
		rb.add_child(mi)
		add_child(rb)
		var off := Vector3(-0.32 + 0.64 * (i % 2), top + CRATE.y * 0.5 + 0.02, 0.2 + 0.7 * (i / 2))
		rb.global_transform = Transform3D(xf.basis, xf * off)
		rb.linear_velocity = v.linear_velocity
		crates.append(rb)
	active = true
	_say("Four crates on top. Drop at the marker, and go easy on the brakes.")


func _finish(_ok: bool) -> void:
	for c in crates:
		c.queue_free()
	crates.clear()
	active = false
	_wait = 4.0


func _say(t: String) -> void:
	if toast_fn.is_valid():
		toast_fn.call(t, 2.5)
