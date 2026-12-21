class_name FpViewmodel
extends Node3D

# Rig viewmodel Firearms (Step 4): possiede l'istanza fp sotto la camera,
# le sue clip e lo stato blocking. Gun delega qui: setup/play_clip/follow,
# e decide da solo le transizioni (pump dopo fire, idle a fine blocco).

signal finished(clip: StringName)

const FP_PISTOL_PATH := "res://addons/psx_firearms/props/fp_pistol.tscn"
const FP_SHOTGUN_PATH := "res://addons/psx_firearms/props/fp_pump_shotgun.tscn"
const FP_BASE_POS := Vector3(0.15, -0.10, -0.16)
const BLOCKING_CLIPS := ["draw", "reload", "inspect", "pump"]

var kind := ""
var blocking := false
var tint_enabled := true
var hands_photo2 := true

const TINT := Color(0.84, 0.80, 0.74)
const SKIN := Color(0.67, 0.45, 0.32)
const SLEEVE := Color(0.07, 0.07, 0.08)

var _rig: Node3D
var _player: AnimationPlayer
var _tinted: Array = []   # [materiale duplicato, albedo originale]
var _hand_overrides: Array = []   # [MeshInstance3D, superficie, materiale precedente]


func setup(p_kind: String) -> bool:
	kind = p_kind
	rotation_degrees.y = 180.0
	position = FP_BASE_POS
	var path := FP_SHOTGUN_PATH if kind == "shotgun" else FP_PISTOL_PATH
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("FpViewmodel: scena non caricabile: " + path)
		return false
	_rig = packed.instantiate() as Node3D
	_rig.scale = Vector3.ONE * 0.98   # riferimento: pistola medio-piccola a destra
	add_child(_rig)
	for cs in _rig.find_children("*", "CollisionShape3D", true, false):
		(cs as CollisionShape3D).set_deferred("disabled", true)
	for mi in _rig.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_apply_tint_to_rig()
	if hands_photo2:
		set_hands_photo2(true)
	_player = _rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player != null:
		_player.animation_finished.connect(_on_anim_finished)
		if _player.has_animation("idle"):
			_player.play("idle")
	return true


func _apply_tint_to_rig() -> void:
	_tinted.clear()
	for mi in _rig.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3 == null or m3.mesh == null:
			continue
		for s in range(m3.mesh.get_surface_count()):
			var src := m3.get_active_material(s) as BaseMaterial3D
			if src == null:
				continue
			var dup := src.duplicate() as BaseMaterial3D
			if dup == null:
				continue
			_tinted.append([dup, dup.albedo_color])
			m3.set_surface_override_material(s, dup)
	set_tint_enabled(tint_enabled)


# Tint caldo verso la palette mondo (toggle debug): duplica i materiali
# del rig (mai quelli dei prop mondo) e li annulla/ripristina.
func set_tint_enabled(on: bool) -> void:
	tint_enabled = on
	for entry in _tinted:
		var mat := entry[0] as BaseMaterial3D
		var orig: Color = entry[1]
		mat.albedo_color = orig * TINT if on else orig


# Mani stile foto di riferimento: pelle calda su mani e avambracci scoperti
# (pompa), manica scura sull'avambraccio della pistola. I mesh hand/forearm
# esistono gia' nel modello Firearms: qui si sostituiscono solo i materiali
# (salvando gli override del tint per poterli ripristinare).
func set_hands_photo2(on: bool) -> void:
	hands_photo2 = on
	for entry in _hand_overrides:
		var mi := entry[0] as MeshInstance3D
		if is_instance_valid(mi):
			mi.set_surface_override_material(int(entry[1]), entry[2] as Material)
	_hand_overrides.clear()
	if not on or _rig == null:
		return
	# Mai sostituire il materiale con uno piatto: si DUPLICA l'originale e si
	# tinta solo albedo/roughness, cosi' le texture delle mani restano.
	for mi in _rig.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3 == null or m3.mesh == null:
			continue
		var path_name := _hand_path_name(m3)
		if path_name.is_empty():
			continue
		var sleeve := kind == "pistol" and path_name.contains("forearm")
		for s in range(m3.mesh.get_surface_count()):
			var prev := m3.get_surface_override_material(s)
			if prev == null:
				prev = m3.mesh.surface_get_material(s)
			var src := prev as BaseMaterial3D
			if src == null:
				continue
			var dup := src.duplicate() as BaseMaterial3D
			if dup == null:
				continue
			dup.albedo_color = dup.albedo_color * (SLEEVE if sleeve else SKIN)
			dup.roughness = 0.9 if sleeve else minf(dup.roughness, 0.55)
			dup.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			_hand_overrides.append([m3, s, prev])
			m3.set_surface_override_material(s, dup)


# Nome del mesh se e' una mano/avambraccio ("" se estraneo). Conta solo il
# nome del mesh (e al massimo del padre immediato): fp_*_hand_r e' antenato
# di tutta l'arma, risalire la gerarchia tingerebbe anche la pistola.
const _GUN_PART_WORDS := ["slide", "magazine", "trigger", "hammer", "bolt", "held", "barrel", "receiver", "grip", "sight", "stock"]
func _hand_path_name(mi: MeshInstance3D) -> String:
	# Solo il NOME del mesh decide: fp_*_hand_r e' antenato di tutta l'arma,
	# quindi niente risalita al padre (tingeva pistola e fucile di pelle).
	var leaf := String(mi.name).to_lower()
	if leaf.contains("hand") or leaf.contains("forearm"):
		return leaf
	return ""


func has_clip(clip: StringName) -> bool:
	return _player != null and _player.has_animation(clip)


func play_clip(clip: StringName, is_blocking: bool) -> void:
	if not has_clip(clip):
		return
	_player.play(clip, 0.05)
	blocking = is_blocking


# Il rig segue (smorzato) gli spostamenti del nodo Gun: bob/sway/rinculo.
# Respiro vivo: micro-oscillazione continua (mai posa statica da slop).
# Compensazione FOV per traslazione (mai per scala: niente stiramenti):
# la posizione viene divisa per tan(FOV/2)/tan(base/2), cosi' mani/arma
# restano sempre alla stessa dimensione e allo stesso punto dello schermo
# quando il FOV cambia (mira, sprint, sfaso). Il rig non viene mai scalato.
func follow(delta_vec: Vector3) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var pos := FP_BASE_POS + delta_vec * 0.35 + Vector3(0.0, sin(t * 1.7) * 0.004, 0.0)
	rotation.z = sin(t * 1.3) * 0.014 + sin(t * 2.9) * 0.004
	var cam := get_parent() as Camera3D
	if cam != null:
		var base_fov := clampf(float(GameSettings.fov), 40.0, 120.0)
		var k := clampf(tan(deg_to_rad(clampf(cam.fov, 20.0, 150.0) * 0.5)) / tan(deg_to_rad(base_fov * 0.5)), 0.6, 1.45)
		pos = pos / k
	position = pos


func align_muzzle(muzzle: Node3D) -> void:
	if muzzle == null or _rig == null:
		return
	call_deferred("_align_now", muzzle)


func _align_now(muzzle: Node3D) -> void:
	if muzzle == null or _rig == null or not is_instance_valid(muzzle):
		return
	for n in _rig.find_children("*", "Node3D", true, false):
		var n3 := n as Node3D
		if n3 != null and String(n3.name).to_lower().contains("slide"):
			var fwd: Vector3 = -n3.global_transform.basis.z.normalized()
			muzzle.global_position = n3.global_position + fwd * 0.17 + Vector3.UP * 0.015
			return


func _on_anim_finished(clip: StringName) -> void:
	if String(clip) in BLOCKING_CLIPS:
		blocking = false
	finished.emit(clip)
