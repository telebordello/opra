extends Node3D
## LESED PSX Survivor Hands - first-person horror arms for Godot 4.
## Put this node where the player's eyes are (child of your head / camera pivot).
## The built-in Camera3D rides on the "camera" bone, so camera shake, flinch and death falls come with the clips.
##
##   $SurvivorHands.left("lighter_ignite")      # left hand: lighter / flashlight
##   $SurvivorHands.right("door_push")          # right hand: door, pickup, phone
##   $SurvivorHands.full("read_note")           # both hands + camera
##   $SurvivorHands.set_skin("bloody")          # survivor / bloody / pale

signal clip_finished(clip: StringName)

const LEFT_CLIPS := ["L_idle_empty", "L_hidden", "lighter_ignite", "lighter_idle", "lighter_close",
	"flashlight_draw", "flashlight_idle", "flashlight_shake", "flashlight_putaway"]
const RIGHT_CLIPS := ["R_idle_empty", "R_hidden", "door_push", "pickup_inspect", "phone_raise", "phone_idle", "phone_putaway"]
const FULL_CLIPS := ["read_note", "hide_cover_mouth", "jumpscare_flinch", "grabbed_struggle", "wounded_look", "death_fall"]
const LOOPS := ["L_idle_empty", "L_hidden", "lighter_idle", "flashlight_idle", "R_idle_empty", "R_hidden", "phone_idle", "grabbed_struggle"]
const LEFT_PROPS := ["prop_lighter", "prop_lighter_lid", "prop_flame", "prop_flashlight"]
const RIGHT_PROPS := ["prop_phone", "prop_key", "prop_note"]
## What plays after a one-shot clip ends.
const NEXT := {
	"lighter_ignite": "lighter_idle", "lighter_close": "L_hidden",
	"flashlight_draw": "flashlight_idle", "flashlight_shake": "flashlight_idle", "flashlight_putaway": "L_hidden",
	"door_push": "R_hidden", "pickup_inspect": "R_idle_empty",
	"phone_raise": "phone_idle", "phone_putaway": "R_hidden",
}
const SKINS := {
	"survivor": "res://LESED_Survivor_Hands/textures/hands_survivor.png",
	"bloody": "res://LESED_Survivor_Hands/textures/hands_bloody.png",
	"pale": "res://LESED_Survivor_Hands/textures/hands_pale.png",
}

@export var model_scene: PackedScene = preload("res://LESED_Survivor_Hands/models/LESED_Survivor_Hands.glb")
@export var skin := "survivor"
@export var make_camera_current := true
@export var start_left := "L_idle_empty"
@export var start_right := "R_idle_empty"
@export var blend_time := 0.12
@export_group("Lights")
@export var flame_energy := 0.5
## Lower = softer falloff: the hand next to the flame is not blown out.
@export var flame_attenuation := 0.45
@export var flame_range := 4.0
@export var flashlight_energy := 6.0
@export var flashlight_range := 14.0
@export var phone_energy := 0.35
## Share of the flashlight energy used for the soft light on the hand.
@export var flashlight_spill := 0.03
## Dim fill light on the camera so the hands stay readable in the dark (0 = off).
@export var hand_fill_energy := 0.35

var model: Node3D
var skeleton: Skeleton3D
var camera: Camera3D
var p_left: AnimationPlayer
var p_right: AnimationPlayer
var p_full: AnimationPlayer
var flame_light: Light3D
var flash_light: Light3D
var phone_light: Light3D
var flash_spill: OmniLight3D
var hand_fill: OmniLight3D
var _last_left := ""
var _last_right := ""
var _t := 0.0
var _bones := {}


func _ready() -> void:
	model = model_scene.instantiate()
	add_child(model)
	skeleton = _find_type(model, "Skeleton3D") as Skeleton3D
	var src := _find_type(model, "AnimationPlayer") as AnimationPlayer
	camera = _find_type(model, "Camera3D") as Camera3D
	# Godot wraps bone-attached lights in a BoneAttachment3D of the same name: look for the Light3D itself
	flame_light = _find_light(model, "LIGHT_lighter_flame")
	flash_light = _find_light(model, "LIGHT_flashlight")
	phone_light = _find_light(model, "LIGHT_phone_screen")
	_setup_lights()
	p_left = _make_player("HandsLeft", src, LEFT_CLIPS)
	p_right = _make_player("HandsRight", src, RIGHT_CLIPS)
	p_full = _make_player("HandsFull", src, FULL_CLIPS)
	src.stop()
	src.queue_free()
	for b in ["prop_flame", "prop_flashlight", "prop_phone", "prop_lighter"]:
		_bones[b] = skeleton.find_bone(b)
	set_skin(skin)
	if camera and make_camera_current:
		camera.current = true
	left(start_left)
	right(start_right)


## Play a left-hand clip (lighter / flashlight / empty / hidden).
func left(clip: String) -> void:
	if not _has(p_left, clip):
		return
	_end_full()
	_last_left = clip
	p_left.play(clip, blend_time)


## Play a right-hand clip (door, pickup, phone, empty, hidden).
func right(clip: String) -> void:
	if not _has(p_right, clip):
		return
	_end_full()
	_last_right = clip
	p_right.play(clip, blend_time)


## Play a two-hand clip that also moves the camera. Left and right resume afterwards (except death_fall).
func full(clip: String) -> void:
	if not _has(p_full, clip):
		return
	p_left.stop(true)
	p_right.stop(true)
	p_full.play(clip, blend_time)


func is_busy() -> bool:
	return p_full.is_playing() or (p_left.is_playing() and not LOOPS.has(String(p_left.current_animation))) \
		or (p_right.is_playing() and not LOOPS.has(String(p_right.current_animation)))


func set_skin(name: String) -> void:
	skin = name
	var path: String = SKINS.get(name, SKINS["survivor"])
	if not ResourceLoader.exists(path):
		push_warning("SurvivorHands: skin '%s' is in the full pack" % name)
		path = SKINS["survivor"]
	var tex := load(path) as Texture2D
	for mi in _all_meshes(model):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m is BaseMaterial3D:
				var mm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				mm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				if mi.name.begins_with("FP_Arms_mesh"):
					mm.albedo_texture = tex
				mi.set_surface_override_material(s, mm)


func _process(delta: float) -> void:
	_t += delta
	if flame_light:
		var on := _bone_visible("prop_flame") and _bone_visible("prop_lighter")
		flame_light.visible = on
		flame_light.light_energy = flame_energy * (0.8 + 0.25 * sin(_t * 23.0) * sin(_t * 7.3) + 0.1 * randf())
	if flash_light:
		var on := _bone_visible("prop_flashlight")
		var e := flashlight_energy
		if p_left.current_animation == "flashlight_shake":
			var k := p_left.current_animation_position * 24.0
			e = 0.0 if (k > 5.0 and k < 26.0 and int(k) % 4 < 3) else flashlight_energy
		flash_light.visible = on and e > 0.0
		flash_light.light_energy = e
		if flash_spill:
			flash_spill.light_energy = e * flashlight_spill
	if phone_light:
		phone_light.visible = _bone_visible("prop_phone")
		phone_light.light_energy = phone_energy


# ------------------------------------------------------------------ internals
func _has(p: AnimationPlayer, clip: String) -> bool:
	if p.has_animation(clip):
		return true
	push_warning("SurvivorHands: clip '%s' is not in this pack" % clip)
	return false


func _bone_visible(b: String) -> bool:
	var i: int = _bones.get(b, -1)
	return i >= 0 and skeleton.get_bone_pose_scale(i).x > 0.5


func _make_player(n: String, src: AnimationPlayer, clips: Array) -> AnimationPlayer:
	var p := AnimationPlayer.new()
	p.name = n
	src.get_parent().add_child(p)
	p.root_node = p.get_path_to(src.get_node(src.root_node))
	var lib := AnimationLibrary.new()
	for c in clips:
		if not src.has_animation(c):
			continue
		var a := src.get_animation(c).duplicate() as Animation
		a.loop_mode = Animation.LOOP_LINEAR if LOOPS.has(c) else Animation.LOOP_NONE
		if n != "HandsFull":
			_keep_side(a, ".L" if n == "HandsLeft" else ".R", LEFT_PROPS if n == "HandsLeft" else RIGHT_PROPS)
		lib.add_animation(c, a)
	p.add_animation_library("", lib)
	p.animation_finished.connect(_on_finished.bind(p))
	return p


## One-hand clips keep only their own arm and props, so the left and right players never fight.
## (Godot's glTF importer adds rest-pose tracks for every bone to every clip.)
func _keep_side(a: Animation, suffix: String, props: Array) -> void:
	for t in range(a.get_track_count() - 1, -1, -1):
		var path := String(a.track_get_path(t))
		var i := path.rfind(":")
		if i < 0:
			continue
		var bone := path.substr(i + 1)
		if not (bone.ends_with(suffix) or props.has(bone)):
			a.remove_track(t)


func _on_finished(clip: StringName, p: AnimationPlayer) -> void:
	clip_finished.emit(clip)
	var c := String(clip)
	if p == p_full:
		if c != "death_fall":
			left(_last_left if _last_left != "" else start_left)
			right(_last_right if _last_right != "" else start_right)
		return
	if NEXT.has(c):
		if p == p_left:
			left(NEXT[c])
		else:
			right(NEXT[c])


func _end_full() -> void:
	if p_full and p_full.is_playing():
		p_full.stop(true)


func _setup_lights() -> void:
	if flame_light is OmniLight3D:
		(flame_light as OmniLight3D).omni_range = flame_range
		(flame_light as OmniLight3D).omni_attenuation = flame_attenuation
		flame_light.light_color = Color(1.0, 0.62, 0.3)
		flame_light.shadow_enabled = true
	if flash_light is SpotLight3D:
		(flash_light as SpotLight3D).spot_range = flashlight_range
		(flash_light as SpotLight3D).spot_angle = 24.0
		flash_light.shadow_enabled = true
	if flash_light:
		# soft spill around the lens so the hand holding the flashlight is not pitch black
		flash_spill = OmniLight3D.new()
		flash_spill.name = "FlashlightSpill"
		flash_spill.omni_range = 0.7
		flash_spill.light_color = Color(1.0, 0.93, 0.8)
		flash_spill.light_specular = 0.0
		flash_light.add_child(flash_spill)
		# above and behind the lens, so it lights the back of the fist, not the gaps between the fingers
		flash_spill.position = Vector3(0.0, 0.12, 0.12)
	if camera and hand_fill_energy > 0.0:
		# short-range fill from the eyes: lights the hands only, never the room
		hand_fill = OmniLight3D.new()
		hand_fill.name = "HandFill"
		hand_fill.omni_range = 0.9
		hand_fill.omni_attenuation = 0.6
		hand_fill.light_color = Color(0.85, 0.88, 1.0)
		hand_fill.light_energy = hand_fill_energy
		hand_fill.light_specular = 0.0
		camera.add_child(hand_fill)
		hand_fill.position = Vector3(0.0, 0.08, 0.05)
	if phone_light is OmniLight3D:
		(phone_light as OmniLight3D).omni_range = 1.2
		phone_light.light_color = Color(0.5, 1.0, 0.7)
	for l in [flame_light, flash_light, phone_light]:
		if l:
			l.visible = false


func _find_light(n: Node, prefix: String) -> Light3D:
	if n is Light3D and String(n.name).begins_with(prefix):
		return n
	for c in n.get_children():
		var r := _find_light(c, prefix)
		if r:
			return r
	return null


func _find_type(n: Node, t: String) -> Node:
	if n.is_class(t):
		return n
	for c in n.get_children():
		var r := _find_type(c, t)
		if r:
			return r
	return null


func _all_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		out.append(n)
	for c in n.get_children():
		out.append_array(_all_meshes(c))
	return out
