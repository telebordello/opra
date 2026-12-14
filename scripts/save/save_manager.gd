class_name StorySaveManager
extends Node

const MAX_SLOTS: int = 10

func _save_dir() -> String:
	# user:// e' sempre scrivibile (anche su Android e in Program Files)
	return ProjectSettings.globalize_path("user://saves")

func _file_path(file_name: String) -> String:
	return _save_dir().path_join(file_name)

func _ensure_save_dir() -> bool:
	var error: Error = DirAccess.make_dir_recursive_absolute(_save_dir())
	return error == OK or error == ERR_ALREADY_EXISTS



func save_progress(data: Dictionary) -> bool:
	if not _ensure_save_dir():
		return false
	var file: FileAccess = FileAccess.open(_file_path("story_progress.tmp"), FileAccess.WRITE)
	if file == null:
		push_error("StorySaveManager: impossibile creare il file temporaneo del salvataggio.")
		return false

	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		push_error("StorySaveManager: errore durante la scrittura del salvataggio temporaneo.")
		return false

	var temp_absolute: String = _file_path("story_progress.tmp")
	var save_absolute: String = _file_path("story_progress.json")
	var backup_absolute: String = _file_path("story_progress.bak")
	var has_previous_save: bool = FileAccess.file_exists(_file_path("story_progress.json"))

	# Protegge il salvataggio precedente. Se il secondo rename fallisce,
	# il file originale viene rimesso al suo posto.
	if has_previous_save:
		if FileAccess.file_exists(_file_path("story_progress.bak")):
			DirAccess.remove_absolute(backup_absolute)
		var backup_error: Error = DirAccess.rename_absolute(save_absolute, backup_absolute)
		if backup_error != OK:
			push_error("StorySaveManager: impossibile proteggere il salvataggio precedente.")
			return false

	var rename_error: Error = DirAccess.rename_absolute(temp_absolute, save_absolute)
	if rename_error != OK:
		if has_previous_save:
			DirAccess.rename_absolute(backup_absolute, save_absolute)
		push_error("StorySaveManager: impossibile finalizzare il salvataggio.")
		return false

	if FileAccess.file_exists(_file_path("story_progress.bak")):
		DirAccess.remove_absolute(backup_absolute)
	return true


func load_progress() -> Dictionary:
	var primary_data: Dictionary = _read_dictionary(_file_path("story_progress.json"))
	if not primary_data.is_empty():
		return primary_data

	# Recupera la copia precedente se il salvataggio principale manca o e' corrotto.
	var backup_data: Dictionary = _read_dictionary(_file_path("story_progress.bak"))
	if not backup_data.is_empty():
		push_warning("StorySaveManager: recuperato il salvataggio dalla copia di sicurezza.")
		return backup_data
	return {}


func _read_dictionary(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("StorySaveManager: impossibile aprire " + path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return parsed
	push_warning("StorySaveManager: JSON non valido in " + path)
	return {}


func delete_progress() -> void:
	for path: String in [_file_path("story_progress.json"), _file_path("story_progress.tmp"), _file_path("story_progress.bak")]:
		if not FileAccess.file_exists(path):
			continue
		var absolute_path: String = path
		var error: Error = DirAccess.remove_absolute(absolute_path)
		if error != OK:
			push_warning("StorySaveManager: impossibile eliminare %s." % path)


func has_any_progress_file() -> bool:
	return FileAccess.file_exists(_file_path("story_progress.json")) or FileAccess.file_exists(_file_path("story_progress.tmp")) or FileAccess.file_exists(_file_path("story_progress.bak"))


# Salvataggi multipli: ogni slot e' un file JSON indipendente.


func _slot_path(slot_id: int) -> String:
	return _save_dir().path_join("slot_%02d.json" % slot_id)


func get_active_slot() -> int:
	var config := ConfigFile.new()
	if config.load(_file_path("active_save.cfg")) != OK:
		return -1
	var slot: int = int(config.get_value("save", "active_slot", -1))
	return slot if slot >= 0 and slot < MAX_SLOTS else -1


func slot_exists(slot_id: int) -> bool:
	if slot_id < 0 or slot_id >= MAX_SLOTS:
		return false
	var backup_path := _save_dir().path_join("slot_%02d.bak" % slot_id)
	return FileAccess.file_exists(_slot_path(slot_id)) or FileAccess.file_exists(backup_path)


func clear_active_slot() -> void:
	if FileAccess.file_exists(_file_path("active_save.cfg")):
		DirAccess.remove_absolute(_file_path("active_save.cfg"))


func set_active_slot(slot_id: int) -> bool:
	if slot_id < 0 or slot_id >= MAX_SLOTS:
		return false
	var config := ConfigFile.new()
	config.set_value("save", "active_slot", slot_id)
	return config.save(_file_path("active_save.cfg")) == OK


func get_latest_slot_id(exclude_slot: int = -1) -> int:
	var latest_id: int = -1
	var latest_updated: String = ""
	for entry: Dictionary in list_slots():
		var slot_id: int = int(entry.get("id", -1))
		if slot_id < 0 or slot_id == exclude_slot:
			continue
		var updated: String = str(entry.get("updated", ""))
		if latest_id < 0 or updated >= latest_updated:
			latest_id = slot_id
			latest_updated = updated
	return latest_id


func list_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for slot_id in range(MAX_SLOTS):
		var path: String = _slot_path(slot_id)
		var data: Dictionary = _read_dictionary(path)
		if data.is_empty():
			data = _read_dictionary(_save_dir().path_join("slot_%02d.bak" % slot_id))
		if data.is_empty():
			continue
		result.append({
			"id": slot_id,
			"name": str(data.get("slot_name", "Salvataggio %d" % (slot_id + 1))),
			"updated": str(data.get("saved_at", "")),
			"version": int(data.get("version", 1))
		})
	return result


func _write_slot_atomic(slot_id: int, payload: Dictionary) -> bool:
	var final_path := _slot_path(slot_id)
	var temp_path := _save_dir().path_join("slot_%02d.tmp" % slot_id)
	var backup_path := _save_dir().path_join("slot_%02d.bak" % slot_id)
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("StorySaveManager: impossibile aprire il file temporaneo dello slot %d." % slot_id)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp_path)
		push_error("StorySaveManager: scrittura incompleta dello slot %d." % slot_id)
		return false

	var had_previous := FileAccess.file_exists(final_path)
	if had_previous:
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(backup_path)
		var backup_error := DirAccess.rename_absolute(final_path, backup_path)
		if backup_error != OK:
			DirAccess.remove_absolute(temp_path)
			push_error("StorySaveManager: impossibile creare il backup dello slot %d." % slot_id)
			return false
	var rename_error := DirAccess.rename_absolute(temp_path, final_path)
	if rename_error != OK:
		if had_previous:
			DirAccess.rename_absolute(backup_path, final_path)
			push_error("StorySaveManager: salvataggio non finalizzato; ripristinato il backup.")
		return false
	# Il backup della versione precedente resta sul disco: se il nuovo file
	# dovesse corrompersi, load_slot()/list_slots() possono ancora recuperarlo.
	return true


func create_slot(slot_id: int, slot_name: String, data: Dictionary) -> bool:
	if slot_id < 0 or slot_id >= MAX_SLOTS or not _ensure_save_dir():
		return false
	var payload: Dictionary = data.duplicate(true)
	payload["slot_name"] = slot_name.strip_edges() if not slot_name.strip_edges().is_empty() else "Salvataggio %d" % (slot_id + 1)
	payload["saved_at"] = Time.get_datetime_string_from_system()
	if not _write_slot_atomic(slot_id, payload):
		return false
	if not set_active_slot(slot_id):
		push_error("StorySaveManager: slot creato ma impossibile impostarlo come attivo.")
		return false
	# Il salvataggio globale legacy ha ormai una copia nello slot: eliminarlo
	# evita che riappaia come partita fantasma quando lo slot attivo viene cancellato.
	delete_progress()
	return true


func save_slot(slot_id: int, data: Dictionary) -> bool:
	if slot_id < 0 or slot_id >= MAX_SLOTS:
		return false
	var final_path := _slot_path(slot_id)
	var backup_path := _save_dir().path_join("slot_%02d.bak" % slot_id)
	var existing: Dictionary = _read_dictionary(final_path)
	if existing.is_empty():
		existing = _read_dictionary(backup_path)
		if existing.is_empty():
			return false
		if FileAccess.file_exists(final_path):
			DirAccess.remove_absolute(final_path)
		if FileAccess.file_exists(backup_path) and DirAccess.rename_absolute(backup_path, final_path) != OK:
			return false
	var payload: Dictionary = data.duplicate(true)
	payload["slot_name"] = str(existing.get("slot_name", "Salvataggio %d" % (slot_id + 1)))
	payload["saved_at"] = Time.get_datetime_string_from_system()
	if not _ensure_save_dir() or not _write_slot_atomic(slot_id, payload):
		return false
	return set_active_slot(slot_id)


func load_slot(slot_id: int) -> Dictionary:
	if slot_id < 0 or slot_id >= MAX_SLOTS:
		return {}
	var path := _slot_path(slot_id)
	var data: Dictionary = _read_dictionary(path)
	if data.is_empty():
		var backup_path := _save_dir().path_join("slot_%02d.bak" % slot_id)
		data = _read_dictionary(backup_path)
		if not data.is_empty():
			push_warning("StorySaveManager: recuperato lo slot %d dal backup." % slot_id)
	# Nota: la lettura NON cambia lo slot attivo. Chi carica una partita decide
	# esplicitamente quale slot rendere attivo (StoryManager.load_from_slot).
	# Prima qui c'era un set_active_slot() nascosto: persino _stored_game_state()
	# cambiava partita solo per aver letto un salvataggio.
	return data


func delete_slot(slot_id: int) -> bool:
	if slot_id < 0 or slot_id >= MAX_SLOTS:
		return false
	var paths := [_slot_path(slot_id), _save_dir().path_join("slot_%02d.tmp" % slot_id), _save_dir().path_join("slot_%02d.bak" % slot_id)]
	var success := true
	for path: String in paths:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			success = false
	if success and get_active_slot() == slot_id:
		var config := ConfigFile.new()
		config.set_value("save", "active_slot", -1)
		config.save(_file_path("active_save.cfg"))
	return success


func delete_all_slots() -> bool:
	var success: bool = true
	for slot_id in range(MAX_SLOTS):
		if not delete_slot(slot_id):
			success = false
	if FileAccess.file_exists(_file_path("active_save.cfg")):
		var error: Error = DirAccess.remove_absolute(_file_path("active_save.cfg"))
		if error != OK:
			success = false
	return success
