extends GutTest
## Clothes and who wears them where (src/actors/wardrobe.gd).


func test_outfits_have_a_look_and_walks_of_their_body():
	for body: String in Crowd.BODIES:
		var ids := {}
		assert_gt(Wardrobe.of(body).size(), 0, body)
		for o: Dictionary in Wardrobe.of(body):
			assert_false(ids.has(o.id), "%s %s twice" % [body, o.id])
			ids[o.id] = true
			for w: String in o.walks:
				assert_has(Gait.WALKS_FOR[body], w, "%s %s" % [body, o.id])
			for level in ["", "_mid", "_far"]:
				assert_true(ResourceLoader.exists("%s%s.%s%s.res" % [PeopleLooks.DIR, body, o.id, level]), "%s %s%s" % [body, o.id, level])


func test_areas_have_their_own_people():
	var share := func(body: String, id: String, area: String, hour: float) -> float:
		var total := 0.0
		var one := 0.0
		for o: Dictionary in Wardrobe.of(body):
			var w := Wardrobe.weight(o, area, hour)
			total += w
			one += w if o.id == id else 0.0
		return one / total
	assert_gt(share.call("male", "clerk", "nariman_point", 9.0), 2.0 * share.call("male", "clerk", "girgaon", 9.0), "office crowds")
	assert_gt(share.call("female", "burqa", "bhendi_bazaar", 18.0), 0.25)
	assert_lt(share.call("female", "burqa", "malabar_hill", 18.0), 0.05)
	assert_gt(share.call("female_heavy", "fisherwoman", "worli_village", 9.0), 0.5)
	assert_gt(share.call("male_thin", "porter", "kalbadevi", 11.0), share.call("male_thin", "porter", "churchgate", 11.0) * 3.0)
	assert_gt(share.call("male_thin", "tiffin", "churchgate", 12.0), 0.2, "lunch goes out")
	assert_eq(share.call("male_thin", "tiffin", "churchgate", 22.0), 0.0, "and not at night")
	assert_eq(share.call("male", "runner", "kalbadevi", 7.0), 0.0)


func test_every_area_of_the_map_is_known():
	for id: String in Areas.ids():
		assert_has(Wardrobe.KIND, id)


func test_everybody_can_be_dressed_everywhere():
	for b: String in Crowd.BODIES:
		for id: String in Areas.ids():
			for hour in 24:
				var total := 0.0
				for o: Dictionary in Wardrobe.of(b):
					total += Wardrobe.weight(o, id, hour)
				assert_gt(total, 0.0, "%s %s %d" % [b, id, hour])


func test_the_crowd_can_carry_everything_its_walks_need():
	for b: String in Crowd.BODIES:
		var a := Crowd.build_mesh(b, Wardrobe.of(b)[0].id, true).surface_get_arrays(0)
		var seen := {}
		for v: Vector2 in a[Mesh.ARRAY_TEX_UV2]:
			seen[Gait.PROPS[roundi(v.x)]] = true
		for o: Dictionary in Wardrobe.of(b):
			for w: String in o.walks:
				assert_true(seen.has(Gait.style(w).prop), "%s %s" % [b, w])


func test_people_near_adi_wear_the_same_things():
	var rng := RandomNumberGenerator.new()
	assert_eq(Wardrobe.CAST.size(), Humanoid.VARIANTS)
	for v in Wardrobe.CAST.size():
		var o := Humanoid.street_outfit(v, rng)
		assert_eq(Humanoid.body_of(o), Wardrobe.CAST[v][0])
		assert_eq(o.job, Wardrobe.CAST[v][1])
		assert_eq(Wardrobe.cast_of(o.body, o.job), v)
	var office := 0
	for k in 60:
		var v := Wardrobe.suited(k % 30, "nariman_point", 9.0, rng)
		office += 1 if Wardrobe.CAST[v][1] in ["clerk", "junior", "office", "manager", "student", "college"] else 0
	assert_gt(office, 25)
