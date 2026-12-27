class_name PartyMember
extends CharacterBody3D

# Compagno di squadra (riuso dello schema AI esistente: CharacterBody3D che
# insegue con move_and_slide come Enemy, percezione via raycast sul gruppo
# "enemy", dialogo via DialogueBox). Nato come NPC reclutabile in piedi:
# il reclutamento NON duplica nulla, cambia solo il suo stato.

signal order_received(order: int)
signal bark_requested(text: String)
signal health_changed(hp: int, max_hp: int)
signal ammo_changed(amount: int, mag: int)
signal recruited_changed(is_recruited: bool)

enum Order { FOLLOW, HOLD, COVER, ATTACK, REGROUP, ASSIST, SCOUT }

const GRAVITY := 22.0
const SPEED_WALK := 3.6
const SPEED_RUN := 5.6
const SPEED_COMBAT := 2.8
const INTERACT_RANGE := 2.6
# Formazione larga: niente compagni incollati al giocatore.
const FORMATION_OFFSETS := [
	Vector3(2.4, 0.0, 1.8),
	Vector3(-2.6, 0.0, 2.0),
	Vector3(0.4, 0.0, 3.6),
]
const STOP_DISTANCE := 2.4
# Voci dei compagni, drop-in dell'utente: un file per membro e categoria,
# "<id>_<categoria>.wav|ogg|mp3" (es. turiddu_scanzu_combat.wav). Le categorie
# sono quelle di _bark(): combat, reload, hurt, support, down, command, ambient.
# Se il file manca resta il blip sintetico (nessun errore).
const VOICE_PARTY_DIR := "res://assets/audio/voci/party/"

var profile: PartyMemberProfile
var recruited := false
var order: int = Order.FOLLOW
var order_point := Vector3.ZERO
var health := 100
var ammo := 12
var target: Node3D
var last_seen := Vector3.ZERO
var has_last_seen := false

var _player: Node3D
var _formation_index := 0
var _reload_left := 0.0
var _fire_cd := 0.0
var _think_t := 0.0
var _cover_point := Vector3.ZERO
var _has_cover := false
var _cover_t := 0.0   # ricontrollo periodico: la copertura puo' diventare inefficace
var _under_fire_until := 0
var _heal_cd := 0.0
var _flash: OmniLight3D
var _flash_left := 0.0
var _voice: AudioStreamPlayer3D
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _human_pause := 0.0   # micro-esitazione: si ferma, si guarda intorno
var _look_t := 0.0
var _move_scale := 1.0    # scala del giocatore: le velocita' la seguono
var _ambient_t := 25.0
var _had_target := false
var _repos_t := 8.0
var downed := false
var reserve_ammo := 36
var _downed_until := 0

const DOWNED_TIMEOUT_MSEC := 30000
const DOWNED_REVIVE_HEALTH := 35
var _visual: CharacterModel


func setup(p_profile: PartyMemberProfile, formation_index: int = 0) -> void:
	profile = p_profile
	_formation_index = formation_index
	health = profile.max_health if profile != null else 100
	ammo = profile.mag_size if profile != null else 12
	reserve_ammo = (profile.mag_size if profile != null else 12) * 4


func _ready() -> void:
	add_to_group("party_candidate")
	add_to_group("party_member")   # i nemici possono ingaggiarli come il giocatore
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.7
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	if profile == null and not PartyMemberProfile.default_profiles().is_empty():
		setup(PartyMemberProfile.default_profiles()[0])
	_build_model()
	_match_player_scale()
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.8, 0.45)
	_flash.light_energy = 0.0
	_flash.omni_range = 4.0
	_flash.position = Vector3(0.25, 1.25, -0.45)
	add_child(_flash)
	# "Voce" delle battute: blip sintetico esistente, intonato alla personalita'.
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = GameSettings.BUS_SFX
	_voice.stream = AmbienceSynth.make_one_shot(&"blip")
	_voice.volume_db = -16.0
	_voice.max_distance = 12.0
	_voice.position = Vector3(0.0, 1.4, 0.0)
	add_child(_voice)
	# La fondina/pistola procedurale e' stata rimossa insieme al vecchio corpo
	# primitivo: non seguiva nessun osso e restava sospesa accanto al GLB.


# Stessa altezza percepita del giocatore: capsula 0.8u × scala della scena
# (Sanatorio 2.25 -> 1.80 m; città 1.0 -> 0.80u). Il modello nasce a 1.7.
func _match_player_scale() -> void:
	var p := _player_node()
	if p == null:
		return
	var target_height: float = 0.8 * p.scale.y
	scale = Vector3.ONE * clampf(target_height / 1.7, 0.25, 3.0)
	_move_scale = clampf(scale.y, 0.3, 2.0)


# Velocita' coerente alla statura percepita (in città i membri sono piu' piccoli).
func _spd(base: float) -> float:
	return base * _move_scale


# Modello 3D del compagno: GLB del profilo tramite CharacterModel, adattato
# all'altezza della capsula (1.7 unita' locali), con locomozione guidata dalla
# velocita' del corpo. I colori coat/hair/skin restano nel profilo come dati
# ma non tingono il modello. Nessun perno di arto esisteva in questo schema:
# l'animazione e' interamente quella delle ossa del GLB (idle/walk/sparo/colpo).
func _build_model() -> void:
	var path := ""
	if profile != null and profile.model_path != "":
		path = profile.model_path
	else:
		path = PartyMemberProfile.FALLBACK_MODEL
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var visual := CharacterModel.new()
	visual.target_height = 1.7
	visual.drive_by_parent_velocity = true
	# Il GLB guarda +Z; PartyMember ruota assumendo -Z in avanti (Godot).
	visual.yaw_offset_deg = 180.0
	visual.add_child(packed.instantiate())
	add_child(visual)
	_visual = visual


# --- Interazione / reclutamento ---------------------------------------------

func _party() -> Node:
	return get_tree().root.get_node_or_null("Party")


func _can_recruit_interact() -> bool:
	if recruited or _party() == null:
		return false
	var p := _player_node()
	return p != null and global_position.distance_to(p.global_position) <= INTERACT_RANGE


func _player_node() -> Node3D:
	if _player != null and is_instance_valid(_player):
		return _player
	_player = get_tree().get_first_node_in_group("player") as Node3D
	return _player


# Lega il compagno al giocatore esatto che lo ha evocato (evita ambiguita'
# quando nel gruppo "player" c'e' piu' di un nodo).
func bind_player(p: Node3D) -> void:
	_player = p
	_match_player_scale()


func _unhandled_input(event: InputEvent) -> void:
	# Rianimazione: il giocatore vicino preme F su un compagno a terra.
	if downed:
		var pl := _player_node()
		if pl != null and global_position.distance_to(pl.global_position) <= INTERACT_RANGE and event.is_action_pressed("interact"):
			get_viewport().set_input_as_handled()
			revive()
		return
	if not _can_recruit_interact():
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_party().call("offer_recruitment", self)


func prompt_text() -> String:
	if recruited or not _can_recruit_interact():
		return ""
	return str(InputRegistry.binding_label("interact")) + " - PARLA"


# --- Ciclo fisico -----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	# Abbattuto: resta a terra e attende soccorso; dopo il timeout sparisce.
	if downed:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if Time.get_ticks_msec() > _downed_until:
			downed = false
			_final_death()
		return
	_fire_cd = maxf(0.0, _fire_cd - delta)
	_flash_left = maxf(0.0, _flash_left - delta)
	if _flash != null:
		_flash.light_energy = 3.5 if _flash_left > 0.0 else 0.0
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			var take := mini(profile.mag_size, reserve_ammo)
			ammo = take
			reserve_ammo -= take
			ammo_changed.emit(ammo, profile.mag_size)
			if reserve_ammo <= 0:
				_bark("no_ammo")
			elif reserve_ammo < profile.mag_size:
				_bark("low_ammo")
	_heal_cd = maxf(0.0, _heal_cd - delta)
	if not recruited:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return
	# Commento ambientale ogni 35-60 s, solo quando non c'e' un bersaglio.
	_ambient_t -= delta
	if _ambient_t <= 0.0:
		_ambient_t = randf_range(35.0, 60.0)
		if target == null:
			_bark("ambient")
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.2
		_acquire_target()
	_update_combat(delta)
	_update_movement(delta)
	move_and_slide()


# --- Percezione: SOLO nemici realmente visti (raycast), come da specifica -----

func _acquire_target() -> void:
	var party := _party()
	if party != null:
		party.call("release_claims", self)
	target = null
	if party != null and not bool(party.get("combat_enabled")):
		return
	var max_d := profile.range_m if profile != null else 22.0
	# Candidati ordinati per distanza; poi fuoco coordinato: ogni nemico viene
	# ingaggiato da un solo compagno (claim su Party), gli altri passano al
	# bersaglio successivo.
	var cands: Array = []
	for node in get_tree().get_nodes_in_group("enemy"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e):
			continue
		var dead: Variant = e.get("is_dead")
		if dead != null and bool(dead):
			continue
		var d := global_position.distance_to(e.global_position)
		if d < max_d and _has_los(e):
			cands.append([d, e])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for c in cands:
		var e: Node3D = c[1]
		if party == null or party.call("claim_target", self, e):
			target = e
			break
	if target != null:
		last_seen = target.global_position
		has_last_seen = true
	# Eventi vocali: nemico avvistato / area libera (contesto reale, non casuale).
	if target != null and not _had_target:
		_bark("combat")
	elif target == null and _had_target:
		_bark("clear")
	_had_target = target != null


func _has_los(target_node: Node3D) -> bool:
	var from := global_position + Vector3(0.0, 1.2, 0.0)
	var to := target_node.global_position + Vector3(0.0, 0.5, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	var collider = hit.get("collider")
	return collider == target_node


# --- Combattimento ---------------------------------------------------------

func _update_combat(delta: float) -> void:
	# Personalita': il prudente sotto fuoco si copre, l'aggressivo si avvicina.
	var under_fire := Time.get_ticks_msec() < _under_fire_until
	if under_fire and _prudent() and order == Order.FOLLOW:
		if not _has_cover:
			_find_cover()
		if _has_cover:
			_move_toward_point(_cover_point, _spd(SPEED_COMBAT), delta)
			return
	if target == null or not is_instance_valid(target):
		return
	_cover_t -= delta
	if _has_cover and _cover_t <= 0.0:
		_cover_t = 1.0
		var eye := target.global_position + Vector3(0.0, 1.0, 0.0)
		var q := PhysicsRayQueryParameters3D.create(eye, _cover_point + Vector3(0.0, 1.0, 0.0))
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			_has_cover = false   # il nemico ora vede: cerca un'altra copertura
	var d := global_position.distance_to(target.global_position)
	var want := profile.range_m * (0.55 + _trait(&"aggression") * 0.35) if profile != null else 16.0
	if d <= want and _has_los(target):
		_aim_at(target.global_position)
		_try_fire()
	elif has_last_seen and order != Order.HOLD:
		_move_toward_point(last_seen, _spd(SPEED_COMBAT), delta)


# Tratti di personalita' con fallback neutro.
func _trait(key: String) -> float:
	if profile == null or profile.personality == null:
		return 0.5
	var v: Variant = profile.personality.get(key)
	return float(v) if v != null else 0.5


func _prudent() -> bool:
	return _trait(&"caution") > 0.55


func _try_fire() -> void:
	if _fire_cd > 0.0 or _reload_left > 0.0 or target == null or not is_instance_valid(target):
		return
	if ammo <= 0:
		if reserve_ammo > 0:
			_reload_left = 1.4
			_bark("reload")
		return
	var from := global_position + Vector3(0.0, 1.25, 0.0)
	var to := target.global_position + Vector3(0.0, 0.5, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var excl: Array[RID] = [get_rid()]
	var p := _player_node()
	if p is CollisionObject3D:
		excl.append((p as CollisionObject3D).get_rid())
	var party := _party()
	if party != null:
		for m in party.get("members"):
			if m != self and m is CollisionObject3D:
				excl.append((m as CollisionObject3D).get_rid())
	q.exclude = excl
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var collider = hit.get("collider")
	if collider != target:
		return   # niente fuoco amico: se c'e' qualcosa in mezzo non spara
	ammo -= 1
	ammo_changed.emit(ammo, profile.mag_size if profile != null else 12)
	_fire_cd = profile.fire_interval if profile != null else 0.35
	_flash_left = 0.06
	if _visual != null:
		_visual.play_oneshot(["pistol_shoot", "punch"])
	if target.has_method("take_damage"):
		target.call("take_damage", profile.damage if profile != null else 8, &"party")
	_bark("combat")


func _aim_at(point: Vector3) -> void:
	var flat := Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)
	if flat.length() > 0.05:
		rotation.y = atan2(-flat.x, -flat.z)


# --- Movimento / ordini ----------------------------------------------------

func _update_movement(delta: float) -> void:
	var p := _player_node()
	if p == null:
		return
	# Comportamento umano: ogni tanto si ferma, si guarda intorno e riparte
	# (mai durante un ordine esplicito di attacco).
	if _human_pause > 0.0:
		_human_pause -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		_look_t += delta
		rotation.y += sin(_look_t * 1.3) * delta * 0.5
		return
	if order == Order.FOLLOW and randf() < delta * 0.05:
		_human_pause = randf_range(0.5, 1.5)
		_look_t = 0.0
	# Iniziativa: chi ne ha molta cambia posto da solo quando e' tranquillo.
	_repos_t -= delta
	if _repos_t <= 0.0:
		_repos_t = randf_range(7.0, 13.0)
		if order == Order.FOLLOW and target == null and _trait(&"initiative") > 0.6:
			_formation_index = (_formation_index + 1) % FORMATION_OFFSETS.size()
	var goal := global_position
	var speed := _spd(SPEED_WALK)
	match order:
		Order.FOLLOW:
			var spacing := 1.0
			if _party() != null:
				spacing = float(_party().get("formation_spacing"))
			var off: Vector3 = FORMATION_OFFSETS[_formation_index % FORMATION_OFFSETS.size()] * spacing
			goal = p.global_position + off.rotated(Vector3.UP, p.rotation.y)
			if global_position.distance_to(goal) > 8.0 * _move_scale:
				speed = _spd(SPEED_RUN)
		Order.HOLD:
			goal = order_point
			if global_position.distance_to(goal) > 0.8:
				speed = _spd(SPEED_WALK)
			else:
				_hold_and_guard(delta)
				return
		Order.REGROUP:
			goal = p.global_position
			speed = _spd(SPEED_RUN)
		Order.COVER:
			if not _has_cover:
				_find_cover()
			goal = _cover_point if _has_cover else p.global_position
		Order.ATTACK:
			goal = target.global_position if (target != null and is_instance_valid(target)) else (last_seen if has_last_seen else p.global_position)
			speed = _spd(SPEED_RUN)
		Order.SCOUT:
			# Perlustra: gira punti intorno al giocatore finche' non viene richiamato.
			if order_point == Vector3.ZERO or global_position.distance_to(order_point) < 1.5:
				order_point = _scout_point(p)
			goal = order_point
			speed = _spd(SPEED_WALK)
		Order.ASSIST:
			var ally := _hurt_ally()
			if ally != null:
				goal = ally.global_position
				if global_position.distance_to(goal) <= 2.2:
					_heal_ally(ally)
			else:
				goal = p.global_position
	if global_position.distance_to(goal) > STOP_DISTANCE:
		_move_toward_point(goal, speed, delta)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	# Recupero quando resta bloccato fuori vista e fuori combattimento.
	_last_pos = global_position
	if order == Order.FOLLOW and global_position.distance_to(p.global_position) > 25.0 and target == null:
		_stuck_t += delta
		if _stuck_t > 3.0:
			_stuck_t = 0.0
			global_position = p.global_position + Vector3(1.0, 0.2, 1.0)
	else:
		_stuck_t = 0.0


var _path := PackedVector3Array()
var _path_index := 0
var _path_t := 0.0


# Segue il percorso A* del grafo di navigazione quando la mappa ne espone uno
# (gruppo "nav_graph"); il waypoint successivo sostituisce la mira diretta,
# cosi' porte e corridoi non vengono attraversati a caso.
func _nav_point(point: Vector3, delta: float) -> Vector3:
	# Via diretta libera: niente percorso, si va dritti (evita giri strani).
	var direct := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.9, point + Vector3.UP * 0.9)
	if get_world_3d().direct_space_state.intersect_ray(direct).is_empty():
		_path = PackedVector3Array()
		return point
	var nav := get_tree().get_first_node_in_group("nav_graph")
	if nav == null or not nav.has_method("nav_find_path"):
		return point
	_path_t -= delta
	if _path_t <= 0.0 or _path.is_empty():
		_path_t = 0.5
		_path = nav.call("nav_find_path", global_position, point)
		_path_index = 0
	if _path.is_empty():
		return point
	while _path_index < _path.size() and global_position.distance_to(_path[_path_index]) < 0.7:
		_path_index += 1
	return _path[_path_index] if _path_index < _path.size() else point


func _move_toward_point(point: Vector3, speed: float, delta: float) -> void:
	point = _nav_point(point, delta)
	var dir := Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)
	if dir.length() < 0.05:
		return
	dir = dir.normalized()
	# Evita i nemici in movimento davanti al percorso: sterza lateralmente
	# quando uno è vicino e nella direzione di marcia (oltre alla separazione).
	var avoid := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("enemy"):
		if not (n is Node3D):
			continue
		var away: Vector3 = global_position - (n as Node3D).global_position
		away.y = 0.0
		var l := away.length()
		if l > 0.01 and l < 2.5 and (-away / l).dot(dir) > 0.4:
			avoid += Vector3(-dir.z, 0.0, dir.x) * (1.0 if away.cross(dir).y > 0.0 else -1.0) * (2.5 - l) * 0.6
	# Non intralciare il giocatore: se ci puntano addosso, fatti da parte.
	var pl := _player_node()
	if pl != null:
		var to_me: Vector3 = global_position - pl.global_position
		to_me.y = 0.0
		var dl := to_me.length()
		var pv: Vector3 = pl.get("velocity") if pl.get("velocity") != null else Vector3.ZERO
		if dl < 1.5 and dl > 0.01 and pv.dot(-to_me.normalized()) > 0.5:
			avoid += Vector3(-to_me.z, 0.0, to_me.x).normalized() * (1.5 - dl) * 1.5
	velocity.x = dir.x * speed + avoid.x
	velocity.z = dir.z * speed + avoid.z
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, 8.0 * delta))
	if is_on_wall():
		var side := Vector3(-dir.z, 0.0, dir.x) * (1.0 if _formation_index % 2 == 0 else -1.0)
		velocity.x += side.x * speed * 0.7
		velocity.z += side.z * speed * 0.7
	# Separazione: non incollarsi ai compagni ne' ai nemici.
	var push := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("party_member"):
		if n == self or not (n is Node3D):
			continue
		var away: Vector3 = global_position - (n as Node3D).global_position
		away.y = 0.0
		var l := away.length()
		if l > 0.01 and l < 1.2:
			push += away.normalized() * (1.2 - l)
	for n in get_tree().get_nodes_in_group("enemy"):
		if not (n is Node3D):
			continue
		var away2: Vector3 = global_position - (n as Node3D).global_position
		away2.y = 0.0
		var l2 := away2.length()
		if l2 > 0.01 and l2 < 1.8:
			push += away2.normalized() * (1.8 - l2)
	velocity.x += push.x * 2.5
	velocity.z += push.z * 2.5


func _scout_point(p: Node3D) -> Vector3:
	var ang := randf() * TAU
	var r := randf_range(6.0, 14.0)
	return p.global_position + Vector3(cos(ang), 0.0, sin(ang)) * r


func _hold_and_guard(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if target != null and is_instance_valid(target):
		_aim_at(target.global_position)


func _hurt_ally() -> Node3D:
	var best: Node3D = null
	var best_hp := 0.99
	var p := _player_node()
	if p != null:
		var hp := float(p.get("health")) / maxf(1.0, float(p.get("max_health")))
		if hp < best_hp:
			best_hp = hp
			best = p as Node3D
	var party := _party()
	if party == null:
		return null
	for m in party.get("members"):
		if m == self:
			continue
		var ratio := float(m.health) / maxf(1.0, float(m.profile.max_health))
		if ratio < best_hp:
			best_hp = ratio
			best = m
	# Il disponibile all'aiuto interviene anche su feriti meno gravi.
	return best if best_hp < 0.6 + _trait(&"helpfulness") * 0.2 else null


func _heal_ally(ally: Node3D) -> void:
	if _heal_cd > 0.0:
		return
	_heal_cd = 1.0
	if ally is PartyMember and (ally as PartyMember).downed:
		(ally as PartyMember).revive(40)   # priorità: rimettere in piedi il compagno
	elif ally.has_method("heal"):
		ally.call("heal", 6)
	elif ally.has_method("take_damage"):
		var cur := int(ally.get("health"))
		var mx := int(ally.get("max_health"))
		if cur < mx:
			ally.set("health", mini(mx, cur + 6))
	_bark("support")


# --- Copertura --------------------------------------------------------------

func _find_cover() -> void:
	_has_cover = false
	if target == null or not is_instance_valid(target):
		return
	var enemy_pos := target.global_position + Vector3(0.0, 1.0, 0.0)
	var best := Vector3.ZERO
	var best_d := INF
	for i in range(8):
		var ang := TAU * float(i) / 8.0
		var cand := global_position + Vector3(cos(ang), 0.0, sin(ang)) * 2.6
		var to_cand := cand + Vector3(0.0, 1.0, 0.0)
		var q := PhysicsRayQueryParameters3D.create(enemy_pos, to_cand)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			var d := global_position.distance_squared_to(cand)
			if d < best_d:
				best_d = d
				best = cand
	if best_d < INF:
		_has_cover = true
		_cover_point = best
		_cover_t = 1.0


# --- Danno, cura, battute ----------------------------------------------------

func take_damage(amount: int, source_kind: StringName = &"") -> void:
	if amount <= 0 or downed:
		return
	# Fuoco amico del giocatore: non annulla del tutto (coerenza col resto del
	# gioco) ma pesa il 20% e il compagno si lamenta.
	if source_kind == &"pistol" or source_kind == &"fists" or source_kind == &"pump_shotgun":
		amount = maxi(1, int(round(float(amount) * 0.2)))
		_bark("friendly")
	health = maxi(0, health - amount)
	_under_fire_until = Time.get_ticks_msec() + 2500
	health_changed.emit(health, profile.max_health if profile != null else 100)
	_bark("hurt")
	if order == Order.FOLLOW and health < 35:
		_bark("support")
	if health > 0 and _visual != null:
		_visual.play_oneshot(["hit"])
	if health <= 0:
		_go_down()


func heal(amount: int) -> void:
	var mx := profile.max_health if profile != null else 100
	health = mini(mx, health + amount)
	health_changed.emit(health, mx)


# Abbattuto ma vivo: resta a terra, può essere rianimato entro il timeout.
func _go_down() -> void:
	if _visual != null:
		_visual.play_oneshot(["death"])
	downed = true
	health = 0
	_downed_until = Time.get_ticks_msec() + DOWNED_TIMEOUT_MSEC
	_bark("down")
	health_changed.emit(0, profile.max_health if profile != null else 100)
	var fb := get_tree().root.get_node_or_null("UIFeedback")
	if fb != null:
		fb.call("notify_story", (profile.display_name if profile != null else "COMPAGNO").to_upper() + ": A TERRA! (E per rianimarlo)", "party_down")


func revive(amount: int = DOWNED_REVIVE_HEALTH) -> void:
	if not downed:
		return
	downed = false
	if _visual != null:
		_visual.resume_locomotion()
	var mx := profile.max_health if profile != null else 100
	health = mini(mx, amount)
	health_changed.emit(health, mx)
	_bark("support")


func _final_death() -> void:
	_bark("down")
	var party := _party()
	if party != null:
		party.call("remove_member", self)


func _bark(category: String) -> void:
	var party := _party()
	if party == null:
		return
	# Frequenza per personalita': i socievoli parlano spesso, i riservati poco
	# (danno e caduta passano sempre: sono informazioni, non colore).
	if category != "hurt" and category != "down" and randf() > 0.35 + _trait(&"sociability") * 0.65:
		return
	var text: String = party.get("dialogue").pick_line(self, category)
	if text != "":
		bark_requested.emit(text)
		_play_voice(category)


# Voce reale se caricata dall'utente in assets/audio/voci/party/
# (<id>_<categoria>.wav|ogg|mp3, vedi VOICE_PARTY_DIR), altrimenti blip sintetico.
func _play_voice(category: String) -> void:
	if _voice == null or profile == null:
		return
	var base := VOICE_PARTY_DIR + "%s_%s.wav" % [profile.id, category]
	var real := GamePaths.resolve_sfx(base)
	if real != "":
		_voice.stream = load(real) as AudioStream
		_voice.pitch_scale = randf_range(0.97, 1.03)
	else:
		_voice.stream = AmbienceSynth.make_one_shot(&"blip")
		# Intonazioni distinte per categoria finché non ci sono le voci vere.
		var cat_pitch := {"combat": 1.15, "reload": 1.05, "hurt": 0.8, "support": 0.95, "down": 0.7, "command": 1.0, "ambient": 0.9}
		_voice.pitch_scale = (0.9 + _trait(&"sociability") * 0.25) * float(cat_pitch.get(category, 1.0))
	_voice.play()


# Unica sede dell'etichetta ordine (usata da HUD, telefono e F9).
static func order_name(order: int) -> String:
	match order:
		Order.FOLLOW: return "SEGUITEMI"
		Order.HOLD: return "MANTENERE LA POSIZIONE"
		Order.COVER: return "CERCA COPERTURA"
		Order.ATTACK: return "CONCENTRATE IL FUOCO"
		Order.REGROUP: return "RIUNITEVI"
		Order.ASSIST: return "ASSISTENZA"
		Order.SCOUT: return "PERLUSTRA"
	return "ORDINE"
