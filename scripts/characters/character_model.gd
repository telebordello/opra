class_name CharacterModel
extends Node3D

# Modello 3D di un personaggio: misura il GLB importato, lo scala all'altezza
# richiesta, appoggia il punto piu' basso al pavimento e riproduce le clip
# del modello (idle, locomozione dalla velocita' del parent, azioni
# una-tantum). Se il modello non ha clip applica un idle procedurale e
# un'andatura procedurale guidati dalla velocita' del parent. Il movimento
# del personaggio resta al suo root: questo nodo anima solo il visual.

@export var sway_amount := 0.045
@export var speed := 2.0
@export var prefer_clip := "idle"
# Altezza desiderata del modello, in unita' locali del parent. 0 = invariata.
@export var target_height := 0.0
# Y del pavimento nelle coordinate del parent (il root del personaggio).
# 0 se il bottom della collisione e' sull'origine; es. -0.25 per una sfera
# di raggio 0.25 centrata sul root. Il fit compensa anche la posizione di
# questo nodo (wrapper) nel parent.
@export var feet_y_in_parent := 0.0
# Se true sceglie idle/walk/sprint in base alla velocita' del parent
# CharacterBody3D.
@export var drive_by_parent_velocity := false
@export var walk_speed_reference := 2.0
# Rotazione extra sull'asse Y: molti GLB guardano +Z mentre il gioco assume
# lo standard Godot -Z in avanti. 180 li raddrizza.
@export var yaw_offset_deg := 0.0
# Solo per verifiche/debug: stampa lo scarto piedi/pavimento dopo il fit.
@export var print_floor_gap := false

var _visual: Node3D
var _anim: AnimationPlayer
var _t := 0.0
var _base_pos := Vector3.ZERO
var _base_rot := Vector3.ZERO
var _using_clip := false
var _action: Tween
var _idle_clip := ""
var _walk_clip := ""
var _sprint_clip := ""
var _current_clip := ""
var _oneshot_left := 0.0
var _walk_phase := 0.0
var _rock_half_x := 0.15   # semiampiezza (unita' wrapper) dalla posa: serve a compensare il roll
var _rock_half_z := 0.10
var _proc_skeleton: Skeleton3D
var _proc_bones: Array = []   # {idx, base: Quaternion, axis: Vector3, amp, phase0, kind}


func _ready() -> void:
	if get_child_count() == 0:
		return
	_visual = get_child(0) as Node3D
	if _visual == null:
		return
	_base_pos = _visual.position
	_base_rot = _visual.rotation
	if yaw_offset_deg != 0.0:
		_base_rot.y += deg_to_rad(yaw_offset_deg)
		_visual.rotation = _base_rot
	_anim = _find_animation_player(_visual)
	if _anim != null:
		_idle_clip = _find_clip([prefer_clip])
		_walk_clip = _find_clip(["walk", "jog_fwd", "jog"])
		_sprint_clip = _find_clip(["sprint", "run"])
		if _idle_clip != "":
			_anim.play(_idle_clip)
			_current_clip = _idle_clip
			_using_clip = true
			# Applica la posa della clip prima di misurare: il fitting deve
			# valere per il modello animato, non per la posa di bind.
			var len := _anim.get_animation(_idle_clip).length
			_anim.seek(minf(0.05, len * 0.25), true)
	if target_height > 0.0:
		_fit_to_height()
	_compute_rock_extents()
	if not _using_clip:
		_relax_arms()
		_collect_procedural_bones()
	elif _anim != null and _idle_clip != "":
		_anim.play(_idle_clip)
		_current_clip = _idle_clip
		_oneshot_left = 0.0
	if print_floor_gap:
		print_floor_gap_now()


# Distanza (nelle unita' del parent) tra il punto piu' basso del modello e
# il pavimento atteso (feet_y_in_parent). Valore assunto nei test/capture.
func floor_gap_in_parent() -> float:
	if _visual == null:
		return 0.0
	var box := _measure_aabb()
	if box.size.y <= 0.0:
		return 0.0
	var feet_in_parent := position.y + box.position.y * scale.y
	return feet_in_parent - feet_y_in_parent


func print_floor_gap_now() -> void:
	var who := ""
	var p := get_parent()
	if p != null:
		who = str(get_parent().get_parent().name) if get_parent().get_parent() != null else str(p.name)
	print("FLOOR_GAP %s gap_parent=%.4f feet_parent=%.4f" % [who, floor_gap_in_parent(), feet_y_in_parent])


# Riproduce la prima clip che corrisponde alle keyword (una-tantum) e poi
# riprende la locomozione. Punto unico per attacco, colpo, morte, lancio.
func play_oneshot(keywords: Array) -> bool:
	if _anim == null:
		return false
	var clip := _find_clip(keywords)
	if clip == "":
		return false
	_anim.play(clip)
	_current_clip = clip
	_oneshot_left = maxf(_anim.get_animation(clip).length, 0.2)
	return true


# Interrompe un'azione una-tantum e riprende idle/locomozione.
func resume_locomotion() -> void:
	_oneshot_left = 0.0
	_current_clip = ""
	if _anim == null:
		return
	if drive_by_parent_velocity:
		_drive_locomotion()
	elif _idle_clip != "":
		_anim.play(_idle_clip)
		_current_clip = _idle_clip
		_oneshot_left = 0.0


# Azione di lancio/attacco: clip del modello se esiste (pugno), altrimenti
# affondo procedurale del solo visual, con ritorno alla posa base.
func play_throw() -> void:
	if _visual == null or (_action != null and _action.is_running()):
		return
	if play_oneshot(["throw", "punch_cross", "punch_jab", "punch", "attack"]):
		_visual.rotation = _base_rot
		return
	_action = create_tween()
	_action.tween_property(_visual, "rotation:x", _base_rot.x - 0.35, 0.12).set_trans(Tween.TRANS_SINE)
	_action.tween_property(_visual, "rotation:x", _base_rot.x, 0.35).set_trans(Tween.TRANS_SINE)


func _parent_speed() -> float:
	var body := get_parent() as CharacterBody3D
	if body == null:
		return 0.0
	return Vector2(body.velocity.x, body.velocity.z).length()


func _process(delta: float) -> void:
	if _visual == null:
		return
	if _oneshot_left > 0.0:
		_oneshot_left -= delta
		if _oneshot_left <= 0.0:
			resume_locomotion()
	if _action != null and _action.is_running():
		return
	_t += delta * speed
	var spd := _parent_speed()
	if _using_clip:
		# Nessun sollevamento in Y: i piedi restano sul pavimento e il
		# movimento visibile viene dalla clip; da fermo si aggiunge solo
		# una piccola oscillazione attorno all'origine ai piedi.
		_visual.position = _base_pos
		if drive_by_parent_velocity:
			_drive_locomotion()
		if spd <= 0.1 and _oneshot_left <= 0.0:
			# Dondolio da fermo: roll attorno all'origine ai piedi, con
			# sollevamento compensato pari alla discesa dell'angolo piu'
			# basso, cosi' un piede resta sempre sul pavimento.
			var rz := sin(_t * 0.63) * sway_amount * 0.55
			var rx := sin(_t) * 0.01
			_visual.position.y += _rock_half_x * absf(sin(rz)) + _rock_half_z * absf(sin(rx))
			_visual.rotation = _base_rot + Vector3(rx, sin(_t * 0.4) * 0.02, rz)
		else:
			_visual.rotation = _base_rot
		return
	# Modello senza clip: idle procedurale da fermo, andatura dalla
	# velocita' del parent in movimento.
	_visual.position = _base_pos
	if drive_by_parent_velocity and spd > 0.15:
		_walk_phase += delta * clampf(4.0 + spd * 2.4, 4.0, 14.0)
		_visual.position.y += absf(sin(_walk_phase)) * 0.02
		_visual.rotation = _base_rot + Vector3(0.05, 0.0, sin(_walk_phase) * sway_amount * 0.3)
		_apply_procedural_bones(true)
	else:
		var rz2 := sin(_t * 0.63) * sway_amount * 0.55
		var rx2 := sin(_t) * 0.01
		_visual.position.y += _rock_half_x * absf(sin(rz2)) + _rock_half_z * absf(sin(rx2))
		_visual.rotation = _base_rot + Vector3(rx2, sin(_t * 0.4) * 0.03, rz2)
		_apply_procedural_bones(false)


# Sceglie idle/walk/sprint in base alla velocita' orizzontale del parent.
func _drive_locomotion() -> void:
	if _anim == null or _oneshot_left > 0.0:
		return
	var spd := _parent_speed()
	var want := _idle_clip
	if spd > 0.1:
		want = _sprint_clip if (spd > walk_speed_reference * 1.6 and _sprint_clip != "") else _walk_clip
		if want == "":
			want = _idle_clip
	if want != "" and want != _current_clip:
		_anim.play(want)
		_current_clip = want
	_anim.speed_scale = clampf(spd / walk_speed_reference, 0.7, 2.2) if _current_clip != _idle_clip else 1.0


# Misura l'AABB dei mesh in coordinate del wrapper, accumulando le
# trasformate annidate sotto il visual.
func _measure_aabb() -> AABB:
	var state := {"box": AABB(), "has": false}
	_measure_children(_visual, Transform3D.IDENTITY, state)
	if not state["has"]:
		return AABB()
	return _visual.transform * (state["box"] as AABB)


func _measure_children(node: Node3D, cum: Transform3D, state: Dictionary) -> void:
	for child in node.get_children():
		var c := child as Node3D
		if c == null:
			continue
		var here := cum * c.transform
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh != null:
			var box := here * mi.get_aabb()
			if state["has"]:
				state["box"] = (state["box"] as AABB).merge(box)
			else:
				state["box"] = box
				state["has"] = true
		_measure_children(c, here, state)


# Scala il modello all'altezza target e appoggia il punto piu' basso a
# feet_y_in_parent, compensando la posizione del wrapper nel parent.
func _fit_to_height() -> void:
	var box := _measure_aabb()
	if box.size.y < 0.001:
		return
	var k := target_height / box.size.y
	_visual.scale = _visual.scale * k
	# Con scala uniforme applicata sul visual, ogni punto misurato si
	# sposta da p a p + (x - p) * k nelle coordinate del wrapper.
	var p := _visual.position
	var min_y_new := p.y + (box.position.y - p.y) * k
	var center_new := p + (box.get_center() - p) * k
	var sy := scale.y if absf(scale.y) > 0.0001 else 1.0
	var sx := scale.x if absf(scale.x) > 0.0001 else 1.0
	var sz := scale.z if absf(scale.z) > 0.0001 else 1.0
	var desired_feet := (feet_y_in_parent - position.y) / sy
	var desired_center := Vector3((0.0 - position.x) / sx, 0.0, (0.0 - position.z) / sz)
	_visual.position = Vector3(
		_visual.position.x + desired_center.x - center_new.x,
		_visual.position.y + desired_feet - min_y_new,
		_visual.position.z + desired_center.z - center_new.z)
	_base_pos = _visual.position


# Semiampiezza orizzontale dei bone nella posa corrente (coordinate
# wrapper): quanto scende l'angolo piu' basso quando il visual ruota di
# roll attorno all'origine. Usata per compensare il dondolio da fermo.
func _compute_rock_extents() -> void:
	var state := {"hx": 0.0, "hz": 0.0}
	_collect_bone_extents(_visual, _visual.transform, state)
	if float(state["hx"]) > 0.001:
		_rock_half_x = float(state["hx"])
	if float(state["hz"]) > 0.001:
		_rock_half_z = float(state["hz"])


func _collect_bone_extents(node: Node3D, cum: Transform3D, state: Dictionary) -> void:
	for child in node.get_children():
		var c := child as Node3D
		if c == null:
			continue
		var here := cum * c.transform
		var skel := c as Skeleton3D
		if skel != null:
			for i in skel.get_bone_count():
				var p: Vector3 = here * skel.get_bone_global_pose(i).origin
				state["hx"] = maxf(float(state["hx"]), absf(p.x - _visual.position.x))
				state["hz"] = maxf(float(state["hz"]), absf(p.z - _visual.position.z))
		_collect_bone_extents(c, here, state)


# Senza clip il modello resta in T-pose: abbassa le braccia ruotando i bone
# delle spalle. L'asse dipende dal rig; best effort come gia' validato.
func _relax_arms() -> void:
	for n in _visual.find_children("*", "Skeleton3D", true, false):
		var skel := n as Skeleton3D
		for i in skel.get_bone_count():
			var bone := skel.get_bone_name(i).to_lower()
			if not (bone.contains("upperarm") or bone.contains("shoulder") or bone.contains("arm")):
				continue
			if bone.contains("forearm") or bone.contains("lowerarm") or bone.contains("hand"):
				continue
			var side := -1.0 if bone.contains("left") else 1.0
			var q := skel.get_bone_pose_rotation(i)
			skel.set_bone_pose_rotation(i, q * Quaternion(Vector3(0, 0, 1), side * deg_to_rad(60)))


func _collect_procedural_bones() -> void:
	_proc_bones.clear()
	_proc_skeleton = null
	for n in _visual.find_children("*", "Skeleton3D", true, false):
		_proc_skeleton = n as Skeleton3D
		break
	if _proc_skeleton == null:
		return
	for i in _proc_skeleton.get_bone_count():
		var bone := _proc_skeleton.get_bone_name(i).to_lower()
		var left := bone.contains("left") or bone.contains("_l") or bone.ends_with("l")
		var phase0 := PI if left else 0.0
		if (bone.contains("thigh") or bone.contains("upperleg")) and not bone.contains("lower"):
			_proc_bones.append({"idx": i, "base": _proc_skeleton.get_bone_pose_rotation(i), "axis": Vector3.RIGHT, "amp": 0.55, "phase0": phase0, "kind": "leg"})
		elif bone.contains("shin") or bone.contains("calf") or bone.contains("lowerleg"):
			_proc_bones.append({"idx": i, "base": _proc_skeleton.get_bone_pose_rotation(i), "axis": Vector3.RIGHT, "amp": 0.35, "phase0": phase0 + 0.6, "kind": "leg"})
		elif (bone.contains("upperarm") or bone.contains("shoulder")) and not bone.contains("forearm") and not bone.contains("lowerarm"):
			_proc_bones.append({"idx": i, "base": _proc_skeleton.get_bone_pose_rotation(i), "axis": Vector3.FORWARD, "amp": 0.35, "phase0": PI - phase0, "kind": "arm"})
		elif bone.contains("chest") or bone.contains("spine"):
			_proc_bones.append({"idx": i, "base": _proc_skeleton.get_bone_pose_rotation(i), "axis": Vector3.RIGHT, "amp": 0.05, "phase0": 0.0, "kind": "torso"})


func _apply_procedural_bones(walking: bool) -> void:
	if _proc_skeleton == null:
		return
	for entry in _proc_bones:
		var d: Dictionary = entry
		var value := 0.0
		if walking:
			if str(d["kind"]) == "torso":
				value = sin(_t) * 0.03
			else:
				value = sin(_walk_phase + float(d["phase0"])) * float(d["amp"])
		else:
			if str(d["kind"]) == "torso":
				value = sin(_t) * float(d["amp"])
			elif str(d["kind"]) == "arm":
				value = sin(_t * 0.63 + float(d["phase0"])) * 0.08
		_proc_skeleton.set_bone_pose_rotation(int(d["idx"]), (d["base"] as Quaternion) * Quaternion(d["axis"] as Vector3, value))


func _find_animation_player(root: Node) -> AnimationPlayer:
	for n in root.find_children("*", "AnimationPlayer", true, false):
		return n as AnimationPlayer
	return null


func _find_clip(keywords: Array) -> String:
	if _anim == null:
		return ""
	var clips := _anim.get_animation_list()
	# Prima la corrispondenza esatta: senza questo "Crouch_Idle" verrebbe
	# scelto al posto di "Idle" solo perche' viene prima in ordine alfabetico.
	for n in clips:
		for k: String in keywords:
			if str(n).to_lower() == k:
				return str(n)
	for n in clips:
		var low := str(n).to_lower()
		for k: String in keywords:
			if low.contains(k):
				return str(n)
	return ""
