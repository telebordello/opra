class_name SettingsMenu
extends Control

# Menu impostazioni, usato sia dalla schermata iniziale sia dal menu di pausa.
# Si apre con open(); quando si chiude emette "closed".

signal closed

const TITLE_TEXT := "MENU_SETTINGS"
const BACK_TEXT := "BACK"

var back_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()


func open() -> void:
	visible = true
	UIStyle.pop_in(self, 0.22)
	back_button.grab_focus()


func close() -> void:
	visible = false
	GameSettings.save_settings()
	closed.emit()


func _build_ui() -> void:
	# Velo scuro che blocca i click sul menu sotto
	var dim := ColorRect.new()
	dim.color = Color(GameStyle.NERO, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(0.9))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UIStyle.fs(16))
	panel.add_child(box)

	box.add_child(UIStyle.make_label(TITLE_TEXT, UIStyle.fs(44), UIStyle.GOLD))
	_add_slider(box, "SET_MASTER", 0.0, 1.0, 0.01, GameSettings.master_volume, GameSettings.set_master_volume)
	_add_slider(box, "SET_MUSIC", 0.0, 1.0, 0.01, GameSettings.music_volume, GameSettings.set_music_volume)
	_add_slider(box, "SET_SFX", 0.0, 1.0, 0.01, GameSettings.sfx_volume, GameSettings.set_sfx_volume)
	_add_slider(box, "SET_SENS", 0.2, 3.0, 0.05, GameSettings.mouse_sensitivity_scale, GameSettings.set_mouse_sensitivity_scale)
	_add_slider(box, "SET_FOV", 60.0, 110.0, 1.0, GameSettings.fov, GameSettings.set_fov, 1.0, "")
	_add_slider(box, "SET_PIX", 0.0, 1.0, 0.05, GameSettings.pixelation, GameSettings.set_pixelation, 100.0, "%")
	_add_slider(box, "SET_MOOD", 0.0, 1.0, 0.01, GameSettings.color_mood, GameSettings.set_color_mood, 100.0, "%")
	var resolutions: Array = GameSettings.RESOLUTIONS.map(func(v: Vector2i) -> String: return "%dx%d" % [v.x, v.y])
	_add_option(box, "SET_RES", resolutions, GameSettings.resolution_index, GameSettings.set_resolution)
	_add_option(box, "SET_WINMODE", [tr("WIN_WINDOWED"), tr("WIN_BORDERLESS"), tr("WIN_FULL")], GameSettings.window_mode, GameSettings.set_window_mode)
	_add_option(box, "SET_SKIN", Array(PlayerSkins.SKIN_NAMES).map(tr), GameSettings.skin, GameSettings.set_skin)
	_add_toggle(box, "SET_ADV", GameSettings.advanced_graphics, GameSettings.set_advanced_graphics)
	_add_toggle(box, "SET_RETRO", GameSettings.retro_filter, GameSettings.set_retro_filter)
	_add_toggle(box, "SET_PSX", GameSettings.psx_style, GameSettings.set_psx_style)
	_add_toggle(box, "SET_FOG", GameSettings.atmospheric_fog, GameSettings.set_atmospheric_fog)

	back_button = UIStyle.make_button(BACK_TEXT)
	back_button.pressed.connect(close)
	box.add_child(back_button)
	UIStyle.apply_font(self)


func _add_slider(parent: Control, text: String, min_value: float, max_value: float, step_value: float, start_value: float, on_change: Callable, display_scale: float = 100.0, suffix: String = "%") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UIStyle.fs(20))
	parent.add_child(row)

	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(UIStyle.px(300.0), 0.0)
	label.add_theme_font_size_override("font_size", UIStyle.fs(24))
	row.add_child(label)

	var slider := HSlider.new()
	UIStyle.style_slider(slider)
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step_value
	slider.value = start_value
	slider.custom_minimum_size = Vector2(UIStyle.px(380.0), UIStyle.px(32.0))
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)

	var value_label := Label.new()
	value_label.text = "%d%s" % [roundi(start_value * display_scale), suffix]
	value_label.custom_minimum_size = Vector2(UIStyle.px(80.0), 0.0)
	value_label.add_theme_font_size_override("font_size", UIStyle.fs(24))
	row.add_child(value_label)

	slider.value_changed.connect(func(new_value: float) -> void:
		value_label.text = "%d%s" % [roundi(new_value * display_scale), suffix]
		on_change.call(new_value)
	)


func _add_option(parent: Control, text: String, items: Array, selected: int, on_select: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UIStyle.fs(20))
	parent.add_child(row)

	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(UIStyle.px(300.0), 0.0)
	label.add_theme_font_size_override("font_size", UIStyle.fs(24))
	row.add_child(label)

	var option := OptionButton.new()
	UIStyle.restyle(option, UIStyle.fs(22))
	UIStyle.animate_button(option)
	for item in items:
		option.add_item(str(item))
	option.selected = selected
	option.custom_minimum_size = Vector2(UIStyle.px(380.0), UIStyle.px(40.0))
	option.add_theme_font_size_override("font_size", UIStyle.fs(24))
	row.add_child(option)
	option.item_selected.connect(on_select)


func _add_toggle(parent: Control, text: String, start_value: bool, on_toggle: Callable) -> void:
	var check := CheckButton.new()
	UIStyle.restyle(check, UIStyle.fs(22))
	UIStyle.animate_button(check)
	check.text = text
	check.button_pressed = start_value
	check.add_theme_font_size_override("font_size", UIStyle.fs(24))
	parent.add_child(check)
	check.toggled.connect(on_toggle)
