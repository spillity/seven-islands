# Painted look: how the Girgaon lane is made, and how to spread it

The lane stands in the map at `ReelSite.ORIGIN` (src/world/reel_site.gd, the only place
that holds its position). `data/map/areas.json` "clear" keeps generated buildings off it.
If the map's z shifts, move ORIGIN and the "clear" rectangle together.

**Aarsh approved the lane and asked to spread it (Dec 23 2026).**

## Rebuild
Needs numpy, scipy, Pillow, scikit-image, and a MakeHuman checkout for people.
1. `python3 tools/art/reel/lane_textures.py . [names]` paints the textures.
2. `python3 tools/art/reel/build_lane.py . [chawl stall street bridge green props beyond street_site]`
3. `python3 tools/art/reel/cast.py . <makehuman> [names]` makes the people.
4. `godot --headless --import --path .`, then
   `godot --headless --path . -s res://tools/art/reel/bake_lane.gd -- [names]`
   writes `art/lane/*.res`, the `_shadow.res` files and the people's `_far.res` bodies.

## Look at it
- `reel_shot.gd`: the reel's camera, 1180 x 2300. Compare with the reel frame at 4.5 s.
- `site_shot.gd -- --out=DIR --only=street`: the lane in the real map.
- `play_check.gd -- --new-game --stop=1`: the real game with Adi put there, prints draws and triangles.
- Never commit reel frames or crops of them.

## Rules that make it look right
- Compatibility renderer: ALBEDO, vertex colours and textures are sRGB. Never convert to linear.
- Every surface is `painted.gdshader`: flat paint, soft wrap light, brush strokes. No gloss, no normal maps.
- Colour lives in vertex colours; a texture only adds dirt. Bake corner shade with `S.save(rays=.., dist=..)`.
- Trim is charcoal, not brown: the warm sun turns brown into red.
- Dirt starts under ledges, sills and the parapet. A clean wall looks fake.
- LaneLight: low warm sun on upper walls only, the street in soft violet shade, violet-to-peach sky.
- Vehicles keep the game's own model and finish. The lane only sets `lift` and `coat`.
- Soft contact patch under every foot and paw, or people float.
- Every strap, wire and handle must end on something.

## Limits
1 million triangles and 250 draws in the running game. The city alone takes about 650 thousand at the lane.
- People within `PaintedPerson.FAR_M` use the full body (6 to 8 draws), beyond it the one-surface body.
- Crowds are `_far` bodies in a MultiMesh and cast no shadow.

## How it spreads through the city
- **Light and colour**: `Lighting` builds on `LaneLight`; every matte shader calls `dusk_tint`
  (`src/art/dusk.gdshaderinc`) and the soft light in `soft_light.gdshaderinc`. Write plain daylight
  colours in code, the shader warms them.
- **Walls and roads**: `grime` and `dab` in `src/art/city.gdshaderinc` paint strokes, rain marks and
  worn patches. `Areas.limewash` leans grey plaster to ochre, `StreetKit._worn` holds pale roads down.
- **Buildings**: `src/world/facades/plaster_chawl.gd` is the lane's chawl for any street.
- **Stalls**: `vada_pav` and `chai` in `AreaProps`, at most one hot stall every few shops.
- **Clothes**: `Humanoid.TOPS` and `BOTTOMS`.
- **Trees**: big leaf cards round a dark heart (`AreaProps._heart`).
- **Bare side walls**: `Facade.dress_sides`, only where `CityCell._side_open` finds no neighbour.
- **Depth without triangles**: window panes are marked in the atlas with alpha near 0.63 (`sunk()` in
  `tools/art/gen_atlas.py`) and `city.gdshader` slides the sight line in behind them (`sight_slide`,
  `window_depth`, off beyond `window_range`). `shop.gdshader` does the same with a counter and a back
  wall (`counter`, `room`). Up and down faces are left alone. After changing the atlas run `--import`.
- **Cloth on side walls**: `Facade._side_washing`, by the area's `laundry`. The busiest cell sits just
  under its 450 thousand triangle limit, so anything added there must replace something.
- **Wall weathering**: `art/lane/weather.png` (`lane_textures.py <repo> weather`) carries the lane facade's
  mould, worn lime and rain runs on a 12 m tile; `dabs()` lays it over every upright face. It fades above
  24 m and on blue glass. This was the change that moved the score: flat mid-tone walls were the biggest gap.
- **Trim**: `Areas.sooty` takes pale trim to old putty and brown to charcoal.
- **Goods**: `StreetLife._display`, a sloping stand with a `goods_*` tile, 8 triangles, by the shop's trade.
- A separate agent put the streets at 5.5 to 6 of 10 against the lane for five rounds, then 6 against 5.5
  for the round before, shown side by side without being told which was newer. What it still asks for is
  modelled relief on plain blocks, finer leaves and signs, not more paint.

## Known gaps to the reel
Faces and hands are plainer, the tarp is rounder, leaves are squarer, the counter reads less like
steel, and the lane's people only move their heads.
