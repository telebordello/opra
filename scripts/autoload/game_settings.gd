extends Node

# Impostazioni del giocatore: salvate in user://settings.cfg e applicate all'avvio.
# E' un autoload, quindi si usa da ovunque con GameSettings.xxx

signal settings_changed
signal ui_scale_changed
signal color_mood_changed

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]

const SETTINGS_PATH := "user://settings.cfg"
const BUS_MASTER := &"Master"
const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"

var master_volume: float = 1.0
var music_volume: float = 1.0
var sfx_volume: float = 1.0
var mouse_sensitivity_scale: float = 1.0
var fullscreen: bool = false
var advanced_graphics: bool = true
var retro_filter: bool = true
var psx_style: bool = false
var atmospheric_fog: bool = true
var fov: float = 85.0
var pixelation: float = 0.55
var resolution_index: int = 2
var window_mode: int = 0
var skin: int = 0
var color_mood: float = 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus(BUS_MUSIC)
	_ensure_bus(BUS_SFX)
	load_settings()
	_apply_volume(BUS_MASTER, master_volume)
	_apply_volume(BUS_MUSIC, music_volume)
	_apply_volume(BUS_SFX, sfx_volume)
	_apply_window()


func set_master_volume(value: float) -> void:
	master_volume = value
	_apply_volume(BUS_MASTER, value)


func set_music_volume(value: float) -> void:
	music_volume = value
	_apply_volume(BUS_MUSIC, value)


func set_sfx_volume(value: float) -> void:
	sfx_volume = value
	_apply_volume(BUS_SFX, value)


func set_mouse_sensitivity_scale(value: float) -> void:
	mouse_sensitivity_scale = value


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	_apply_window()


func set_advanced_graphics(enabled: bool) -> void:
	advanced_graphics = enabled
	settings_changed.emit()


func set_retro_filter(enabled: bool) -> void:
	retro_filter = enabled
	settings_changed.emit()


func set_psx_style(enabled: bool) -> void:
	psx_style = enabled
	settings_changed.emit()


func set_atmospheric_fog(enabled: bool) -> void:
	atmospheric_fog = enabled
	settings_changed.emit()


func set_fov(value: float) -> void:
	fov = value

func set_pixelation(value: float) -> void:
	pixelation = value
	settings_changed.emit()

func set_resolution(index: int) -> void:
	resolution_index = clampi(index, 0, RESOLUTIONS.size() - 1)
	DisplayServer.window_set_size(RESOLUTIONS[resolution_index])
	_center_window()
	_notify_ui_scale()

func set_window_mode(index: int) -> void:
	window_mode = clampi(index, 0, 2)
	fullscreen = window_mode == 2
	match window_mode:
		0:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		2:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_center_window()
	_notify_ui_scale()


# La finestra e' cambiata: aggiorna i font di tutte le schermate gia' aperte.
func _notify_ui_scale() -> void:
	ui_scale_changed.emit()
	call_deferred("_refresh_ui_fonts")


func _refresh_ui_fonts() -> void:
	var ratio := UIStyle.scale_cycle_ratio()
	if ratio <= 0.0 or is_equal_approx(ratio, 1.0):
		return
	for child in get_tree().root.get_children():
		if child is Control:
			UIStyle.refresh_fonts(child as Control, ratio)
		elif child is CanvasLayer:
			for ui in child.get_children():
				if ui is Control:
					UIStyle.refresh_fonts(ui as Control, ratio)

func _center_window() -> void:
	if window_mode != 2:
		var screen := DisplayServer.window_get_current_screen()
		var screen_size := DisplayServer.screen_get_size(screen)
		DisplayServer.window_set_position((screen_size - DisplayServer.window_get_size()) / 2)


func set_skin(index: int) -> void:
	skin = index
	settings_changed.emit()


func set_color_mood(value: float) -> void:
	color_mood = clampf(value, 0.0, 1.0)
	# Ricalcola tutti i materiali/luci registrati, non solo vegetazione e lampade.
	ColorMood.apply_all()
	color_mood_changed.emit()


# Lingua: "it" (Indaliano) o "scn" (Sancatallisi). I testi stanno in res://locale/testi.csv
var language := "it"


func set_language(code: String) -> void:
	language = code
	apply_language()
	save_settings()


func apply_language() -> void:
	TranslationServer.set_locale(language)


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.set_value("controls", "mouse_sensitivity_scale", mouse_sensitivity_scale)
	config.set_value("video", "fullscreen", fullscreen)
	config.set_value("video", "advanced_graphics", advanced_graphics)
	config.set_value("video", "retro_filter", retro_filter)
	config.set_value("video", "psx_style", psx_style)
	config.set_value("video", "atmospheric_fog", atmospheric_fog)
	config.set_value("video", "fov", fov)
	config.set_value("video", "pixelation", pixelation)
	config.set_value("video", "resolution_index", resolution_index)
	config.set_value("video", "window_mode", window_mode)
	config.set_value("player", "skin", skin)
	config.set_value("video", "color_mood", color_mood)
	config.set_value("game", "language", language)
	config.save(SETTINGS_PATH)


func load_settings() -> void:
	apply_language()
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	master_volume = float(config.get_value("audio", "master", master_volume))
	music_volume = float(config.get_value("audio", "music", music_volume))
	sfx_volume = float(config.get_value("audio", "sfx", sfx_volume))
	mouse_sensitivity_scale = float(config.get_value("controls", "mouse_sensitivity_scale", mouse_sensitivity_scale))
	fullscreen = bool(config.get_value("video", "fullscreen", fullscreen))
	advanced_graphics = bool(config.get_value("video", "advanced_graphics", advanced_graphics))
	retro_filter = bool(config.get_value("video", "retro_filter", retro_filter))
	psx_style = bool(config.get_value("video", "psx_style", psx_style))
	atmospheric_fog = bool(config.get_value("video", "atmospheric_fog", atmospheric_fog))
	fov = float(config.get_value("video", "fov", fov))
	pixelation = float(config.get_value("video", "pixelation", pixelation))
	resolution_index = int(config.get_value("video", "resolution_index", resolution_index))
	window_mode = int(config.get_value("video", "window_mode", window_mode))
	skin = int(config.get_value("player", "skin", skin))
	color_mood = float(config.get_value("video", "color_mood", color_mood))
	language = str(config.get_value("game", "language", language))
	apply_language()
	# Il colore letto dal disco non emette il segnale: ricalcola subito i
	# materiali registrati, altrimenti all'avvio restano quelli di default.
	ColorMood.apply_all()


# Crea al volo i bus audio "Music" e "SFX" (cosi' non serve configurarli a mano)
func _ensure_bus(bus_name: StringName) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, BUS_MASTER)


func _apply_volume(bus_name: StringName, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index == -1:
		return
	AudioServer.set_bus_mute(index, linear <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.001)))


func _apply_window() -> void:
	if OS.has_feature("mobile"):
		return
	DisplayServer.window_set_size(RESOLUTIONS[clampi(resolution_index, 0, RESOLUTIONS.size() - 1)])
	if fullscreen:
		window_mode = 2
	set_window_mode(window_mode)
