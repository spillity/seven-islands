# Better graphics, same speed: how a change to the look is judged

The game runs in a browser, on whatever PC a friend has. A change to the look
is only kept if it costs nothing a player would notice.

## Limits, against the build before the change (same spot, same tool)

| What | Limit |
| --- | --- |
| Triangles in a frame | +3% at most |
| Draw calls | +5 at most |
| Texture memory, buffer memory | +5 MB each at most |
| Web download (gzip) | +2 MB at most |
| Street building (`cell_time.gd`) | +5% at most: the browser builds streets while you play |
| Pixel cost | no screen-wide effects, no new lights, no extra shadow passes, no dependent texture loops; a few maths ops or one extra texture read in a surface shader is fine |
| Shaders | no new shader file or material setting unless ShaderWarmup draws it (a new one freezes the picture the first time it is seen) |

## Tools (there is no graphics card here: frame rate cannot be measured)

    HOME=/tmp/h-yourname xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 -- --new-game --gfx-bot=/tmp/out [--gfx-spots=girgaon,fort] [--gfx-dusk]
    xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 -s res://tools/art/area_views.gd -- --out=/tmp/areas --areas=fort --per=1
    godot --headless --path . -s res://tools/art/cell_time.gd

The first shows the real game (people, traffic) and writes costs.json; the
second the streets alone, faster. Also: tools/art/street_views.gd,
vehicle_show.gd, people/looks_show.gd. Run `godot --headless --import` after
pulling. Tests: `godot --headless --fixed-fps 30 --path . -s addons/gut/gut_cmdln.gd -gexit`.

## The look

Aarsh likes the map, the buildings, the trees, the vehicles and the people:
improve on them, don't replace them. The goal is the reference reel, a warm
hand-painted animated film (no reel pixels in the game or repo). Colours in
data and shaders are sRGB; never convert to linear.
