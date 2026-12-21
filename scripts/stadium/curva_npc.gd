class_name CurvaNpc
extends StoryNpc

# Personaggio della Curva: riusa StoryNpc (F per parlare, nome sopra la testa,
# scala abbinata al giocatore) e ci mette sopra dialoghi contestuali
# prima/dopo l'ammissione e l'avvio dei minigiochi dello stadio.

const NAMES := {
	&"capo": "Capo Curva",
	&"bastemmiatore": "U Bastemmiatore",
	&"tamburista": "U Tamburista",
	&"abbonato": "U Vecchio Abbonato",
	&"esaltato": "U Tifoso Esaltato",
	&"venditore": "U Baracchinaru",
}

var role: StringName = &"abbonato"


func _ready() -> void:
	kind = StringName("curva_" + str(role))
	super._ready()


func _display_name() -> String:
	return str(NAMES.get(role, "Tifoso"))


func _admitted() -> bool:
	return bool(StoryManager.story_flags.get("curva_admitted", false))


func _stadium() -> Node:
	var node := get_tree().get_first_node_in_group("stadium")
	if node != null and node.has_method("play_minigame"):
		return node
	var cur := get_tree().current_scene
	if cur != null and cur.has_method("play_minigame"):
		return cur
	return null


func _reputation() -> int:
	var stadium = _stadium()
	if stadium != null and stadium.has_method("get_reputation"):
		return int(stadium.get_reputation())
	return clampi(int(StoryManager.story_flags.get("curva_reputation", 0)), 0, 3)


func _reputation_title() -> String:
	var titles := ["ESTERNU", "NOVU DELLA CURVA", "VOLTU CONOSCIUTU", "ANIMA DELLA CURVA"]
	return titles[clampi(_reputation(), 0, titles.size() - 1)]


# --- Interazione -------------------------------------------------------------
func _interact() -> void:
	if busy:
		return
	var box := DialogueBox.get_box(self)
	if Time.get_ticks_msec() - box.closed_msec < 300:
		return
	busy = true
	match role:
		&"capo":
			await _capo_talk(box)
		&"bastemmiatore":
			await _minigame_talk(box, &"bastimie", "GARA DI BASTIMIE")
		&"tamburista":
			await _minigame_talk(box, &"tamburo", "MAESTRO DEL TAMBURO")
		&"esaltato":
			await _minigame_talk(box, &"cori", "GARA DI CORI")
		&"abbonato":
			await _abbonato_talk()
		&"venditore":
			await _venditore_talk()
	near = false
	busy = false


func _say_lines(lines: Array) -> void:
	var box := DialogueBox.get_box(self)
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
	box.open(_display_name(), lines, player)
	await box.closed


# Domanda a scelte: attende la pressione e restituisce l'indice (-1 se si esce).
func _choose(box: DialogueBox, text: String, options: Array) -> int:
	box.present(_display_name(), text)
	var picked: Array[int] = [-1]
	box.set_choices(options, func(i: int) -> void: picked[0] = i)
	while picked[0] < 0 and is_inside_tree():
		await get_tree().process_frame
	box.hide_box()
	return picked[0]


# --- Capo Curva: ammissione ------------------------------------------------
func _capo_talk(box: DialogueBox) -> void:
	if _admitted():
		await _say_lines([
			"Ciao %s. La Curva ti conosce: sei %s." % ["compare", _reputation_title()],
			"Se vuoi allenarti: il Bastemmiatore, il Tamburista e il Tifoso Esaltato sono qui in giro.",
		])
		return
	var choice := await _choose(box,
		"Faccia nova! Vuoi entrare nella Curva? Non basta presentarsi: serve voce, fegato e un po' di faccia tosta.",
		["Vorrei entrare nella Curva.", "Che ci vuole per entrare?", "Ci penso."])
	if choice == 1:
		choice = await _choose(box,
			"Due prove: GARA DI BASTIMIE e GARA DI CORI. Ne basta UNA vinta. Se le perdi tutte e due, ridi e riprova.",
			["Vorrei entrare nella Curva.", "Ci penso."])
		if choice == 1:
			choice = -1
	if choice != 0:
		return
	var stadium = _stadium()
	if stadium == null:
		await _say_lines(["La Curva oggi è chiusa. Torna quando c'è il portone aperto."])
		return
	await _say_lines(["Bene. Respira, scaldati la voce e non farmi pentire."])
	var result: Dictionary = await stadium.run_admission_trial()
	if bool(result.get("admitted", false)):
		await _say_lines([
			"PASSI! Benvenuto nella Curva, %s." % _reputation_title(),
			"Da oggi il portone è aperto: entra quando vuoi e cerca gli altri.",
		])
	else:
		await _say_lines([
			"AH AH AH! Due prove e zero vittorie: sei ufficialmente un ospite.",
			"Ma la Curva non porta rancore: torna quando hai la voce calda e riprova.",
		])


# --- Attivita' con minigioco ---------------------------------------------------
func _minigame_talk(box: DialogueBox, kind: StringName, label: String) -> void:
	var stadium = _stadium()
	var intro: Array = []
	if not _admitted():
		intro = ["Questo posto è per quelli della Curva. Parla con il Capo, là fuori."]
	elif kind == &"bastimie":
		intro = ["%s: io urlo, tu rispondi. Tre turni, niente scuse." % label]
	elif kind == &"tamburo":
		intro = ["%s: tieni il tempo, che la Curva segue te." % label]
	else:
		intro = ["%s: il megafono è tuo. Fatti sentire." % label]
	var choice := await _choose(box, "\n".join(PackedStringArray(intro)),
		["Iniziamo!", "Più tardi."])
	if choice != 0 or stadium == null:
		return
	var result: Dictionary = await stadium.play_minigame(kind)
	var win := bool(result.get("win", false))
	var score := int(result.get("score", 0))
	if kind == &"bastimie":
		await _say_lines(["Ahia! %d punti." % score if win else "Ahia! %d punti e ancora ridi. Riprova." % score])
	else:
		await _say_lines(["Precisione %d%%: %s" % [score, "la Curva canta con te." if win else "il gruppo si guarda. Riprova."]])


# --- Vecchio Abbonato: aneddoti -----------------------------------------------
func _abbonato_talk() -> void:
	if _admitted():
		await _say_lines([
			"Nel '59 ho visto segnare un gol da sotto la curva. Era un pallone, credo.",
			"Da allora vengo qui ogni domenica: il medico dice di camminare, io urlo.",
		])
	else:
		await _say_lines([
			"Quarant'anni di curva e ancora mi chiedono il biglietto.",
			"Se vuoi entrare, parla con il Capo: è quello con la faccia da doganiere.",
		])


# --- Venditore: punto di ritrovo ----------------------------------------------
func _venditore_talk() -> void:
	if _admitted():
		await _say_lines([
			"Baracchino: panino ca' meusa, birra tiepida e acqua del rubinetto.",
			"Prima della partita offro io una birra a chi entra in curva. Dopo, paga la Curva.",
		])
	else:
		await _say_lines([
			"Fuori dalla Curva? Allora niente credito: pago solo chi ha la faccia da tifoso.",
			"Vai dal Capo, là al portone. E digli che il baracchino vuole il suo posto.",
		])
