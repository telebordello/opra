extends Node

## Adapter per il menu terminale (da "opra test").
## Il terminale si aspetta l'API SaveSystem del sorgente
## (active_slot / list_slots / save_slot / load_slot / delete_slot);
## qui delega al sistema salvataggi vero del progetto:
## StoryManager.save_manager (StorySaveManager, scripts/save/save_manager.gd),
## cosi' gli slot scritti dal terminale sono gli stessi letti dal gioco.

signal save_written(slot: int)
signal save_loaded(slot: int)
signal save_deleted(slot: int)

const MAX_SLOTS := 10


func _story() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("StoryManager")


func _manager() -> Node:
	var story := _story()
	return story.get("save_manager") as Node if story != null else null


var active_slot: int:
	get:
		var mgr := _manager()
		return int(mgr.call("get_active_slot")) if mgr != null else -1
	set(value):
		var mgr := _manager()
		if mgr == null:
			return
		if value < 0:
			mgr.call("clear_active_slot")
		else:
			mgr.call("set_active_slot", value)


func list_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mgr := _manager()
	for slot in range(MAX_SLOTS):
		var entry: Dictionary = {
			"slot": slot,
			"exists": false,
			"slot_name": "",
			"saved_at": 0,
			"playtime_sec": 0.0,
			"summary": "",
		}
		if mgr != null and bool(mgr.call("slot_exists", slot)):
			var data: Dictionary = mgr.call("load_slot", slot)
			if not data.is_empty():
				entry["exists"] = true
				entry["slot_name"] = str(data.get("slot_name", ""))
				var saved_at := str(data.get("saved_at", ""))
				entry["saved_at"] = int(Time.get_unix_time_from_datetime_string(saved_at)) if not saved_at.is_empty() else 0
				entry["playtime_sec"] = float(data.get("playtime_sec", 0.0))
				entry["summary"] = saved_at
		out.append(entry)
	return out


func save_slot(slot: int, slot_name: String = "") -> bool:
	var story := _story()
	var mgr := _manager()
	if story == null or mgr == null or slot < 0 or slot >= MAX_SLOTS:
		return false
	var ok := false
	if bool(mgr.call("slot_exists", slot)):
		ok = bool(story.call("save_to_slot", slot))
	else:
		var name := slot_name.strip_edges()
		if name.is_empty():
			name = "Partita %d" % (slot + 1)
		var data: Dictionary = story.call("_build_save_data")
		ok = bool(mgr.call("create_slot", slot, name, data))
	if ok:
		save_written.emit(slot)
	return ok


func load_slot(slot: int) -> bool:
	var story := _story()
	if story == null or slot < 0 or slot >= MAX_SLOTS:
		return false
	var ok := bool(story.call("load_from_slot", slot))
	if ok:
		save_loaded.emit(slot)
	return ok


func delete_slot(slot: int) -> bool:
	var story := _story()
	if story == null or slot < 0 or slot >= MAX_SLOTS:
		return false
	var ok := bool(story.call("delete_save_slot", slot))
	if ok:
		save_deleted.emit(slot)
	return ok


func has_valid_save() -> bool:
	for entry: Dictionary in list_slots():
		if bool(entry.get("exists", false)):
			return true
	return false


func latest_slot() -> int:
	var best := -1
	var best_at := -1
	for entry: Dictionary in list_slots():
		var at := int(entry.get("saved_at", 0))
		if bool(entry.get("exists", false)) and at >= best_at:
			best_at = at
			best = int(entry.get("slot", -1))
	return best
