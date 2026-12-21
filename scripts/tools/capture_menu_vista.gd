extends SceneTree

# Cattura la vista 3D del Main Menu in un PNG (sfondo statico del menu).
# Uso (finestra reale, NON headless: serve il renderer):
#   godot --path "O:\Progetti\opra" -s res://scripts/tools/capture_menu_vista.gd
# Salva res://assets/images/menu_vista.png alla risoluzione base del progetto.

const VISTA_SCENE := "res://scenes/menus/menu_vista.tscn"
const OUT_PATH := "res://assets/images/menu_vista.png"
const BASE_SIZE := Vector2i(1920, 1080)


func _initialize() -> void:
	root.size = BASE_SIZE
	var packed := load(VISTA_SCENE) as PackedScene
	if packed == null:
		push_error("capture_menu_vista: cannot load " + VISTA_SCENE)
		quit(1)
		return
	var vista := packed.instantiate()
	root.add_child(vista)
	for i in range(3):
		await process_frame
	await create_timer(0.5).timeout
	var image := root.get_viewport().get_texture().get_image()
	var err := image.save_png(OUT_PATH)
	print("capture_menu_vista: ", OUT_PATH, " err=", err, " size=", image.get_size())
	quit(0)
