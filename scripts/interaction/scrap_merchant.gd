class_name ScrapMerchant
extends Node3D

# Mercante di ferro vecchio della mappa test: usa il sistema di mercato vero
# (inventario + soldi del giocatore). Interazione con F vicino al bancone:
# dialogo a scelte (present/set_choices di DialogueBox) Vendita 1 / tutto.

const INTERACT_RANGE := 3.2

var _player: Player
var _busy_dialog := false
var _price := 2.0   # prezzo unitario: fonte unica = dato oggetto in Inventory


func _ready() -> void:
	_price = float(Inventory.info("ferro_vecchio").get("sell_price", 2.0))
	_build_stall()


func _build_stall() -> void:
	var wood := Color(0.42, 0.28, 0.16)
	var dark := Color(0.25, 0.18, 0.12)
	# Bancone, montanti e tettoia del banco.
	PlayerSkins.part(self, PlayerSkins.box(Vector3(2.2, 0.95, 0.8)), wood, Vector3(0.0, 0.48, 0.35))
	for x in [-1.0, 1.0]:
		PlayerSkins.part(self, PlayerSkins.cylinder(0.05, 0.05, 2.3), dark, Vector3(x, 1.15, 0.35))
	var canopy := PlayerSkins.part(self, PlayerSkins.box(Vector3(2.6, 0.08, 1.5)), Color(0.55, 0.30, 0.16), Vector3(0.0, 2.32, 0.2))
	canopy.rotation_degrees.x = -14.0
	# Il mercante dietro il bancone (guardia verso Sud, +Z verso il giocatore).
	var coat := Color(0.30, 0.32, 0.18)
	var skin := Color(0.80, 0.62, 0.52)
	PlayerSkins.part(self, PlayerSkins.box(Vector3(0.42, 1.05, 0.22)), coat, Vector3(0.0, 1.05, -0.35))
	PlayerSkins.part(self, PlayerSkins.ball(0.16), skin, Vector3(0.0, 1.78, -0.35))
	PlayerSkins.part(self, PlayerSkins.box(Vector3(0.34, 0.08, 0.34)), Color(0.18, 0.12, 0.08), Vector3(0.0, 1.94, -0.35))
	var sign := Label3D.new()
	sign.text = "FERRO VECCHIO\nSI COMPRA"
	sign.font = NoirTokens.font(&"head")
	sign.font_size = 64
	sign.pixel_size = 0.006
	sign.modulate = NoirTokens.OCRA
	sign.outline_size = 12
	sign.outline_modulate = Color.BLACK
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0.0, 2.75, 0.35)
	add_child(sign)


func _process(_delta: float) -> void:
	if _busy_dialog or DialogueBox.is_open:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
	if _player.is_dead or global_position.distance_to(_player.global_position) > INTERACT_RANGE:
		return
	if Input.is_action_just_pressed("interact"):
		_open_shop()


func _open_shop() -> void:
	_busy_dialog = true
	var box := DialogueBox.get_box(self)
	var count := Inventory.count("ferro_vecchio")
	box.present("Mercante di ferro", "Hai %d di ferro vecchio. Pago %d € l'uno: fanno %d €." % [count, int(_price), int(count * _price)])
	box.set_choices(["Vendi 1", "Vendi tutto (%d €)" % int(count * _price), "Chiudi"], func(i: int) -> void:
		_on_choice(i, box))


func _on_choice(index: int, box: DialogueBox) -> void:
	match index:
		0:
			_sell(1, box)
		1:
			_sell(Inventory.count("ferro_vecchio"), box)
		_:
			_close(box)


func _sell(amount: int, box: DialogueBox) -> void:
	var count := Inventory.count("ferro_vecchio")
	var actual := mini(amount, count)
	if actual <= 0:
		box.present("Mercante di ferro", "Non hai ferro da vendere, compare.")
		box.set_choices(["Chiudi"], func(_i: int) -> void: _close(box))
		return
	# Ricontrollo in transazione: se il ferro non si puo' prendere, niente soldi.
	if not Inventory.remove("ferro_vecchio", actual):
		box.present("Mercante di ferro", "Non riesco a prendere il ferro, compà. Riprova.")
		box.set_choices(["Chiudi"], func(_i: int) -> void: _close(box))
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player != null:
		player.money += actual * _price
		player.ui.update_vitals(player.money, player.drunkenness, player.sfaso)
		player.ui.play_sfx(GamePaths.SFX_CASH_SPEND)
	# L'evento missione parte solo a transazione riuscita (una volta sola qui).
	StoryManager.report_event("sell_scrap", actual)
	box.present("Mercante di ferro", "Venduti %d: eccoti %d €. Fatti furbo, torna con altro." % [actual, int(actual * _price)])
	box.set_choices(["Chiudi"], func(_i: int) -> void: _close(box))


func _close(box: DialogueBox) -> void:
	box.hide_box()
	_busy_dialog = false
