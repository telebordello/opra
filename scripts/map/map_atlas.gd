class_name MapAtlas
extends RefCounted

# Atlas cartografici usati da minimappa e mappa grande (tasto M).
# Le PNG sono generate da scripts/tools/generate_map_atlases.ps1; le coordinate
# qui sotto sono in metri, piano XZ, e devono combaciare con i bounds della mappa.

const TOWN := "town"
const DINER := "diner"
const GAS := "gas_station"

# Paese: same calcolo di GameMap.get_bounds() (AABB dei mesh + margine 4 m).
const TOWN_BOUNDS := Rect2(-51.5294, -27.6803, 119.2842, 79.6277)
# Aree fuori mappa: AABB reale dei modelli calcolata da OffmapAreas + 4 m di margine.
# (valori stampati da scripts/tools/export_map_atlases.gd)
const DINER_BOUNDS := Rect2(377.6113, -28.0229, 44.7590, 44.7590)
const GAS_BOUNDS := Rect2(339.6093, 157.6499, 119.8106, 119.8106)

const PATHS := {
	TOWN: "res://assets/images/maps/atlas_town.png",
	DINER: "res://assets/images/maps/atlas_diner.png",
	GAS: "res://assets/images/maps/atlas_gas_station.png",
}

const TITLES := {
	TOWN: "MAP_TITLE",
	DINER: "DINER · FUORI MAPPA",
	GAS: "DISTRIBUTORE · FUORI MAPPA",
}

static var _cache := {}


# Area attiva: si guarda il telefono, non la posizione (le aree sono lontane dal paese).
static func active_key(tree: SceneTree) -> String:
	var areas := tree.get_first_node_in_group("offmap_areas") as OffmapAreas
	if areas != null:
		var area := areas.current_area()
		if area == DINER or area == GAS:
			return area
	return TOWN


static func atlas_rect(key: String) -> Rect2:
	match key:
		DINER: return DINER_BOUNDS
		GAS: return GAS_BOUNDS
	return TOWN_BOUNDS


# Confini da usare nella mappa grande: fuori dal paese servono quelli dell'area,
# altrimenti il giocatore finirebbe fuori cornice.
static func bounds_for(tree: SceneTree, around: Vector3) -> Rect2:
	var key := active_key(tree)
	if key != TOWN:
		return atlas_rect(key)
	return MapStyle.get_bounds(tree, around)


static func title_for(tree: SceneTree) -> String:
	return TranslationServer.translate(str(TITLES.get(active_key(tree), "MAP_TITLE")))


static func texture(key: String) -> Texture2D:
	if _cache.has(key):
		return _cache[key] as Texture2D
	var path := str(PATHS.get(key, ""))
	var tex: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_cache[key] = tex
	return tex


# Configura il materiale di MapStyle. Se la PNG manca lascia il render 3D dal vivo.
static func bind(mat: ShaderMaterial, tree: SceneTree) -> void:
	if mat == null:
		return
	var key := active_key(tree)
	var tex := texture(key)
	if tex == null:
		mat.set_shader_parameter("atlas_on", 0.0)
		return
	var rect := atlas_rect(key)
	mat.set_shader_parameter("atlas_tex", tex)
	mat.set_shader_parameter("atlas_origin", rect.position)
	mat.set_shader_parameter("atlas_size", rect.size)
	mat.set_shader_parameter("atlas_on", 1.0)


static func using_atlas(mat: ShaderMaterial) -> bool:
	return mat != null and float(mat.get_shader_parameter("atlas_on")) > 0.5
