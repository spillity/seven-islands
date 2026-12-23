extends GutTest
## Landmarks: 38 sites with invented names, models inside their budgets,
## placed on land off the carriageway in their districts, safe zones for the
## 26/11 memorials, sacred and private sites, and no mission fights in them.

const BUDGET_PC := {"A": 150000, "B": 50000, "C": 15000}
## real names and brands that must never reach the screen (rename list)
const BANNED := ["gateway", "taj", "leopold", "afghan", "sassoon", "regal", "rajabai", "chhatrapati", "victoria",
	"crawford", "wankhede", "air india", "ncpa", "haji", "banganga", "babulnath", "mahalaxmi", "antilia", "ambani",
	"nehru", "bandra", "worli", "siddhivinayak", "elephanta", "chowpatty", "marine drive", "flora", "horniman",
	"kala ghoda", "metro", "mani bhavan", "minara", "chor bazaar", "dhobi", "bse", "bmc", "csmt", "jehangir",
	"asiatic", "eros", "mumbai", "bombay"]


func test_all_38_sites_with_unique_invented_names():
	var sites := Landmarks.all()
	assert_eq(sites.size(), 38)
	var ids := {}
	var names := {}
	for s in sites:
		assert_false(ids.has(s.id), "unique id " + s.id)
		ids[s.id] = true
		var n := String(s.name).to_lower()
		if s.zone == "private":
			assert_eq(n, "", "private homes are never named")
			continue
		assert_ne(n, "", "named: " + s.id)
		assert_false(names.has(n), "unique name " + n)
		names[n] = true
		for b in BANNED:
			assert_false(n.contains(b), "%s avoids the real name '%s'" % [s.name, b])


func test_every_model_exists_and_fits_its_pc_budget():
	for s in Landmarks.all():
		var inf := Landmarks.info(s.id)
		assert_false(inf.is_empty(), "index has " + s.id)
		assert_true(ResourceLoader.exists(Landmarks.MODEL_DIR + s.id + ".glb"), "model for " + s.id)
		assert_lt(int(inf.tris), int(BUDGET_PC[inf.tier]), "%s tris %d within tier %s" % [s.id, inf.tris, inf.tier])
		assert_eq(String(s.tier), String(inf.tier))


func test_placed_sites_stand_on_land_inside_the_walls_and_off_the_road():
	var map := MapData.get_map()
	for s in Landmarks.placed():
		if s.placement != "map":
			continue
		var p: Vector3 = s.pos
		assert_true(p.x > 152.0 and p.x < map.size.x - 152.0, "%s inside the map walls" % s.id)
		assert_true(p.z > 0.0 and p.z < map.size.y, "%s on the map" % s.id)
		var inf := Landmarks.info(s.id)
		var xf := Transform3D(Basis(Vector3.UP, float(s.yaw)), p)
		var n := 0
		var road := 0
		var u := float(inf.min[0]) + 1.0
		while u < float(inf.max[0]) - 1.0:
			var v := float(inf.min[2]) + 1.0
			while v < float(inf.max[2]) - 1.0:
				var w := xf * Vector3(u, 0, v)
				var g := map.ground_at(w.x, w.z)
				n += 1
				if g == MapData.G.ROAD or g == MapData.G.RAIL:
					road += 1
				v += 3.0
			u += 3.0
		assert_lt(float(road) / maxf(1.0, n), 0.12, "%s footprint mostly off the street and rail (%d of %d)" % [s.id, road, n])
		assert_ne(map.ground_at(p.x, p.z), MapData.G.SEA, "%s origin not in the sea" % s.id)


func test_sites_sit_in_their_story_district():
	var map := MapData.get_map()
	for s in Landmarks.placed():
		if s.placement == "skyline":
			assert_eq(int(s.month), 0, s.id + " is always on the skyline")
			continue
		var d := map.district_at(s.pos)
		assert_eq(String(s.district), String(d.id), s.id + " district")
		assert_eq(int(s.month), int(d.month), s.id + " opens with its district")


func test_june_opens_only_girgaon_landmarks_and_the_skyline():
	for s in Landmarks.open_by(6):
		assert_true(s.district == "girgaon" or s.placement == "skyline", s.id + " open in June")
	assert_eq(Landmarks.open_by(9).size(), Landmarks.placed().size(), "all placed by September")
	assert_true(Landmarks.site("vighnaharta_mandir").placement == "later", "Dadar waits for its district")


func test_safe_zones_cover_memorials_sacred_and_private_sites():
	var memorial := ["sagar_mahal_hotel", "the_terminus", "panther_cafe"]
	var sacred := ["st_judes_by_the_sea", "pahadi_mandir", "baan_talao", "khau_galli", "dariya_peer_dargah", "vighnaharta_mandir"]
	for id in memorial:
		assert_eq(Landmarks.site(id).zone, "memorial", id)
		assert_eq(Landmarks.zone_at(Landmarks.site(id).pos), Landmarks.Zone.MEMORIAL, id + " zone at its centre")
		assert_true(Landmarks.weapons_holstered_at(Landmarks.site(id).pos))
	for id in sacred:
		assert_eq(Landmarks.site(id).zone, "sacred", id)
	for id in sacred.slice(0, 5):
		assert_true(Landmarks.weapons_holstered_at(Landmarks.site(id).pos), id + " holsters weapons")
	assert_eq(Landmarks.zone_at(Landmarks.site("sky_mansion").pos), Landmarks.Zone.PRIVATE)
	assert_false(Landmarks.weapons_holstered_at(Landmarks.site("sky_mansion").pos), "private is not a holster zone")
	assert_true(Landmarks.no_combat_at(Landmarks.site("sky_mansion").pos))
	assert_eq(Landmarks.zone_at(Landmarks.site("sagar_stadium").pos), Landmarks.Zone.NONE, "the stadium is free")
	# the dargah's causeway is part of the shrine
	var dg := Landmarks.site("dariya_peer_dargah")
	var along := Vector3(sin(float(dg.yaw)), 0, cos(float(dg.yaw)))
	assert_eq(Landmarks.zone_at(dg.pos + along * 140.0), Landmarks.Zone.SACRED, "causeway")


func test_no_mission_fight_inside_a_safe_zone():
	for m in MissionDefs.all():
		for st: Dictionary in m.steps:
			if not st.type in ["chase", "escape"]:
				continue
			var pts: Array = st.get("path", [])
			if st.has("pos"):
				pts.append(st.pos)
			for p: Vector3 in pts:
				var z := Landmarks.zone_at(p)
				assert_true(z == Landmarks.Zone.NONE, "%s %s step clear of safe zones at %s" % [m.id, st.type, p])


func test_cells_drop_the_generated_buildings_under_a_landmark():
	var s := Landmarks.site("chandni_clock_tower")
	var p: Vector3 = s.pos
	assert_true(Landmarks.clears_point(p.x, p.z), "the tower clears its lot")
	assert_false(Landmarks.clears_point(p.x + 400.0, p.z + 400.0), "but not the whole district")
	var map := MapData.get_map()
	var c := Vector2i(int(p.x / MapData.CELL), int(p.z / MapData.CELL))
	var kept := 0
	for bi: int in map.buildings_in_cell(c):
		var row: Array = map.buildings[bi]
		if not Landmarks.clears_point(float(row[0]), float(row[1])):
			kept += 1
	var cell := CityCell.generate(c, 71995)
	assert_eq(int(cell.get_meta("buildings")), kept)
	cell.free()


func test_landmark_node_has_mesh_and_collision():
	var n := Landmarks.make_node("darya_darwaza")
	assert_not_null(n.get_node("Mesh").mesh)
	assert_gt(n.get_node("Body").get_child_count(), 10, "collision boxes")
	# the main arch is open: no box blocks its middle at head height
	var blocked := false
	for cs in n.get_node("Body").get_children():
		var sh: BoxShape3D = cs.shape
		var local: Vector3 = cs.transform.affine_inverse() * Vector3(0, 1.8, 0)
		if absf(local.x) < sh.size.x * 0.5 and absf(local.y) < sh.size.y * 0.5 and absf(local.z) < sh.size.z * 0.5:
			blocked = true
	assert_false(blocked, "you can walk through the Sea Gate")
	n.free()


func test_layer_loads_near_landmarks_and_the_sea_front():
	var layer := LandmarkLayer.new()
	layer.month = 6
	layer.focus = Landmarks.site("sea_curve_beach").pos
	add_child_autofree(layer)
	assert_true(layer.is_loaded("sea_curve_beach"), "beach built when Adi is there")
	assert_false(layer.is_loaded("darya_darwaza"), "Colaba not built in June")
	assert_not_null(layer.get_node_or_null("Linear_sea_curve"), "sea front lamps")
	var mm: MultiMesh = layer.get_node("Linear_sea_curve").multimesh
	assert_gt(mm.instance_count, 40, "a lamp every 24 m along the curve")
	layer.update_focus(Landmarks.site("sea_curve_beach").pos + Vector3(0, 0, 3000))
	assert_false(layer.is_loaded("sea_curve_beach"), "freed when Adi leaves")
