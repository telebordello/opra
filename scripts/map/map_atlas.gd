class_name MapAtlas
extends RefCounted

# Atlas cartografico della citta' usato da minimappa e mappa grande (tasto M).
# L’ortofoto è ricavata dai settori di San Cataldo. Le
# coordinate sono in unita' di mondo, piano XZ, e combaciano coi bounds di GameMap.

const TOWN := "town"
const SANATORIO := "sanatorio"

const PATHS := {
	TOWN: "res://san_cataldo/atlas.jpg",
	SANATORIO: "res://assets/images/maps/atlas_sanatorio.png",
}

const TITLES := {
	TOWN: "SAN CATALDO",
	SANATORIO: "SANATORIO",
}

static var _cache := {}
static var atlas_enabled := true   # F9: false = torna al render live dall'alto


# Chiave per scena: la citta' usa l'atlante PNG; il Sanatorio non ha atlante
# (render live dall'alto delle stanze vere, bounds dedicati qui sotto).
static func active_key(tree: SceneTree) -> String:
	var path := ""
	var cs := tree.current_scene
	if cs != null:
		path = cs.scene_file_path
	if path == "":
		var w := tree.get_first_node_in_group("game_world")
		if w != null:
			path = w.scene_file_path
	if path.ends_with("test_map.tscn"):
		return "test"
	return SANATORIO if path.contains("sanatorio") else TOWN


# Confini della mappa (piano XZ): coincidono con i bounds di GameMap.
static func bounds_for(tree: SceneTree, around: Vector3) -> Rect2:
	if active_key(tree) == "test":
		return Rect2(-22, -22, 44, 44)
	if active_key(tree) == SANATORIO:
		# Demo_Free Imersa: AABB reale della mappa (~16x18 m, piano a y=0).
		return Rect2(Vector2(0.0, -12.1), Vector2(16.1, 18.4))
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
	var tex := texture(active_key(tree))
	if tex == null or not atlas_enabled:
		mat.set_shader_parameter("atlas_on", 0.0)
		return
	var rect := bounds_for(tree, Vector3.ZERO)
	mat.set_shader_parameter("atlas_tex", tex)
	mat.set_shader_parameter("atlas_origin", rect.position)
	mat.set_shader_parameter("atlas_size", rect.size)
	mat.set_shader_parameter("atlas_on", 1.0)


static func using_atlas(mat: ShaderMaterial) -> bool:
	return mat != null and float(mat.get_shader_parameter("atlas_on")) > 0.5
