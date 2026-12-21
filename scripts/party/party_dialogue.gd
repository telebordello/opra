class_name PartyDialogue
extends RefCounted

# Battute contestuali dei compagni: cooldown globale + anti-ripetizione,
# priorita' (combattimento/danno sopra l'ambiente), sottotitoli via DialogueBox.
# Le battute personali stanno nel profilo; qui i fallback generici.

const GLOBAL_COOLDOWN := 2.5
const REPEAT_WINDOW_MSEC := 45000

# Frasi celebri di San Cataldo (Cinebordello, js/data.js): siciliano volgare
# diretto dalla fonte, niente piu' battute generiche in italiano.
const GENERIC := {
	"combat": ["Ti dugnu na testata ca ti fazzu cantà 'o sole mio di notti", "Allo compà, io voglio ammazzà u burdellu di genti...", "Scupetta ca ammazza cu spara"],
	"reload": ["One beer SUBBETO", "Lo vuoi ora o subito?", "RIPIT UNTIL"],
	"hurt": ["Ma pirchì mi rumbiti la minghia?", "Sono nella merda, mi tiro", "Ultime lettere di Japoco Ortis: Che cazzo?!"],
	"support": ["A misericordia di Dio c'è, pi cu ci cridi", "Dammi un euro, compà", "Si avi bisugnu di mi è già morta"],
	"down": ["Uno dei chiodi che è stato usato per APPIZZARE il signore", "La vita è bella quando dura poco"],
	"command": ["Comandi! Adduma ssu Johnson", "Lo vuoi ora o subito?", "One beer SUBBETO"],
	"ambient": ["A San Cat è qualit è un ci n'è", "Lapa 300cc", "U Pirtusu 2: Du pirtusa"],
	"clear": ["Erretto", "Gli uomini morti non raccontano favole", "Tranquillu è cu è murtu"],
	"friendly": ["Chi minghia t'he dà lignati arrà?", "Ma pirchì mi rumbiti la minghia? - Ma che vuol dire!", "Ehhii allorua te li fai i cazzi toi"],
	"no_ammo": ["Un c'è minghia di studiari", "C'è picca di studiari"],
	"low_ammo": ["C'è picca di studiari", "Quannu chiovi, chiovi"],
}

var _reply_guard := false

var enabled := true   # F9/impostazioni: battute dei compagni on/off
var _global_cd := 0.0
var _recent := {}   # battuta -> msec dell'ultima volta


func update(delta: float) -> void:
	_global_cd = maxf(0.0, _global_cd - delta)


# Sceglie una battuta per la categoria: "" se in cooldown o nessuna disponibile.
func pick_line(member: PartyMember, category: String) -> String:
	if not enabled or _global_cd > 0.0 or member == null:
		return ""
	var lines: Array = []
	if member.profile != null:
		var personal: Variant = member.profile.barks.get(category, [])
		if personal is Array:
			lines = (personal as Array).duplicate()
	if lines.is_empty():
		var generic: Variant = GENERIC.get(category, [])
		if generic is Array:
			lines = (generic as Array).duplicate()
	if lines.is_empty():
		return ""
	# Soppressione: niente chiacchiere ambientali se c'e' un nemico vicino.
	if category == "ambient" and _enemy_near(member, 15.0):
		return ""
	var now := Time.get_ticks_msec()
	var fresh: Array = []
	for l in lines:
		var key := str(l)
		if now - int(_recent.get(key, -1000000)) > REPEAT_WINDOW_MSEC:
			fresh.append(key)
	if fresh.is_empty():
		fresh = lines
	var pick: String = fresh[randi() % fresh.size()]
	_recent[pick] = now
	_global_cd = GLOBAL_COOLDOWN
	_show_subtitle(pick)
	if category == "ambient":
		_maybe_reply(member)
	return pick


func _enemy_near(member: PartyMember, radius: float) -> bool:
	for n in member.get_tree().get_nodes_in_group("enemy"):
		var e := n as Node3D
		if e != null and is_instance_valid(e) and member.global_position.distance_to(e.global_position) <= radius:
			return true
	return false


# Breve scambio tra compagni quando il gruppo e' tranquillo.
func _maybe_reply(speaker: PartyMember) -> void:
	if _reply_guard or randf() > 0.35:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var party := tree.root.get_node_or_null("Party")
	if party == null:
		return
	var others: Array = []
	for m in party.get("members"):
		if m != speaker and is_instance_valid(m) and not bool(m.get("downed")):
			others.append(m)
	if others.is_empty():
		return
	var responder: PartyMember = others[randi() % others.size()]
	_reply_guard = true
	tree.create_timer(1.4).timeout.connect(func() -> void:
		_reply_guard = false
		if is_instance_valid(responder):
			responder.call("_bark", "ambient")
	)


func _show_subtitle(text: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var host: Node = tree.current_scene
	if host == null:
		return
	var box := DialogueBox.get_box(host)
	if box != null and not DialogueBox.is_open:
		box.show_caption("", text, 2.6)
