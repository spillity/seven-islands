"""Turn an lkit mesh into a GLB with baked ambient occlusion (headless Blender).

Vertex colour = palette colour x baked AO, so the landmark needs no unique
texture; the Godot shader adds the painted brush grain, grime and the grade.
GLB materials: "lm" (opaque painted stone and plaster), "glow" (lamps,
lit windows), "glass" (windows, water). Godot's importer makes the LOD chain.
"""
import math

import bpy
import bmesh
import numpy as np


def _mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    return m


def to_blender(mesh, name):
    """lkit Mesh (Godot space) -> Blender object (Blender space: x, -z, y)."""
    me = bpy.data.meshes.new(name)
    verts = [(x, -z, y) for x, y, z in mesh.v]
    faces = [f[0] for f in mesh.f]
    me.from_pydata(verts, [], faces)
    mats = ["lm", "glow", "glass"]
    for m in mats:
        me.materials.append(_mat(m))
    idx = np.array([mats.index(f[3]) for f in mesh.f], dtype=np.int32)
    me.polygons.foreach_set("material_index", idx)
    sm = np.array([bool(f[2]) for f in mesh.f], dtype=bool)
    me.polygons.foreach_set("use_smooth", sm)
    # per-corner base colour
    base = me.color_attributes.new("base", "FLOAT_COLOR", "CORNER")
    cols = np.zeros((len(me.loops), 4), dtype=np.float32)
    li = 0
    for (ind, c, _s, _m) in mesh.f:
        n = len(ind)
        cols[li:li + n, 0:3] = c
        cols[li:li + n, 3] = 1.0
        li += n
    base.data.foreach_set("color", cols.ravel())
    me.validate(clean_customdata=False)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def finish(mesh, name, path, samples=12, ground=True, ao_strength=0.75):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    ob = to_blender(mesh, name)
    # weld coincident corners so smooth parts shade as one surface
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    plane = None
    if ground:
        pm = bpy.data.meshes.new("gp")
        r = 400.0
        pm.from_pydata([(-r, -r, -0.02), (r, -r, -0.02), (r, r, -0.02), (-r, r, -0.02)], [], [(0, 1, 2, 3)])
        plane = bpy.data.objects.new("gp", pm)
        scene.collection.objects.link(plane)
    world = bpy.data.worlds.new("w")
    scene.world = world
    ao = ob.data.color_attributes.new("ao", "BYTE_COLOR", "CORNER")
    ob.data.color_attributes.active_color = ao
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    world.light_settings.distance = 6.0
    bpy.context.view_layer.objects.active = ob
    for o in scene.objects:
        o.select_set(o == ob)
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    if plane:
        bpy.data.objects.remove(plane, do_unlink=True)
    me = ob.data
    n = len(me.loops)
    a = np.zeros(n * 4, dtype=np.float32)
    me.color_attributes["ao"].data.foreach_get("color", a)
    b = np.zeros(n * 4, dtype=np.float32)
    me.color_attributes["base"].data.foreach_get("color", b)
    a = a.reshape(-1, 4)[:, 0:1]
    b = b.reshape(-1, 4)
    k = (1.0 - ao_strength) + ao_strength * np.clip(a * 1.1, 0, 1)
    out = b.copy()
    out[:, 0:3] = b[:, 0:3] * k
    col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    col.data.foreach_set("color", out.ravel())
    me.color_attributes.remove(me.color_attributes["ao"])
    me.color_attributes.remove(me.color_attributes["base"])
    me.color_attributes.active_color = me.color_attributes["Col"]
    me.color_attributes.render_color_index = 0
    for m in ("lm", "glow", "glass"):
        mt = bpy.data.materials[m]
        mt.use_nodes = True
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    for o in scene.objects:
        o.select_set(o == ob)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_materials="EXPORT",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_normals=True,
                              export_texcoords=False, export_yup=True, export_apply=False,
                              export_animations=False, export_extras=False)
    bb = np.array(mesh.v)
    return {"tris": tris, "min": [round(float(x), 2) for x in bb.min(axis=0)],
            "max": [round(float(x), 2) for x in bb.max(axis=0)]}
