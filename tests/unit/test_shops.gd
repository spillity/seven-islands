extends GutTest
## A shop sells what its board says.


func test_every_trade_has_a_front_and_a_board():
	for t: String in ShopTiles.RECTS:
		assert_true(SignTiles.BY_TRADE.has(t), "a board for %s" % t)
	for t: String in SignTiles.BY_TRADE:
		assert_true(ShopTiles.RECTS.has(t), "a front for %s" % t)
	for id: String in Areas.ids():
		for t: String in Areas.rules(id).trades:
			assert_true(ShopTiles.RECTS.has(t), "%s trades in %s" % [id, t])


func test_boards_match_the_shops_under_them():
	var map := MapData.get_map()
	var boards := 0
	var wrong := 0
	for i in range(0, map.buildings.size(), 7):
		var row: Array = map.buildings[i]
		if float(row[8]) < 0.0:
			continue
		var bd := CityCell._building_of(row, Vector3.ZERO)
		var rng := RandomNumberGenerator.new()
		rng.seed = bd.seed_v
		var spots := []
		var mb: Array[MeshBuilder] = []
		for k in 5:
			mb.append(MeshBuilder.new())
		Facades.build(bd, Areas.at(float(row[0]), float(row[1])), rng, mb[0], mb[1], mb[2], mb[3], mb[4], spots)
		for sp: Dictionary in spots:
			if sp.k == "shop" and sp.has("sign"):
				boards += 1
				if SignTiles.TRADES[sp.sign] != sp.t:
					wrong += 1
	assert_gt(boards, 200)
	assert_eq(wrong, 0)
