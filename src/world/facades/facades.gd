class_name Facades
extends RefCounted
## Building type name (tools/osm/build_map.py STYLES) -> its file in this
## folder. A type with no working file is drawn as the shop house.

const DIR := "res://src/world/facades/"

static var _types := {}


static func _type(style: String) -> GDScript:
	if not _types.has(style):
		var path := DIR + style + ".gd"
		var s: GDScript = load(path) if ResourceLoader.exists(path) else null
		_types[style] = s if s != null and s.can_instantiate() else load(DIR + "shop_house.gd")
	return _types[style]


static func build(bd: BlockGenerator.Building, area: Dictionary, rng: RandomNumberGenerator, shell: MeshBuilder, detail: MeshBuilder, cut: MeshBuilder, boards: MeshBuilder, fronts: MeshBuilder, spots: Array) -> void:
	_type(bd.style).build(Facade.make(bd, area, rng, shell, detail, cut, boards, fronts, spots))


## Only the outline, for the far ring of cells.
static func far(bd: BlockGenerator.Building, area: Dictionary, m: MeshBuilder) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = bd.seed_v
	var none := MeshBuilder.new()
	_type(bd.style).far(Facade.make(bd, area, rng, m, none, none, none, none, []))


## What stops people and cars: [centre in the building's frame, size] boxes.
## Garden walls are known once `build` has run. The whole block, unless the type has its own `solids(bd)`.
static func solids(bd: BlockGenerator.Building) -> Array:
	var t := _type(bd.style)
	if t.has_method("solids"):
		return t.solids(bd) + bd.walls
	var h := bd.floors * BlockGenerator.FLOOR_H
	return [[Vector3(0, h * 0.5, -bd.depth * 0.5), Vector3(bd.width, h, bd.depth)]] + bd.walls
