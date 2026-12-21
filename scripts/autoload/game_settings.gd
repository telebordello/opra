extends Node

# Impostazioni del giocatore: salvate in user://settings.cfg e applicate all'avvio.
# E' un autoload, quindi si usa da ovunque con GameSettings.xxx

signal settings_changed
signal ui_scale_changed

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
const BUS_AMBIENCE := &"Ambience"
const BUS_DIALOGUE := &"Dialogue"
const BUS_UI := &"UI"
const BUS_REVERB := &"Reverb"   # bus di mandata con AudioEffectReverb (zone acustiche)

var master_volume: float = 1.0
var music_volume: float = 1.0
var sfx_volume: float = 1.0
var ambience_volume: float = 1.0
var dialogue_volume: float = 1.0
var ui_volume: float = 1.0
var mouse_sensitivity_scale: float = 1.0
var fullscreen: bool = false
var fov: float = 85.0
var resolution_index: int = 2
var window_mode: int = 0
# Effetti del motore grafico: avanzati (SSAO e glow separati) e look retro.
var ssao: bool = true
var glow: bool = true
var retro_look: bool = true
# Accessibilita' (Fase 11): riducono scosse camera e flash di danno.
var reduce_shake: bool = false
var reduce_flashes: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus(BUS_MUSIC)
	_ensure_bus(BUS_SFX)
	_ensure_bus(BUS_AMBIENCE)
	_ensure_bus(BUS_DIALOGUE)
	_ensure_bus(BUS_UI)
	_ensure_bus(BUS_REVERB)
	load_settings()
	_apply_volume(BUS_MASTER, master_volume)
	_apply_volume(BUS_MUSIC, music_volume)
	_apply_volume(BUS_SFX, sfx_volume)
	_apply_volume(BUS_AMBIENCE, ambience_volume)
	_apply_volume(BUS_DIALOGUE, dialogue_volume)
	_apply_volume(BUS_UI, ui_volume)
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


func set_ambience_volume(value: float) -> void:
	ambience_volume = value
	_apply_volume(BUS_AMBIENCE, value)


func set_dialogue_volume(value: float) -> void:
	dialogue_volume = value
	_apply_volume(BUS_DIALOGUE, value)


func set_ui_volume(value: float) -> void:
	ui_volume = value
	_apply_volume(BUS_UI, value)


func set_mouse_sensitivity_scale(value: float) -> void:
	mouse_sensitivity_scale = value



func set_ssao(enabled: bool) -> void:
	ssao = enabled
	settings_changed.emit()


func set_glow(enabled: bool) -> void:
	glow = enabled
	settings_changed.emit()


func set_retro_look(enabled: bool) -> void:
	retro_look = enabled
	settings_changed.emit()


func set_reduce_shake(value: bool) -> void:
	reduce_shake = value
	settings_changed.emit()


func set_reduce_flashes(value: bool) -> void:
	reduce_flashes = value
	settings_changed.emit()


func set_fov(value: float) -> void:
	fov = value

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
	config.set_value("audio", "ambience", ambience_volume)
	config.set_value("audio", "dialogue", dialogue_volume)
	config.set_value("audio", "ui", ui_volume)
	config.set_value("controls", "mouse_sensitivity_scale", mouse_sensitivity_scale)
	config.set_value("video", "fullscreen", fullscreen)
	config.set_value("video", "ssao", ssao)
	config.set_value("video", "glow", glow)
	config.set_value("video", "retro_look", retro_look)
	config.set_value("video", "fov", fov)
	config.set_value("video", "resolution_index", resolution_index)
	config.set_value("video", "window_mode", window_mode)
	config.set_value("accessibility", "reduce_shake", reduce_shake)
	config.set_value("accessibility", "reduce_flashes", reduce_flashes)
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
	ambience_volume = float(config.get_value("audio", "ambience", ambience_volume))
	dialogue_volume = float(config.get_value("audio", "dialogue", dialogue_volume))
	ui_volume = float(config.get_value("audio", "ui", ui_volume))
	mouse_sensitivity_scale = float(config.get_value("controls", "mouse_sensitivity_scale", mouse_sensitivity_scale))
	fullscreen = bool(config.get_value("video", "fullscreen", fullscreen))
	ssao = bool(config.get_value("video", "ssao", ssao))
	glow = bool(config.get_value("video", "glow", glow))
	retro_look = bool(config.get_value("video", "retro_look", retro_look))
	fov = float(config.get_value("video", "fov", fov))
	resolution_index = int(config.get_value("video", "resolution_index", resolution_index))
	window_mode = int(config.get_value("video", "window_mode", window_mode))
	reduce_shake = bool(config.get_value("accessibility", "reduce_shake", reduce_shake))
	reduce_flashes = bool(config.get_value("accessibility", "reduce_flashes", reduce_flashes))
	language = str(config.get_value("game", "language", language))
	apply_language()


# Crea al volo i bus audio "Music" e "SFX" (cosi' non serve configurarli a mano)
func _ensure_bus(bus_name: StringName) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		if bus_name == BUS_REVERB:
			_ensure_reverb_effect(AudioServer.get_bus_index(bus_name))
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, BUS_MASTER)
	if bus_name == BUS_REVERB:
		_ensure_reverb_effect(index)


# Il bus Reverb esiste per le zone acustiche (Area3D.reverb_bus_*): un solo
# AudioEffectReverb, parametrizzato da AudioEnvironmentManager.
func _ensure_reverb_effect(index: int) -> void:
	for i in AudioServer.get_bus_effect_count(index):
		if AudioServer.get_bus_effect(index, i) is AudioEffectReverb:
			return
	var reverb := AudioEffectReverb.new()
	reverb.room_size = 0.5
	reverb.damping = 0.5
	reverb.wet = 0.0
	reverb.dry = 1.0
	AudioServer.add_bus_effect(index, reverb)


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
