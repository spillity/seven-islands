# Painted look: how the Girgaon lane is made, and how to spread it

The lane stands in the map at `ReelSite.ORIGIN` (src/world/reel_site.gd, the only place
that holds its position). `data/map/areas.json` "clear" keeps generated buildings off it.
If the map's z shifts, move ORIGIN and the "clear" rectangle together.

**Do not spread this look before Aarsh approves the lane.**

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

## Spreading it (Sonnet can do these, one pull request each)
1. **Light and city colours, together in one commit.** Remove the extra colour conversion in
   `src/art/city.gdshaderinc`, move `Lighting` to the SUN and ENV values in `LaneLight`, and use the
   painted sky everywhere. Then `ReelSite` no longer has to fade the light. Doing one without the
   other makes the city too bright or too dark. Check one view in each area before and after.
2. **Chawl as a building type.** New file in `src/world/facades/` (see "Areas" in ARCHITECTURE.md),
   made from `chawl()` in build_lane.py: mouldy parapet, sunshades, balconies with washing,
   sooty band with three worn sign boards.
3. **Stall kit.** Counter, tarp, tea shelf and tiffin rack from `stall()` and `props()` as street kit pieces.
4. **Crowd clothes.** Use the cast's cloth colours in the city crowd. The movement thread owns
   `Crowd.build_mesh` and the vertex part of `crowd.gdshader`.
Render each step from three street views and have a separate agent compare it with the lane.

## Known gaps to the reel
Faces and hands are plainer, the tarp is rounder, leaves are squarer, the counter reads less like
steel, and the lane's people only move their heads.
