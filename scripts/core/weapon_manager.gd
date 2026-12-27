extends Node

# Unica gestione delle armi: pistola (Diocaner) e pugni.
# Il Player registra qui il proprio viewmodel (Gun sotto la camera); il resto
# del gioco chiede a questo nodo chi e' l'arma attiva, cosa e' visibile e
# quante munizioni mostrare. Si cambia arma con la rotellina del mouse
# (cycle_weapon) oppure col click centrale / pulsante touch (toggle_melee).

signal weapon_changed(melee: bool)

const PISTOL_POS := Vector3(0.16, -0.20, -0.42)
const PISTOL_YAW := 6.0
const PISTOL_ROLL := 4.0
const PISTOL_DAMAGE := 10
const PISTOL_FIRE_RATE := 0.2
const PISTOL_RANGE := 100.0
const FISTS_DAMAGE := 18
const FISTS_FIRE_RATE := 0.42
const FISTS_RANGE := 2.2
const SHOTGUN_DAMAGE := 42
const SHOTGUN_FIRE_RATE := 0.9
const SHOTGUN_MAG := 6

var player: Player = null
var primary: Gun = null
var shotgun: Gun = null
var fists: Gun = null
var current: Gun = null
var is_melee := false
var _index := 0   # 0 pistola, 1 pompa, 2 pugni
var _rig: SurvivorRig = null
var survivor_active := false
var _flashlight_on := false
var viewmodel_tint_enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p: Player, pistol: Gun) -> void:
	player = p
	primary = pistol
	primary.name = "Diocaner"
	primary.weapon_id = "diocaner"
	primary.display_name = "DIOCANER"
	primary.damage = PISTOL_DAMAGE
	primary.fire_rate = PISTOL_FIRE_RATE
	primary.max_range = PISTOL_RANGE
	primary.mag_size = p.max_ammo
	primary.setup_ammo(p.max_ammo)
	# Viewmodel in stile FPS: pistola ancorata in basso a destra, inclinata
	# verso il centro (yaw) e con la canna che sale (roll).
	primary.base_position = PISTOL_POS
	primary.position = PISTOL_POS
	primary.rotation.y = deg_to_rad(PISTOL_YAW)
	primary.rotation.z = deg_to_rad(PISTOL_ROLL)
	primary.enable_fp_viewmodel("pistol")

	# Pompa: terzo Gun dedicato, viewmodel Firearms fp_pump_shotgun.
	if shotgun == null:
		shotgun = Gun.new()
		shotgun.name = "Pompa"
		shotgun.weapon_id = "pump_shotgun"
		shotgun.display_name = "POMPA"
		shotgun.fp_kind = "shotgun"
		shotgun.damage = SHOTGUN_DAMAGE
		shotgun.fire_rate = SHOTGUN_FIRE_RATE
		shotgun.max_range = PISTOL_RANGE
		shotgun.mag_size = SHOTGUN_MAG
		shotgun.model_path = ""
		p.camera.add_child(shotgun)
		shotgun.base_position = PISTOL_POS
		shotgun.position = PISTOL_POS
		shotgun.rotation.y = deg_to_rad(PISTOL_YAW)
		shotgun.rotation.z = deg_to_rad(PISTOL_ROLL)

	# Pugni: stesso Gun in modalita' melee, senza arma ma con pugni procedurali.
	if fists == null:
		fists = Gun.new()
		fists.name = "ManiNude"
		fists.weapon_id = "mani_nude"
		fists.display_name = "MANI NUDE"
		fists.melee = true
		fists.model_path = ""
		fists.damage = FISTS_DAMAGE
		fists.fire_rate = FISTS_FIRE_RATE
		fists.max_range = FISTS_RANGE
		fists.mag_size = 0
		p.camera.add_child(fists)
		fists.base_position = Vector3.ZERO
		fists.position = Vector3.ZERO
	is_melee = false
	_index = 0
	current = primary
	_setup_survivor()
	_apply_viewmodel_tint()
	sync()


# Pugni <-> pistola (click centrale o pulsante touch).
func toggle_melee() -> void:
	if not _can_switch():
		return
	_select_index(0 if is_melee else 2)


# Selezione diretta (gesti MO/TE): passa ai pugni se serve.
func set_melee(melee: bool) -> void:
	if not _can_switch():
		return
	if melee and _index != 2:
		_select_index(2)
	elif not melee and is_melee:
		_select_index(0)


# Rotellina del mouse: scorre pistola -> pompa -> pugni (e ritorno).
func cycle_weapon(direction: int = 1) -> void:
	if direction == 0 or not _can_switch():
		return
	_select_index(posmod(_index + (1 if direction > 0 else -1), 3))


# Selezione diretta dallo slot (tasti 1/2/3 del registro controlli).
func select_slot(idx: int) -> void:
	if not _can_switch():
		return
	_select_index(clampi(idx, 0, 2))


func _can_switch() -> bool:
	return player != null and not player.is_dead and not player.phone_out and not player.story_movement_locked and not survivor_active


func _select_index(idx: int) -> void:
	_index = idx
	is_melee = idx == 2
	current = [primary, shotgun, fists][idx]
	current.play_draw()
	sync()
	weapon_changed.emit(is_melee)


# --- Rig Survivor (contesti interazione, Step 5) ---------------------------

func _setup_survivor() -> void:
	if player == null or _rig != null:
		return
	_rig = SurvivorRig.new()
	add_child(_rig)
	if not _rig.setup(player.camera):
		_rig = null
		return
	_rig.context_ended.connect(_on_survivor_context_ended)


# Mostra il rig Survivor per un contesto (accendino, porta, pickup):
# nasconde i viewmodel arma finche' le clip non finiscono (is_busy=false).
func show_survivor_context(left_clip: String = "", right_clip: String = "") -> bool:
	if _rig == null or not _rig.show_context(left_clip, right_clip):
		return false
	survivor_active = true
	refresh()
	refresh_hud()
	return true


func _on_survivor_context_ended() -> void:
	if _flashlight_on:
		return
	survivor_active = false
	refresh()
	refresh_hud()


# Torcia Survivor (Step 5): draw -> idle loop finche' non la spegni.
func toggle_flashlight() -> void:
	if player == null or player.is_dead or player.phone_out or player.story_movement_locked:
		return
	if _flashlight_on:
		_flashlight_on = false
		show_survivor_context("flashlight_putaway", "R_idle_empty")
		return
	if survivor_active:
		return
	_flashlight_on = true
	show_survivor_context("flashlight_draw", "R_idle_empty")


# Viewmodel nascosto (telefono, prop in mano, veicolo) o morto: arma invisibile.
func refresh() -> void:
	if player == null or primary == null or fists == null:
		return
	var shown := not player.is_dead and not player.phone_out and not player.is_viewmodel_busy() and not player.viewmodel_hidden and not survivor_active
	primary.visible = shown and _index == 0
	if shotgun != null:
		shotgun.visible = shown and _index == 1
	fists.visible = shown and _index == 2


func refresh_hud() -> void:
	if player == null or primary == null or player.ui == null:
		return
	var w := current if current != null else primary
	player.ammo = w.ammo
	player.max_ammo = w.mag_size
	player.ui.update_ammo(w.ammo, w.mag_size, is_melee)
	player.ui.set_ammo_visible(not player.phone_out and not is_melee and not survivor_active)


func sync() -> void:
	refresh()
	refresh_hud()


# Ripristino da salvataggio: si torna sempre con la pistola in mano.
func restore_state(ammo_value: int) -> void:
	if primary == null:
		return
	primary.setup_ammo(clampi(ammo_value, 0, primary.mag_size))
	is_melee = false
	_index = 0
	current = primary
	sync()


func set_viewmodel_tint(on: bool) -> void:
	viewmodel_tint_enabled = on
	_apply_viewmodel_tint()


func _apply_viewmodel_tint() -> void:
	for gun in [primary, shotgun]:
		if gun != null and gun.get("_fp") != null:
			(gun.get("_fp") as FpViewmodel).set_tint_enabled(viewmodel_tint_enabled)


var hands_photo2_enabled := true


func set_hands_photo2(on: bool) -> void:
	hands_photo2_enabled = on
	for gun in [primary, shotgun]:
		if gun != null and gun.get("_fp") != null:
			(gun.get("_fp") as FpViewmodel).set_hands_photo2(on)
