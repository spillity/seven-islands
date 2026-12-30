# Art look test

A self-contained Godot 4.8 project (Compatibility renderer) that proves the art direction
from the reference reel: low-poly geometry, nearest-filtered 16 px painted textures,
golden-hour sun, warm master grade, and a night variant. The art bible holds the reasoning.

```
python3 gen_tex.py                      # regenerates tex/*.png (needs Pillow, numpy)
xvfb-run -a godot --path . --rendering-driver opengl3 -- shot=1          # shoulder cam
xvfb-run -a godot --path . --rendering-driver opengl3 -- shot=2 night    # night street
# extra flags: shot=3 (high view), nograde (skip the grade pass)
```

Each run saves `shotN[_night][_raw].png` and prints draw calls, primitives and video memory.
`grade.gdshader` is the master grade every look uses; `sky.gdshader` is the painted sky.

The folder has a `.gdignore` so the main game project skips it; open or run it as its own project.
