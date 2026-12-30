class_name InputRegistry
extends RefCounted

# Registro centrale dei controlli: unica fonte di verita' per le azioni di gioco.
# Regola: UN INPUT = UNA AZIONE. Ogni sistema registra qui le proprie azioni;
# le preferenze utente stanno in user://controls.cfg e i conflitti sono bloccati.

const SAVE_PATH := "user://controls.cfg"

# action -> [tipo ("key"/"mouse"), codice]
const DEFAULTS := {
	# Movimento
	"move_forward": ["key", KEY_W], "move_back": ["key", KEY_S],
	"move_left": ["key", KEY_A], "move_right": ["key", KEY_D],
	"jump": ["key", KEY_SPACE], "sprint": ["key", KEY_SHIFT], "crouch": ["key", KEY_C],
	# Combattimento
	"shoot": ["mouse", MOUSE_BUTTON_LEFT], "zoom": ["mouse", MOUSE_BUTTON_RIGHT],
	"reload": ["key", KEY_R], "melee": ["key", KEY_V],
	"dive": ["key", KEY_ENTER], "spit": ["key", KEY_BACKSPACE],
	# Interazione e oggetti
	"interact": ["key", KEY_E], "grab": ["key", KEY_G],
	"drink": ["key", KEY_H], "smoke": ["key", KEY_Q],
	"flashlight": ["key", KEY_L], "weapon_inspect": ["key", KEY_T],
	"look_back": ["key", KEY_B],
	# Equipaggiamento (fila numerica superiore)
	"weapon_1": ["key", KEY_1], "weapon_2": ["key", KEY_2], "weapon_3": ["key", KEY_3],
	# Interfacce
	"map": ["key", KEY_M], "phone": ["key", KEY_P], "inventory": ["key", KEY_I],
	"journal": ["key", KEY_J],
	# Mani
	"mo": ["key", KEY_KP_ADD], "te": ["key", KEY_KP_SUBTRACT],
	# Squadra (SOLO tastierino numerico)
	"party_follow": ["key", KEY_KP_1], "party_hold": ["key", KEY_KP_2],
	"party_cover": ["key", KEY_KP_3], "party_attack": ["key", KEY_KP_4],
	"party_regroup": ["key", KEY_KP_5], "party_assist": ["key", KEY_KP_6],
	"party_scout": ["key", KEY_KP_7],
}

const LABELS := {
	"move_forward": "Avanti", "move_back": "Indietro", "move_left": "Sinistra", "move_right": "Destra",
	"jump": "Salto", "sprint": "Corsa", "crouch": "Accovacciarsi",
	"shoot": "Sparare", "zoom": "Mirare", "reload": "Ricarica", "melee": "Corpo a corpo",
	"dive": "S'AFFUNNA' (tuffo)", "spit": "Sputo muco",
	"interact": "Interazione", "grab": "Afferrare", "drink": "Bere", "smoke": "Fumare",
	"flashlight": "Torcia", "weapon_inspect": "Ispeziona arma", "look_back": "Guardati indietro",
	"weapon_1": "Arma primaria", "weapon_2": "Arma secondaria", "weapon_3": "Mani nude",
	"map": "Mappa", "phone": "Telefono", "inventory": "Inventario", "journal": "Diario missioni",
	"mo": "Mano MO", "te": "Mano TE",
	"party_follow": "Squadra: seguitemi", "party_hold": "Squadra: fermi",
	"party_cover": "Squadra: copertura", "party_attack": "Squadra: attaccate",
	"party_regroup": "Squadra: richiamateli", "party_assist": "Squadra: assistete",
	"party_scout": "Squadra: perlustrate",
}

static var _overrides := {}   # action -> [tipo, codice]
static var _loaded := false


static func ensure_actions() -> void:
	_load()
	for action: String in DEFAULTS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		_apply(action, _binding(action))


static func _binding(action: String) -> Array:
	return _overrides.get(action, DEFAULTS[action])


static func _apply(action: String, binding: Array) -> void:
	InputMap.action_erase_events(action)
	var ev: InputEvent
	if str(binding[0]) == "mouse":
		var mb := InputEventMouseButton.new()
		mb.button_index = int(binding[1])
		ev = mb
	else:
		var kb := InputEventKey.new()
		kb.physical_keycode = int(binding[1])
		ev = kb
	InputMap.action_add_event(action, ev)


# Assegna un input a un'azione. Restituisce "" se ok, altrimenti il nome
# dell'azione che gia' usa quell'input (nessuna configurazione ambigua salvata).
static func set_binding(action: String, event: InputEvent) -> String:
	_load()
	var conflict := conflict_of(event, action)
	if conflict != "":
		return conflict
	var binding: Array
	if event is InputEventMouseButton:
		binding = ["mouse", (event as InputEventMouseButton).button_index]
	elif event is InputEventKey:
		binding = ["key", (event as InputEventKey).physical_keycode]
	else:
		return ""
	_overrides[action] = binding
	_apply(action, binding)
	_save()
	return ""


# Quale altra azione usa gia' questo input? ("" se libero)
static func conflict_of(event: InputEvent, except_action: String = "") -> String:
	for action: String in DEFAULTS:
		if action == except_action:
			continue
		for ev in InputMap.action_get_events(action):
			if _same_input(ev, event):
				return action
	return ""


static func _same_input(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return (a as InputEventKey).physical_keycode == (b as InputEventKey).physical_keycode
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return (a as InputEventMouseButton).button_index == (b as InputEventMouseButton).button_index
	return false


static func reset_defaults() -> void:
	_overrides.clear()
	for action: String in DEFAULTS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		_apply(action, DEFAULTS[action])
	_save()


# Etichetta del tasto nel layout reale della tastiera dell'utente.
static func binding_label(action: String) -> String:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k := ev as InputEventKey
			var code := k.keycode
			if k.physical_keycode != 0:
				code = k.physical_keycode if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
			return OS.get_keycode_string(code)
		if ev is InputEventMouseButton:
			match (ev as InputEventMouseButton).button_index:
				MOUSE_BUTTON_LEFT: return "MOUSE SINISTRO"
				MOUSE_BUTTON_RIGHT: return "MOUSE DESTRO"
				MOUSE_BUTTON_MIDDLE: return "ROTELLA"
	return "-"


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for action: String in DEFAULTS:
		if cfg.has_section_key("bindings", action):
			var v: Variant = cfg.get_value("bindings", action)
			if v is Array and (v as Array).size() == 2:
				_overrides[action] = [str((v as Array)[0]), int((v as Array)[1])]


static func _save() -> void:
	var cfg := ConfigFile.new()
	for action: String in _overrides:
		cfg.set_value("bindings", action, _overrides[action])
	cfg.save(SAVE_PATH)
