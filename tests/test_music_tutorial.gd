extends SceneTree

# Test musica/tutorial: cheat a tre pressioni, timeout, libreria, filtraggio
# brani e progressi del tutorial.
# Uso: godot --headless --path . --script res://tests/test_music_tutorial.gd

var _fails := 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("OK: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	await process_frame   # gli autoload hanno fatto _ready (steps caricati)
	# Cheat: due pressioni non bastano, la terza sblocca tutto.
	MusicUnlockController.reset()
	var a := MusicUnlockController.press()
	var b := MusicUnlockController.press()
	_check(not a and not b, "due pressioni non sbloccano")
	MusicUnlockController.press()
	_check(MusicLibrary.all_unlocked(), "tre pressioni consecutive sbloccano tutto")
	# Timeout/uscita dal telefono: azzera il conteggio.
	MusicUnlockController.reset()
	_check(not MusicUnlockController.press(), "reset azzera la sequenza")
	# Libreria: album, metadati e copertina.
	var albums := MusicLibrary.albums()
	_check(albums.size() >= 1, "album nella libreria (%d)" % albums.size())
	if not albums.is_empty():
		var aid := str((albums[0] as Dictionary)["id"])
		_check(MusicLibrary.cover_for(aid) != null, "copertina album disponibile")
		_check(MusicLibrary.album_unlocked(aid), "album sbloccato dopo il cheat")
	# Filtro brani: logica pura in MusicLibrary (testabile in headless).
	var tracks := GamePaths.radio_tracks()
	if not tracks.is_empty():
		MusicLibrary.set_album_filter("")
		_check(MusicLibrary.track_visible(tracks[0]), "brano sbloccato visibile")
		var alb := str(MusicLibrary.track(String(tracks[0]).get_file().get_basename()).get("album_id", ""))
		MusicLibrary.set_album_filter(alb)
		_check(MusicLibrary.track_visible(tracks[0]), "filtro album: il brano del suo album resta visibile")
		MusicLibrary.set_album_filter("album_inesistente")
		_check(not MusicLibrary.track_visible(tracks[0]), "filtro album: gli altri album lo nascondono")
		MusicLibrary.set_album_filter("")
	# Tutorial: sezioni, tasti reali da InputMap, skip e riavvio.
	var tut := root.get_node_or_null("Tutorial")
	_check(tut != null, "autoload Tutorial presente")
	if tut != null:
		_check((tut.get("steps") as Array).size() >= 7, "sezioni del tutorial")
		_check(str(tut.call("key_hint", "ui_accept")) != "", "tasto letto dalla InputMap corrente")
		tut.call("finish", true)
		_check(not bool(tut.call("should_auto_start")), "dopo SALTA non riparte da solo")
		tut.call("restart")
		_check(bool(tut.call("should_auto_start")), "RIAVVIA TUTORIAL lo riattiva")

	print("Results: ", _fails, " failed")
	quit(0 if _fails == 0 else 1)
