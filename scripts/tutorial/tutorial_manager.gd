extends Node

# TutorialManager (autoload "Tutorial"): sequenza del walkthrough, progressi
# salvati, ripresa/riavvio. L'overlay evidenzia i controlli REALI dell'HUD.

const SAVE_PATH := "user://tutorial.cfg"

var steps: Array = []
var index := 0
var completed := false
var skipped := false
var overlay: TutorialOverlay
# Istruzioni contestuali gia' mostrate (una volta sola in tutto il gioco).
var hints_shown: Dictionary = {}


func _ready() -> void:
	steps = _default_steps()
	_load()


func should_auto_start() -> bool:
	return not completed and not skipped


# Istruzione contestuale one-time: stessa persistenza del tutorial globale
# (cfg + flag di storia), presentazione leggera via UIFeedback.
func hint_once(id: String, text: String, seconds: float = 5.0) -> bool:
	if id.is_empty() or bool(hints_shown.get(id, false)):
		return false
	hints_shown[id] = true
	_save()
	var story := _story()
	if story != null and story.has_method("set_story_flag"):
		story.call("set_story_flag", "tutorial_hint_" + id, true)
	if is_inside_tree():
		UIFeedback.notify("TUTORIAL · " + text, {"kind": "info", "id": "hint_" + id, "duration": seconds})
	return true


func start(hud: Node) -> void:
	if hud == null:
		return
	index = 0
	if overlay == null or not is_instance_valid(overlay):
		overlay = TutorialOverlay.new()
		overlay.manager = self
		hud.add_child(overlay)
	overlay.open_current()


func current_step() -> Dictionary:
	if steps.is_empty():
		return {}
	return steps[clampi(index, 0, steps.size() - 1)]


func next() -> void:
	if index < steps.size() - 1:
		index += 1
		if overlay != null:
			overlay.open_current()
	else:
		finish(false)


func prev() -> void:
	index = maxi(0, index - 1)
	if overlay != null:
		overlay.open_current()


func skip() -> void:
	skipped = true
	if overlay != null:
		overlay.dismiss()
	_save()


func close() -> void:
	if overlay != null:
		overlay.dismiss()


func finish(was_skipped: bool) -> void:
	if was_skipped:
		skipped = true
	else:
		completed = true
	if overlay != null:
		overlay.dismiss()
	_save()


# Riavvia da capo (menu impostazioni): se c'è l'HUD lo mostra subito.
func restart() -> void:
	completed = false
	skipped = false
	index = 0
	_save()
	var p := get_tree().get_first_node_in_group("player")
	var hud: Node = (p.get("ui") as Node) if p != null else null
	if hud != null:
		start(hud)


# Tasto effettivo dell'azione InputMap corrente (mai hardcoded).
func key_hint(action: String) -> String:
	if action == "" or not InputMap.has_action(action):
		return ""
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var k := e as InputEventKey
			# Le azioni di sistema usano keycode, le nostre physical_keycode.
			var code: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
			return OS.get_keycode_string(code)
	return ""


# Salvataggio: nei flag della storia (slot attivo) quando c'è, con il cfg
# come fallback per quando nessun salvataggio è caricato.
func _save() -> void:
	var story := _story()
	if story != null and story.has_method("set_story_flag"):
		story.call("set_story_flag", "tutorial_completed", completed)
		story.call("set_story_flag", "tutorial_skipped", skipped)
	var cfg := ConfigFile.new()
	cfg.set_value("tutorial", "completed", completed)
	cfg.set_value("tutorial", "skipped", skipped)
	cfg.set_value("tutorial", "index", index)
	cfg.set_value("tutorial", "hints", hints_shown)
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		completed = bool(cfg.get_value("tutorial", "completed", false))
		skipped = bool(cfg.get_value("tutorial", "skipped", false))
		index = int(cfg.get_value("tutorial", "index", 0))
		var hints_value: Variant = cfg.get_value("tutorial", "hints", {})
		hints_shown = hints_value.duplicate(true) if hints_value is Dictionary else {}
	# I flag della storia (se un salvataggio è attivo) hanno la precedenza.
	var story := _story()
	if story != null:
		var flags: Variant = story.get("story_flags")
		if flags is Dictionary and (flags as Dictionary).has("tutorial_completed"):
			completed = bool((flags as Dictionary)["tutorial_completed"])
			skipped = bool((flags as Dictionary).get("tutorial_skipped", skipped))


func _story() -> Node:
	return get_tree().root.get_node_or_null("StoryManager") if is_inside_tree() else null


# target: chiave risolta dall'overlay sui controlli reali dell'HUD.
# action: azione InputMap di cui mostrare il tasto assegnato.
func _default_steps() -> Array:
	return [
		{"title": "INTERFACCIA", "text": "Il radar in alto a sinistra: nord, compagni e nemici vicini.", "target": "minimap", "action": ""},
		{"title": "MUNIZIONI", "text": "In basso a destra colpi e soldi. Sotto il 20% il numero lampeggia.", "target": "ammo", "action": ""},
		{"title": "SQUADRA", "text": "Con dei compagni, in basso a sinistra vedi vita e ordine di ognuno.", "target": "party", "action": ""},
		{"title": "TUFFO", "text": "Premi Invio: parte la voce e un secondo dopo il tuffo bullet-time.", "target": "dive", "action": "dive"},
		{"title": "MOVIMENTO", "text": "Muoviti con WASD, doppia W per la corsa arena.", "target": "", "action": "move_forward"},
		{"title": "CORSA", "text": "Shift per correre normalmente.", "target": "", "action": "sprint"},
		{"title": "SALTO", "text": "Salta con Spazio.", "target": "", "action": "jump"},
		{"title": "INTERAZIONE", "text": "E per parlare, raccogliere e rianimare i compagni a terra.", "target": "", "action": "interact"},
		{"title": "TELEFONO", "text": "Apri il telefono: RADIO per la musica, SQUADRA per gli ordini a distanza, EVOCA per i sopravvissuti.", "target": "", "action": ""},
		{"title": "RADIO", "text": "Nella RADIO trovi la libreria con album e copertine; il pulsante RADIO in Home la apre.", "target": "", "action": ""},
		{"title": "MISSIONI", "text": "Gli obiettivi compaiono sull'HUD e nel telefono; J apre il diario missioni. La musica si ferma all'avvio di una nuova missione.", "target": "", "action": ""},
	]
