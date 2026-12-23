class_name PeopleLooks
extends RefCounted
## The painted people (tools/art/people/looks.py): which mesh an outfit gets,
## and its colours. One mesh serves every colour of an outfit, because the
## colours are per-instance shader values, so nothing is built during play.

const DIR := "res://art/people/"
## Outfit slots in `cols` order, as shader names.
const DYES := ["dye_skin", "dye_top", "dye_bottom", "dye_hair", "dye_shoes", "dye_accent"]
## Story people with a look of their own.
const STORY := {"Adi": "adi", "Juhi": "juhi", "Aai": "aai", "Pandu-kaka": "pandu", "Tanvi": "tanvi", "Bhau": "bhau", "ZipZap": "zipzap", "Rider": "rider",
	"Pinto": "pinto", "Raju": "raju", "Havaldar Shinde": "shinde", "Constable": "constable", "Rhea": "rhea", "Salim-chacha": "salim", "Mehta-sir": "mehta",
	"Uncle": "uncle", "Casting guy": "casting", "Builder's boy": "builder_son", "Builder's son": "builder_son", "Jeweller": "jeweller", "Ramesh": "ramesh",
	"Peon": "peon", "Spot boy": "spotboy", "Banker": "banker", "Foreigner Aunty": "foreigner", "Old Lady": "old_lady", "Auntie": "auntie",
	"Fruitwala": "fruitwala", "Watchman": "watchman", "Official": "official", "Tourist girl": "tourist", "Red File Man": "red_file",
	"Runaway Bride": "bride", "Doorman": "doorman", "Kit Man": "kitman", "Dhobi-mama": "dhobi", "Captain": "captain", "Team Manager": "team_manager"}


## The plain look of each body, for outfits that do not name one.
const PLAIN := {"male": "male.local", "male_thin": "male_thin.lad", "male_heavy": "male_heavy.uncle", "male_strong": "raju", "male_old": "male_old.pensioner",
	"female": "female.salwar", "female_heavy": "female_heavy.salwar", "female_old": "female_old.saree"}

static var _meshes := {}
static var _heads := {}


## Graphics tier, "pc" or "mobile": Config.tier when the autoload is up
## (game), else the platform and a `--tier=` argument (tools run with -s).
static func tier() -> String:
	var ml := Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		var cfg := (ml as SceneTree).root.get_node_or_null("Config")
		if cfg != null:
			return cfg.tier
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tier="):
			return a.substr(7)
	return "mobile" if OS.has_feature("mobile") else "pc"


static func look_of(o: Dictionary) -> String:
	return o["look"] if o.has("look") else PLAIN[o.get("body", "male")]


## A look's mesh, kept once loaded. `level`: "" near Adi, "_mid" the crowd
## close by, "_far" the rest.
static func mesh(look: String, level := "") -> ArrayMesh:
	var key := look + level
	if not _meshes.has(key):
		_meshes[key] = load(DIR + key + ".res")
	return _meshes[key]


static func body_of(look: String) -> String:
	return look.get_slice(".", 0) if "." in look else str(mesh(look).get_meta("body"))


## Bone head positions of a body, in Humanoid.BONES order.
static func heads(body: String) -> Array[Vector3]:
	if not _heads.has(body):
		var out: Array[Vector3] = []
		out.assign(mesh(PLAIN[body], "_far").get_meta("heads"))
		_heads[body] = out
	return _heads[body]


## Give a mesh instance an outfit's colours.
static func dye(mi: GeometryInstance3D, o: Dictionary) -> void:
	var cols: Array = o["cols"]
	for i in DYES.size():
		mi.set_instance_shader_parameter(DYES[i], cols[i])
	mi.material_override = WorldMaterials.people()
