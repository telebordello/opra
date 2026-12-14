extends Node

# Inventario del giocatore.
# - Gli oggetti sono definiti qui in ITEMS: non servono file .tres.
# - Le chiavi sono String (non StringName) perche' il salvataggio passa da JSON.
# - Le armi possedute determinano quali voci appaiono nella rotellina delle armi.
# - I dati viaggiano dentro Player.capture_save_state() / restore_save_state().

signal changed
signal item_added(id: String, amount: int)
signal item_removed(id: String, amount: int)

const ITEMS := {
	"mani_nude": {
		"name": "MANI NUDE",
		"desc": "Niente di piu' affidabile dei tuoi pugni. Non consumano munizioni.",
		"icon": "✊", "type": "weapon", "weapon": "mani_nude"
	},
	"diocaner": {
		"name": "DIOCANER",
		"desc": "La tua pistola. Precisa, rumorosa, sempre a portata di mano.",
		"icon": "🔫", "type": "weapon", "weapon": "diocaner"
	},
	"fucile": {
		"name": "FUCILE A CANNA LISCIAL",
		"desc": "Sei colpi a pallettoni. Sparge il danno a corta distanza, ma ricarica lento.",
		"icon": "💥", "type": "weapon", "weapon": "fucile"
	},
	"birra": {
		"name": "BIRRA",
		"desc": "Una lattina. Rinvilisce, ma rende il tiro meno preciso.",
		"icon": "🍺", "type": "consumabile"
	},
	"sigaretta": {
		"name": "SIGARETTA",
		"desc": "La tieni sempre in tasca, anche quando non serve.",
		"icon": "🚬", "type": "consumabile"
	}
}

# Ordine delle armi nella rotellina (le mani nude sono sempre la prima voce).
const WEAPON_ORDER := [
	"mani_nude", "diocaner", "fucile"
]

const DEFAULT_ITEMS := {
	"mani_nude": 1, "diocaner": 1, "fucile": 1,
	"birra": 2, "sigaretta": 3
}

var items: Dictionary = {}


func _ready() -> void:
	reset_to_defaults()


func reset_to_defaults() -> void:
	items = DEFAULT_ITEMS.duplicate(true)
	changed.emit()


func has(id: String) -> bool:
	return int(items.get(id, 0)) > 0


func count(id: String) -> int:
	return int(items.get(id, 0))


func info(id: String) -> Dictionary:
	var value: Variant = ITEMS.get(id, {})
	return value.duplicate(true) if value is Dictionary else {}


func add(id: String, amount: int = 1) -> void:
	if amount <= 0 or not ITEMS.has(id):
		return
	items[id] = count(id) + amount
	item_added.emit(id, amount)
	changed.emit()


func remove(id: String, amount: int = 1) -> bool:
	if not has(id) or amount <= 0:
		return false
	var left := count(id) - amount
	if left > 0:
		items[id] = left
	else:
		items.erase(id)
	item_removed.emit(id, amount)
	changed.emit()
	return true


# Armi possedute, nell'ordine della rotellina. Le mani nude non si possono perdere.
func weapon_ids() -> Array[String]:
	var out: Array[String] = []
	for id in WEAPON_ORDER:
		if id == "mani_nude" or has(id):
			out.append(id)
	return out


# Voci da mostrare nella pagina INVENTARIO del telefono.
func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in ITEMS.keys():
		var n := count(id)
		if n <= 0:
			continue
		var data := info(id)
		data["id"] = id
		data["count"] = n
		out.append(data)
	return out


func serialize() -> Dictionary:
	var saved := {}
	for id in items.keys():
		saved[str(id)] = int(items[id])
	return {"items": saved}


func deserialize(data: Dictionary) -> void:
	var incoming: Variant = data.get("items", {})
	reset_to_defaults()
	if not (incoming is Dictionary):
		return
	# Un salvataggio vecchio può non contenere oggetti: in quel caso restano i default.
	var merged := DEFAULT_ITEMS.duplicate(true)
	for id in incoming.keys():
		var key := str(id)
		if ITEMS.has(key):
			merged[key] = maxi(0, int(incoming[id]))
	items = merged
	changed.emit()
