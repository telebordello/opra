extends Node

# Inventario del giocatore.
# - Gli oggetti sono definiti qui in ITEMS: non servono file .tres.
# - Le chiavi sono String (non StringName) perche' il salvataggio passa da JSON.
# - ITEMS elenca gli oggetti; niente rotelline: si usano pugni/pistola (Q).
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
	"birra": {
		"name": "BIRRA",
		"desc": "Una lattina. Rinvilisce, ma rende il tiro meno preciso.",
		"icon": "🍺", "type": "consumabile"
	},
	"sigaretta": {
		"name": "SIGARETTA",
		"desc": "La tieni sempre in tasca, anche quando non serve.",
		"icon": "🚬", "type": "consumabile"
	},
	"ferro_vecchio": {
		"name": "FERRO VECCHIO",
		"desc": "Rottame. Si vende dal mercante della mappa test.",
		"icon": "🔩", "type": "materiale", "sell_price": 2.0
	},
	"coppola_biscottino": {
		"name": "COPPOLA DI BISCOTTINO",
		"desc": "La coppola che Biscottino ha lasciato cadere. Leggera come se non esistesse.",
		"icon": "🧢", "type": "narrativo"
	}
}

# Armi sempre disponibili: mani nude e pistola.
const DEFAULT_ITEMS := {
	"mani_nude": 1, "diocaner": 1,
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
	var incoming_value: Variant = data.get("items", null)
	if not (incoming_value is Dictionary):
		# Salvataggio vecchio senza inventario: si riparte dai default.
		reset_to_defaults()
		return
	var incoming: Dictionary = incoming_value
	var restored := {}
	for id: Variant in incoming.keys():
		var key := str(id)
		if not ITEMS.has(key):
			continue
		var n := maxi(0, int(incoming[id]))
		if n > 0:
			restored[key] = n
	# Le armi base non mancano mai, anche in un salvataggio senza di esse.
	for weapon_id: String in ["mani_nude", "diocaner"]:
		restored[weapon_id] = maxi(1, int(restored.get(weapon_id, 0)))
	# Ripristino esatto: un oggetto consumato NON deve risorgere dal default.
	items = restored
	changed.emit()
