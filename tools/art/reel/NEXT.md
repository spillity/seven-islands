# Reel lane: state and next step

Branch claude/project-thread-s22eje. Not in the real map yet, no PR yet.

Rebuild: `lane_textures.py <root>`, `build_lane.py <root>`, `cast.py <root> <makehuman checkout>`,
then `godot --headless --import --path .`. Render: `reel_shot.gd` (see its header).
Compare with the frame at 4.5 s of the reel, cropped to 1180 x 2300.

Findings
- Compatibility renderer: ALBEDO, vertex colours and textures are sRGB. Never convert to linear.
- The reel camera is level with a shifted frame (frustum offset), not tilted.
- Humanoid's L bones are at +X, the right-hand side of a body that faces -Z.
- Lane textures need mipmaps on, or far surfaces look like sandpaper.
- Vehicles keep their in-game model and finish; the lane only sets `lift` and `coat`.

Next
1. Fix: Adi's stride is too wide and his hem too tight, woman's teeth, tilt her face down,
   thinner tea stream, steel front too much like wood, posts too orange, dog too orange and smooth,
   cook's brows, taxi position, orange cast too strong (contrast 1.10 in LaneLight).
2. Checker round 2 with a separate agent. Round 1 scored layout 6, colour 5, texture 3.5, people 3, props 4.
3. Triangles are 2.97M at 1180x2300 against a 1M gate: thin the cast (56k-94k each) and the bus passengers.
4. Lane into the map: add its rectangle to "clear" in data/map/areas.json (Areas.is_clear, area thread).
5. Rerun tests/unit/test_reel_lane.gd: last passed before the camera change, so test 6 may need the new camera.
6. Recipe for Sonnet, then show Aarsh the side by side with the gaps listed.
