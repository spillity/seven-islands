class_name Humanoid
extends Node3D
## A person with a 20-bone skeleton, one painted body (PeopleLooks: a mesh per
## kind of person, coloured per instance) and an AnimationTree blending idle,
## walk and run.
##
## The model faces -Z (Godot forward). 1.7m tall.

const BONES := [
	# name, parent, model-space head position
	["Root", -1, Vector3(0, 0, 0)],
	["Hips", 0, Vector3(0, 0.95, 0)],
	["Spine", 1, Vector3(0, 1.08, 0)],
	["Chest", 2, Vector3(0, 1.25, 0)],
	["Neck", 3, Vector3(0, 1.48, 0)],
	["Head", 4, Vector3(0, 1.56, 0)],
	["L_Shoulder", 3, Vector3(0.08, 1.44, 0)],
	["L_UpperArm", 6, Vector3(0.21, 1.44, 0)],
	["L_LowerArm", 7, Vector3(0.22, 1.17, 0)],
	["L_Hand", 8, Vector3(0.22, 0.93, 0)],
	["R_Shoulder", 3, Vector3(-0.08, 1.44, 0)],
	["R_UpperArm", 10, Vector3(-0.21, 1.44, 0)],
	["R_LowerArm", 11, Vector3(-0.22, 1.17, 0)],
	["R_Hand", 12, Vector3(-0.22, 0.93, 0)],
	["L_UpperLeg", 1, Vector3(0.1, 0.92, 0)],
	["L_LowerLeg", 14, Vector3(0.1, 0.5, 0)],
	["L_Foot", 15, Vector3(0.1, 0.08, 0)],
	["R_UpperLeg", 1, Vector3(-0.1, 0.92, 0)],
	["R_LowerLeg", 17, Vector3(-0.1, 0.5, 0)],
	["R_Foot", 18, Vector3(-0.1, 0.08, 0)],
]

const SKINS := [Color(0.71, 0.55, 0.46), Color(0.62, 0.47, 0.39), Color(0.78, 0.62, 0.52), Color(0.54, 0.41, 0.34),
	Color(0.66, 0.50, 0.42), Color(0.58, 0.43, 0.35)]
## muted city clothes so the hero's colour always stands out (art bible)
## Clothes of the painted Girgaon lane: worn whites and creams, then mustard,
## brick, plum, faded blue, bottle green and slate. Trousers mostly near black.
const TOPS := [Color(0.90, 0.85, 0.75), Color(0.80, 0.56, 0.22), Color(0.66, 0.27, 0.22), Color(0.44, 0.52, 0.62),
	Color(0.36, 0.22, 0.34), Color(0.28, 0.38, 0.34), Color(0.82, 0.70, 0.52), Color(0.30, 0.32, 0.42)]
const BOTTOMS := [Color(0.17, 0.16, 0.18), Color(0.34, 0.36, 0.42), Color(0.80, 0.72, 0.60), Color(0.15, 0.14, 0.16), Color(0.36, 0.31, 0.28)]
const VARIANTS := 30        ## Wardrobe.CAST

## Outfit: skin, top, bottom, hair, shoes and accent colours plus `look`, the
## mesh to wear (PeopleLooks). Without one the body type picks a plain look.
static func outfit(skin: Color, top: Color, bottom: Color, opts := {}) -> Dictionary:
	var o := {"cols": [skin, top, bottom, Color(0.1, 0.08, 0.08), Color(0.25, 0.18, 0.12), Color(0.12, 0.12, 0.14)]}
	o.merge(opts, true)
	return o


## Adi: teal checked shirt, rolled denim, white sneakers, black backpack.
static func adi_outfit() -> Dictionary:
	var o := outfit(Color(0.62, 0.47, 0.39), Color(0.30, 0.62, 0.62), Color(0.42, 0.50, 0.70),
		{"look": "adi", "idle": "idle_shift", "walk": "adi", "movers": ["adi", "adi_brisk", "adi_jog", "adi_run"]})
	o["cols"][4] = Color(0.95, 0.95, 0.93)
	return o


## Adi's best friend: orange kurta, white pants, braid, tote bag.
static func friend_outfit() -> Dictionary:
	return SceneCast.outfit("Juhi")


## Mission givers are dressed in SceneCast.
static func giver_outfit(giver: String) -> Dictionary:
	return SceneCast.outfit(giver)


## Height of the hips above the feet at rest: put the origin this far below a seat.
func seat_height() -> float:
	return rest_heads(body_type)[1].y


static func create_adi() -> Humanoid:
	return create(0, adi_outfit())


static var _skins := {}             ## body -> Skin
static var _libraries := {}         ## body -> AnimationLibrary
static var _street: Array[Dictionary] = []      ## the outfits of Wardrobe.CAST
static var _props := {}             ## body and thing -> mesh

var skeleton: Skeleton3D
var anim_tree: AnimationTree
var body_type := "male"
var outfit_worn := {}               ## what create() or wear() dressed them in
var walk_style := "easy"            ## a Gait style: how this person walks
var idle_style := "idle"            ## a Gait habit: how they stand
var _points: Array = []             ## [[speed, metres per loop], ...] of the loco blend
var _blend := 0.0
var _pace := 0.0                    ## loops per second
var _state := "loco"
var _look: LookModifier
var _jump: JumpModifier
var _acting: Acting

## Poses the animation tree can switch to besides walking.
const STATES := ["loco", "ride", "sit", "drive", "wave", "talk", "ride_bike", "cower", "crouch", "strike"]
## Upper-body aim layers (combat): blended over whatever the legs do.
const AIMS := ["aim", "aim_two", "aim_hip", "aim_high"]
const LIGHT_M := 22.0      ## where lighten_far() changes bodies; the crowd changes at 22 m
const AIM_BONES := ["Spine", "Chest", "Neck", "Head", "L_Shoulder", "L_UpperArm", "L_LowerArm", "L_Hand",
	"R_Shoulder", "R_UpperArm", "R_LowerArm", "R_Hand"]


## Body type for an outfit: that of its look.
static func body_of(o: Dictionary) -> String:
	return PeopleLooks.body_of(PeopleLooks.look_of(o))


## Bone head positions for a body.
static func rest_heads(body: String) -> Array[Vector3]:
	return PeopleLooks.heads(body)


## A ready-made street person, or anybody at all when given an outfit (or an
## array of skin, top, bottom, hair and shoe colours).
static func create(variant: int, colors_override: Variant = []) -> Humanoid:
	_ensure_shared()
	var custom: bool = (colors_override is Dictionary) or (colors_override is Array and not colors_override.is_empty())
	var spec: Dictionary = _spec(colors_override) if custom else _street[variant % VARIANTS]
	var body := body_of(spec)
	var walk: String = spec.get("walk", "")
	if walk == "":
		walk = "w_easy" if body.begins_with("female") else ("old_walk" if body == "male_old" else "easy")
	_ensure_body(body)
	var heads := rest_heads(body)
	var h := Humanoid.new()
	h.name = "Humanoid"
	h.add_to_group("humanoids")
	h.body_type = body
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	for i in BONES.size():
		sk.add_bone(BONES[i][0])
	for i in BONES.size():
		var parent: int = BONES[i][1]
		sk.set_bone_parent(i, parent)
		var local: Vector3 = heads[i] - (heads[parent] if parent >= 0 else Vector3.ZERO)
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
	sk.reset_bone_poses()
	h.add_child(sk)
	h.skeleton = sk
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.skin = _skins[body]
	mi.skeleton = NodePath("..")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if PeopleLooks.tier() == "mobile":
		mi.lod_bias = 0.2               # phones start from the lighter levels
	sk.add_child(mi)
	h.wear(spec)
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	ap.add_animation_library("", _libraries[body])
	h.add_child(ap)
	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	h.walk_style = walk
	h.idle_style = str(spec["idle"]) if spec.has("idle") else Gait.stand_for(walk)
	var movers: Array = spec.get("movers", [walk, Gait.run_for(body)])
	h._points = _loco_points(movers, heads)
	for clip in [h.idle_style] + movers:
		_ensure_clip(body, clip)
	tree.tree_root = _tree_root(h.idle_style, h._points)
	tree.anim_player = NodePath("../AnimationPlayer")
	tree.active = true
	h.add_child(tree)
	h.anim_tree = tree
	tree.set("parameters/state/transition_request", "loco")   # no pose until a state is picked
	tree.set("parameters/pace/scale", 0.0)
	h._look = LookModifier.new()
	sk.add_child(h._look)
	return h


## [[speed m/s, metres per loop, clip], ...] for a body, slowest first.
static func _loco_points(movers: Array, heads: Array[Vector3]) -> Array:
	var out := []
	for m: String in movers:
		out.append([Gait.pace(m, heads), Gait.stride(m, heads), m])
	return out


## Locomotion plus pose states behind one transition. The moving clips all last
## one second and stay in step with each other; "pace" plays them at the rate
## that matches ground speed (feet never slide), "move" fades from standing.
static func _tree_root(idle: String, points: Array) -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	var bs := AnimationNodeBlendSpace1D.new()
	bs.sync = true
	for pt in points:
		var an := AnimationNodeAnimation.new()
		an.animation = pt[2]
		bs.add_blend_point(an, pt[0], -1, StringName(pt[2]))
	bs.min_space = 0.0
	bs.max_space = 8.0
	bt.add_node("gait", bs, Vector2(-400, 100))
	bt.add_node("pace", AnimationNodeTimeScale.new(), Vector2(-200, 100))
	bt.connect_node("pace", 0, "gait")
	var stand := AnimationNodeAnimation.new()
	stand.animation = idle
	bt.add_node("stand", stand, Vector2(-200, 0))
	bt.add_node("loco", AnimationNodeBlend2.new(), Vector2(0, 0))
	bt.connect_node("loco", 0, "stand")
	bt.connect_node("loco", 1, "pace")
	var tr := AnimationNodeTransition.new()
	tr.xfade_time = 0.25
	for i in STATES.size():
		tr.add_input(STATES[i])
	bt.add_node("state", tr, Vector2(300, 0))
	bt.connect_node("state", 0, "loco")
	for i in range(1, STATES.size()):
		var an := AnimationNodeAnimation.new()
		an.animation = STATES[i]
		bt.add_node(STATES[i], an, Vector2(0, 120 * i))
		bt.connect_node("state", i, STATES[i])
	# combat: an aim pose over the spine and arms, off (0) unless a gun is up
	var aim_pick := AnimationNodeTransition.new()
	aim_pick.xfade_time = 0.15
	for a in AIMS:
		aim_pick.add_input(a)
		var an := AnimationNodeAnimation.new()
		an.animation = a
		bt.add_node(a, an, Vector2(300, 120 * (STATES.size() + AIMS.find(a))))
	bt.add_node("aim_kind", aim_pick, Vector2(500, 200))
	for i in AIMS.size():
		bt.connect_node("aim_kind", i, AIMS[i])
	var aim := AnimationNodeBlend2.new()
	aim.filter_enabled = true
	for b in AIM_BONES:
		aim.set_filter_path(NodePath("Skeleton3D:%s" % b), true)
	bt.add_node("aim_layer", aim, Vector2(650, 0))
	bt.connect_node("aim_layer", 0, "state")
	bt.connect_node("aim_layer", 1, "aim_kind")
	bt.connect_node("output", 0, "aim_layer")
	return bt


## Ground speed in m/s, called once per physics tick: picks the stand, walk or
## run blend and the step rate. Negative steps backwards.
func set_speed(v: float) -> void:
	_blend = lerpf(_blend, v, 0.35)
	if absf(_blend) < 0.02 and v == 0.0:
		_blend = 0.0
	var sp := absf(_blend)
	var metres: float = _points[0][1]
	var natural: float = _points[0][0]
	for i in range(1, _points.size()):
		if sp > float(_points[i - 1][0]):
			var t := clampf(inverse_lerp(_points[i - 1][0], _points[i][0], sp), 0.0, 1.0)
			metres = lerpf(_points[i - 1][1], _points[i][1], t)
	# slower than a stroll the steps get shorter, not just slower
	var move := pow(clampf(sp / (natural * 0.75), 0.0, 1.0), 0.6)
	anim_tree.set("parameters/gait/blend_position", sp)
	anim_tree.set("parameters/loco/blend_amount", move)
	_pace = _blend / maxf(metres * maxf(move, 0.25), 0.1)
	anim_tree.set("parameters/pace/scale", _pace)


## Change how this person walks (a Gait style), such as "limp" when hurt.
func set_walk(style: String) -> void:
	if style == walk_style:
		return
	walk_style = style
	_ensure_clip(body_type, style)
	_points[0] = _loco_points([style], rest_heads(body_type))[0]
	var bs: AnimationNodeBlendSpace1D = (anim_tree.tree_root as AnimationNodeBlendTree).get_node("gait")
	(bs.get_blend_point_node(0) as AnimationNodeAnimation).animation = style
	bs.set_blend_point_position(0, _points[0][0])


## Change how this person stands (a Gait habit). Best done while they are still
## walking: the walk fades into the new habit as they stop.
func set_stand(habit: String) -> void:
	if habit == idle_style:
		return
	idle_style = habit
	_ensure_clip(body_type, habit)
	((anim_tree.tree_root as AnimationNodeBlendTree).get_node("stand") as AnimationNodeAnimation).animation = habit


## Seconds between footfalls at the present speed (for footstep sounds).
func step_time() -> float:
	return 0.5 / maxf(absf(_pace), 0.1)


## Ground speed this person walks at when nothing hurries them.
func walk_pace() -> float:
	return _points[0][0]


func run_pace() -> float:
	return _points[-1][0]


## Turn the head (radians, + = to their left) towards something, on top of
## whatever they are doing; it eases there. 0 looks ahead again.
func look(yaw: float, pitch := 0.0) -> void:
	_look.want = Vector2(clampf(yaw, -1.1, 1.1), clampf(pitch, -0.5, 0.4))


## Jump poses: made the first time someone jumps.
func jumper() -> JumpModifier:
	if _jump == null:
		_jump = JumpModifier.new()
		skeleton.add_child(_jump)
		skeleton.move_child(_jump, _look.get_index())
	return _jump


## Hand gestures, held poses and lip movement (made the first time it's asked for).
func acting() -> Acting:
	if _acting == null:
		_acting = Acting.new()
		_acting.body_mesh = skeleton.get_node("Body")
		skeleton.add_child(_acting)
	return _acting


## Lean the whole body from the feet (radians): forward/back when speeding up
## or stopping, sideways into a turn.
func lean(pitch: float, roll: float) -> void:
	skeleton.rotation = Vector3(pitch, 0.0, roll)


## Switch pose: "loco" (idle/walk/run by speed), "ride" (scooter or bike),
## "drive" (car seat), "sit" (sea wall, bench), "wave", "talk".
func set_state(state: String) -> void:
	if state == _state or not STATES.has(state):
		return
	_state = state
	anim_tree.set("parameters/state/transition_request", state)


func get_state() -> String:
	return _state


var _aim := 0.0
var _aim_kind := ""


## Raise a gun: kind "aim" (one hand), "aim_two" (both hands) or "" (down).
## The legs keep walking underneath.
func set_aim(kind: String, amount := 1.0) -> void:
	if kind != "" and kind != _aim_kind and AIMS.has(kind):
		_aim_kind = kind
		anim_tree.set("parameters/aim_kind/transition_request", kind)
	var a := amount if kind != "" else 0.0
	if not is_equal_approx(a, _aim):
		_aim = a
		anim_tree.set("parameters/aim_layer/blend_amount", a)


func aim_amount() -> float:
	return _aim


const TWIST := 1.25                ## rad the hips turn off the crosshair at most
var _aimer: AimModifier
var _leg_yaw := 0.0
var _backwards := false


## Moves about with a gun up: the chest stays on `yaw` and `pitch` (radians)
## while the hips and feet turn the way he runs, or away from it when that is
## behind him.
func aim_along(yaw: float, pitch: float, vel: Vector3, delta: float) -> void:
	var sp := Vector2(vel.x, vel.z).length()
	var want := 0.0
	if sp > 0.4:
		want = angle_difference(yaw, atan2(-vel.x, -vel.z))
		if absf(want) > (1.5 if _backwards else 1.9):
			_backwards = true
			want = wrapf(want + PI, -PI, PI)
		else:
			_backwards = false
	else:
		_backwards = false
	_leg_yaw = lerpf(_leg_yaw, clampf(want, -TWIST, TWIST), 1.0 - exp(-14.0 * delta))
	basis = Basis(Vector3.UP, yaw + _leg_yaw)
	set_speed(-sp if _backwards else sp)
	aimer().twist = -_leg_yaw
	aimer().pitch = pitch


## Sitting in something with a gun out of the window: only the upper half
## turns to where it points. `yaw` counts from straight ahead.
func sit_and_aim(yaw: float, pitch: float, on: bool) -> void:
	if not on:
		if _aimer != null and _aimer.twist != 0.0:
			aim_done()
		return
	aimer().twist = clampf(wrapf(yaw, -PI, PI), -2.4, 2.4)
	aimer().pitch = pitch


## The gun is down again.
func aim_done() -> void:
	_leg_yaw = 0.0
	if _aimer != null:
		_aimer.twist = 0.0
		_aimer.pitch = 0.0
		_aimer.low = 0.0


func aimer() -> AimModifier:
	if _aimer == null:
		_aimer = AimModifier.new()
		skeleton.add_child(_aimer)
	return _aimer


func set_shadows(on: bool) -> void:
	var body: MeshInstance3D = skeleton.get_node("Body")
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _ensure_body(body: String) -> void:
	if _skins.has(body):
		return
	var heads := rest_heads(body)
	var skin := Skin.new()
	for i in BONES.size():
		skin.add_named_bind(BONES[i][0], Transform3D(Basis.IDENTITY, heads[i]).affine_inverse())
	_skins[body] = skin
	_libraries[body] = _build_library(heads)


static func _ensure_shared() -> void:
	if not _street.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for v in VARIANTS:
		var o := street_outfit(v, rng)
		_ensure_body(body_of(o))
		mesh_for(o)
		_street.append(o)


## One street person: body type, clothes, hair and carried things picked
## together so they fit (Wardrobe).
static func street_outfit(v: int, rng: RandomNumberGenerator) -> Dictionary:
	return Wardrobe.spec(v, rng)


## Ready-made person `v` with the same walk but colours of their own.
static func recoloured(v: int, rng: RandomNumberGenerator) -> Dictionary:
	_ensure_shared()
	var o := _street[v % VARIANTS].duplicate()
	o["cols"] = Wardrobe.spec(v, rng)["cols"]
	return o


static func _spec(spec: Variant) -> Dictionary:
	var o: Dictionary = spec if spec is Dictionary else outfit(spec[0], spec[1], spec[2])
	if spec is Array and spec.size() >= 5:
		o["cols"][3] = spec[3]
		o["cols"][4] = spec[4]
	return o


## The body mesh of an outfit. Call it ahead for people who turn up in the
## middle of play: the first load of a look takes a few milliseconds.
static func mesh_for(spec: Variant) -> ArrayMesh:
	return PeopleLooks.mesh(PeopleLooks.look_of(_spec(spec)))


## Change into an outfit on the spot. The bones stay as they are, so a look of
## another body moves a little less exactly.
func wear(o: Dictionary) -> void:
	outfit_worn = o
	var mi: MeshInstance3D = skeleton.get_node("Body")
	mi.mesh = mesh_for(o)
	PeopleLooks.dye(mi, o)
	if skeleton.has_node("BodyFar"):
		lighten_far()
	var held: MeshInstance3D = skeleton.get_node_or_null("Prop")
	if held:
		skeleton.remove_child(held)
		held.free()
	var prop: String = o.get("prop", "")
	if prop != "":
		held = MeshInstance3D.new()
		held.name = "Prop"
		held.mesh = _prop_mesh(prop, body_type, o["cols"][5])
		held.skin = _skins[body_type]
		held.skeleton = NodePath("..")
		held.cast_shadow = mi.cast_shadow
		skeleton.add_child(held)


## Past LIGHT_M draw the light body the far crowd wears: 600 triangles for
## 14,000. For drivers and riders, who are seen up to 250 m away.
func lighten_far() -> void:
	var near: MeshInstance3D = skeleton.get_node("Body")
	var far: MeshInstance3D = skeleton.get_node_or_null("BodyFar")
	if far == null:
		far = MeshInstance3D.new()
		far.name = "BodyFar"
		far.skin = near.skin
		far.skeleton = NodePath("..")
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far.visibility_range_begin = LIGHT_M
		near.visibility_range_end = LIGHT_M
		skeleton.add_child(far)
	far.mesh = PeopleLooks.boned_far(PeopleLooks.look_of(outfit_worn))
	PeopleLooks.dye(far, outfit_worn)


## The colours Gait.add_prop paints with: 1 loads and straw, 3 dark things,
## 4 steel, 5 bags, baskets and handles.
static func prop_colours(prop: String, bag: Color) -> Array:
	return [Color(0.56, 0.42, 0.34), Color(0.66, 0.58, 0.42), Color(0.5, 0.5, 0.5), Color(0.1, 0.08, 0.08), Color(0.72, 0.73, 0.74),
		bag if prop == "bag" else Color(0.50, 0.38, 0.26)]


static func _prop_mesh(prop: String, body: String, bag: Color) -> ArrayMesh:
	var key := "%s %s %s" % [prop, body, bag.to_html() if prop == "bag" else ""]
	if not _props.has(key):
		var st := SurfaceTool.new()
		st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		Gait.add_prop(BodyBuilder.new(st, prop_colours(prop, bag)), prop, rest_heads(body))
		st.index()
		var m := st.commit()
		m.surface_set_material(0, WorldMaterials.actor())
		_props[key] = m
	return _props[key]


## Adds a Gait walk, run or standing habit to a body's library the first time
## someone needs it. Walks last one second (set_speed plays them at the right
## rate), habits their own period.
static func _ensure_clip(body: String, clip: String) -> void:
	var lib: AnimationLibrary = _libraries[body]
	if lib.has_animation(clip):
		return
	var heads := rest_heads(body)
	var period: float = Gait.idle(clip).period if Gait.IDLES.has(clip) else 1.0
	lib.add_animation(clip, _anim(period, heads[1], func(ph: float) -> Dictionary: return Gait.pose(ph / TAU, clip, heads), Gait.KEYS))


## Seats, gestures and combat poses for one body (hips rest height differs per
## body); walks and standing habits come from Gait.
## Angle conventions (model faces -Z): +X on a leg or arm swings it forward,
## -X on a lower leg bends the knee, +X on a lower arm bends the elbow, -X on
## the spine leans forward, +Z on a left (+x) limb lifts it outward.
static func _build_library(heads: Array[Vector3]) -> AnimationLibrary:
	var hips: Vector3 = heads[1]
	var lib := AnimationLibrary.new()
	# angles solved for the modelled seats: scooter feet on the floorboard,
	# motorbike feet on the pegs, hands on the grips
	lib.add_animation("ride", _anim(2.0, hips, _ride.bind(86.0, -110.0, 80.0, 16.0, -20.0)))
	lib.add_animation("ride_bike", _anim(2.0, hips, _ride.bind(72.0, -104.0, 78.0, 14.0, -24.0)))
	lib.add_animation("drive", _anim(2.0, hips, _ride.bind(84.0, -28.0, 62.0, 24.0, -4.0)))
	lib.add_animation("sit", _anim(4.0, hips, _sit))
	lib.add_animation("wave", _anim(1.2, hips, _wave))
	lib.add_animation("talk", _anim(2.4, hips, _talk))
	# combat (research/weapons): aim layers, cowering, crouch (getting up), a swing
	for kind: String in AIMS:
		lib.add_animation(kind, _anim(3.0, hips, aim_pose.bind(kind)))
	lib.add_animation("cower", _anim(1.6, hips, _cower))
	lib.add_animation("crouch", _anim(2.0, hips, _crouch))
	lib.add_animation("strike", _anim(0.9, hips, _strike))
	return lib


const _ANIM_BONES := ["Hips", "Spine", "Chest", "Neck", "Head", "L_UpperArm", "R_UpperArm", "L_LowerArm", "R_LowerArm",
	"L_Hand", "R_Hand", "L_UpperLeg", "R_UpperLeg", "L_LowerLeg", "R_LowerLeg", "L_Foot", "R_Foot"]


static func _q(x: float, y := 0.0, z := 0.0) -> Quaternion:
	return Basis.from_euler(Vector3(deg_to_rad(x), deg_to_rad(y), deg_to_rad(z))).get_rotation_quaternion()


## Samples `pose(phase) -> {bone: Quaternion, "_pos": hips offset}` into a
## looping animation with `keys` keys.
static func _anim(period: float, hips: Vector3, pose: Callable, keys := 16) -> Animation:
	var a := Animation.new()
	a.length = period
	a.loop_mode = Animation.LOOP_LINEAR
	var tracks := {}
	for bone in _ANIM_BONES:
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, NodePath("Skeleton3D:%s" % bone))
		tracks[bone] = t
	var pt := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(pt, NodePath("Skeleton3D:Hips"))
	for k in keys + 1:
		var time := period * k / keys
		var ph := TAU * k / keys
		var p: Dictionary = pose.call(ph)
		for bone in _ANIM_BONES:
			a.rotation_track_insert_key(tracks[bone], time, p.get(bone, Quaternion.IDENTITY))
		a.position_track_insert_key(pt, time, hips + p.get("_pos", Vector3.ZERO))
	return a


static func _idle(ph: float) -> Dictionary:
	var s := sin(ph)
	var c := cos(ph)
	return {
		"_pos": Vector3(0.012 * s, -0.004 * absf(s), 0),
		"Hips": _q(0, 0, 1.6 * s),
		"Spine": _q(-1.0 + 0.6 * c, 0, -1.0 * s),
		"Chest": _q(-0.5 + 1.2 * sin(ph * 2.0), 0, -0.6 * s),
		"Head": _q(2.0 + 1.5 * sin(ph * 2.0), 9.0 * sin(ph + 0.6), 0),
		"L_UpperArm": _q(2.0, 0, 5.0 + 1.5 * c), "R_UpperArm": _q(2.0, 0, -5.0 - 1.5 * c),
		"L_LowerArm": _q(9.0 + 2.0 * s), "R_LowerArm": _q(9.0 - 2.0 * s),
		"L_UpperLeg": _q(1.0, 0, -1.6 * s), "R_UpperLeg": _q(-1.0, 0, -1.6 * s),
		"L_LowerLeg": _q(-2.0 - 2.0 * maxf(0.0, -s)), "R_LowerLeg": _q(-2.0 - 2.0 * maxf(0.0, s)),
	}


## Seated on a two-wheeler or in a car: thighs forward, shins down, hands
## forward on the bars or wheel, a small road bob.
static func _ride(ph: float, thigh: float, shin: float, arm_fwd: float, elbow: float, lean: float) -> Dictionary:
	var s := sin(ph)
	return {
		"_pos": Vector3(0, 0.006 * sin(ph * 3.0), 0),
		"Spine": _q(lean * 0.5 + 0.8 * s),
		"Chest": _q(lean * 0.5),
		"Neck": _q(-lean * 0.4),
		"Head": _q(-lean * 0.3, 6.0 * sin(ph + 1.0), 0),
		"L_UpperLeg": _q(thigh, 0, 9.0), "R_UpperLeg": _q(thigh, 0, -9.0),
		"L_LowerLeg": _q(shin), "R_LowerLeg": _q(shin),
		"L_Foot": _q(10.0), "R_Foot": _q(10.0),
		"L_UpperArm": _q(arm_fwd, 0, 6.0), "R_UpperArm": _q(arm_fwd, 0, -6.0),
		"L_LowerArm": _q(elbow), "R_LowerArm": _q(elbow),
		"L_Hand": _q(-10.0), "R_Hand": _q(-10.0),
	}


## Sitting on the sea wall, legs hanging, hands on the thighs.
static func _sit(ph: float) -> Dictionary:
	var s := sin(ph)
	return {
		"Spine": _q(-5.0 + 0.6 * s),
		"Chest": _q(-3.0 + 1.0 * sin(ph * 2.0)),
		"Head": _q(3.0, 10.0 * sin(ph + 0.5), 0),
		"L_UpperLeg": _q(86.0, 0, 6.0), "R_UpperLeg": _q(86.0, 0, -6.0),
		"L_LowerLeg": _q(-78.0 + 4.0 * s), "R_LowerLeg": _q(-82.0 - 4.0 * s),
		"L_UpperArm": _q(28.0, 0, 8.0), "R_UpperArm": _q(28.0, 0, -8.0),
		"L_LowerArm": _q(42.0), "R_LowerArm": _q(42.0),
	}


## Waving with the right arm over the head, the other arm relaxed.
static func _wave(ph: float) -> Dictionary:
	var s := sin(ph)
	var p := _idle(ph * 0.3)
	p["R_UpperArm"] = _q(10.0, 0, -150.0)
	p["R_LowerArm"] = _q(20.0, 0, 28.0 * s)
	p["R_Hand"] = _q(0, 0, 10.0 * s)
	p["Chest"] = _q(0, 0, 3.0)
	p["Head"] = _q(-4.0, 0, 0)
	return p


## Talking with the hands: forearms lift and open in turn, small nods.
static func _talk(ph: float) -> Dictionary:
	var s := sin(ph)
	var s2 := sin(ph * 2.0)
	var p := _idle(ph * 0.5)
	p["L_UpperArm"] = _q(14.0 + 8.0 * maxf(0.0, s), 0, 8.0)
	p["R_UpperArm"] = _q(14.0 + 8.0 * maxf(0.0, -s), 0, -8.0)
	p["L_LowerArm"] = _q(55.0 + 25.0 * maxf(0.0, s), 0, -10.0 * s)
	p["R_LowerArm"] = _q(55.0 + 25.0 * maxf(0.0, -s), 0, -10.0 * s)
	p["Chest"] = _q(-1.0, 4.0 * s, 0)
	p["Head"] = _q(3.0 * s2, -5.0 * s, 0)
	return p


## A gun up, in his right hand (the rig's L is the person's right): "aim" a
## handgun in both hands, "aim_two" a long gun at the shoulder, "aim_hip" a
## heavy one at the hip, "aim_high" a tube on the shoulder. The arms are
## solved so the hands are where GunMesh has the grip and the fore-end;
## straight ahead is wherever the gun points (GunMesh.grip).
static func aim_pose(ph: float, kind: String) -> Dictionary:
	var s := 0.6 * sin(ph)
	match kind:
		"aim_two":
			return {"Spine": _q(-3.0, -6.0, 0), "Chest": _q(-2.0 + s, -10.0, 0), "Neck": _q(3.0, 8.0, 0), "Head": _q(3.0, 8.0, -4.0),
				"L_UpperArm": _q(14.0, 36.0, 43.0), "L_LowerArm": _q(114.0), "R_UpperArm": _q(92.0, 23.0, 44.0), "R_LowerArm": _q(4.0)}
		"aim_hip":
			return {"Spine": _q(-3.0, -6.0, 0), "Chest": _q(-2.0 + s, -8.0, 0), "Neck": _q(3.0, 6.0, 0), "Head": _q(3.0, 8.0, 0),
				"L_UpperArm": _q(1.0, 11.0, 27.0), "L_LowerArm": _q(77.0), "R_UpperArm": _q(70.0, 0, 34.0), "R_LowerArm": _q(4.0)}
		"aim_high":
			return {"Spine": _q(-2.0, -3.0, 0), "Chest": _q(-1.0 + s, -5.0, 0), "Neck": _q(2.0, 4.0, 4.0), "Head": _q(2.0, 4.0, 5.0),
				"L_UpperArm": _q(38.0, 26.0, 52.0), "L_LowerArm": _q(110.0, 0, -4.0), "R_UpperArm": _q(98.0, 0, 34.0), "R_LowerArm": _q(4.0)}
	return {"Spine": _q(-2.0, 3.0, 0), "Chest": _q(-1.0 + s, 5.0, 0), "Neck": _q(2.0, -4.0, 0), "Head": _q(2.0, -4.0, 0),
		"L_UpperArm": _q(68.0, 2.0, 2.0), "L_LowerArm": _q(54.0, 0, -2.0), "R_UpperArm": _q(89.0, 0, 37.0), "R_LowerArm": _q(4.0)}


## Crouched low with the arms over the head (gunfire close by).
static func _cower(ph: float) -> Dictionary:
	var s := sin(ph * 2.0)
	return {
		"_pos": Vector3(0, -0.36, 0.05),
		"Spine": _q(-28.0 + 2.0 * s), "Chest": _q(-16.0 + 1.5 * s), "Head": _q(-20.0, 6.0 * sin(ph), 0),
		"L_UpperLeg": _q(78.0, 0, 8.0), "R_UpperLeg": _q(78.0, 0, -8.0),
		"L_LowerLeg": _q(-118.0), "R_LowerLeg": _q(-118.0),
		"L_Foot": _q(40.0), "R_Foot": _q(40.0),
		"L_UpperArm": _q(150.0, 0, -12.0), "R_UpperArm": _q(150.0, 0, 12.0),
		"L_LowerArm": _q(115.0 + 4.0 * s), "R_LowerArm": _q(115.0 - 4.0 * s),
	}


## One knee down, a hand on the other knee: the middle of getting up.
static func _crouch(ph: float) -> Dictionary:
	var s := sin(ph)
	return {
		"_pos": Vector3(0, -0.4, 0.06),
		"Spine": _q(-22.0 + s), "Chest": _q(-10.0), "Head": _q(6.0),
		"L_UpperLeg": _q(88.0, 0, 6.0), "L_LowerLeg": _q(-96.0), "L_Foot": _q(8.0),
		"R_UpperLeg": _q(-8.0, 0, -6.0), "R_LowerLeg": _q(-118.0), "R_Foot": _q(60.0),
		"L_UpperArm": _q(40.0, 0, 6.0), "L_LowerArm": _q(36.0),
		"R_UpperArm": _q(22.0, 0, -10.0), "R_LowerArm": _q(30.0),
	}


## Overhead swing with the right arm (lathi, a slap, a punch).
static func _strike(ph: float) -> Dictionary:
	var t := fposmod(ph / TAU, 1.0)
	var swing := sin(clampf((t - 0.35) / 0.3, 0.0, 1.0) * PI * 0.5)   # wind-up, then down fast
	var p := _idle(ph)
	p["Spine"] = _q(-4.0 - 10.0 * swing, 14.0 - 28.0 * swing, 0)
	p["Chest"] = _q(-6.0 * swing, 10.0 - 20.0 * swing, 0)
	p["R_UpperArm"] = _q(150.0 - 110.0 * swing, 0, 10.0)
	p["R_LowerArm"] = _q(60.0 - 50.0 * swing)
	p["L_UpperArm"] = _q(30.0, 0, 10.0)
	p["L_LowerArm"] = _q(50.0)
	p["L_UpperLeg"] = _q(18.0, 0, 4.0)
	p["L_LowerLeg"] = _q(-16.0)
	return p
