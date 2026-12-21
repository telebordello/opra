class_name NoirFilmFXController
extends CanvasLayer

# NoirFilmFX: unico passaggio fullscreen del mondo 3D (layer 0, sotto HUD
# layer 10 e menu: testo sempre nitido). Autoload — istanza unica; NoirRender
# delega qui le sue facciate storiche (retro look, sfaso, poster/ink, rossi).
# Dust/scratches sono burst occasionali pilotati da _process; gate instability
# attiva solo nel preset CINEMA (menu/narrativa), mai in gameplay.

const PROFILE_PATH := "res://rendering/noir_film_profile.tres"
const SAVE_PATH := "user://noir_film_profile.cfg"
const MENU_HINT := "menus/"
const CINEMA := {
	"intensity": 1.0, "contrast": 1.22, "saturation": 0.72,
	"vignette": 0.0, "warm_highlights": 0.065, "cool_shadows": 0.045,
	"chroma_px": 0.0, "halation": 0.0, "scanline_amount": 0.0, "flicker_amount": 0.0,
	"gate_amount": 0.0, "poster_amount": 0.0, "poster_steps": 7.0,
	"ink_amount": 0.0, "red_desat": 0.30,
	"crush_amount": 0.35, "highlight_gain": 0.20, "wet_amount": 0.35, "distort_amount": 0.3, "soften_amount": 0.15,
	"vhs_intensity": 0.35, "vhs_chroma": 1.0, "vhs_scanline": 0.0, "vhs_tracking": 0.0, "vhs_vignette": 0.0, "vhs_distort": 0.4,
	"dust_amount": 0.0, "scratch_amount": 0.0,
}
const PARAM_KEYS := ["intensity", "contrast", "saturation", "vignette",
	"warm_highlights", "cool_shadows", "chroma_px", "halation", "scanline_amount", "flicker_amount",
	"gate_amount", "poster_amount", "poster_steps", "ink_amount", "red_desat",
	"crush_amount", "highlight_gain", "wet_amount", "distort_amount", "soften_amount",
	"vhs_intensity", "vhs_chroma", "vhs_scanline", "vhs_tracking", "vhs_vignette", "vhs_distort",
	"dust_amount", "scratch_amount"]

var _rect: ColorRect
var _mat: ShaderMaterial
var _hud_layer: CanvasLayer
var _hud_mat: ShaderMaterial
var _vals := {}
var _enabled := true
var _retro := true
var _preset_name := "gameplay"
var _scene_path := ""
var _in_menu := false
var _stash := {}
var _watch_t := 0.0
var _burst_t := -1.0
var _burst_kind := ""
var _burst_left := 0.0
var _burst_manual := false   # F9 ha preso il controllo di polvere/graffi

@onready var _profile: NoirFilmProfile = load(PROFILE_PATH) as NoirFilmProfile


func _ready() -> void:
	layer = 0
	_rect = get_node("FilmRect") as ColorRect
	_mat = _rect.material as ShaderMaterial
	_build_hud_pass()
	_vals = _vals_from_profile(_profile)
	_load_saved()
	_force_gameplay_clean_vals()
	_apply_vals()
	_update_visibility()


# Pass VHS sopra HUD (layer 110): aberrazioni leggere su tutta l'interfaccia,
# come la foto di riferimento. Creato qui per non duplicare la scena .tscn.
func _build_hud_pass() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "VhsHudLayer"
	_hud_layer.layer = 110
	get_tree().root.add_child.call_deferred(_hud_layer)
	_hud_mat = ShaderMaterial.new()
	_hud_mat.shader = load("res://rendering/shaders/vhs_hud.gdshader") as Shader
	var rect := ColorRect.new()
	rect.name = "VhsHudRect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.material = _hud_mat
	_hud_layer.add_child(rect)


# I parametri vhs_* vivono sul materiale HUD, gli altri sul grade mondo.
func _mat_for(param: StringName) -> ShaderMaterial:
	return _hud_mat if str(param).begins_with("vhs_") else _mat


func _vals_from_profile(p: NoirFilmProfile) -> Dictionary:
	var out := {}
	if p == null:
		return out
	for k in PARAM_KEYS:
		out[k] = float(p.get(k))
	return out


func _apply_vals() -> void:
	for k in _vals:
		var m := _mat_for(StringName(str(k)))
		if m != null:
			m.set_shader_parameter(str(k), float(_vals[k]))


func _update_visibility() -> void:
	visible = _enabled and _retro
	if _hud_layer != null:
		_hud_layer.visible = visible


# --- API usata da NoirRender / pannello debug F9 ------------------------------

func get_values() -> Dictionary:
	return _vals.duplicate()


func is_film_enabled() -> bool:
	return _enabled


func set_enabled(on: bool) -> void:
	_enabled = on
	_update_visibility()


func set_retro_enabled(on: bool) -> void:
	_retro = on
	_update_visibility()


func set_param(param: StringName, v: float) -> void:
	_vals[param] = v
	if param == &"dust_amount" or param == &"scratch_amount":
		_burst_manual = true
	var m := _mat_for(param)
	if m != null:
		m.set_shader_parameter(param, v)


func set_intensity(v: float) -> void:
	set_param(&"intensity", v)


func set_sfaso_aberration(v: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("sfaso_aberration", clampf(v, 0.0, 1.0))


func set_madness_amount(v: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("madness_amount", clampf(v, 0.0, 1.0))


func set_bullet_amount(v: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("bullet_amount", clampf(v, 0.0, 1.0))


func set_sfaso(v: float) -> void:
	set_sfaso_aberration(clampf((v - 0.2) / 0.8, 0.0, 1.0))


func set_poster_amount(v: float) -> void:
	set_param(&"poster_amount", clampf(v, 0.0, 1.0))


func set_ink_amount(v: float) -> void:
	set_param(&"ink_amount", clampf(v, 0.0, 1.0))


func set_red_desat(v: float) -> void:
	set_param(&"red_desat", clampf(v, 0.0, 1.0))


func preset_name() -> String:
	return _preset_name


func apply_gameplay_preset() -> void:
	_burst_manual = false
	_preset_name = "gameplay"
	_vals = _vals_from_profile(_profile)
	_force_gameplay_clean_vals()
	_apply_vals()


func apply_cinema_preset() -> void:
	_burst_manual = false
	_preset_name = "cinema"
	_vals = CINEMA.duplicate()
	_apply_vals()


func cycle_preset() -> String:
	if _preset_name == "cinema":
		apply_gameplay_preset()
	else:
		apply_cinema_preset()
	return _preset_name


func reset_preset() -> void:
	apply_gameplay_preset()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in _vals:
		cfg.set_value("film", str(k), float(_vals[k]))
	cfg.set_value("film", "enabled", _enabled)
	cfg.set_value("film", "preset", _preset_name)
	cfg.save(SAVE_PATH)


func _load_saved() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for k in PARAM_KEYS:
		if cfg.has_section_key("film", k):
			_vals[k] = float(cfg.get_value("film", k))
	_enabled = bool(cfg.get_value("film", "enabled", true))
	_preset_name = str(cfg.get_value("film", "preset", "gameplay"))


# Scanline/tracking VHS fuori dal gameplay (richiesta utente 2026-12-20 #3):
# forzati a 0 anche quando arrivano da un vecchio user://noir_film_profile.cfg
# o dallo stash ripristinato uscendo dal menu.
func _force_gameplay_clean_vals() -> void:
	_vals["scanline_amount"] = 0.0
	_vals["vhs_scanline"] = 0.0
	_vals["vhs_tracking"] = 0.0


# --- Burst occasionali dust/scratches + watcher preset per scena --------------

func _process(delta: float) -> void:
	_watch_t -= delta
	if _watch_t <= 0.0:
		_watch_t = 0.5
		_watch_scene()
	if not visible or _mat == null:
		return
	# Nei menu niente burst dust/scratch: sono artefatti da videocamera
	# fastidiosi (richiesta utente 2026-12-20). Gameplay invariato.
	if _in_menu:
		return
	if _burst_manual:
		return
	# Burst dust/scratch disattivati ovunque (richiesta utente: la linea bianca
	# che scorre è un artefatto di film fastidioso). I parametri restano a 0
	# salvo controllo manuale dal pannello F9.
	_mat.set_shader_parameter("dust_amount", 0.0)
	_mat.set_shader_parameter("scratch_amount", 0.0)
	return
	if _burst_left > 0.0:
		_burst_left -= delta
		if _burst_left <= 0.0:
			_mat.set_shader_parameter("dust_amount", 0.0)
			_mat.set_shader_parameter("scratch_amount", 0.0)
		return
	_burst_t -= delta
	if _burst_t <= -0.01:
		_burst_kind = "dust" if randf() < 0.6 else "scratch"
		_burst_left = randf_range(0.12, 0.35)
		_burst_t = randf_range(5.0, 18.0)
		_mat.set_shader_parameter("dust_seed", randf_range(0.0, 100.0))
		if _burst_kind == "dust":
			_mat.set_shader_parameter("dust_amount", 1.0)
		else:
			_mat.set_shader_parameter("scratch_amount", 1.0)


func _watch_scene() -> void:
	var cs := get_tree().current_scene
	var path := cs.scene_file_path if cs != null else ""
	if path == _scene_path:
		return
	_scene_path = path
	var menu := path.contains(MENU_HINT)
	if menu and not _in_menu:
		_stash = _vals.duplicate()
		apply_cinema_preset()
		# Un burst in corso avrebbe lasciato dust/scratch a 1.0 sul materiale:
		# azzera esplicitamente al passaggio in menu (gameplay invariato).
		if _mat != null:
			_mat.set_shader_parameter("dust_amount", 0.0)
			_mat.set_shader_parameter("scratch_amount", 0.0)
		_in_menu = true
	elif not menu and _in_menu:
		if not _stash.is_empty():
			_vals = _stash.duplicate()
			_force_gameplay_clean_vals()
			_apply_vals()
			_preset_name = "gameplay"
		_in_menu = false
