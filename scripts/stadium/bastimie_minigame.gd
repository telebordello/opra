class_name BastimieMinigame
extends StadiumMinigame

# "La gara di bastimie": sfida a turni contro il Bastemmiatore.
# Ogni turno mostra 6 frammenti (2 per slot: chi / come / chiusura); il
# giocatore ne sceglie fino a 3 e li urla entro il tempo limite. Il punteggio
# premia scelta, combinazione riconosciuta, varieta' e prontezza; penalizza
# ripetizioni e combinazioni incoerenti (stesso slot piu' volte).

const DATA_PATH := "res://story/stadium/insulti.json"
const TURNS := 3
const TURN_LIMIT := 10.0
const MAX_FRAGMENTS := 3
const REACTION_SEC := 1.8

enum State { COMPOSING, REACTION, RESULT }

var _data: Dictionary = {}
var _fragments: Dictionary = {}   # id -> definizione
var _recipes: Array = []
var _prompts: Array = []
var _opponent_lines: Array = []
var _reactions: Array = []

var _state := State.COMPOSING
var _turn := 0
var _time_left := TURN_LIMIT
var _reaction_left := 0.0
var _selected: Array[String] = []
var _last_ids: Array = []
var _previous_ids: Array = []
var _player_total := 0
var _opponent_total := 0
var _rng := RandomNumberGenerator.new()

var _prompt_label: Label
var _phrase_label: Label
var _timer_bar: ProgressBar
var _grid: GridContainer
var _opponent_label: Label
var _reaction_label: Label
var _turn_label: Label


func _build_game() -> void:
	_title_label.text = "GARA DI BASTIMIE"
	_subtitle_label.text = "Stadio Comunale San Cataldo - sotto la Curva, si urla in coro"
	_hint_label.text = "1-6 o CLICK = scegli frammento (max 3)   •   INVIO = URLA!   •   ESC = esci"
	_rng.randomize()
	_load_data()

	_turn_label = UIStyle.make_label("", 26, NoirTokens.OCRA)
	_content.add_child(_turn_label)
	_prompt_label = UIStyle.make_heading("", 34, NoirTokens.FADED_TEAL)
	_content.add_child(_prompt_label)
	_phrase_label = UIStyle.make_label("LA TUA BASTIMIA: ...", 28, NoirTokens.TEXT)
	_content.add_child(_phrase_label)

	_timer_bar = ProgressBar.new()
	_timer_bar.max_value = TURN_LIMIT
	_timer_bar.show_percentage = false
	_timer_bar.custom_minimum_size = Vector2(0.0, UIStyle.px(10.0))
	var fill := StyleBoxFlat.new()
	fill.bg_color = NoirTokens.SIGNAL_AMBER
	var back := StyleBoxFlat.new()
	back.bg_color = Color(NoirTokens.PANEL_CHARCOAL, 0.9)
	_timer_bar.add_theme_stylebox_override("fill", fill)
	_timer_bar.add_theme_stylebox_override("background", back)
	_content.add_child(_timer_bar)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", int(UIStyle.fs(10)))
	_grid.add_theme_constant_override("v_separation", int(UIStyle.fs(10)))
	_content.add_child(_grid)

	_reaction_label = UIStyle.make_heading("", 40, NoirTokens.OCRA)
	_content.add_child(_reaction_label)
	_opponent_label = UIStyle.make_label("", 24, NoirTokens.TEXT_DIM)
	_content.add_child(_opponent_label)


func _load_data() -> void:
	_data = {}
	_fragments.clear()
	_recipes = []
	_prompts = []
	_opponent_lines = []
	_reactions = []
	if not FileAccess.file_exists(DATA_PATH):
		push_warning("Bastimie: dati mancanti: " + DATA_PATH)
		return
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		push_warning("Bastimie: JSON non valido: " + DATA_PATH)
		return
	_data = parsed
	for entry: Variant in _data.get("fragments", []):
		if entry is Dictionary:
			_fragments[str((entry as Dictionary).get("id", ""))] = entry
	_recipes = _data.get("recipes", [])
	_prompts = _data.get("prompts", [])
	_opponent_lines = _data.get("opponent_lines", [])
	_reactions = _data.get("reactions", [])


func _start() -> void:
	_turn = 0
	_player_total = 0
	_opponent_total = 0
	_previous_ids = []
	_begin_turn()


# --- Punteggio (funzioni pure, testate senza UI) ----------------------------
# ids: frammenti scelti; fragments: id -> definizione; recipes: lista combo;
# time_left/limit: prontezza; previous: frammenti del turno precedente.
static func score_phrase(ids: Array, fragments: Dictionary, recipes: Array,
		time_left: float, limit: float, previous: Array) -> Dictionary:
	var base := 0
	var slots := {}
	var unique := 0
	var repeats := 0
	for raw_id in ids:
		var id := str(raw_id)
		var frag: Dictionary = fragments.get(id, {})
		base += int(frag.get("punch", 0))
		slots[int(frag.get("slot", -1))] = true
		if previous.has(id):
			repeats += 1
		else:
			unique += 1
	var combo := 0
	var combo_line := ""
	if ids.size() >= 2:
		for raw_recipe in recipes:
			var recipe: Dictionary = raw_recipe if raw_recipe is Dictionary else {}
			var combo_ids: Array = recipe.get("combo", [])
			if combo_ids.size() != ids.size():
				continue
			var all_found := true
			for combo_id in combo_ids:
				if not ids.has(str(combo_id)):
					all_found = false
					break
			if all_found:
				combo = int(recipe.get("bonus", 0))
				combo_line = str(recipe.get("line", ""))
				break
	var quick := clampf(time_left / maxf(limit, 0.001), 0.0, 1.0)
	var timing := roundi(quick * 6.0)
	var variety := unique * 3
	var incoherent := 0
	if ids.size() < 2:
		incoherent += 8
	incoherent += maxi(0, ids.size() - slots.size()) * 4
	var penalty := repeats * 6 + incoherent
	var total := maxi(0, base + combo + timing + variety - penalty)
	return {
		"score": total,
		"base": base,
		"combo": combo,
		"combo_line": combo_line,
		"timing": timing,
		"variety": variety,
		"penalty": penalty,
	}


static func reaction_for(score: int, reactions: Array) -> String:
	var label := "FISCHI"
	var best_min := -100000
	for raw in reactions:
		var entry: Dictionary = raw if raw is Dictionary else {}
		var minimum := int(entry.get("min", 0))
		if score >= minimum and minimum >= best_min:
			best_min = minimum
			label = str(entry.get("label", label))
	return label


# --- Turni -------------------------------------------------------------------
func _begin_turn() -> void:
	if _turn >= TURNS:
		_finish_match()
		return
	_turn += 1
	_state = State.COMPOSING
	_time_left = TURN_LIMIT
	_previous_ids = _last_ids.duplicate()
	_last_ids.clear()
	_selected.clear()
	_reaction_label.text = ""
	_turn_label.text = "TURNO %d/%d    TU %d  -  LUI %d" % [_turn, TURNS, _player_total, _opponent_total]
	_prompt_label.text = str(_prompts[_rng.randi() % maxi(1, _prompts.size())])
	_build_options()
	_refresh_phrase()


func _build_options() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var by_slot := {}
	for id in _fragments:
		var frag: Dictionary = _fragments[id]
		var slot := int(frag.get("slot", 0))
		if not by_slot.has(slot):
			by_slot[slot] = []
		(by_slot[slot] as Array).append(id)
	var picked: Array[String] = []
	for slot in by_slot:
		var pool: Array = (by_slot[slot] as Array).duplicate()
		pool.shuffle()
		for i in mini(2, pool.size()):
			picked.append(str(pool[i]))
	picked.shuffle()
	for i in picked.size():
		var id := picked[i]
		var frag: Dictionary = _fragments[id]
		var btn := UIStyle.make_button("%d. %s" % [i + 1, str(frag.get("text", id))])
		btn.custom_minimum_size = Vector2(0.0, UIStyle.px(58.0))
		btn.pressed.connect(_toggle_fragment.bind(id))
		_grid.add_child(btn)


func _toggle_fragment(id: String) -> void:
	if _state != State.COMPOSING:
		return
	AudioDirector.play(GamePaths.SFX_PHONE_TAP)
	if _selected.has(id):
		_selected.erase(id)
	elif _selected.size() < MAX_FRAGMENTS:
		_selected.append(id)
	_refresh_phrase()


func _refresh_phrase() -> void:
	if _selected.is_empty():
		_phrase_label.text = "LA TUA BASTIMIA: ..."
		return
	var words := PackedStringArray()
	for id in _selected:
		words.append(str((_fragments.get(id, {}) as Dictionary).get("text", id)))
	_phrase_label.text = "LA TUA BASTIMIA: " + " ".join(words)


func _confirm() -> void:
	if _state != State.COMPOSING:
		return
	_state = State.REACTION
	_reaction_left = REACTION_SEC
	_last_ids = _selected.duplicate()
	var result := score_phrase(_selected, _fragments, _recipes, _time_left, TURN_LIMIT, _previous_ids)
	var score := int(result["score"])
	_player_total += score
	var reaction := reaction_for(score, _reactions)
	_reaction_label.text = "%s   +%d" % [reaction, score]
	var combo_line := str(result["combo_line"])
	if not combo_line.is_empty():
		_reaction_label.text += "\n" + combo_line
	var opp := _opponent_turn_score()
	_opponent_total += opp
	var line := "IL BASTEMMIATORE: \"%s\"  (+%d)" % [
		str(_opponent_lines[_rng.randi() % maxi(1, _opponent_lines.size())]), opp]
	_opponent_label.text = line
	_timer_bar.value = 0.0
	if score >= 26:
		AudioDirector.play("res://assets/audio/voci/party/evviva.wav", -8.0)
	elif score < 10:
		AudioDirector.play(GamePaths.random_bastemia(), -10.0, 1.05)


func _opponent_turn_score() -> int:
	var bases := [12, 17, 22]
	var base: int = bases[mini(_turn - 1, bases.size() - 1)]
	return maxi(0, base + _rng.randi_range(-4, 5))


func _finish_match() -> void:
	_state = State.RESULT
	var win := _player_total >= _opponent_total
	var headline := "VINCE LA CURVA!" if win else "IL BASTEMMIATORE SI INCHINA"
	if _player_total == _opponent_total:
		headline = "PAREGGIO: LA CURVA VI ABBRACCIA A METÀ"
	_show_result(headline, "Tu %d - Lui %d. %s" % [_player_total, _opponent_total,
		"La Curva ti ha sentito." if win else "Riprova: la voce si scalda."], win, _player_total)


func _process(delta: float) -> void:
	if _closed:
		return
	match _state:
		State.COMPOSING:
			_time_left = maxf(0.0, _time_left - delta)
			_timer_bar.value = _time_left
			if _time_left <= 0.0:
				_confirm()
		State.REACTION:
			_reaction_left -= delta
			if _reaction_left <= 0.0:
				_begin_turn()


func _input(event: InputEvent) -> void:
	super._input(event)
	if _closed or _state != State.COMPOSING:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code := key.keycode if key.keycode != 0 else key.physical_keycode
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		get_viewport().set_input_as_handled()
		_confirm()
		return
	if code >= KEY_1 and code <= KEY_6:
		get_viewport().set_input_as_handled()
		var index := code - KEY_1
		if index < _grid.get_child_count():
			var btn := _grid.get_child(index) as Button
			if btn != null:
				btn.pressed.emit()


func _current_score() -> int:
	return _player_total
