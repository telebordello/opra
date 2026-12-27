class_name MusicLibrary
extends RefCounted

# Catalogo musicale centrale: album e brani costruiti dalle tracce radio vere,
# metadati opzionali in res://assets/music/library.json (aggiungi album senza
# toccare il codice), stato di sblocco persistente in user://music_library.cfg.

const SAVE_PATH := "user://music_library.cfg"
const META_PATH := "res://assets/music/library.json"
const COVER_DIR := "res://assets/images/music/"

static var _loaded := false
static var _albums: Array = []   # {id,title,artist,description,category,tracks:Array[id],cover}
static var _tracks: Dictionary = {}   # id -> {id,title,path,album_id,category}
static var _unlocked := {}       # id -> true
static var _all_unlocked := false
# Filtro album attivo (logica pura qui: la UI radio la usa e i test la
# verificano in headless senza dover caricare le classi di interfaccia).
static var album_filter := ""


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var meta := _read_meta()
	var albums_by_id := {}
	for entry_v in meta:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var id := str(entry.get("id", "album"))
		albums_by_id[id] = {
			"id": id,
			"title": str(entry.get("title", id.to_upper())),
			"artist": str(entry.get("artist", "AA.VV.")),
			"description": str(entry.get("description", "")),
			"category": str(entry.get("category", "main")),
			"tracks": [],
		}
	if albums_by_id.is_empty():
		albums_by_id["radio"] = {"id": "radio", "title": "RADIO OPRA", "artist": "AA.VV.",
			"description": "La radio del gioco.", "category": "main", "tracks": []}
	var ids: Array = albums_by_id.keys()
	for path in GamePaths.radio_tracks():
		var id := String(path).get_file().get_basename()
		var album_id := _album_for(id, meta, ids)
		_tracks[id] = {"id": id, "title": RadioPlayer.title_of(path), "path": path,
			"album_id": album_id, "category": str((albums_by_id[album_id] as Dictionary)["category"])}
		((albums_by_id[album_id] as Dictionary)["tracks"] as Array).append(id)
	for a_id in albums_by_id:
		_albums.append(albums_by_id[a_id])
	_load_state()


static func _album_for(track_id: String, meta: Array, album_ids: Array) -> String:
	# 1) album esplicito nei metadati; 2) assegnazione deterministica per nome.
	for entry_v in meta:
		if entry_v is Dictionary:
			var listed: Variant = (entry_v as Dictionary).get("tracks", [])
			if listed is Array and (listed as Array).has(track_id):
				return str((entry_v as Dictionary).get("id", ""))
	return str(album_ids[absi(track_id.hash()) % maxi(album_ids.size(), 1)])


static func _read_meta() -> Array:
	if not FileAccess.file_exists(META_PATH):
		return []
	var file := FileAccess.open(META_PATH, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary and (parsed as Dictionary).get("albums") is Array:
		return (parsed as Dictionary)["albums"]
	return parsed if parsed is Array else []


static func albums() -> Array:
	_ensure()
	return _albums


static func tracks() -> Dictionary:
	_ensure()
	return _tracks


static func track(id: String) -> Dictionary:
	_ensure()
	return _tracks.get(id, {})


static func is_unlocked(id: String) -> bool:
	_ensure()
	return _all_unlocked or _unlocked.has(id)


static func album_unlocked(album_id: String) -> bool:
	_ensure()
	if _all_unlocked:
		return true
	for a in _albums:
		if str((a as Dictionary)["id"]) == album_id:
			for tid in (a as Dictionary)["tracks"]:
				if _unlocked.has(str(tid)):
					return true
	return false


static func all_unlocked() -> bool:
	_ensure()
	return _all_unlocked


static func set_album_filter(album_id: String) -> void:
	album_filter = album_id


# Un brano compare nella lista RADIO se sbloccato e (se filtri un album) suo.
static func track_visible(path: String) -> bool:
	var id := String(path).get_file().get_basename()
	if not is_unlocked(id):
		return false
	if album_filter == "":
		return true
	var t := track(id)
	return not t.is_empty() and str(t.get("album_id", "")) == album_filter


static func unlock_all() -> void:
	_ensure()
	_all_unlocked = true
	_save_state()


static func cover_for(album_id: String) -> Texture2D:
	var path := COVER_DIR + album_id + ".png"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	# Copertina segnaposto generata (sostituibile caricando la PNG).
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var h := float(absi(album_id.hash()) % 100) / 100.0
	var c1 := Color.from_hsv(h, 0.45, 0.25)
	var c2 := Color.from_hsv(fmod(h + 0.12, 1.0), 0.55, 0.55)
	for y in range(64):
		for x in range(64):
			var t := (float(x + y) / 126.0)
			img.set_pixel(x, y, c1.lerp(c2, t))
	return ImageTexture.create_from_image(img)


static func _load_state() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		# Prima volta: sbloccato il primo album (il resto si scopre in gioco).
		if not _albums.is_empty():
			for tid in (_albums[0] as Dictionary)["tracks"]:
				_unlocked[str(tid)] = true
		return
	_all_unlocked = bool(cfg.get_value("library", "all_unlocked", false))
	var list: Variant = cfg.get_value("library", "unlocked", [])
	if list is Array:
		for id in list:
			_unlocked[str(id)] = true


static func _save_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("library", "all_unlocked", _all_unlocked)
	cfg.set_value("library", "unlocked", _unlocked.keys())
	cfg.save(SAVE_PATH)
