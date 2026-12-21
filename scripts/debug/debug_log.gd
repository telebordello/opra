class_name DebugLog
extends RefCounted

# Log eventi overhaul (Fase 8) + toggle runtime separati (F9).
# Estatico e leggero: cap 40 voci, letto da DebugOverlay. Nessun effetto
# sul gameplay se non i tre toggle, consultati dai sistemi interessati.

static var vfx_enabled := true
static var ambience_enabled := true
static var npc_reactions_enabled := true

static var entries: Array[Dictionary] = []

const MAX_ENTRIES := 40


static func push(category: StringName, message: String) -> void:
	entries.append({"msec": Time.get_ticks_msec(), "cat": String(category), "msg": message})
	while entries.size() > MAX_ENTRIES:
		entries.pop_front()


static func recent(max_count: int = 6) -> Array[String]:
	var out: Array[String] = []
	var start := maxi(0, entries.size() - max_count)
	for i in range(start, entries.size()):
		var e: Dictionary = entries[i]
		out.append("[%s] %s" % [str(e.get("cat", "?")), str(e.get("msg", ""))])
	return out


static func set_vfx_enabled(value: bool) -> void:
	vfx_enabled = value
	push(&"debug", "VFX " + ("ON" if value else "OFF"))


static func set_ambience_enabled(value: bool) -> void:
	ambience_enabled = value
	push(&"debug", "Ambience " + ("ON" if value else "OFF"))


static func set_npc_reactions_enabled(value: bool) -> void:
	npc_reactions_enabled = value
	push(&"debug", "NPC reactions " + ("ON" if value else "OFF"))
