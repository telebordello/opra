extends SceneTree

# Collaudo fotografico Step 10 (doc §11): salva PNG in
# Desktop/Nuova cartella/collaudo/ nelle condizioni: esterno bagnato,
# corridoio, seminterrato, prima persona con sigaretta/accendino, torcia.
# Uso (finestra reale, NON headless):
#   godot --path . --script res://tests/collaudo_shots.gd

const OUT_DIR := "C:/Users/thami/Desktop/Nuova cartella/collaudo"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var packed := load("res://scenes/sanatorio/sanatorio_main.tscn") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	await process_frame
	var player := inst.get_node("Player") as CharacterBody3D
	var cam := player.get_node("Camera3D") as Camera3D
	var wm := root.get_node("WeaponManager")

	# 01 - Esterni bagnato (spawn nel vicolo, come si apre la scena).
	await _frames(20)
	await _shot("01_esterno_bagnato.png")

	# 02 - Corridoio (fluorescenti instabili + hum).
	_teleport(player, Vector3(8.0, 0.1, -3.0), 0.0)
	await _frames(25)
	await _shot("02_corridoio.png")

	# 03 - Seminterrato (emergenza rossa, pozzanghera di sangue).
	_teleport(player, Vector3(12.0, 0.1, 1.0), 180.0)
	await _frames(25)
	await _shot("03_seminterrato.png")

	# 06 - Sala pausa da riferimento: panca a sinistra, tavolo diagonale,
	# radio al centro, fluoro in alto, porta buia a destra.
	_teleport(player, Vector3(3.0, 0.1, 3.0), 45.0)
	await _frames(25)
	await _shot("06_sala_pausa.png")

	# 04 - Prima persona: sigaretta con accendino Survivor.
	_teleport(player, Vector3(1.0, 0.1, 5.0), 0.0)
	await _frames(15)
	for c in cam.get_children():
		if String(c.name).begins_with("fp_pistol"):
			c.visible = false
	root.get_node("Inventory").call("add", "sigaretta", 1)
	player.call("smoke")
	await _frames(70)
	await _shot("04_sigaro_accendino.png")

	# Attende il ripristino del rig armi, poi 05 - torcia accesa.
	var waited := 0
	while bool(wm.get("survivor_active")) and waited < 400:
		await physics_frame
		waited += 1
	wm.call("toggle_flashlight")
	await _frames(80)
	await _shot("05_torcia.png")

	print("COLLAUDO SHOTS DONE -> ", OUT_DIR)
	quit(0)


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _teleport(player: CharacterBody3D, pos: Vector3, yaw_deg: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = pos
	player.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)


func _shot(file_name: String) -> void:
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var err := img.save_png(OUT_DIR + "/" + file_name)
	print("shot ", file_name, " err=", err, " size=", img.get_size())
