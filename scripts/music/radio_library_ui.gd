class_name RadioLibraryUI
extends RefCounted

# Libreria musicale dentro la pagina RADIO del telefono: schede album,
# dettaglio album, filtro dei brani. Il player (play/pausa/stop/seek/volume)
# resta quello già presente in phone_ui.gd: nessun secondo player.

static var _phone: Node


static func build(phone: Node) -> void:
	_phone = phone
	var box := _page_box("radio")
	if box == null:
		return
	box.add_child(phone.call("_section_label", "LIBRERIA MUSICALE", 22))
	var cards := VBoxContainer.new()
	cards.name = "AlbumCards"
	cards.add_theme_constant_override("separation", 6)
	box.add_child(cards)
	var vol_row := HBoxContainer.new()
	var vol_lab := Label.new()
	vol_lab.text = "VOL"
	vol_lab.add_theme_font_size_override("font_size", 20)
	vol_row.add_child(vol_lab)
	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.01
	vol.value = GameSettings.music_volume
	vol.custom_minimum_size = Vector2(240.0, 28.0)
	vol.value_changed.connect(func(v: float) -> void: GameSettings.set_music_volume(v))
	vol_row.add_child(vol)
	box.add_child(vol_row)
	refresh()


static func _page_box(page: String) -> VBoxContainer:
	if _phone == null or not is_instance_valid(_phone):
		return null
	var boxes: Dictionary = _phone.get("page_boxes")
	return boxes.get(page) as VBoxContainer


static func refresh() -> void:
	var box := _page_box("radio")
	if box == null:
		return
	var cards := box.get_node_or_null("AlbumCards") as VBoxContainer
	if cards == null:
		return
	for c in cards.get_children():
		c.queue_free()
	for a_v in MusicLibrary.albums():
		var a: Dictionary = a_v
		var unlocked := MusicLibrary.album_unlocked(str(a["id"]))
		var b := Button.new()
		b.text = ("%s  %s  ·  %d brani" % ["▸", str(a["title"]), (a["tracks"] as Array).size()]) if unlocked \
			else ("%s  %s  ·  BLOCCATO" % ["▤", str(a["title"])])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 44.0
		b.pressed.connect(_open_album.bind(str(a["id"])))
		cards.add_child(b)
	if MusicLibrary.album_filter != "":
		var back := Button.new()
		back.text = "◀  TUTTI I BRANI"
		back.pressed.connect(_clear_album)
		cards.add_child(back)
	if _phone.has_method("_refresh_radio"):
		_phone.call("_refresh_radio")


static func _open_album(album_id: String) -> void:
	MusicLibrary.set_album_filter(album_id)
	refresh()


static func _clear_album() -> void:
	MusicLibrary.set_album_filter("")
	refresh()


static func album_filter() -> String:
	return MusicLibrary.album_filter


static func track_visible(path: String) -> bool:
	return MusicLibrary.track_visible(path)
