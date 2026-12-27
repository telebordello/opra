class_name TerminalMissionsSection
extends TerminalSection

## Sezione MISSIONI (Fase 7): catalogo della storia da debug_catalog().
## In gioco (o con uno slot caricato) si avvia con launch_debug(id); dal menu
## senza salvataggio si legge solo catalogo e descrizione.


func id() -> String:
	return "missioni"


func build() -> void:
	host.clear_output()
	host.set_header(["MISSIONI", "catalogo dâ storia"])
	host.set_side_panel("MISSIONI", [
		"- bloccata · > disponibili · * attiva · V completa",
		"In giocu si avvia cu launch_debug.",
		"ESC · arretu.",
	])
	var can_launch := can_launch_here()
	if not can_launch:
		host.print_line("pi avviari una missioni carica un salvataggio.", &"dim")
	var items: Array[TerminalMenuItem] = []
	for chapter: Dictionary in StoryManager.debug_catalog():
		items.append(TerminalMenuItem.make(
			"hdr_" + str(chapter.get("id", "")),
			"[ %s ]" % str(chapter.get("title", ""))).as_header())
		var missions_value: Variant = chapter.get("missions", [])
		if not (missions_value is Array):
			continue
		for entry: Dictionary in missions_value:
			var mission_id := str(entry.get("id", ""))
			var state := str(entry.get("state", "locked"))
			var mark := str({"locked": "-", "available": ">", "active": "*", "completed": "V"}.get(state, "-"))
			var item := TerminalMenuItem.make(
				"mission_" + mission_id,
				"%s %s [%s]" % [mark, str(entry.get("title", mission_id)), state.to_upper()],
				"Missioni %s · statu %s" % [mission_id, state],
				_on_launch.bind(mission_id))
			item.numbered = false
			items.append(item)
	items.append(plain(TerminalMenuItem.make("arretu", ">arretu", "Turna ô menu.", back)))
	host.set_menu(items)


## In gioco si può sempre; dal menu solo se c'è uno slot caricato.
func can_launch_here() -> bool:
	return bool(host.in_game) or SaveSystem.active_slot >= 0


func _on_launch(mission_id: String) -> void:
	if not can_launch_here():
		host.print_line("errore: carica un salvataggio prima di avviari", &"err")
		return
	if StoryManager.launch_debug(mission_id):
		host.print_line("missioni avviata: " + mission_id, &"ok")
	else:
		host.print_line("errore: missioni nun avviabile: " + mission_id, &"err")
