extends Node

# Look "primi anni 2000" (era PS1/PS2): dithering ordinato a bassa profondita' colore sopra il 3D,
# quello che nascondeva le bande di colore sulle console di allora.
#
# Usa lo shader dell'addon MIT "PSX Visuals - GD4 Port" (res://addons/psx_visuals_gd4, vedi THIRD_PARTY.md).
# Dell'addon si usa volutamente SOLO il passaggio a schermo: i materiali del gioco hanno gia' il loro
# stile (PlayerSkins) e vengono animati a runtime, quindi non vengono sostituiti.
# Si accende/spegne da Impostazioni (GameSettings.psx_style) ed e' spento col telefono in mano,
# come il filtro retro, cosi' il testo dello schermo resta nitido.

const DITHER_MATERIAL_PATH := "res://addons/psx_visuals_gd4/materials/mat_psx_postprocess.tres"
const BIT_DEPTH := 6   # livelli per canale = 2^6 (la PS1 ne aveva 2^5: qui piu' dolce)

# Parametri globali letti dagli shader dell'addon. Sono dichiarati anche in project.godot [shader_globals];
# qui si ricreano solo se mancano, per non avere errori di compilazione dello shader.
const GLOBAL_DEFAULTS := {
	&"psx_affine_strength": [RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
	&"psx_bit_depth": [RenderingServer.GLOBAL_VAR_TYPE_INT, BIT_DEPTH],
	&"psx_fog_color": [RenderingServer.GLOBAL_VAR_TYPE_COLOR, Color(0.5, 0.5, 0.5, 0.0)],
	&"psx_fog_far": [RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 20.0],
	&"psx_fog_near": [RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 10.0],
	&"psx_snap_distance": [RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.025],
}

var _layer: CanvasLayer
var _phone_open := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("psx_style")
	_ensure_globals()
	if ResourceLoader.exists(DITHER_MATERIAL_PATH):
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE   # non deve mai bloccare i click
		rect.material = load(DITHER_MATERIAL_PATH) as Material
		_layer = CanvasLayer.new()
		# Sopra il 3D (canvas 0) e sopra retro_post(1)/lighting_fx(2), sotto l'HUD(10).
		# Con -100 il dithering finiva DIETRO il mondo e non si vedeva mai.
		_layer.layer = 3
		_layer.add_child(rect)
		add_child(_layer)
	else:
		push_warning("PsxStyle: materiale non trovato: " + DITHER_MATERIAL_PATH)
	GameSettings.settings_changed.connect(_refresh)
	_refresh()


# Chiamato dal Player quando apre/chiude il telefono.
func set_phone(open: bool) -> void:
	_phone_open = open
	_refresh()


func _refresh() -> void:
	if _layer != null:
		_layer.visible = GameSettings.psx_style and not _phone_open


func _ensure_globals() -> void:
	# I parametri sono gia' dichiarati in project.godot [shader_globals]: li creiamo
	# solo se il progetto non li ha (es. progetto copiato senza quella sezione).
	# NOTA: RenderingServer.global_shader_parameter_get_list() e' riservata all'editor
	# e a runtime stampa un errore, quindi si controlla ProjectSettings.
	for key in GLOBAL_DEFAULTS:
		if ProjectSettings.has_setting("shader_globals/" + String(key)):
			continue
		var spec: Array = GLOBAL_DEFAULTS[key]
		RenderingServer.global_shader_parameter_add(key, spec[0], spec[1])
