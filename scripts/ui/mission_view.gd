class_name MissionView
extends RefCounted

# Pannello obiettivi condiviso da HUD e menu di pausa.
# Legge le missioni narrative attive dal catalogo dei capitoli e costruisce
# righe leggibili con spunta, testo e progresso. Nessuno stato: si ricostruisce
# da StoryManager.mission_manager a ogni aggiornamento.

const HEADING := "OBIETTIVI"


# Crea il pannello. Il contenitore delle righe e' salvato nel meta "rows".
static func create_panel(vp: Vector2, alpha: float = 0.5) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UIStyle.glass(clampf(alpha + 0.30, 0.6, 0.94), UIStyle.px(18.0, vp)))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UIStyle.fs(7) as int)
	panel.add_child(box)
	# Occhiello stile board: "OBIETTIVO" piccolo e spaziato, in spettro tenue.
	var head := UIStyle.eyebrow(TranslationServer.translate("HUD_OBJECTIVE"), NoirTokens.SPETTRO)
	box.add_child(head)
	box.add_child(UIStyle.rule(180.0, 1.0, 0.4))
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
# Missioni narrative in corso: obiettivi e progresso arrivano dai JSON dei capitoli.
	var story_missions: StoryMissionManager = StoryManager.mission_manager
	if story_missions != null:
		for id: String in story_missions.active_missions:
			var data: Dictionary = story_missions.missions.get(id, {}) as Dictionary
			var label := UIStyle.make_label(TranslationServer.translate(str(data.get("title", id))), 19, NoirTokens.TEXT, &"head")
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
	var mark := UIStyle.make_label("✓" if done else "–", 19, NoirTokens.SPETTRO if done else NoirTokens.TEXT_FAINT, &"head")
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(mark)
	var label := UIStyle.make_label(text, 18, NoirTokens.TEXT_DIM if done else NoirTokens.TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var count := UIStyle.make_label("%d/%d" % [mini(progress, target), target], 17, NoirTokens.SPETTRO if done else NoirTokens.TEXT_FAINT, &"mono")
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(count)
	return row
