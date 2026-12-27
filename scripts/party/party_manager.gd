extends Node

# PartyManager (autoload "Party"): membri, limite, reclutamento, ordini.
# Riusa DialogueBox per i dialoghi e UIFeedback per l'HUD; il telefono
# chiama issue_order(..., from_phone = true) per comandare a distanza.

signal changed
signal order_issued(order: int, member_name: String)

# Azioni InputMap (tastierino numerico): rimappabili dalle impostazioni.
const ORDER_ACTIONS := {
	"party_follow": PartyMember.Order.FOLLOW,
	"party_hold": PartyMember.Order.HOLD,
	"party_cover": PartyMember.Order.COVER,
	"party_attack": PartyMember.Order.ATTACK,
	"party_regroup": PartyMember.Order.REGROUP,
	"party_assist": PartyMember.Order.ASSIST,
	"party_scout": PartyMember.Order.SCOUT,
}


var max_members := 3
var near_distance := 12.0
var members: Array[PartyMember] = []
var dialogue := PartyDialogue.new()
# Interruttori F9/impostazioni.
var combat_enabled := true
var barks_enabled := true
var formation_spacing := 1.0

var _recruit_dialog_open := false
var _claims := {}   # id nemico -> PartyMember che lo sta ingaggiando


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_actions()


# Evoca un sopravvissuto davanti al giocatore (dal menu EVOCA del telefono).
# È un normale PartyMember in attesa di reclutamento, già in scala del giocatore.
func spawn_survivor(profile_id: String) -> PartyMember:
	var p := _player_node()
	if p == null:
		return null
	var profiles := PartyMemberProfile.default_profiles()
	var profile: PartyMemberProfile = profiles[0] if not profiles.is_empty() else null
	for pr in profiles:
		if pr.id == profile_id:
			profile = pr
			break
	if profile == null:
		return null
	var m := PartyMember.new()
	m.setup(profile, members.size())
	var host: Node = get_tree().current_scene
	if host == null:
		host = p.get_parent()
	host.add_child(m)
	var fwd := -p.global_transform.basis.z
	var pos: Vector3 = p.global_position + fwd * 1.6
	# Solo un pavimento vero (normale verso l'alto) è valido: se il raggio
	# prende il bordo di un muro si resta vicini al giocatore.
	var from: Vector3 = pos + Vector3.UP * 3.0
	var q := PhysicsRayQueryParameters3D.create(from, pos - Vector3.UP * 5.0)
	q.exclude = [p.get_rid()]
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.7:
		pos = hit["position"]
	else:
		pos = p.global_position + Vector3(0.6, 0.1, 0.6)
	m.global_position = pos + Vector3.UP * 0.1
	m.bind_player(p)
	return m


func _ensure_actions() -> void:
	# Fonte unica: il registro centrale dei controlli.
	InputRegistry.ensure_actions()


# --- Fuoco coordinato: un nemico alla volta per compagno ---------------------

func claim_target(member: PartyMember, enemy: Node3D) -> bool:
	var id := enemy.get_instance_id()
	var holder: Variant = _claims.get(id)
	if holder != null and is_instance_valid(holder as Object) and holder != member:
		return false
	_claims[id] = member
	return true


func release_claims(member: PartyMember) -> void:
	for id in _claims.keys():
		if _claims[id] == member:
			_claims.erase(id)


func set_combat_enabled(on: bool) -> void:
	combat_enabled = on


func set_barks_enabled(on: bool) -> void:
	barks_enabled = on
	dialogue.enabled = on


func set_formation_spacing(v: float) -> void:
	formation_spacing = clampf(v, 0.5, 2.0)
	changed.emit()


func _process(delta: float) -> void:
	dialogue.update(delta)


# --- Membri -----------------------------------------------------------------

func add_member(m: PartyMember) -> bool:
	if m == null or not is_instance_valid(m) or members.has(m):
		return false
	if members.size() >= max_members:
		return false
	members.append(m)
	m.recruited = true
	m.order = PartyMember.Order.FOLLOW
	m.order_point = m.global_position
	m.recruited_changed.emit(true)
	changed.emit()
	return true


func remove_member(m: PartyMember) -> void:
	if not members.has(m):
		return
	members.erase(m)
	release_claims(m)
	if is_instance_valid(m):
		m.recruited = false
		m.recruited_changed.emit(false)
	changed.emit()


func replace_member(old: PartyMember, new_member: PartyMember) -> bool:
	var idx := members.find(old)
	if idx < 0:
		return add_member(new_member)
	members[idx] = new_member
	if is_instance_valid(old):
		old.recruited = false
		old.order = PartyMember.Order.HOLD
		old.order_point = old.global_position
		old.recruited_changed.emit(false)
	new_member.recruited = true
	new_member.order = PartyMember.Order.FOLLOW
	new_member.recruited_changed.emit(true)
	changed.emit()
	return true


func near_members() -> Array[PartyMember]:
	var out: Array[PartyMember] = []
	var p := _player_node()
	if p == null:
		return out
	for m in members:
		if is_instance_valid(m) and m.global_position.distance_to(p.global_position) <= near_distance:
			out.append(m)
	return out


# --- Ordini -----------------------------------------------------------------

func issue_order(order: int, member: PartyMember = null, from_phone := false) -> bool:
	if members.is_empty():
		return false
	if not from_phone and near_members().is_empty():
		return false
	var targets: Array = [member] if member != null and is_instance_valid(member) else members.duplicate()
	for m in targets:
		var pm := m as PartyMember
		if pm == null or not is_instance_valid(pm):
			continue
		pm.order = order
		pm.order_point = pm.global_position
		pm.order_received.emit(order)
		var line := dialogue.pick_line(pm, "command")
		if line != "":
			pm.bark_requested.emit(line)
	var who := "SQUADRA"
	if member != null and member.profile != null:
		who = member.profile.display_name.to_upper()
	order_issued.emit(order, who)
	UIFeedback.notify_story(who + ": " + PartyMember.order_name(order), "party_order")
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if DialogueBox.is_open or _phone_open():
		return   # mai catturare i tasti mentre si scrive/parla/telefona
	for action: String in ORDER_ACTIONS:
		if event.is_action_pressed(action):
			if issue_order(int(ORDER_ACTIONS[action])):
				get_viewport().set_input_as_handled()
			return


# --- Reclutamento via dialogo -------------------------------------------------

func offer_recruitment(m: PartyMember) -> void:
	if m == null or not is_instance_valid(m) or m.recruited or _recruit_dialog_open:
		return
	_recruit_dialog_open = true
	var box := _box()
	box.present(m.profile.display_name, "Ehi compà, aspè! Un sugnu di loro. Mi pigghi cu tia?")
	var opts := ["Va bene, vieni con noi.", "Prima dimmi cosa sai.", "Resta qui, magari torno.", "Non posso portarti con me."]
	box.set_choices(opts, func(i: int) -> void: _on_recruit_choice(i, m, box))


func _on_recruit_choice(index: int, m: PartyMember, box: DialogueBox) -> void:
	if not is_instance_valid(m):
		box.hide_box()
		_recruit_dialog_open = false
		return
	match index:
		0:
			_try_accept(m, box)
		1:
			box.present(m.profile.display_name, "Chistu postu è 'nfestatu, ho vistu robba brutta abbascio. E u fucile u sacciu teniri.")
			box.set_choices(["Va bene, vieni con noi.", "Resta qui."],
				func(i: int) -> void: _on_recruit_choice(0 if i == 0 else 2, m, box))
		_:
			box.present(m.profile.display_name, "Capitu. Si canci idea, sugnu ccà.")
			box.hide_box()
			_recruit_dialog_open = false


func _try_accept(m: PartyMember, box: DialogueBox) -> void:
	if members.size() < max_members:
		add_member(m)
		box.present(m.profile.display_name, "Grazie compà, un ti ne pentirai.")
		box.hide_box()
		_recruit_dialog_open = false
		return
	var opts: Array = []
	for mem in members:
		opts.append(mem.profile.display_name)
	opts.append("Nessuno, resta qui.")
	box.present(m.profile.display_name, "Siete già troppi, compà. Chi lassu fora?")
	box.set_choices(opts, func(i: int) -> void:
		if i >= members.size():
			box.hide_box()
			_recruit_dialog_open = false
			return
		var old := members[i]
		replace_member(old, m)
		box.present(m.profile.display_name, "Grazie compà, un vi rallentu, promessu.")
		box.hide_box()
		_recruit_dialog_open = false)


func _box() -> DialogueBox:
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_tree().root
	return DialogueBox.get_box(host)


# --- Persistenza nei salvataggi (game_state della scena) ----------------------

func capture_state() -> Dictionary:
	var list: Array = []
	for m in members:
		if is_instance_valid(m) and m.profile != null:
			list.append({"id": m.profile.id, "health": m.health, "ammo": m.ammo,
				"reserve": m.reserve_ammo, "order": m.order})
	return {"members": list}


func restore_state(data: Dictionary) -> void:
	for m in members.duplicate():
		remove_member(m)
	for entry_v in data.get("members", []):
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var pm := spawn_survivor(str(entry.get("id", "")))
		if pm == null:
			continue
		pm.health = int(entry.get("health", pm.profile.max_health))
		pm.ammo = int(entry.get("ammo", pm.profile.mag_size))
		pm.reserve_ammo = int(entry.get("reserve", pm.reserve_ammo))
		add_member(pm)
		pm.order = int(entry.get("order", PartyMember.Order.FOLLOW))


func _player_node() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func _phone_open() -> bool:
	var p := _player_node()
	return p != null and bool(p.get("phone_out"))
