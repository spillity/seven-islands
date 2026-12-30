# Seven Islands

An open-source, free, open-world story game set in Mumbai, for Android first
(then iOS). Built with Godot 4.8 and open-source tools only. Code is MIT,
original art is CC BY-SA 4.0. No ads, no loot boxes, one complete package.

This repository currently holds the **greybox phone benchmark**: the test
that decides whether Godot can run a dense third-person Mumbai street at a
stable 30fps on a 4GB Android phone. The same scene grows into the vertical
slice (mission V1, "Meter Down").

## What is in the benchmark

- A 7x7 grid of streamed 200m greybox blocks (1.4km square), 3x3 at full
  detail around the player, the next ring as one merged mesh per block, fog
  beyond. Blocks load on a background thread and attach a few nodes a frame.
- A behind-the-shoulder camera on a SpringArm3D (5m chase in the taxi, and a
  raised chase camera as the fallback).
- Touch controls: move stick, look drag, run; steer buttons, gas, brake, horn.
- 20 smart pedestrians with a 20-bone skeleton and an AnimationTree (idle,
  walk, run), wandering footpaths and fleeing fast cars or the horn.
- 150 background walkers in one MultiMesh, animated in the vertex shader.
- AI traffic: 15 cars, 2 buses, 10 bikes and autos, keeping left, stopping at
  signals, turning at junctions, braking for whatever is ahead.
- A drivable taxi: raycast suspension on Jolt physics at 30 ticks a second.
- A bot that plays four routes and a recorder that logs every frame.

## Play on a computer

`godot --path .` starts the game. Esc pauses: controls, picture quality (Low,
Medium, High), full screen, quit. `--quality=low|medium|high` after `--`
overrides the saved choice; `--tier=mobile --touch` previews the phone version.
Bake the city once first, or the first ride streams it live:
`godot --headless --path . -s res://tools/bake_blocks.gd -- --cells`

## Run the benchmark

```sh
# once: bake the 49 greybox blocks (about 3 s, 22 MB, not committed)
godot --headless --path . -s res://tools/bake_blocks.gd

# play (WASD, Shift to run, Space to jump, F to enter/leave the taxi, mouse to look; --touch shows the phone UI)
godot --path .

# bench routes: 1 walk, 2 drive, 3 soak (15 min), 4 headroom (no fps cap)
godot --path . -- --scenario=2 --bench-out=/tmp/drive
python3 ci/check_results.py /tmp/drive

# unit tests
godot --headless --path . -s addons/gut/gut_cmdln.gd -gexit
```

Options after `--`: `--scenario=N`, `--duration=S`, `--bench-out=DIR`,
`--touch`, `--camera=raised`, `--fallback=1..5` (the plan's fallback steps),
`--npcs=N`, `--crowd=N`, `--render-scale=F`, `--shadow-distance=M`,
`--far=M`, `--no-occlusion`, `--no-shots`, `--generate`.

Each bench run writes `frames.csv`, `memory.csv`, `events.csv`,
`summary.json` and three screenshots.

## Testing

- GUT unit tests for the streamer, generator, traffic, taxi physics, NPCs,
  routes and stats (`tests/unit`).
- GitHub Actions runs the tests, then the walk and drive routes on a software
  renderer, and fails the build on any frame over 250 draw calls or 200k
  triangles. Screenshots and logs are kept as build artifacts.
- Frame times only count on real phones: Firebase Test Lab game-loop runs on
  the free Spark plan (next step, see `ARCHITECTURE.md`).

See `ARCHITECTURE.md` for how the pieces fit.
