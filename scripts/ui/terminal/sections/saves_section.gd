class_name TerminalSavesSection
extends TerminalSection

## Sezione SALVATAGGI (Fase 7): 10 slot dal SaveSystem, riepilogo con nome,
## data, tempo e summary. Slot vacante = partita nuova; slot chinu = conferma
## (carica / sovrascrivi / cancella con seconda conferma).
##
## Porta la logica di save_slots_panel.gd del sorgente nella pelle terminale,
## senza il vecchio pannello inclinato.

var last_slots: Array[Dictionary] = []
var confirm_slot := -1
var delete_pending := false


func id() -> String:
	return "salvataggi"


func build() -> void:
	host.clear_output()
	if confirm_slot >= 0:
		_build_slot_actions()
		return
	host.set_header(["ARCHIVIU DÎ PARTITI", "10 slot · carica o cumincia"])
	host.set_side_panel("SALVATAGGI", [
		"Slot vacanti: cumincia una partita nova.",
		"Slot chini: carica, sovrascrivi o cancella.",
		"ESC · arretu ô menu.",
	])
	last_slots = SaveSystem.list_slots()
	var items: Array[TerminalMenuItem] = []
	var used := 0
	for entry: Dictionary in last_slots:
		var slot := int(entry.get("slot", 0))
		var exists := bool(entry.get("exists", false))
		if exists:
			used += 1
		var label := ""
		var description := ""
		if exists:
			var slot_name := str(entry.get("slot_name", ""))
			if slot_name.is_empty():
				slot_name = "Partita %d" % (slot + 1)
			label = "%02d  %s · %s · %s" % [
				slot + 1, slot_name,
				TerminalStyle.format_date(int(entry.get("saved_at", 0))),
				TerminalStyle.format_playtime(float(entry.get("playtime_sec", 0.0))),
			]
			description = "Premi pi vidiri li azioni di stu slot."
		else:
			label = "%02d  VACANTI" % (slot + 1)
			description = "Slot vacanti: cumincia una partita nova."
		if slot == SaveSystem.active_slot:
			label += "  ·  IN USU"
		var item := TerminalMenuItem.make("slot_%02d" % slot, label, description, _on_slot.bind(slot))
		item.numbered = false
		items.append(item)
	items.append(plain(TerminalMenuItem.make("arretu", ">arretu", "Turna ô menu principali.", back)))
	host.print_line("slot occupati: %d / %d" % [used, SaveSystem.MAX_SLOTS], &"dim")
	host.set_menu(items)


func slot_count() -> int:
	return last_slots.size()


func slot_item_id(index: int) -> String:
	return "slot_%02d" % index


# --- Slot selezionato -------------------------------------------------------------

func _on_slot(slot: int) -> void:
	var exists := false
	if slot >= 0 and slot < last_slots.size():
		exists = bool(last_slots[slot].get("exists", false))
	if exists:
		confirm_slot = slot
		delete_pending = false
		build()
	else:
		new_game_in_slot(slot)


## Slot vacante (o sovrascrittura confermata): nuova partita.
## active_slot a -1 prima di start_new_game: l'autosave della storia non
## deve scrivere sopra il vecchio slot attivo.
func new_game_in_slot(slot: int) -> bool:
	SaveSystem.active_slot = -1
	StoryManager.start_new_game()
	# Partita nuova = stato nuovo: la storia si resetta in start_new_game;
	# contatori della run ripartono da PlayerStats.start_run(). Niente
	# GameState.reset(): nel progetto target non esiste (inventario e stato
	# giocatore si resettano in main.gd all'avvio della scena di gioco).
	PlayerStats.start_run()
	var slot_name := "Partita %d" % (slot + 1)
	if not SaveSystem.save_slot(slot, slot_name):
		host.print_line("errore: salvataggio fallitu", &"err")
		return false
	host.print_line("partita nova in slot %02d: %s" % [slot + 1, slot_name], &"ok")
	host.enter_game("new", slot)
	return true


func _build_slot_actions() -> void:
	if confirm_slot < 0 or confirm_slot >= last_slots.size():
		confirm_slot = -1
		build()
		return
	var entry: Dictionary = last_slots[confirm_slot]
	var slot_name := str(entry.get("slot_name", ""))
	if slot_name.is_empty():
		slot_name = "Partita %d" % (confirm_slot + 1)
	host.set_header([
		"SLOT %02d · %s" % [confirm_slot + 1, slot_name],
		"data: %s · tempu: %s" % [
			TerminalStyle.format_date(int(entry.get("saved_at", 0))),
			TerminalStyle.format_playtime(float(entry.get("playtime_sec", 0.0))),
		],
	])
	host.set_side_panel("SLOT %02d" % (confirm_slot + 1), [
		"data: %s" % TerminalStyle.format_date(int(entry.get("saved_at", 0))),
		"CANCELLA: lu slot sparirà pi sempri.",
	])
	var items: Array[TerminalMenuItem] = []
	if delete_pending:
		items.append(TerminalMenuItem.make("cancella_conferma", ">cunfermi a cancellari",
			"Lu salvataggio sparirà pi sempri.", _delete_slot))
		items.append(TerminalMenuItem.make("cancella_lassa", ">lassalu",
			"Nun cancellari nenti.", _cancel_actions))
	else:
		items.append(TerminalMenuItem.make("carica", ">carica",
			"Carica sta partita e trasi ô jocu.", _load_slot))
		if host.in_game:
			items.append(TerminalMenuItem.make("sovrascrivi", ">sovrascrivi",
				"Sarba la partita attuali ncoppa a stu slot.", _overwrite_slot))
		else:
			items.append(TerminalMenuItem.make("sovrascrivi", ">sovrascrivi",
				"Cancella e cumincia una partita nova ncoppa a stu slot.", _overwrite_slot))
		items.append(TerminalMenuItem.make("cancella", ">cancella",
			"Cancella lu salvataggio (cu conferma).", _ask_delete))
		items.append(TerminalMenuItem.make("arretu", ">arretu",
			"Turna â lista dî slot.", _cancel_actions))
	host.set_menu(items)


func _load_slot() -> void:
	if SaveSystem.load_slot(confirm_slot):
		host.enter_game("load", confirm_slot)
	else:
		host.print_line("errore: nun se pò caricari stu slot", &"err")


func _overwrite_slot() -> void:
	var slot := confirm_slot
	if host.in_game:
		var entry: Dictionary = last_slots[slot] if slot < last_slots.size() else {}
		var slot_name := str(entry.get("slot_name", ""))
		if SaveSystem.save_slot(slot, slot_name):
			host.print_line("sarbatu ncoppa ô slot %02d" % (slot + 1), &"ok")
			confirm_slot = -1
			build()
		else:
			host.print_line("errore: salvataggio fallitu", &"err")
		return
	confirm_slot = -1
	new_game_in_slot(slot)


func _ask_delete() -> void:
	delete_pending = true
	build()


func _delete_slot() -> void:
	if SaveSystem.delete_slot(confirm_slot):
		host.print_line("slot %02d cancellatu" % (confirm_slot + 1), &"ok")
	else:
		host.print_line("errore: slot nun cancellabile", &"err")
	delete_pending = false
	confirm_slot = -1
	build()


func _cancel_actions() -> void:
	delete_pending = false
	confirm_slot = -1
	build()


func back() -> void:
	if confirm_slot >= 0:
		_cancel_actions()
		return
	super.back()
