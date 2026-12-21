extends SceneTree

# Banco di screenshot per l'interfaccia.
# Uso:  godot --path <progetto> -s res://scripts/tools/ui_shots.gd -- <cartella> <scene>[|<nome>] ...
# Apre ogni scena, aspetta che si stabilizzi e salva un PNG della finestra.
# Serve a controllare a occhio com'e' fatta l'interfaccia (HUD, minimappa, menu).

var _queue: Array = []
var _current: Node = null
var _wait := 0
var _pending_name := ""
var _outdir := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("SHOTS: nessun argomento")
		quit(1)
		return
	_outdir = args[0]
	DirAccess.make_dir_recursive_absolute(_outdir)
	for i in range(1, args.size()):
		_queue.append(args[i])


func _process(_delta: float) -> bool:
	if _current == null:
		if _queue.is_empty():
			print("SHOTS: finito")
			return true
		var spec := str(_queue.pop_front())
		var parts := spec.split("|")
		var path := parts[0]
		_pending_name = parts[1] if parts.size() > 1 else path.get_file().get_basename()
		var packed := load(path) as PackedScene
		if packed == null:
			print("SHOTS: scena non caricabile ", path)
			return false
		_current = packed.instantiate()
		root.add_child(_current)
		_wait = 100
		return false

	_wait -= 1
	if _wait > 0:
		return false

	var image := root.get_texture().get_image()
	var out := _outdir.path_join("%s.png" % _pending_name)
	var err := image.save_png(out)
	print("SHOTS: ", out, " ", "ok" if err == OK else "errore %d" % err)
	root.remove_child(_current)
	_current.queue_free()
	_current = null
	return false
