extends GutTest
## Guns, damage, heat from gunfire, ragdolls and the gun missions
## (src/combat/, research/weapons).


func _floor() -> StaticBody3D:
	var f := StaticBody3D.new()
	f.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(80, 1, 80)
	cs.shape = bs
	cs.position.y = -0.5
	f.add_child(cs)
	add_child_autofree(f)
	return f


func test_damage_falls_off_with_range_and_heads_hurt_more():
	assert_eq(WeaponDefs.damage("pistol", 5.0), 35.0)
	assert_gt(WeaponDefs.damage("pistol", 5.0, "head"), 99.0, "a pistol headshot kills")
	assert_lt(WeaponDefs.damage("pistol", 5.0, "legs"), 35.0)
	assert_lt(WeaponDefs.damage("pistol", 60.0), WeaponDefs.damage("pistol", 20.0), "falls off past 25 m")
	assert_eq(WeaponDefs.damage("pistol", 80.0), 0.0, "out of range")
	var close := WeaponDefs.damage("donali", 4.0) * 6.0
	var far := WeaponDefs.damage("donali", 25.0) * 6.0
	assert_gte(close, 90.0, "both barrels' pellets up close")
	assert_lt(far, 30.0, "useless past the next shop")
	assert_eq(WeaponDefs.part_at(1.6), "head")
	assert_eq(WeaponDefs.part_at(1.1), "body")
	assert_eq(WeaponDefs.part_at(0.4), "legs")


func test_every_gun_is_complete_and_has_its_sound():
	for id in WeaponDefs.ORDER:
		var g := WeaponDefs.get_def(id)
		for k in ["name", "damage", "pellets", "spread", "mag", "rpm", "reload", "range", "falloff", "bloom", "bloom_max", "slot", "move", "zoom", "recoil", "price", "push", "loud", "sfx", "hold"]:
			assert_true(g.has(k), "%s has %s" % [id, k])
		assert_true(ResourceLoader.exists("res://art/audio/sfx/%s.ogg" % g.sfx), "%s sound exists" % id)
		assert_gt(GunMesh.get_mesh(id).get_faces().size(), 30, "%s has a mesh" % id)
	for s in ["blast", "ui_hit_tick", "ui_hit_head", "ui_hit_kill", "gun_click", "gun_reload", "gun_draw", "bullet_hit_body", "bullet_hit_wall", "bullet_whiz", "glass_break"]:
		assert_true(ResourceLoader.exists("res://art/audio/sfx/%s.ogg" % s), s)


func test_arsenal_fires_reloads_and_runs_dry():
	var a := Arsenal.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	assert_eq(a.pull(rng), "", "nothing in hand")
	a.give("pistol", 4)
	assert_true(a.draw("pistol"))
	assert_eq(a.pull(rng), "", "still bringing it up")
	a.tick(0.4)
	var fired := 0
	for i in 12:
		if a.pull(rng) == "fired":
			fired += 1
		a.tick(0.3)
	assert_eq(fired, 12, "a full clip")
	assert_eq(a.pull(rng), "empty", "click")
	assert_true(a.reloading(), "an empty pull starts the reload")
	a.tick(2.0)
	assert_eq(a.rounds(), 4, "loaded what was in the bag")
	assert_eq(a.reserve(), 0)
	var d := a.to_dict()
	var b := Arsenal.new()
	b.load_dict(d)
	assert_eq(b.owned, ["pistol"])
	assert_eq(int(b.clip.pistol), 4)
	a.take_all()
	assert_false(a.has_any(), "the hospital or the thana keeps the guns")


func test_katta_misfires_about_one_in_twelve_and_cycle_holsters():
	var a := Arsenal.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	a.give("katta", 2000)
	a.draw("katta")
	var miss := 0
	var tries := 0
	for i in 1200:
		a.tick(5.0)
		var r := a.pull(rng)
		if r == "misfire":
			miss += 1
		if r == "fired" or r == "misfire":
			tries += 1
		if a.rounds() == 0:
			a.reload()
	assert_gt(tries, 500)
	var rate := float(miss) / tries
	assert_between(rate, 0.05, 0.12, "misfire rate %.3f" % rate)
	a.give("pistol")
	a.draw("katta")
	assert_eq(a.step(1), "pistol")
	assert_eq(a.step(1), "katta", "round and round")
	assert_eq(a.toggle(), "", "Q puts it away")
	assert_eq(a.toggle(), "katta", "and takes the same one out again")


func test_number_keys_pick_by_kind():
	var a := Arsenal.new()
	for g in ["pistol", "revolver", "sarkari", "rocket", "ladi"]:
		a.give(g)
	assert_eq(a.pick_slot(4), "sarkari")
	assert_eq(a.pick_slot(1), "revolver")
	assert_eq(a.pick_slot(1), "pistol", "the same key again: the next of that kind")
	assert_eq(a.pick_slot(1), "revolver")
	assert_eq(a.pick_slot(5), "", "nothing there")
	assert_eq(a.current, "revolver", "and the gun in hand stays")


func test_changing_guns_beats_waiting():
	var a := Arsenal.new()
	var rng := RandomNumberGenerator.new()
	a.give("doorbeen")
	a.give("dhamaka")
	a.draw("doorbeen")
	a.tick(0.2)
	assert_eq(a.pull(rng), "fired")
	a.tick(0.1)
	assert_eq(a.pull(rng), "", "still working the bolt")
	a.draw("dhamaka")
	a.tick(0.2)
	assert_eq(a.pull(rng), "fired", "the other gun is ready at once")
	a.draw("doorbeen")
	a.tick(0.2)
	assert_eq(a.pull(rng), "", "swapping back does not skip the bolt")
	a.tick(1.0)
	assert_eq(a.pull(rng), "fired")


func test_rate_of_fire_does_not_hang_on_the_frame_rate():
	for fps in [25.0, 60.0, 144.0]:
		var a := Arsenal.new()
		var rng := RandomNumberGenerator.new()
		a.endless = true
		a.give("machhar", 0)
		a.clip["machhar"] = 9999
		a.draw("machhar")
		a.tick(0.5)
		var n := 0
		for i in int(fps * 4.0):
			if a.pull(rng) == "fired":
				n += 1
			a.tick(1.0 / fps)
		assert_between(n, 56, 62, "15 a second at %d fps: %d in 4 s" % [int(fps), n])


func test_spin_up_burst_and_endless():
	var a := Arsenal.new()
	var rng := RandomNumberGenerator.new()
	a.give("ladi")
	a.draw("ladi")
	a.tick(0.2)
	assert_eq(a.pull(rng), "", "has to spin up")
	for i in 30:
		a.tick(1.0 / 60.0, true)
	assert_eq(a.pull(rng), "fired")
	a.give("teen_patti", 0)
	a.draw("teen_patti")
	a.tick(0.2)
	assert_eq(a.pull(rng), "fired")
	assert_true(a.spend() and a.spend())
	assert_eq(a.rounds(), 21, "three cards")
	assert_false(a.can_reload(), "none in the bag")
	a.endless = true
	assert_true(a.reload(), "Online there are always more")
	a.tick(3.0)
	assert_eq(a.rounds(), 24)
	assert_eq(a.reserve(), 0)


func test_every_gun_has_a_key_a_picture_and_a_word_on_the_wire():
	for id: String in WeaponDefs.ORDER:
		var g := WeaponDefs.get_def(id)
		assert_between(int(g.slot), 1, WeaponDefs.SLOTS.size() - 1)
		assert_true(NetPack.GUNS.has(id), id)
		assert_gt((GunMesh.picture(id)[0] as PackedVector2Array).size(), 60, id)
		var tip := GunMesh.muzzle(id).z
		assert_almost_eq(GunMesh.get_mesh(id).get_aabb().position.z, tip, 0.03, "%s: the flash is at the end of the barrel" % id)
	assert_eq(NetPack.GUNS.slice(0, 6), ["", "katta", "revolver", "pistol", "donali", "fist"], "old numbers stay")
	for id: String in Online.GUNS:
		assert_true(WeaponDefs.GUNS.has(id), id)


func test_guns_point_where_he_looks_and_legs_go_their_own_way():
	for id: String in ["pistol", "sarkari", "ladi", "rocket"]:
		var h := Humanoid.create_adi()
		add_child_autofree(h)
		h.set_aim(GunMesh.hold(id))
		var gun := GunMesh.attach(h, id)
		for way: Vector3 in [Vector3.ZERO, Vector3(5, 0, 0), Vector3(-5, 0, 0), Vector3(0, 0, 5), Vector3(4, 0, 4)]:
			for i in 30:
				h.aim_along(0.0, 0.0, way, 1.0 / 60.0)
				await wait_process_frames(1)
			var ahead: Vector3 = -(gun.get_child(0) as Node3D).global_basis.z.normalized()
			assert_lt(rad_to_deg(ahead.angle_to(Vector3.FORWARD)), 14.0, "%s running %s points %s" % [id, way, ahead])


func test_a_blast_hurts_less_further_off():
	assert_gt(WeaponDefs.damage("rocket", 0.5), 90.0)
	assert_lt(WeaponDefs.damage("rocket", 5.0), 40.0)
	assert_eq(WeaponDefs.damage("rocket", 6.0), 0.0)
	assert_eq(WeaponDefs.reach("rocket"), 120.0)
	assert_gt(Combat._shove(Vector3.ZERO, Vector3(3, 0, 0)).y, 0.2, "always a little up")
	assert_gt(Combat._shove(Vector3.ZERO, Vector3(0, 0.9, 0)).y, 0.99, "under his feet: straight up")


func test_gun_crimes_reach_five_and_cant_be_bribed():
	var h := Heat.new()
	for i in 6:
		h.crime(1)
		h.tick(Heat.GRACE, true)
	assert_eq(h.level, 3, "street crimes stop at 3")
	h.crime(4, Heat.MAX)
	assert_eq(h.level, 4, "a killing")
	assert_true(h.no_bribe(), "no chai-paani for a shooting")
	assert_eq(h.pinto_price(), 25000)
	h.crime(1)
	assert_eq(h.level, 4, "a street crime doesn't lower it")
	h.crime(5, Heat.MAX)
	assert_eq(h.level, 5, "Encounter Squad")
	h.tick(1.0, true)
	h.tick(Heat.COOL[5] - 1.0, false, Vector3(900, 0, 0))
	assert_eq(h.level, 5, "the squad looks longest")
	h.tick(2.0, false, Vector3(900, 0, 0))
	assert_eq(h.level, 0)


func test_ragdoll_falls_keeps_momentum_settles_and_freezes():
	_floor()
	var h := Humanoid.create(3)
	add_child_autofree(h)
	h.set_speed(4.0)
	var r := Ragdoll.build(h)
	assert_eq(r.bones.size(), 12)
	await wait_physics_frames(10)
	assert_false(r.active, "no CPU until something happens")
	var start := r.hips_position()
	h.anim_tree.active = false
	r.fall(Vector3(0, 0, -4.0), Vector3(0, 0, 20.0), "Chest")
	await wait_physics_frames(75)
	var p := r.hips_position()
	assert_lt(p.y, 0.4, "on the ground")
	assert_lt(p.z, start.z - 0.6, "kept going forward (momentum)")
	assert_gt(r.still_time(), 0.3, "settled")
	r.freeze()
	assert_eq(r.mode, Ragdoll.Mode.FROZEN)
	assert_false(r.active, "frozen bodies cost nothing")
	await wait_process_frames(3)
	var hips: Vector3 = h.skeleton.to_global(h.skeleton.get_bone_global_pose(1).origin)
	assert_lt(hips.y, 0.45, "the frozen pose stays on the ground")


func test_stumble_blends_back_to_walking():
	_floor()
	var h := Humanoid.create(5)
	add_child_autofree(h)
	var r := Ragdoll.build(h)
	await wait_physics_frames(5)
	r.stumble(Vector3(8, 0, 0), "Chest", 0.3)
	assert_eq(r.mode, Ragdoll.Mode.STUMBLE)
	await wait_seconds(1.2)
	assert_eq(r.mode, Ragdoll.Mode.OFF, "back on its feet")
	assert_eq(r.influence, 0.0)


func test_victim_hurt_downed_dead():
	_floor()
	var v := Victim.new()
	v.setup(2)
	add_child_autofree(v)
	v.spawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await wait_physics_frames(4)
	var died := []
	v.died.connect(func(x): died.append(x))
	assert_eq(v.hit(30.0, Vector3(5, 0, 0), "Chest", Vector3(-10, 0, 0)), "hurt")
	assert_eq(v.mind, Victim.Mind.FLEE, "a hurt civilian runs")
	for i in 20:
		v.tick(1.0 / 30.0)
		await wait_physics_frames(1)
	assert_gt(v.global_position.x, 0.5, "away from the shooter")
	assert_eq(v.hit(50.0, Vector3(5, 0, 0), "Spine"), "downed")
	assert_eq(v.life, Victim.Life.DOWNED)
	assert_eq(v.collision_layer, 0, "the capsule goes; the bones take hits now")
	assert_eq(v.hit(40.0, Vector3(0, 0, 5), "Chest"), "dead")
	assert_eq(died.size(), 1)
	assert_eq(v.hit(40.0, Vector3.ZERO), "dead", "shooting a body only moves it")
	assert_eq(died.size(), 1, "dies once")


func test_downed_people_get_up_or_bleed_out():
	_floor()
	var rose := 0
	var bled := 0
	for k in 12:       # a coin each, seeded by object id: six all fell the same way 1 run in 40
		var v := Victim.new()
		v.setup(k)
		add_child_autofree(v)
		v.spawn(Transform3D(Basis.IDENTITY, Vector3(k * 3.0, 0.05, 0)))
		await wait_physics_frames(2)
		v.hit(80.0, Vector3(4, 0, 0), "Chest")
		for i in 16 * 30:
			v.tick(1.0 / 30.0)
			if v.life != Victim.Life.DOWNED:
				break
		if v.life == Victim.Life.DEAD:
			bled += 1
		else:
			rose += 1
	assert_eq(rose + bled, 12, "nobody stays downed for ever")
	assert_gt(rose, 0, "some get up and limp off (GTA 6 style)")
	assert_gt(bled, 0, "some don't")


func test_crowd_walkers_can_be_hit_as_capsules():
	var c := Crowd.new()
	add_child_autofree(c)
	c.setup(30, 5, Places.pos("tapri"), true, 6)
	c.update_crowd(0.1, Places.pos("tapri"))
	var who := 0
	while c.walker_xf(who).origin.y < -10.0:   # not placed yet this frame
		who += 1
	var xf := c.walker_xf(who)
	var from := xf.origin + Vector3(6, 1.2, 0)
	var hit := c.hit_test(from, Vector3(-1, 0, 0), 20.0)
	assert_false(hit.is_empty(), "a ray at chest height hits the walker")
	if not hit.is_empty():
		assert_almost_eq(hit.t, 6.0 - Crowd.HIT_R, 0.6)
	var over := c.hit_test(xf.origin + Vector3(6, 2.4, 0), Vector3(-1, 0, 0), 20.0)
	assert_true(over.is_empty() or over.i != who, "over the head misses")
	var n := c.panic_from(xf.origin, 30.0)
	assert_gt(n, 0, "gunfire panics the walkers near it")


func test_mission_runner_shoot_fight_and_give_steps():
	var r := MissionRunner.new()
	var started := []
	r.step_started.connect(func(s): started.append(s.type))
	var done := []
	r.completed.connect(func(m): done.append(m.id))
	r.start({"id": "t", "steps": [
		{"type": "give", "gun": "katta", "text": "x"},
		{"type": "shoot", "text": "bottles", "targets": [{"id": "a", "pos": Vector3.ZERO}, {"id": "b", "pos": Vector3.ONE}]},
		{"type": "fight", "text": "goons", "enemies": [{"kind": "goon_melee", "pos": Vector3.ZERO}]},
	]})
	assert_eq(started, ["give", "shoot"], "give is instant")
	r.target_shot("a")
	r.target_shot("a")
	assert_eq(r.step_type(), "shoot")
	r.target_shot("b")
	assert_eq(r.step_type(), "fight")
	assert_eq(r.fight_left, 1)
	r.fight_done()
	assert_eq(done, ["t"])


func test_gun_missions_come_late_through_pinto():
	var katta := MissionDefs.by_id("a3_katta")
	var mill := MissionDefs.by_id("a4_mill")
	assert_false(katta.is_empty())
	assert_false(mill.is_empty())
	assert_eq(katta.giver, "Pinto")
	assert_eq(int(katta.month), 8, "no guns before August")
	assert_true(katta.requires.has("a3_dock"))
	for m in MissionDefs.all():
		if int(m.get("month", 6)) < 8:
			for s in m.steps:
				assert_ne(s.type, "give", "%s hands out no gun" % m.id)
		# the main line never needs a gun
		for req in m.get("requires", []):
			if m.id != "a4_mill":
				assert_ne(req, "a3_katta", "%s doesn't depend on the gun strand" % m.id)
	var gives := []
	for m in [katta, mill]:
		for s in m.steps:
			if s.type == "give":
				gives.append(s.gun)
	assert_eq(gives, ["katta", "revolver", "donali"], "the pistol is Lobo's to sell")
	assert_false(StoryState.new().to_dict().guns.size() > 0, "a new game owns no gun")


func test_save_keeps_the_guns():
	var s := StoryState.new()
	var a := Arsenal.new()
	a.give("revolver", 18)
	s.guns = a.to_dict()
	var back := StoryState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	var b := Arsenal.new()
	b.load_dict(back.guns)
	assert_eq(b.owned, ["revolver"])
	assert_eq(int(b.spare.revolver), 18)
