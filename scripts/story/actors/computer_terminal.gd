class_name ComputerTerminal
extends Interactable

## Il computer del garage: prop interagibile che apre l'interfaccia di
## investigazione. Riutilizzabile: basta cambiare case_file.
## Gli eventi riportati sono "computer_used" (prima apertura) e
## "sandrine_identified" (indagine risolta).

signal computer_used
signal investigation_solved

var case_file := ""

var _ui: SandrineInvestigationUI
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _used_reported := false


func _ready() -> void:
	super._ready()
	interact_range = 2.6
	scale = Vector3.ONE * Interactable.fit_scale(get_tree())
	_build_visual()


func _build_visual() -> void:
	# Scrivania, monitor, schermo acceso, tastiera e luce fredda da terminale.
	PlayerSkins.part(self, PlayerSkins.box(Vector3(1.4, 0.08, 0.7)), Color(0.20, 0.16, 0.14), Vector3(0.0, 0.85, 0.0))
	for x: float in [-0.6, 0.6]:
		PlayerSkins.part(self, PlayerSkins.box(Vector3(0.08, 0.85, 0.08)), Color(0.15, 0.12, 0.10), Vector3(x, 0.42, 0.0))
	PlayerSkins.part(self, PlayerSkins.box(Vector3(0.62, 0.42, 0.06)), Color(0.10, 0.10, 0.12), Vector3(0.0, 1.15, -0.18))
	var screen := MeshInstance3D.new()
	screen.mesh = PlayerSkins.box(Vector3(0.54, 0.34, 0.02))
	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = Color(0.15, 0.35, 0.30)
	screen_mat.emission_enabled = true
	screen_mat.emission = Color(0.35, 0.85, 0.70)
	screen_mat.emission_energy_multiplier = 1.2
	screen.material_override = screen_mat
	screen.position = Vector3(0.0, 1.15, -0.14)
	add_child(screen)
	PlayerSkins.part(self, PlayerSkins.box(Vector3(0.55, 0.04, 0.2)), Color(0.12, 0.12, 0.14), Vector3(0.0, 0.92, 0.18))
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.4, 0.9, 0.75)
	glow.light_energy = 0.6
	glow.omni_range = 2.0
	glow.position = Vector3(0.0, 1.3, 0.0)
	add_child(glow)


func prompt_text() -> String:
	return "F · USA IL COMPUTER"


func interact() -> void:
	if is_instance_valid(_ui):
		return
	if case_file.is_empty() or not FileAccess.file_exists(case_file):
		push_warning("ComputerTerminal: caso non trovato: " + case_file)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(case_file))
	if not (parsed is Dictionary):
		push_warning("ComputerTerminal: JSON del caso non valido: " + case_file)
		return
	_ui = SandrineInvestigationUI.new()
	_ui.configure(parsed)
	_ui.solved.connect(_on_solved)
	_ui.closed.connect(_on_ui_closed)
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(player):
		player.process_mode = Node.PROCESS_MODE_DISABLED
	var host := get_tree().current_scene
	if host == null:
		host = get_tree().root
	host.add_child(_ui)
	AudioDirector.play(GamePaths.SFX_PHONE_OPEN, -4.0)
	if not _used_reported:
		_used_reported = true
		computer_used.emit()
		StoryManager.report_event("computer_used")


func _on_solved() -> void:
	StoryManager.set_story_flag("sandrine_profiles_found", true)
	StoryManager.report_event("sandrine_identified")
	investigation_solved.emit()


func _on_ui_closed() -> void:
	_ui = null
	Input.mouse_mode = _prev_mouse
	if is_instance_valid(player):
		player.process_mode = Node.PROCESS_MODE_INHERIT
