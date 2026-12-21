extends SceneTree

# Layout headless a più risoluzioni (pattern godot-ui-control): istanzia la
# schermata principale in SubViewport di varie misure e segnala i Control
# visibili fuori schermo. Uso:
#   godot --headless --path . --script res://tests/test_ui_layout.gd

const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(800, 450)]
const SCENE_PATH := "res://scenes/menus/start_menu.tscn"


func _initialize() -> void:
	var failed := 0
	var packed := load(SCENE_PATH) as PackedScene
	if packed == null:
		push_error("cannot load " + SCENE_PATH)
		quit(1)
		return
	for size_v in SIZES:
		var vp := SubViewport.new()
		vp.size = size_v
		root.add_child(vp)
		var ui: Node = packed.instantiate()
		vp.add_child(ui)
		await process_frame
		await process_frame
		var screen := Rect2(Vector2.ZERO, Vector2(size_v))
		for node in ui.find_children("*", "Control", true, false):
			var c := node as Control
			if c.name == "MapBackdrop":
				continue   # bleed decorativo intenzionale del menu (preesistente)
			if c.is_visible_in_tree() and not screen.encloses(c.get_global_rect()):
				# I controlli dentro contenitori scrollabili possono sforare di norma.
				var p := c.get_parent()
				var in_scroll := false
				while p != null:
					if p is ScrollContainer:
						in_scroll = true
						break
					p = p.get_parent()
				if not in_scroll:
					failed += 1
					push_error("%s off-screen at %s: %s" % [ui.get_path_to(c), str(size_v), str(c.get_global_rect())])
		vp.free()
	print("Results: %d failed" % failed)
	quit(1 if failed > 0 else 0)
