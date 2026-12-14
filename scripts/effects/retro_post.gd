class_name RetroPost
extends CanvasLayer

# Applica il filtro retro (assets/shaders/retro_post.gdshader) sopra il 3D e sotto l'interfaccia.
# Oltre a pixel/aberrazione/vignetta, espone due effetti narrativi dinamici:
#   memory = seppia calda dei sogni/ricordi
#   wobble = onda leggera dell'immagine quando Peppe ha bevuto
# I valori arrivano da ShaderDirector; senza di lui restano a zero e non cambia nulla.

const SHADER_PATH := "res://assets/shaders/retro_post.gdshader"

var material: ShaderMaterial
var phone_overlay_value := 0.0
var story_memory_value := 0.0
var story_wobble_value := 0.0
var _phone_mode := false


func _ready() -> void:
	# Ordine dei filtri full-screen: 3D(0) -> retro(1) -> lighting(2) -> psx(3) -> HUD(10).
	# A 0 era sulla stessa layer del canvas di default e di lighting_fx: ordine non deterministico.
	layer = 1
	add_to_group("retro_post")
	if not ResourceLoader.exists(SHADER_PATH):
		push_warning("Shader non trovato: " + SHADER_PATH)
		return
	material = ShaderMaterial.new()
	material.shader = load(SHADER_PATH) as Shader
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = material
	add_child(rect)
	GameSettings.settings_changed.connect(_apply)
	_apply()


# 0 = tutto bene, 1 = quasi morto (bordi rossi pulsanti)
func set_danger(value: float) -> void:
	if material != null:
		material.set_shader_parameter("danger", value)


func set_phone(value: float) -> void:
	phone_overlay_value = value
	if material != null:
		material.set_shader_parameter("phone", value)
	_apply()


# Con il telefono in mano il filtro pixel resta spento per non rovinare il testo.
func set_phone_mode(active: bool) -> void:
	_phone_mode = active
	_apply()


# Effetti narrativi: 0..1 ciascuno. time_v serve solo a muovere l'onda della sbornia.
func set_story_fx(memory: float, wobble: float, time_v: float) -> void:
	story_memory_value = clampf(memory, 0.0, 1.0)
	story_wobble_value = clampf(wobble, 0.0, 1.0)
	if material != null:
		material.set_shader_parameter("memory", story_memory_value)
		material.set_shader_parameter("wobble", story_wobble_value)
		material.set_shader_parameter("time_v", time_v)
	_apply()


func _apply() -> void:
	visible = not _phone_mode and (
		GameSettings.retro_filter
		or phone_overlay_value > 0.0
		or story_memory_value > 0.001
		or story_wobble_value > 0.001
	)
	if material != null:
		# Con "Filtro retro" spento restano solo gli effetti narrativi: niente pixel.
		# Cosi' la seppia del sogno e l'onda della sbornia non riaccendono di nascosto
		# la pixelazione che il giocatore ha disattivato.
		var pixel := GameSettings.pixelation if GameSettings.retro_filter else 0.0
		material.set_shader_parameter("pixelation", pixel)
