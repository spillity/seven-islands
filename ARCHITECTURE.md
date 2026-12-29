# Seven Islands architecture

Owner of core architecture: the lead (one owner). Isolated features can be
built in parallel, but changes to the autoloads, `CityLayout`, `PlayerInput`
or the block format go through the lead.

## Targets this code is built against

4GB Android (Helio G85 / Snapdragon 680), stable 30fps, under 200MB store
download, under 1.5GB installed. Low preset: Compatibility renderer, 3D at
0.7 scale, one sun with 40m shadows in 2 splits, 1024px shadow map, no
SSAO/SSR/SDFGI/volumetric fog, depth fog 120-250m, physics at 30 ticks (Jolt)
with physics interpolation, `max_fps = 30`.

## Autoloads

| Name | File | Job |
| --- | --- | --- |
| `Config` | `src/core/game_config.gd` | Preset, command-line options, fallback steps |
| `InputSetup` | `src/input/input_setup.gd` | Input map in code; keyboard and mouse into `PlayerInput` |
| `BenchRecorder` | `src/bench/bench_recorder.gd` | Per-frame and per-second logs, summary, screenshots |
| `BlockStreamer` | `src/world/block_streamer.gd` | Near ring 3x3 (threaded loads, a few nodes per frame), far ring 16 merged meshes, memory cap 12 |

## World

- `CityLayout` is the one source of truth for the street grid: roads every
  100m, 14m carriageway (2 lanes each way), 4m footpaths, lanes keep left,
  signal phases, footpath loops around each 100m lot. Traffic, NPCs, crowd,
  the generator and the bot all use it, so they always agree.
- `BlockGenerator.generate(block, seed)` builds one 200m block: ground
  (1 draw call), 4 building shells (cast shadows), 4 detail meshes (hidden
  past 75m), props (hidden past 110m), box colliders per building, and an
  occluder. About 11 draw calls and 45k triangles a block. Everything is
  vertex coloured with one shared material (`WorldMaterials`).
- `tools/bake_blocks.gd` saves every block as a compressed `.scn` plus a far
  mesh `.res` into `world/blocks/` (not committed; CI and exports bake it).
  The real game will replace generated blocks with Blender-authored ones in
  the same format: one scene per block, same node names.

## Actors and vehicles

- `PlayerInput` is the only way intent reaches the player, taxi and camera.
  Keyboard (`InputSetup`), touch (`TouchControls`) and the bench `Bot` all
  write into it, so the bot exercises the same code a player does.
- `Humanoid`: 20-bone `Skeleton3D`, skinned greybox mesh, AnimationTree (see
  "On-foot movement"). Bone names match a Rigify export so Blender
  characters can drop in.
- `Npc` (CharacterBody3D, wander / idle / flee) and `NpcManager` (keeps 20
  within 60m, recycles, never frees). `Crowd`: one MultiMesh per body, 150 walkers (285 on PC),
  posed in `crowd.gdshader` from a pose texture.
- `TrafficManager`: kinematic `AnimatableBody3D` vehicles on lanes, car-ahead
  gap keeping, red-light stops, Bezier turns at junctions, recycling within
  170m of the player.
- `Taxi`: RigidBody3D with four raycast wheels (spring-damper, lateral grip,
  rear drive, brake-then-reverse). Tuned for 30Hz physics. Chosen over
  `VehicleBody3D` because the slice spec wants full control of the feel.
- `ShoulderCamera`: SpringArm3D rig; foot 2.2m back/0.6m right/1.6m up,
  car 5m, and the raised chase fallback.

## Bench

`Bot` scenarios match the Firebase Test Lab game-loop numbers: 1 walk
(180s, 6 block edges), 2 drive (180s, about 12 edges), 3 soak (15 min of
drive, park, walk, board), 4 headroom (drive with the cap off).
`ci/check_results.py` checks `summary.json` against the pass marks; desktop
CI enforces only the device-independent ones (draw calls, triangles,
streaming), phones enforce all of them.

## Decisions taken while building (vetoable)

- Smart NPCs follow footpath loops from `CityLayout` instead of a baked
  NavigationMesh: cheaper on phones and deterministic for the bot. A navmesh
  comes back if missions need free pathing through lanes.
- Blocks hold 60-70 buildings rather than 30-40: closer to Colaba density and
  still inside the per-block budget.
- Crowd animation is a vertex-shader limb swing rather than a baked
  animation texture: one draw call either way, far less code.
- Baked blocks are about 22MB for 49 blocks. Fine for the benchmark APK; the
  real city will need texture atlases and shared modules to stay small.

## Next steps

1. Android export in CI (export templates from GitHub releases, debug keystore
   generated in the job).
2. Test Lab game-loop plugin: `TEST_LOOP` intent filter, scenario number and
   log file into `DeviceInfo`, thermal headroom from `PowerManager`.
3. First phone runs on the free Spark quota, then fallbacks if needed.

## Game (June district, first playable)

The program starts in `scenes/title.tscn` (`src/ui/title_screen.gd`: Story or
Online, see [ONLINE.md](ONLINE.md)); any option for the game itself skips it.
The game is `scenes/game.tscn` (`src/game/game_world.gd`); with
`--scenario=N` it hands over to the bench scene so CI and Test Lab runs are
unchanged.

- `MapLayout` (`src/world/map_layout.gd`) is the map data every system reads:
  the 8 x 20 block world (1.6 x 4 km), 100 m lot kinds (sea, beach,
  seafront, chawl, maidan, rail, station, market, fort, colaba, mill),
  districts and the month each opens, `road_exists` / `road_open`,
  landmarks and Island Rail stations. The streamer only loads blocks open
  this month, traffic only uses open roads, crowds avoid the sea.
- `Vehicle` (`src/vehicles/vehicle.gd`): one arcade controller, five
  tunings in `Vehicle.SPECS` (scooter, motorbike, taxi, hatch, tempo).
  Forces scale with mass. Two-wheelers lock roll and pitch and lean the
  body visually. `Taxi` is the taxi tuning, kept for the bench.
- Missions are data (`MissionDefs`) played by `MissionRunner`, which has no
  nodes: the world feeds it positions and answers its signals (dialogue,
  chase runner, rhythm game, photos). Step types: STORY.md, "Mission data
  format". `StoryState` is the save file (user://save.json).
- UI: `GameHud` (objective, money, calendar, timer, compass, minimap),
  `DialogueBox`, `RhythmOverlay`, `TouchControls` (adds SNAP and START).
- `StoryBot` (`--autoplay`) rides the scooter on real physics, then plays
  every June mission and the ZipZap side job, writes screenshots and a
  log, and exits non-zero if anything fails. CI runs it.
- The generator builds the coast, beach, maidans and rail from `MapLayout`;
  the game only adds the far ocean plane and invisible district walls.


### Things to do in missions (story v3)

`StoryPlay` (`world.extras`) owns everything that happens while Adi is doing
something: `Banter` subtitles, loads, goon cars (a `PoliceChase` with `ram`),
`TailTarget`, the parades (`ParadeStage`, and `TroupeStage` for people
playing on the spot) and the hands-on games. A game is a
`MiniGame` (src/ui/games/): it builds a little set (`PlaySet`) at the real
spot, takes the camera and the keys, and reports a score from 0 to 1 through
`finished`; `_auto()` plays it for the bots. The rules live in `MissionRunner`
(suspicion, spill, clock), without nodes, so tests/unit/test_story_play.gd
covers them. `MomentDirector` (`world.moments`) offers the street moments.

## Real-street map (Dec 18 2026)

The game now runs on a compressed copy of real South Bombay instead of the
square grid. The grid city (CityLayout, MapLayout, BlockGenerator,
TrafficManager) stays for the benchmark scenes only.

- `tools/osm/build_map.py` turns the OpenStreetMap extract in `data/osm/`
  (ODbL, credit in `data/osm/LICENSE.txt`) into `data/map/`: a road graph at
  half scale with real road widths, minor streets thinned and close junctions
  merged; a 2 m ground-class raster (sea, land, sand, grass, rail, promenade,
  road, footpath); rail lines, stations, place anchors, story district bands
  by latitude, and ~20k street-front buildings placed along every road side.
  CI rebuilds it and fails if the committed data drifts.
- `MapData` loads that data and answers road, lane, footpath and ground
  queries. `Places` turns anchors into story spots on footpaths, street
  routes and delivery drops.
- `CityCell` builds a 200 m cell: ground rectangles by class, coast faces,
  sea wall and tetrapods on promenades, road ribbons along the real
  polylines, raised footpaths with painted kerbs, centre dashes, junction
  discs, lamps and trees, rail track, and buildings from BlockGenerator's
  building kit. One ocean plane in the game world covers all water.
- `BlockStreamer.use_real_map()` streams cells from `world/cells` (bake with
  `tools/bake_blocks.gd -- --cells`).
- `RoadTraffic` drives the road graph: lanes keep left, junction yield,
  curved turns, spawns past the fog and out of view, cars knocked by the
  player stop and get shoved. Crowd and smart NPCs walk the footpaths.
- Review renders: `tools/map_views.gd`.


## Public transport (Dec 19 2026)

Owned by the transit thread; everything lives in `src/transit/`, plus
marked one-line hooks in `game_world.gd` (search for "transit").

- `tools/transit/build_transit.py` turns `data/map/map.json` into
  `data/transit/transit.json` (CI fails if it drifts): three local-train lines
  on the real OSM rail corridors, smoothed into one centre line each (Sea Line
  on the Western corridor, Mill Line on the Central, Dock Line on the Harbour,
  which shares the Mill Line's track out of The Terminus), 19 stations with
  invented names, level crossings; ten SBT (Saat Bet Transport) bus routes,
  each a closed kerb-lane loop on the road graph with A* that keeps to
  one-way rules and prefers main roads, and 140 shared stops with invented
  names.
- `TransitNet` loads it. `TransitWorld` builds the fixed parts per 200 m
  cell: raised ballast beds, sleepers, rails, OHE masts and wires, compound
  walls, stations (side platforms at real 840 mm height, canopies, name
  boards in Devanagari and English, live next-train indicators, benches, tea
  stall, booking office, stairs, end ramps), crossing barriers, and bus
  shelters with name and route boards.
- `TrainService`: timetable, no simulation. A train's place is a pure
  function of the transit clock and its departure number (one every 4 min
  per line): in from off the north edge, all stations to the terminus,
  layover, crossover, back north. 9-car rakes of 20.6 m, kinematic bodies
  only near the player. Barriers drop and traffic waits.
- `BusService`: every bus simulated along its loop (cheap), with gap keeping
  against traffic, other buses and the player, dwell at every stop, layover
  at the ends; bodies only near the player. Traffic queues behind them.
- `TransitPeople`: pooled Humanoids waiting, sitting, boarding and alighting
  at stops and platforms near the player.
- `Transit` is the facade the game uses: prompts, boarding dialogue (pick a
  stop or station, pay the fare), rides (bus camera, or Adi standing in the
  open doorway), E dozes to your stop (fade, honest clock jump), TC fines.
- Test: `tests/unit/test_transit.gd`; `--transit-bot` rides a bus and a train.

## Graphics tiers and the realism pass (Dec 2026)

`Config.tier` is `"pc"` on desktop and `"mobile"` on phones (`--tier=mobile`
previews the phone tier on PC).

### People (rebuilt Dec 23 2026)

Everybody is a painted **look**: one mesh per kind of person, body and clothes
together. `tools/art/people/looks.py` lists them all: 45 street looks named
`<body>.<outfit>` after `Wardrobe.OUTFITS`, and 36 story people.

| Mesh in `art/people/` | Triangles | Who gets it |
| --- | --- | --- |
| `<look>.res` | 18k street, 20k story, with 3 lighter levels (9k, 4.2k, 620) | `Humanoid` (phones start lower, `lod_bias`) |
| `<look>_mid.res` | 4.2k | crowd within `Crowd.NEAR_M` on PC |
| `<look>_far.res` | 620 | the rest of the crowd, phones, `StreetPeople` baked in cells |

- **Colours** are not in the mesh. Every vertex has a slot (skin, top, bottom,
  hair, shoes, accent) that the shader dyes: instance uniforms `dye_*` for a
  `Humanoid` (`PeopleLooks.dye`), eight shades per slot for the crowd. One mesh
  serves every colour and nothing is built during play.
- `src/art/people.gdshaderinc` is the paint for both: weaves, brush strokes,
  soft light on skin, sheen on hair. It draws the eyes itself from the UV.
- An outfit names its look in `"look"`; `SceneCast` sets the story ones from
  `PeopleLooks.STORY`. Without it the body type picks a plain look.
- All looks of a body must have the same joints, because walks, seats and the
  crowd's pose textures are made per body (tested in `test_realism.gd`).
- **Tools:** `dress.py` (accessories, skin, face), `tailor.py` (shirts, kurtas
  and trousers cut as one solid with the arms held out, so shoulders are
  continuous cloth), `barber.py` (hair, beards, caps grown off the skull),
  `levels.py` (light copies: hidden triangles go first, then simplification).
  Look at people with `looks_show.gd`: posed (`--states=ride,sit,w:easy`),
  talking (`--jaws=0,1`), from behind (`--views=2.8`) and, always, some metres
  off through the game's kind of camera (`--dist=5`).
- The lighter levels come from `levels.py`, not from the engine's
  `generate_lods`, which tears loose clothes open below about 15k triangles.
- Rebuild (needs a MakeHuman checkout, numpy, scipy, scikit-image, bpy and
  fast-simplification, all free): `looks.py`, then `bake_looks.gd`, then the
  cells (`tools/bake_blocks.gd -- --cells`), which hold balcony people.
- Never store the near mesh with `ARRAY_FLAG_COMPRESS_ATTRIBUTES`: a skeleton
  can't move compressed vertices on Compatibility.

### Vehicles and streets

- **Vehicles:** `vehicle.gdshader` adds a clear coat with a sharp reflection of
  the sky and a city skyline (`env_reflect.gdshaderinc`, analytic, works on
  Compatibility), chrome, and model-space wear (grime, dust, streaks, chips,
  rust) driven by `instance uniform float wear` (set per car with
  `set_instance_shader_parameter("wear", x)`, default 0.45).
- **Streets:** `StreetKit.for_edge(map, e)` picks surface, footpath, kerb
  paint, centre and edge lines, lamp style, gutters, bollards and wear decal
  densities from the district, road class and a per-street seed.
  `CityCell._dress_road` draws them in the cell's existing ground, props and
  cutout meshes, so there are no new draw calls. Review renders:
  `tools/art/street_views.gd`.

## PC settings, combined build (Dec 23 2026)

- `Config.PRESETS` (low, medium, high) sets render scale by pixel budget,
  MSAA/FXAA, shadow range and size and a 60 fps cap. `Config.quality == ""`
  means the phone preset: phones, `--tier=mobile` and `--scenario` bench runs.
  `PauseMenu` (Esc) switches them; saved in `user://settings.cfg`.
- Mouse clicks no longer pretend to be touches; `Config.is_touch()` is phones
  or `--touch` only.
- Footpaths stop where another carriageway begins (`CityCell._free_width`,
  `MapData.on_other_road`), so dual roads keep both their lanes.
- A won mission fight stays quiet until the mission's own `escape` step sets
  the wanted level (`Combat.release_heat`). Being caught mid-mission drops the
  mission and puts its giver back (`game_world._drop_mission`).
- `--autoplay --fast-shots` draws only the frames the story bot saves, which
  makes screenshot runs quick on software renderers.

Crowd detail: on PC each crowd body has two MultiMeshes. Walkers within
`Crowd.NEAR_M` of the player use the ~5k triangle body, the rest the ~600
triangle one, packed with `visible_instance_count`. This took the walk bench
from 1.17M to 0.34M triangles a frame. Read walker positions with
`Crowd.walker_xf(i)`, not from the MultiMeshes.

### How vehicles should drive

`tools/make_vehicle_profiles.gd` holds two tables: `FEEL` (speed, weight, gears)
and `DRIVE` (seconds to 50 km/h, braking, cornering, body roll). It works out
the thrust that hits each sprint time. Edit the tables and rerun it, never the
`.tres` files. `tools/handling_lab.gd` measures all 44 on a flat pad.

Road-test figures the classes are tuned around, a little quicker than life off
the line because the map is half scale:

| Class | Real | Source |
|---|---|---|
| 110cc scooter | 0-60 in 10.3 s, 60-0 in 26 m | [ZigWheels](https://zigwheels.com/news-features/general-news/honda-activa-6g-vs-tvs-jupiter-performance-and-mileage-compared/46014) |
| Old taxi | 40-0 in 13.9 m, very slow, vague steering | [Autocar India](https://www.autocarindia.com/auto-features/taxi-test-269395) |
| Hatchback | 0-60 in 5.6 s, 80-0 in 28.9 m | [Autocar India](https://autocarindia.com/car-reviews-amp/maruti-swift-road-test-review-432976/tech-specs) |
| Auto | 63 km/h, 2.88 m turning radius | [CarDekho](https://trucks.cardekho.com/en/trucks/bajaj/compact-4s/specifications) |

The other classes are judged from these and from general knowledge, not from
tests of a particular model.

- Cars and autos move by `TyreModel`: two axles whose tyres share one budget of
  grip between turning, braking and pulling, solved six times a tick. Running
  wide, a light tail under braking and ordinary slides come out of it. Small modern cars pull with the front wheels
  (`FRONT_DRIVE` in the profile tool), old taxis and trucks push with the back.
- Two-wheelers turn by leaning: steering sets a lean the bike falls into, the
  lean sets the turn (`Vehicle._ride`). Riders and drivers sit in the leaning,
  rolling shell (`seat_transform`).
- Space locks the back wheels. On its own it slows a car about a third as hard
  as the pedal and runs straight. With steering above 5.5 m/s it is a held
  drift (`DriftHold`): the tail swings out to the profile's `drift_angle` and
  stays there, steering the other way swings it over, letting go catches it.
  It exists because gas, steering and Space together used to spin cars round.
  On two wheels the back tyre skids and steps out.
- Grip and brakes are above life on purpose (`GRIP`, `BRAKES` in the profile
  tool). The pause menu's Steering setting scales the lock.
- Full lock is as much as the tyres can use at that speed. A key press goes
  most of the way at once and eases in the rest (`ramp_steer`), so a tap nudges.
- Off the throttle every vehicle slows by itself (`coast`).
- The camera looks a little into bends and toward where a sliding car is really
  going (`ShoulderCamera._look_into`).
- `--key-bot --new-game --key-kind=taxi [--key-pad]` drives set moves on real
  key events and logs them; `--drive-bot --drive-keys` drives the streets with
  whole key presses a fifth of a second late. Judge handling with these: bots
  that write `PlayerInput` directly miss anything wrong with the keyboard.
- Vehicles do not collide with people. `Combat.run_over` knocks down whoever is
  in the way and takes that share of the vehicle's momentum.
- Tests that play no story: `--crash-bot` (rams everything) and `--drive-bot`
  (drives nine vehicles round the open streets), both with `--new-game`.

## On-foot movement

- `Player` steps up kerbs and stairs up to `STEP` (0.3 m) by itself: a capsule
  meets a 15 cm edge as a wall, so `_step_up` lifts him to its top and holds him
  there until he stands over it, while the drawn body eases up. Ask
  `Player.on_ground()`, not `is_on_floor()`, whether his feet are down.
- Walks are recorded human strides: `tools/anim/cmu_walks.py` averages the steady
  strides of CMU motion-capture takes into `data/anim/walks.json` (source and
  terms in `data/anim/README.md`). `Gait` fits a take to each body by two-bone IK,
  so a planted foot travels back exactly `stride` metres per loop. `STYLES` names
  the take plus what is held and how much the body slumps. Only the limp, Adi's
  jog and run, two crowd runs, the idles and the `do_*` habits are computed. To add a style, add
  a line there and list it in `WALKS_FOR`. `export_presets.cfg` must include
  `data/anim/*`.
- Nine in ten of the crowd (`Crowd.STANDING`) and four in five smart NPCs just
  stand: at a stall, a shop front, a wall, or in a knot of two or three talking.
  `Footways.stand_near` finds the place, `DRAW` weighs the kinds, knots are laid
  out from the map in `_knot`. They are put there out of Adi's sight and stay
  until something scares them off; `_settled` people cost next to nothing. For a
  moment after a teleport they may appear in view, while the street fills.
- `Footways` holds the shared footpaths: side of the road, corners, crossings,
  lanes round carts and poles, and errand spots. Cells report shops, stalls and
  obstacles in their root meta `errands`, so rebake after changing them. Poles
  and trunks (any thin tall box in the cell's collision) are tied to their
  footpaths at bake time (`post_blocks`). `beside` pushes people out of
  whatever they still walk into.
- `Crowd` and `Npc` people have jobs: walk, go to a spot, do something there
  (buy, sip, sweep, lean, chat), or be indoors. They react to being bumped, to a
  raised gun and to Adi passing.
- `Wardrobe` is who is on the street and what they wear and carry: `OUTFITS` per
  body, weighted by area, kind of area (`KIND`) and hour; `BUSY` is how full each
  area is. Every garment of a body is in its one mesh and hidden in the shader by
  an outfit bitmask, so a crowd stays one draw per body. `CAST` gives the smart
  NPCs near Adi the same clothes.
- People are spread per metre of footpath, thickest near Adi (`Footways.pick_near`).
  A path must be measured before anyone walks it, which is slow for long streets:
  `Footways._survey` does it a little each frame ahead of Adi. Never call
  `Footways.ok` for many new edges in one frame.
- `Player.jump()` (Space, JUMP on phones) with poses from `JumpModifier`, which
  sits on top of the walk clips; `PlayerInput.jump` is the edge.
- `StreetCam` films passers-by close up in the real game: `-- --new-game
  --story-from=a4_visarjan --street-film=DIR --film-places=a,b --film-secs=N`.
  `--film-wide` takes still pictures down the street and counts who is about.
- `Humanoid` turns styles into clips on first use. All moving clips last one
  second and stay in step (`gait` blend space, `sync`); `set_speed` sets the
  `pace` time scale from ground speed over stride length. `set_walk("limp")`
  swaps the walk, `look()` turns the head, `lean()` tips the body.
- `Crowd` bakes a body's styles into a 60 px wide half-float texture (20 bones x
  3 matrix rows, `KEYS + 1` rows per style). Instance custom data is step phase,
  style A + 32 x style B, tints, and the A to B blend. Carried things (phone,
  bag, basket, stick) are in every body mesh and hidden by id.
- Rig naming: `L_` bones are at +X, which is the person's right hand side.
- `Player` always moves the way Adi faces; the facing turns at a limited rate.
- Review: `tools/anim/gait_sheet.gd` (pose sheets), `tools/anim/walk_film.gd`
  (clips). Tests: `tests/unit/test_gait.gd`.

## Map fixes (Dec 23 2026)

- `build_map.py` `part_roads`: dual carriageways take the narrower `DUAL`
  widths and every pair of side-by-side roads is pushed apart, because half
  scale halves the gap but not the widths. `lanes_way` in an edge is its lanes
  in one direction (`MapData.e_way`); `st` numbers the real street
  (`e_street`), so `StreetKit` keeps one look along it.
- Short bridges over the railway are kept as level crossings
  (`crossing_bridges`). Long flyovers are still left out: there is no height.
- Anything placed beside a road asks `MapData.off_road` and `near_rail` first.
- `CityCell.road_y`: roads that still meet at a narrow angle are layered, not
  coplanar. Paint stops where another road crosses.
- After a map change run, in this order, `tools/osm/build_map.py`,
  `tools/landmarks/place_landmarks.py`, `tools/transit/build_transit.py`, then
  rebake. Cells baked from another map are ignored (`stamp.res`).

## Scenes

Every `talk` and `cutscene` step is played by the director, `CutscenePlayer`
(`src/ui/cutscene_player.gd`). It finds open ground near the place
(`SceneStage`), puts everybody who speaks on a mark (`SceneActor`, dressed by
`SceneCast`), gives them gestures and eyelines (`Acting`), moves their lips to
the recorded line and cuts the camera to whoever is talking or listening. A
line needs no directions to play as a scene. Two scene steps in a row share
one stage. If Adi is riding with the mission's `companion`, the talk happens
on the vehicle.

Directions live in `src/cutscene/notes/<act>.gd`, never in the mission data
(voice files are keyed by the exact line): `NOTES[mission id][start of a line]`
is a dictionary with any of these keys.

| key | what it does |
|---|---|
| `shot` | `"close"`, `"close Raju"`, or a list `[[second, "kind who"], ...]`. Without a name it is the speaker. Kinds, wide to near: `wide high master two full three low medium ots close tight`, and `hands profile back up` |
| `act`, `acts` | the speaker's move, or `{who: move}`; a move is a name or `[[second, name], ...]` from `Acting.MOVES` |
| `pose`, `hold` | `{who: name}` held until changed, `""` ends it: `Acting.POSES`, `SceneProps.NAMES` |
| `to`, `look` | who the line is said to; `{who: name}` or `{who: [x, z, height]}` for eyes |
| `cast`, `marks` | who is there when the stage is set, and where: `{who: [x, z]}` |
| `enter`, `go`, `exit` | `{who: [x, z]}`: walks on from there, walks to there, walks off and is gone; `run: true` for all of them |
| `park`, `mount`, `drive` | `{name: [kind, x, z, degrees]}`, `{who: name}`, `{name: [x, z, m/s, leaves]}` for vehicles on the set |
| `at` | `[place, east, south]` to stage the whole beat somewhere else |
| `before`, `after`, `sfx` | seconds of quiet either side of the line, a sound from `art/audio/sfx` |

Stage metres: x runs from Adi (-0.62, 0.10) to the other person (0.62, 0), z
towards the camera, so negative z is behind them. `cast`, `marks` and `at` count
from the first line of a scene; on later lines `marks` places someone who enters.

Checks: `tests/unit/test_scenes.gd` (names and line starts), and a picture of
every camera set-up, without playing the mission:
`godot --path . --audio-driver Dummy --fixed-fps 10 -- --new-game
--story-from=a1_debt --scene=a1_debt:2-5 --sheet=/tmp/a.jpg` (steps 2 to 5).
`tools/anim/cast_sheet.gd` draws the cast.

**What the camera can see.** Leaves, hedges, awnings and shop goods have no
collision, so before staging a scene `SightWalls` turns the triangles drawn
within 16 m into a temporary body on layer 1024 that only the director asks
about. New street art needs nothing extra. In play, awnings are thin boxes on
layer 512 (`CityCell.SHADE_LAYER`) that only `ShoulderCamera` meets, leaf cards
fade out within 2.6 m of the lens, or about 7 m round the crosshair with a gun
up (`city_cutout.gdshader`, global `leaf_clear`), and garden walls
from `Facade.compound` are solid. Shop awnings are drawn in the cutout mesh,
and `city_cutout.gdshader` rolls one back to its wall, smoothly, as the camera
comes under it. A person within 1 m of the lens is not drawn (the
`ShoulderCamera.BYSTANDERS` group, and `crowd.gdshader`).
Pictures and costs of a change to the look: `tools/art/GFX_ROUNDS.md`. Places given by `MissionDefs.at` are moved
out of front yards to the footpath (`MapData.out_of_yard`). Awning and wall
bodies are part of the cell, so rebake after changing them.

## Areas (Dec 23 2026)

Each part of the city follows its own rules, so a local can tell Fort from
Kalbadevi or Colaba while driving. The aim is the feel, not a copy.

- `data/map/areas.json` is the one place for them: 18 areas with colours,
  building mix and heights, laundry, cages, shops by trade, stalls, trees,
  wires and street kit. An area can have a `parent`. `specials` are one-off
  buildings (cottage lane, theatre, twin towers), put on the free frontage
  nearest to `near` (lat, lon). `clear` rectangles stay empty for hand-built
  places.
- `tools/osm/build_map.py` reads it to choose and place the buildings and
  writes a 20 m grid of area numbers; `Areas` (`src/world/areas.gd`) reads it
  in the game. Neighbours in a joined row share corners. A wall may never
  stand on a footpath (checked on a 0.5 m raster and in `test_areas.gd`).
- Building row: `[x, z, yaw, w, d, floors, style, seed, set]`. `set` is the
  front yard; -1 is a building behind the front row, drawn as an outline.
- `src/world/facades/<style>.gd` draws one building type through the shared
  kit in `facade.gd`; `far()` is the outline for distant cells. Add a type:
  a file there, its name at the end of STYLES in `build_map.py` and
  STYLE_NAMES in `city_cell.gd`, then use it in an area's `mix`.
- `AreaProps` has the trees and stalls, `SeaFront` the sea wall with its
  sitters, `ShopTiles` the open shop fronts (`tools/art/gen_shops.py`).
- Budget: under 450k triangles in the busiest cell and under 32k of it drawn
  at every distance. Street views come to 95k-460k triangles and 34-69 draw
  calls (PC gate 1M).
- Look at it: `tools/art/area_views.gd` (`--areas=`, `--type=`, `--special=`).
- The world is still flat: hills, flyovers and the big rail bridges wait for a
  height system.
- The map reaches north to all of Worli, Prabhadevi and Dadar (lat 19.02694).
  z counts from the north edge, so this moved every z by exactly +1600, eight
  cells. `StoryState.MAP_ID` changed with it: an old save keeps its progress
  and starts at home. Extra OSM downloads go in `data/osm/<name>_<part>.json.gz`.
- `sea_side` in `areas.json` puts open sea beside a road (the Worli sea face,
  without the land reclaimed since). An area with `packed` fills its blocks
  with small houses drawn in full (the fishing village).
- A full bake (`--month=12`) is 412 cells and about 1 GB; the June one is
  about a third of that. Nearly all of it is vertices, already shared and
  compressed.


## The water's edge (Dec 27 2026)

- Nothing on foot or on wheels can get into the sea: `CityCell._shore_walls`
  puts an invisible wall (layer 32, so the camera ignores it) along every
  run of coast, beaches included.
- The 2 m ground squares touching a sea wall are drawn low (`SHELF`), so they
  no longer stick out past the parapet. Where grass or a plot lies between the
  road and the water, the Sea Curve's own line carries the parapet.
- A district the story has not opened is drawn as plain shapes, near or far,
  so its land never shows as open sea.
- `FishingBoats` anchors a few boats with fishers off the Sea Curve.

## Crashes and damage (Dec 23 2026)

- `Vehicle._crash_check` finds a blow from the sudden change of speed plus
  the contact point. Two loose vehicles are left to Jolt; a parked (frozen)
  one, or a car on rails, goes through `CrashMath.exchange`.
- `Crashes` (`src/game/crashes.gd`) takes a traffic car or police jeep off
  its rails the moment it is hit (over 2.5 m/s) and puts a real `Vehicle`
  with the same body, colour and driver there. It also owns wrecks, drivers
  going back into traffic (`RoadTraffic.rejoin`, when present), thrown riders
  and Adi's tumble. Every new `Vehicle` in the world needs `crashes.watch(v)`.
- `VehicleDamage` hangs off a body's MeshInstance3D from the first knock:
  dents, broken glass and lamps, soot and smoke in the vehicle shaders
  compiled again with `DAMAGED` (`dents.gdshaderinc`). Undamaged vehicles
  draw exactly as before.
- What stays on its rails still reacts (`Crashes._jolt`): a bus halts and
  rocks, the getaway car loses speed. Carts tumble (`LooseCart`). Bullets go
  through `Crashes.shot`, fists through `Crashes.thumped`.
- `StreetFolk` (`src/combat/street_folk.gd`) is the one list of people who can
  be hit: walkers, smart NPCs, commuters, stall people baked into the cells,
  the painted lane, and any loose `Humanoid`. `Combat.run_over`, `punch` and
  `_pellet` all use it. Baked people carry a `folk` record on their mesh node
  (from `StreetPeople.add`), so **cells need a rebake** when that changes. Story
  people fall, get up and return (`Victim.stand_in_for`). Children cannot be hit.
- A body with `sync_to_physics` sweeps when teleported and hits what is in
  between: drop its collision layer for a few ticks.
- Checks: `-- --new-game --hit-bot [--hit-at=0..10 --hit-each=N]` (hits one of
  every kind of person and vehicle by car, fist and gun),
  `-- --new-game --crash-bot [--crash-hits=N --crash-from=N]`,
  `-- --new-game --crash-film=DIR [--crash-take=N]`,
  `tools/crash/damage_sheet.gd`, `tests/unit/test_crashes.gd`.

## Street traffic (`src/traffic/road_traffic.gd`)

- Each car drives along its own `path`: lane stretches with rounded bends,
  and a curve across each node. `Car.at` / `Car.fwd` are its true pose.
- Speed follows the car in its path (Intelligent Driver Model). At junctions
  a car is let on only when no crossing car is, longest wait first.
- A car never moves into another vehicle. If some end up each waiting on the
  next, one respawns unseen, or reverses when in view.
- Other vehicles (buses, the getaway car, hailed rides, physics vehicles) call
  `RoadTraffic.join_rail(body, size)` to be solid to traffic; kinematic ones ask
  `RoadTraffic.may_move(body, xf)` before each step.
- Buses can't reverse: two that turn across each other would wait for ever.
  One held too long by vehicles (not by Adi) goes on to the next clear bit of
  its route, out of view if it can (`BusService._held_up`).
- A failed mission step starts again from where that step began
  (`GameWorld._checkpoint`); the pause menu can restart or quit a mission.
- Spawns are always clear of everything; with no free spot a slot waits
  hidden (`Car.parked`). Teleports are untouchable for three ticks.

## Weather

`Weather` (src/world/weather.gd) owns the sky and the sun once the world is
up. Rain is one mesh that wraps round the camera in its shader, the puddles
and the flood are one sheet of water. Missions ask for it with `weather`;
outside them July and August have showers. The rain sound and wet footsteps
read `weather.rain`.

## Taking, scoring and side jobs (Dec 27 2026)

- `GettingIn` walks Adi to the door, pulls the driver out and seats him; E
  takes, T talks. Missions and Online swap at once.
- `GameWorld.hit_stop()` freezes the world for a few hundredths of a second.
  Under `Combat.KNOCK_SPEED` people stagger (`Victim.reel`), above it they fall.
- `MissionScore`: a star for finishing, one for no failed step, one for being
  quick on the road (`goto` and `run` steps only). Kept in
  `StoryState.records`; the pause menu lists missions and plays them again for
  stars only. Every failed go at a timed step adds 15% time, up to 45%.
- `StreetJobs`: races (`race` steps, against a `CarChase` with `pace`) and
  drift trials (`drift` steps). Race times follow the top speed of what Adi
  came on. Add one with a line in `JOBS`; pick the seed so that
  `Places.street_route` has no U-turn.
- `Chaos` is the street score: slides (`DriftMeter`), close passes, air,
  losing the police. A crash banks it. `SmallTasks` are the three rolling ones.
- `AutoPicture` steps the graphics preset by measured frame rate while
  Graphics is on Auto.

## Time of day (Dec 27 2026)

Everything is painted for dusk; `Daylight` holds the afternoon (sun, shade,
haze) and `Weather._hour()` blends the two by `Weather.light.share`, under the
rain. On the street a clock gives 16 minutes of afternoon and 7 of dusk; Online
it runs from the room's age, so friends see the same. A story mission is by day
unless it says `"light": "dusk"`. The clouds are in `painted_sky.gdshader`;
car paint and glass read the global shader parameter `sky_day`.

## The police (Dec 23 2026)

- `Heat` (`src/game/heat.gd`, no nodes) holds the level and what the police
  know: CHASE while a cop sees Adi, SEARCH (a circle round where he was last
  seen, and the ride he was on) once they lose him. Its clock clears every
  level at once. All tuning tables are at the top of the file.
- Report a crime with `GameWorld.commit_crime(level)`, not `heat.crime()`:
  it decides whether a cop saw it, a passer-by phones it in, or nobody did.
  Missions that want the police at once still call `heat.crime()`.
- `GameWorld.tick_wanted()` runs every frame however Adi travels, and tells
  `PoliceChase` where he is, whether he is in a crowd (`hidden`) or carried
  (`blind`).
- `PoliceChase` (`src/traffic/police.gd`) must only use `believed()`, never
  `target`, unless `knows()`. The jeeps tire the longer they are on his tail
  (`tiredness()`). The havaldar who gets out is a `Victim` of kind
  "constable". With `ram` and no `heat` the same class drives Pinto's cars.
- Jeeps and Pinto's cars drive along the streets (`_plan_streets`), slow for
  bends, and never pass through a vehicle (`RoadTraffic.may_move`): they scrape
  past, back up, or, when stuck out of sight, come round another way.
- From level 2 the jeep furthest behind goes round to the front (`_cutter`,
  `ahead()`), from level 3 a street 135 m on is closed by two jeeps with a
  3.6 m gap (`Block`). One jeep fewer chases meanwhile, and getting through
  tires the rest. `radio` says what they are up to; the lines are the
  `cop_radio_*` barks.
- `PoliceBooths`: roadside chowkis that take half the usual chai-paani.
- Checks: `-- --new-game --cops-bot [--cops-levels=3 --cops-ways=taxi,foot
  --cops-runs=N --cops-trace]` drives away with no tricks and reports how
  often it gets away; `--cops-bot --cops-tricks [--cops-only=booth,crowd]
  [--shots-out=DIR]` tries every way out once.

## What a frame costs in the browser

Measured on an M4 Air next to Bhaukal, a three.js game: its frame takes 3 ms of
processor time, ours took 10 while driving and 3 with the tree paused, so game
code is the limit there, not drawing. What keeps it down:

- Work out of sight is done less often, always by the full time that has passed:
  walkers (`Crowd._turn`), buses (`BusService.update`), poses (`PeopleRate`).
- Trains are looked up in the timetable twice a second (`TrainService._maybe`).
- `Crowd._flush` leaves alone whoever has not moved.
- `MapData.yards_near` and `in_building` look in small squares, not whole cells.
- `Crowd._flush` deals out drawing slots every fourth frame or when somebody
  comes or goes; in between it only hands over those who moved.
- Traffic more than 45 m off looks at the road ahead every third tick
  (`RoadTraffic.THINK_M`); it still moves, and checks for a hit, every tick.
- Footpaths are measured beforehand: after the map changes, run
  `godot --headless -s res://tools/bake_footpaths.gd` (a unit test says when).
- The Web preset's `html/head_include` answers one WebGL question itself
  (is SCISSOR_TEST on?). The engine asks it every frame, and Chrome stops the
  game until its graphics process has caught up: 4.6 ms a frame with drawing
  done in software. Keep it when changing the page.

Tried and dropped: an engine compiled for speed (`optimize=speed`) instead of
the stock one compiled for size gained 1 to 3 %, within the noise.
