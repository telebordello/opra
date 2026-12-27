class_name PartyPhoneUI
extends RefCounted

# Sezione SQUADRA del telefono: elenco membri (vita, munizioni, ruolo,
# distanza, stato, ultimo ordine) + ordini a distanza per tutta la squadra
# o per il singolo compagno selezionato. Si aggiorna su Party.changed.

static var _phone: Node
static var _selected: PartyMember


static func build(phone: Node) -> void:
	_phone = phone
	refresh()
	var party := _party()
	if party != null and not party.changed.is_connected(refresh):
		party.changed.connect(refresh)


static func _party() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("Party")


static func _player() -> Node3D:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.get_first_node_in_group("player") as Node3D


static func refresh() -> void:
	if _phone == null or not is_instance_valid(_phone):
		return
	var boxes: Dictionary = _phone.get("page_boxes")
	var box := boxes.get("squadra") as VBoxContainer
	if box == null:
		return
	for c in box.get_children():
		c.queue_free()
	var party := _party()
	if party == null:
		return
	var members: Array = party.members
	box.add_child(_phone.call("_section_label", "SQUADRA  (%d/%d)" % [members.size(), int(party.max_members)], 26))
	if members.is_empty():
		box.add_child(_phone.call("_section_label", "Nessun compagno. Cerca sopravvissuti nella mappa.", 20))
		return
	var p := _player()
	for m in members:
		var pm := m as PartyMember
		if pm == null or not is_instance_valid(pm):
			continue
		# Aggiornamento in tempo reale: vita/munizioni/ordini ridisegnano la pagina.
		for sig in ["health_changed", "ammo_changed", "order_received"]:
			if not pm.is_connected(sig, _on_member_dirty):
				pm.connect(sig, _on_member_dirty)
		var dist := roundi(pm.global_position.distance_to(p.global_position)) if p != null else 0
		var role := str(PartyMemberProfile.ROLE_NAMES.get(pm.profile.role, "RUOLO"))
		var state := "A TERRA" if pm.downed else PartyMember.order_name(pm.order)
		var line := "%s · %s\nVITA %d/%d · MUNIZ %d/%d (+%d)\n%s · %d m" % [
			pm.profile.display_name, role, pm.health, pm.profile.max_health,
			pm.ammo, pm.profile.mag_size, pm.reserve_ammo, state, dist]
		var b: Button = _phone.call("_list_btn", line, _select.bind(pm))
		if _selected == pm:
			b.add_theme_color_override("font_color", NoirTokens.SODIO)
		box.add_child(b)
	box.add_child(_phone.call("_section_label", "ORDINI A DISTANZA", 22))
	var orders := [
		[PartyMember.Order.FOLLOW, "Seguitemi"],
		[PartyMember.Order.HOLD, "Fermatevi"],
		[PartyMember.Order.COVER, "Cerca copertura"],
		[PartyMember.Order.ATTACK, "Concentrate il fuoco"],
		[PartyMember.Order.REGROUP, "Richiamateli"],
		[PartyMember.Order.ASSIST, "Assistete il ferito"],
		[PartyMember.Order.SCOUT, "Perlustrate la zona"],
	]
	for entry in orders:
		var label: String = entry[1]
		if _selected != null:
			label += "  →  " + _selected.profile.display_name
		box.add_child(_phone.call("_menu_btn", "▸  " + label, _order_at.bind(int(entry[0]))))
	box.add_child(_phone.call("_menu_btn", "◀  TUTTA LA SQUADRA", _clear_selection))


static var _last_refresh := 0


# Segnale "sporco" dai membri: ridisegna al massimo 4 volte al secondo.
static func _on_member_dirty(_a: Variant = null, _b: Variant = null) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_refresh < 250:
		return
	_last_refresh = now
	refresh()


static func _select(m: PartyMember) -> void:
	_selected = m
	refresh()


static func _clear_selection() -> void:
	_selected = null
	refresh()


static func _order_at(order: int) -> void:
	var party := _party()
	if party == null:
		return
	party.issue_order(order, _selected, true)
	refresh()
