extends Node3D
## A pickup on an item prop's root: `kind` item gives `amount` of `item` and is gone, save takes one of `takes` per save,
## storage opens and shuts with `clip`. `title`, `text` and `reveal` are what inspect.gd shows; use it with $Key.use(items).

signal used(part: String)
signal picked(item: String)
signal saved
signal opened(open: bool)
signal refused(why: String)  ## the item it wants
signal changed
signal live_changed(live: bool)

@export_enum("item", "save", "storage") var kind := "item"
@export var item := ""
@export var amount := 1
@export var title := ""
@export_multiline var text := ""
@export var reveal := ""
@export var clip := ""
@export var takes := ""
@export var glint := true

var live := false  ## picked up, saved at, or open
var saves := 0
var _player: AnimationPlayer
var _spark
var _moving := ""
var _to := 0.0
var _at := {}


func _ready() -> void:
	_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	_spark = preload("glint.gd").new()
	_spark.place(self, [])


## Uses it, carrying `items`: an item goes into them, a save takes from them. Whether it did anything.
func use(items: Array = [], part := "") -> bool:
	match kind:
		"item":
			for i in amount:
				items.append(item)
			live = true
			picked.emit(item)
			hide()
			process_mode = Node.PROCESS_MODE_DISABLED
		"save":
			if takes and takes not in items:
				refused.emit(takes)
				return false
			if takes:
				items.erase(takes)
			saves += 1
			_play(clip, _len(clip), _pose.bind(clip, 0.0))
			live = true
			saved.emit()
		"storage":
			if _moving == clip and _has(clip):
				return false
			live = not live
			_play(clip, _len(clip) if live else 0.0)
			opened.emit(live)
	used.emit(part)
	live_changed.emit(live)
	changed.emit()
	return true


## Its clip where it is going, at once: for a capture.
func settle() -> void:
	if _moving:
		var c := _moving
		_moving = ""
		_pose(c, _to)
		if c == clip and kind == "save":
			_pose(c, 0.0)


## Nothing to wire: here so a level wires it as it does its machines.
func wire(_machines: Array) -> void:
	pass


func _process(delta: float) -> void:
	_spark.wants = not live
	if _moving:
		var t: float = move_toward(_at.get(_moving, 0.0), _to, delta)
		_pose(_moving, t)
		if t == _to:
			var c := _moving
			_moving = ""
			if c == clip and kind == "save":
				_pose(c, 0.0)


func _play(c: String, to: float, _then = null) -> void:
	if _has(c):
		_moving = c
		_to = to


func _pose(c: String, t: float) -> void:
	if not _has(c):
		return
	_at[c] = t
	_player.play(c)
	_player.seek(t, true)
	_player.pause()


func _has(c: String) -> bool:
	return not c.is_empty() and _player != null and _player.has_animation(c)


func _len(c: String) -> float:
	return _player.get_animation(c).length if _has(c) else 0.0
