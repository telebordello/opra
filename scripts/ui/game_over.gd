extends CanvasLayer

@onready var game_over_label: Label = $GameOverLabel
@onready var restart_button: Button = $RestartButton

var _restarting: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game_over_label.text = tr("GAMEOVER_TITLE")
	restart_button.pressed.connect(_on_restart_button_pressed)
	MenuStyle.style_button(restart_button, true)
	# Tap sonoro una sola volta: style_button non lo collega, make_button sì
	# (qui il pulsante arriva dal .tscn, quindi va connesso a mano con guardia).
	if not restart_button.pressed.is_connected(MenuStyle._play_tap):
		restart_button.pressed.connect(MenuStyle._play_tap)
	var bg := get_node_or_null("Background") as ColorRect
	if bg != null:
		bg.color = NoirTokens.modal_color()
	game_over_label.add_theme_font_override("font", NoirTokens.font(&"title"))
	game_over_label.add_theme_color_override("font_color", NoirTokens.PERICOLO)
	Bleed.attach(game_over_label, NoirTokens.PERICOLO, 9, true, 110.0)
	restart_button.grab_focus()

	# Layout adattivo: i valori fissi del .tscn verrebbero rimpiccioliti in pixel
	# reali alle risoluzioni basse, quindi vengono riscalati qui.
	game_over_label.offset_left = -UIStyle.px(340.0)
	game_over_label.offset_right = UIStyle.px(340.0)
	game_over_label.offset_top = -UIStyle.px(95.0)
	game_over_label.offset_bottom = -UIStyle.px(10.0)
	game_over_label.add_theme_font_size_override("font_size", UIStyle.fs(68))
	restart_button.offset_left = -UIStyle.px(80.0)
	restart_button.offset_right = UIStyle.px(80.0)
	restart_button.offset_top = UIStyle.px(20.0)
	restart_button.offset_bottom = UIStyle.px(60.0)

	# Riepilogo della partita appena finita
	var summary := Label.new()
	var lines := PackedStringArray()
	for r in PlayerStats.rows():
		if r[0] in [tr("STAT_TIME"), tr("STAT_KILLS"), tr("STAT_ACCURACY"), tr("STAT_BEERS"), tr("STAT_MAX_SFASO")]:
			lines.append("%s:  %s" % [r[0], r[1]])
	summary.text = "\n".join(lines)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.set_anchors_preset(Control.PRESET_CENTER)
	summary.offset_left = -UIStyle.px(300.0)
	summary.offset_right = UIStyle.px(300.0)
	summary.offset_top = UIStyle.px(100.0)
	summary.offset_bottom = UIStyle.px(300.0)
	summary.add_theme_font_size_override("font_size", UIStyle.fs(26))
	summary.add_theme_color_override("font_color", NoirTokens.TEXT_DIM)
	summary.add_theme_font_override("font", NoirTokens.font())
	add_child(summary)

	# Impatto secco: titolo compresso, statistiche e pulsante entrano con un piccolo scatto.
	game_over_label.pivot_offset = game_over_label.size / 2.0
	game_over_label.scale = Vector2.ONE * 2.4
	summary.visible = false
	summary.pivot_offset = summary.size / 2.0
	summary.scale = Vector2.ONE * 0.92
	restart_button.visible = false
	restart_button.pivot_offset = restart_button.size / 2.0
	restart_button.scale = Vector2.ONE * 0.92
	var tw := create_tween()
	tw.tween_property(game_over_label, "scale", Vector2.ONE, 0.36).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	var stats_reveal := create_tween()
	stats_reveal.tween_interval(0.18)
	stats_reveal.tween_callback(func(): summary.visible = true)
	stats_reveal.tween_property(summary, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var button_reveal := create_tween()
	button_reveal.tween_interval(0.36)
	button_reveal.tween_callback(func():
		restart_button.visible = true
		restart_button.grab_focus()
	)
	button_reveal.tween_property(restart_button, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_restart_button_pressed() -> void:
	if _restarting:
		return
	_restarting = true
	restart_button.disabled = true
	if not StoryManager.restart_from_save():
		_restarting = false
		restart_button.disabled = false
		restart_button.text = "SALVATAGGIO NON TROVATO"
		push_warning("GameOver: riavvio annullato perche' non esiste un salvataggio recuperabile.")
		return
	SceneTransition.go(GamePaths.SCENE_MAIN, true)
