class_name MissionView
extends RefCounted

# Pannello obiettivi condiviso da HUD e menu di pausa.
# Legge le missioni attive (proiezione gameplay) e quelle narrative, e costruisce
# righe leggibili con spunta, testo e progresso. Nessuno stato: si ricostruisce
# da MissionManager a ogni aggiornamento.

const HEADING := "OBIETTIVI"


# Crea il pannello. Il contenitore delle righe e' salvato nel meta "rows".
static func create_panel(vp: Vector2, alpha: float = 0.5) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new()
	st.bg_color = Color(GameStyle.NERO, clampf(alpha + 0.25, 0.0, 0.94))
	st.border_color = Color(GameStyle.OCRA, 0.7)
	st.set_border_width_all(1)
	st.border_width_left = maxi(2, int(UIStyle.px(3.0, vp)))
	st.set_corner_radius_all(GameStyle.RADIUS)
	st.set_content_margin_all(UIStyle.px(16.0, vp))
	st.shadow_color = Color(GameStyle.NERO, 0.22)
	st.shadow_size = maxi(2, int(UIStyle.px(2.0, vp)))
	st.shadow_offset = Vector2(0.0, 2.0)
	panel.add_theme_stylebox_override("panel", st)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UIStyle.fs(7) as int)
	panel.add_child(box)
	var head := UIStyle.make_heading(HEADING, 20, Color(GameStyle.OCRA, 0.9))
	box.add_child(head)
	box.add_child(UIStyle.rule(200.0, 2.0, 0.55))
	var rows := VBoxContainer.new()
	rows.name = "ObjectiveRows"
	rows.add_theme_constant_override("separation", UIStyle.fs(6) as int)
	box.add_child(rows)
	panel.set_meta("rows", rows)
	panel.set_meta("box", box)
	return panel


# Ricostruisce le righe. Restituisce true se c'e' almeno un obiettivo visibile.
static func refresh_panel(panel: PanelContainer) -> bool:
	if not is_instance_valid(panel) or not panel.has_meta("rows"):
		return false
	var rows := panel.get_meta("rows") as VBoxContainer
	if rows == null:
		return false
	for child in rows.get_children():
		child.queue_free()

	var any := false
	for mission: Mission in MissionManager.missions:
		if mission.state != Mission.State.ACTIVE:
			continue
		any = true
		var title := UIStyle.make_label(mission.title, 20, GameStyle.OCRA, &"chronicle")
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(title)
		for objective: Mission.Objective in mission.objectives:
			any = true
			rows.add_child(_objective_row(objective))

	# Missioni narrative in corso (la missione 0 e' gia' la legacy qui sopra).
	var story_missions: StoryMissionManager = StoryManager.mission_manager
	if story_missions != null:
		for id: String in story_missions.active_missions:
			if id == StoryManager.STORY_MISSION_ZERO:
				continue
			any = true
			var data: Dictionary = story_missions.missions.get(id, {}) as Dictionary
			var label := UIStyle.make_label("★ " + TranslationServer.translate(str(data.get("title", id))), 19, GameStyle.BIANCO, &"chronicle")
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rows.add_child(label)
			# Le missioni narrative devono mostrare obiettivi e progresso come quelle
			# gameplay: senza queste righe sembra che la missione non sia partita.
			var progress_map: Dictionary = story_missions.get("objective_progress") as Dictionary
			var mission_progress: Dictionary = progress_map.get(id, {}) as Dictionary
			for objective: Variant in data.get("objectives", []):
				if not (objective is Dictionary):
					continue
				var obj: Dictionary = objective as Dictionary
				var oid: String = str(obj.get("id", ""))
				any = true
				rows.add_child(_story_objective_row(obj, int(mission_progress.get(oid, 0))))
	return any


# Riga obiettivo per le missioni narrative (i dati arrivano dai JSON, non da Mission).
static func _story_objective_row(objective: Dictionary, progress: int) -> Control:
	var target: int = maxi(1, int(objective.get("target", 1)))
	var done := progress >= target
	var text: String = TranslationServer.translate(str(objective.get("description", str(objective.get("id", "")))))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var mark := UIStyle.make_label("[x]" if done else "[ ]", 18, GameStyle.GREEN if done else Color(GameStyle.BONE, 0.6), &"mono_bold")
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(mark)
	var label := UIStyle.make_label(text, 18, GameStyle.BIANCO if done else Color(GameStyle.BONE, 0.88))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var count := UIStyle.make_label("%d/%d" % [mini(progress, target), target], 17, GameStyle.OCRA if done else Color(GameStyle.BONE, 0.6), &"mono")
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(count)
	return row


static func _objective_row(objective: Mission.Objective) -> Control:
	var done := objective.is_done()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var mark := UIStyle.make_label("[x]" if done else "[ ]", 18, GameStyle.GREEN if done else Color(GameStyle.BONE, 0.6), &"mono_bold")
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(mark)
	var text := UIStyle.make_label(objective.text, 18, GameStyle.BIANCO if done else Color(GameStyle.BONE, 0.88))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var count := UIStyle.make_label("%d/%d" % [objective.progress, objective.target], 17, GameStyle.OCRA if done else Color(GameStyle.BONE, 0.6), &"mono")
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(count)
	return row
