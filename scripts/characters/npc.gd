class_name Npc
extends Node3D

# Personaggio seduto con cui parlare: vicino a lui compare "F - Parla" e premendo F parte un audio.
# Cambia l'audio da "voice_path" nell'Inspector.
# Oltre al dialogo: percepisce (vista/udito) e reagisce a stati
# (ROUTINE -> NOTICE -> INVESTIGATE -> ALERT -> RECOVER), vedi _perceive/_act.

@export_file("*.wav", "*.ogg", "*.mp3") var voice_path: String = GamePaths.SFX_NPC
@export var interact_distance: float = 2.5
@export var prompt_text: String = "PROMPT_TALK"
@export var profile: NpcProfile

enum State { ROUTINE, NOTICE, INVESTIGATE, ALERT, RECOVER }

var state: int = State.ROUTINE
var _state_time := 0.0
var _stimulus_pos := Vector3.ZERO
var _has_stimulus := false
var _last_stimulus_msec := 0
var _seen_player := false
var _vision_timer := 0.0
var _home_pos := Vector3.ZERO
var _home_yaw := 0.0
var _flee_left := 0.0
var _voice_ready_msec := 0

var voice: AudioStreamPlayer3D
var player: Player

var head: MeshInstance3D
var idle_clock := 0.0
var idle_pause_left := 0.0
var next_idle_pause := 5.0
var idle_phase := 0.0
# Fase 6: stimoli strutturati, reazioni per profilo, conversazioni.
var last_stimulus: Dictionary = {}
var _last_stimulus_id := 0
var _pending_stim: Dictionary = {}
var _pending_at_msec := 0
var _crouch_k := 0.0
var _glance_left := 0.0
var _chain_at_msec := 0
var _chain_stim: Dictionary = {}
var _last_bark := ""
var _blip_player: AudioStreamPlayer3D
var _conv_partner: Npc = null
var _conv_until_msec := 0
var _conv_next_msec := 0
var _conv_line := 0
var _conv_turn_id := 0
var _conv_check_left := randf_range(1.0, 3.0)
var _base_scale := 0.8   # abbinata al giocatore in _ready (scala del mondo)
static var _area_bark_ready := {}
static var _pair_conv_ready := {}

# Battute da Cinebordello (js/data.js, frasi celebri di San Cataldo):
# siciliano volgare diretto dalla fonte, per archetipo di profilo.
const BARKS_ALERT := {
	"curioso": ["Mah! Pirchì? Boh...", "Chi minghia è un MASCALZONE"],
	"pauroso": ["Quando vedo la divisa mi arrassu di cursa", "Tranquillu è cu è murtu"],
	"guardia": ["A ti t'h e dari lignati, ma dopo però", "Ti lassu i' n terra pi vittima"],
	"aggressore": ["Si u sticchiu è duci a minghia ietta vuci", "Chi minghia t'he dà lignati arrà?"],
	"eccentrico": ["Interroga la Sibilla umana e ti risponderà", "Resta un discorso della nostra ipotetica fantasia"],
}
const BARKS_NOTICE := {
	"curioso": ["Fonti? Ti u dicu i", "Mah! Pirchì? Boh..."],
	"pauroso": ["A viju talemente niura ca un la viju", "Non c'è anima viva (Carabiniere al Cimitero)"],
	"guardia": ["Ni vidimu ai tri e mezza au Principi", "Comandi! Adduma ssu Johnson"],
	"aggressore": ["Bastardo purosangue", "Ehhii allorua te li fai i cazzi toi"],
	"eccentrico": ["La vita è bella quando dura poco", "Ogni Napoleone ha la sua Elba"],
}
const CONV_LINES := [
	"Du a pinsanu e l'antru a dici",
	"Amunì ca cangiamu pista",
	"Nuci e cruci",
	"Non bevo, non fumo e non dico parolacce",
	"Sin dagli albori, i era sciarriatu cu u signuri",
	"Chi cerca trova e chi trova se le cercata",
	"Vizi e virtù",
	"Si nasci tunnu un po mori quatratu",
]


# Scala radice abbinata al giocatore (come StoryNpc/Party): nel Sanatorio e
# nella mappa test il player e' x2.25, un 0.8 fisso rendeva gli NPC nani.
func _scale_matched_to_player() -> float:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return 0.8
	return clampf(0.8 * p.scale.y / 1.7, 0.25, 3.0)


func _ready() -> void:
	add_to_group("npc")
	add_to_group("npc_perception")
	if profile == null:
		profile = NpcProfile.new()
	_home_pos = global_position
	_home_yaw = rotation.y
	_vision_timer = randf() * 0.15
	_base_scale = _scale_matched_to_player()
	scale = Vector3.ONE * _base_scale
	_build_model()
	voice = AudioStreamPlayer3D.new()
	voice.bus = GameSettings.BUS_SFX
	voice.position = Vector3(0.0, 0.7, 0.0)
	voice.max_distance = 15.0
	add_child(voice)
	voice.stream = GamePaths.load_sfx(voice_path)
	_blip_player = AudioStreamPlayer3D.new()
	_blip_player.bus = GameSettings.BUS_SFX
	_blip_player.stream = AmbienceSynth.make_one_shot(&"blip")
	_blip_player.position = Vector3(0.0, 0.7, 0.0)
	_blip_player.max_distance = 15.0
	_blip_player.volume_db = -14.0
	add_child(_blip_player)


func _process(delta: float) -> void:
	# Respiro quasi impercettibile, interrotto da brevi pause innaturali.
	idle_phase += delta
	idle_clock += delta
	if idle_pause_left > 0.0:
		idle_pause_left = maxf(0.0, idle_pause_left - delta)
	elif idle_clock >= next_idle_pause:
		idle_pause_left = randf_range(0.18, 0.48)
		idle_clock = 0.0
		next_idle_pause = randf_range(4.0, 8.0)
	scale = Vector3(_base_scale, _base_scale * (1.0 - 0.22 * _crouch_k), _base_scale)
	if idle_pause_left <= 0.0:
		head.position.y = (0.6 + sin(idle_phase * 1.6) * 0.004) * (1.0 - 0.15 * _crouch_k)
		head.rotation.z = sin(idle_phase * 0.55) * 0.006
		_apply_gesture()

	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
		if player == null:
			return
	var near := not player.is_dead and global_position.distance_to(player.global_position) <= interact_distance

	if near and Input.is_action_just_pressed("interact"):
		_speak(2)

	_update_pending()
	_perceive(delta)
	_act(delta)
	_update_chain()
	_conv_check_left -= delta
	if _conv_check_left <= 0.0:
		_conv_check_left = randf_range(2.5, 4.5)
		if state == State.ROUTINE:
			try_start_conversation(false)
	_update_conversation()


func _apply_gesture() -> void:
	if profile == null:
		return
	match profile.gesture_kind:
		&"look_around":
			head.rotation.y = sin(idle_phase * 0.35) * 0.4
			head.rotation.x = sin(idle_phase * 0.5) * 0.05
		&"agitato":
			head.rotation.y = sin(idle_phase * 2.2) * 0.18
			head.rotation.x = absf(sin(idle_phase * 3.1)) * 0.08
		&"tap":
			var gate := 1.0 if sin(idle_phase * 0.7) > 0.3 else 0.0
			head.rotation.x = maxf(0.0, sin(idle_phase * 7.0)) * 0.07 * gate
			head.rotation.y = sin(idle_phase * 0.8) * 0.12
		&"stare":
			head.rotation.y *= 0.9
			head.rotation.x = 0.03 + sin(idle_phase * 0.4) * 0.015
		_:
			head.rotation.y = sin(idle_phase * 0.3) * 0.08
			head.rotation.x = 0.04 + sin(idle_phase * 0.9) * 0.04


func state_name() -> String:
	return ["ROUTINE", "NOTICE", "INVESTIGATE", "ALERT", "RECOVER"][clampi(state, 0, 4)]


func _speak(prio: int = 2, text: String = "") -> void:
	if voice == null or voice.stream == null:
		return
	var now := Time.get_ticks_msec()
	if now < _voice_ready_msec:
		return
	if not text.is_empty():
		if text == _last_bark:
			return
		var area_key := Vector2i(roundi(global_position.x / 12.0), roundi(global_position.z / 12.0))
		if now < int(_area_bark_ready.get(area_key, 0)):
			return
		_area_bark_ready[area_key] = now + 4000
		_last_bark = text

	var pitch := 0.9 + float(get_instance_id() % 7) * 0.05
	if AudioDirector.claim(voice.stream.get_length() / pitch, prio):
		voice.pitch_scale = pitch
		voice.play()
		_voice_ready_msec = now + int(profile.voice_cooldown_sec * 1000.0)


# --- Percezione e stati (T3.1) ---------------------------------------------
# Vista: cono + distanza + linea di vista (raycast), controllata ogni 0.15 s.
# Udito: receive_noise() chiamato da gun.gd a ogni sparo, con occlusione muro.
# L'NPC non sa nulla di cio' che non puo' percepire: solo stimoli datati.

func _eye_pos() -> Vector3:
	return global_position + Vector3(0.0, 0.55, 0.0)


func _los_clear(to_pos: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(_eye_pos(), to_pos)
	if player != null:
		q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var hp: Vector3 = hit["position"]
	return _eye_pos().distance_to(hp) >= _eye_pos().distance_to(to_pos) - 0.4


func receive_noise(from_pos: Vector3, intensity: float) -> void:
	receive_stimulus(WorldStimulus.make(&"gunshot", from_pos, intensity))


func receive_stimulus(stim: Dictionary) -> void:
	if profile == null or not DebugLog.npc_reactions_enabled:
		return
	var visited: Array = stim.get("visited", [])
	if visited.has(get_instance_id()):
		return
	# Ritardo di reazione per profilo (l'eccentrico ci pensa un attimo).
	var delay := profile.reaction_delay_sec
	if delay > 0.01:
		_pending_stim = stim.duplicate()
		_pending_at_msec = Time.get_ticks_msec() + int(delay * 1000.0)
		return
	_apply_stimulus(stim)


func _update_pending() -> void:
	if _pending_at_msec > 0 and Time.get_ticks_msec() >= _pending_at_msec:
		var stim := _pending_stim
		_pending_at_msec = 0
		_pending_stim = {}
		_apply_stimulus(stim)


func _heat_at(pos: Vector3) -> float:
	var heat_node := get_tree().get_first_node_in_group("world_heat")
	if heat_node != null and heat_node.has_method("heat_at"):
		return float(heat_node.call("heat_at", pos))
	return 0.0


func _apply_stimulus(stim: Dictionary) -> void:
	if profile == null:
		return
	var kind := StringName(str(stim.get("type", "gunshot")))
	var from_pos: Vector3 = stim.get("position", Vector3.ZERO)
	var intensity := float(stim.get("intensity", 1.0))
	var source_id := int(stim.get("source_id", 0))
	var now := Time.get_ticks_msec()
	# Raffica dallo stesso tiratore: aggiorna la posizione nota, non ri-scatta tutto.
	if source_id != 0 and source_id == _last_stimulus_id and now - _last_stimulus_msec < 1500:
		_stimulus_pos = from_pos
		_last_stimulus_msec = now
		last_stimulus = stim.duplicate()
		return
	var dist := global_position.distance_to(from_pos)
	var radius := profile.hearing_radius * intensity
	if kind == &"explosion":
		radius *= 1.4
	if dist > radius:
		return
	var strength := 1.0 - dist / radius
	if not _los_clear(from_pos):
		strength *= 0.3
	var heat := _heat_at(global_position)
	var notice_thr := maxf(0.05, profile.notice_threshold - heat * 0.12)
	var alert_thr := maxf(notice_thr + 0.05, profile.alert_threshold - heat * 0.15)
	if strength < notice_thr:
		return
	_last_stimulus_id = source_id
	_stimulus_pos = from_pos
	_has_stimulus = true
	_last_stimulus_msec = now
	last_stimulus = stim.duplicate()
	_end_conversation()
	DebugLog.push(&"npc", "%s %s str %.2f heat %.2f" % [profile.display_name, String(kind), strength, heat])
	if strength >= alert_thr:
		_enter_state(State.ALERT)
	elif state == State.ROUTINE:
		_enter_state(State.NOTICE)


func _perceive(delta: float) -> void:
	_vision_timer -= delta
	if _vision_timer > 0.0:
		return
	_vision_timer = 0.15
	_seen_player = false
	if player == null or player.is_dead:
		return
	var to_player: Vector3 = player.global_position - global_position
	var dist := to_player.length()
	if dist > profile.vision_radius:
		return
	var dir_flat := Vector3(to_player.x, 0.0, to_player.z)
	if dir_flat.length() < 0.001:
		return
	dir_flat = dir_flat.normalized()
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var angle := rad_to_deg(fwd.angle_to(dir_flat))
	if angle > profile.vision_cone_deg * 0.5 and dist > profile.personal_space:
		return
	if not _los_clear(player.global_position + Vector3(0.0, 0.6, 0.0)):
		return
	_seen_player = true
	# Vista fresca: la posizione nota si aggiorna solo mentre lo vedi davvero.
	_stimulus_pos = player.global_position
	_has_stimulus = true
	_last_stimulus_msec = Time.get_ticks_msec()
	last_stimulus = {"type": "seen", "position": player.global_position}
	if state == State.ROUTINE:
		_enter_state(State.NOTICE)


func _enter_state(next: int) -> void:
	if next == state:
		return
	state = next
	_state_time = 0.0
	if next != State.ROUTINE:
		_end_conversation()
	if next == State.NOTICE:
		_glance_left = 0.35
		var notice_lines: Array = BARKS_NOTICE.get(profile.display_name, []) if profile != null else []
		if not notice_lines.is_empty() and randf() < 0.6:
			_speak(2, str(notice_lines[randi() % notice_lines.size()]))
	if state == State.ALERT:
		var alert_lines: Array = BARKS_ALERT.get(profile.display_name, []) if profile != null else []
		if not alert_lines.is_empty():
			_speak(1, str(alert_lines[randi() % alert_lines.size()]))
		else:
			_speak(1)
		if profile != null and profile.flee_on_alert:
			_flee_left = profile.flee_distance
		# Catena controllata: 1 hop, ritardo 0.4s, visited anti-rimbalzo.
		if profile != null and profile.chain_alert and int(last_stimulus.get("hops", 0)) == 0:
			var chain := WorldStimulus.make(&"npc_alert", global_position, 1.2, get_instance_id(), 1, ["chain"])
			(chain["visited"] as Array).append(get_instance_id())
			_chain_stim = chain
			_chain_at_msec = Time.get_ticks_msec() + 400


func _stimulus_age_sec() -> float:
	if not _has_stimulus:
		return INF
	return (Time.get_ticks_msec() - _last_stimulus_msec) / 1000.0


func _yaw_toward(point: Vector3, rate: float, delta: float) -> void:
	var dir: Vector3 = point - global_position
	dir.y = 0.0
	if dir.length() < 0.001:
		return
	dir = dir.normalized()
	var desired := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, desired, minf(1.0, rate * delta))


func _act(delta: float) -> void:
	_state_time += delta
	_glance_left = maxf(0.0, _glance_left - delta)
	var crouch_target := 1.0 if (state == State.ALERT and profile != null and profile.crouch_on_alert) else 0.0
	_crouch_k = move_toward(_crouch_k, crouch_target, delta * 3.0)
	var stale := _stimulus_age_sec() > profile.recover_after
	match state:
		State.ROUTINE:
			rotation.y = lerp_angle(rotation.y, _home_yaw, minf(1.0, 1.5 * delta))
			# Spazio personale: fa un passo indietro se il giocatore gli e' addosso.
			if profile != null and profile.retreat_personal_space and is_instance_valid(player) and not player.is_dead:
				var to_p := player.global_position - global_position
				to_p.y = 0.0
				if to_p.length() < profile.personal_space and to_p.length() > 0.01:
					_step_directional(-to_p.normalized(), 0.7 * delta)
		State.NOTICE:
			if _has_stimulus:
				_yaw_toward(_stimulus_pos, 6.0, delta)
			if _state_time > 0.7:
				_enter_state(State.INVESTIGATE if not stale else State.RECOVER)
		State.INVESTIGATE:
			if _has_stimulus:
				_yaw_toward(_stimulus_pos, 3.0, delta)
				# Guardia/aggressore: va all'ULTIMA posizione nota, non insegue in tempo reale.
				if profile != null and profile.approach_on_alert:
					_move_toward_point(_stimulus_pos, profile.approach_speed, delta, 1.0)
			if stale and state == State.INVESTIGATE:
				_enter_state(State.RECOVER)
		State.ALERT:
			if _has_stimulus:
				_yaw_toward(_stimulus_pos, 8.0, delta)
			if _flee_left > 0.0 and _has_stimulus:
				_flee_step(delta)
			elif _has_stimulus and profile != null and profile.approach_on_alert and not profile.crouch_on_alert:
				_move_toward_point(_stimulus_pos, profile.approach_speed, delta, 1.1)
			elif _state_time > 2.0 and stale:
				_enter_state(State.RECOVER)
		State.RECOVER:
			rotation.y = lerp_angle(rotation.y, _home_yaw, minf(1.0, 2.0 * delta))
			var flat := Vector3(global_position.x - _home_pos.x, 0.0, global_position.z - _home_pos.z)
			if flat.length() > 0.05:
				var step: Vector3 = (Vector3(_home_pos.x, global_position.y, _home_pos.z) - global_position).normalized() * minf(0.7 * delta, flat.length())
				global_position += step
			elif absf(angle_difference(rotation.y, _home_yaw)) < 0.05:
				_enter_state(State.ROUTINE)


func _flee_step(delta: float) -> void:
	var away: Vector3 = global_position - _stimulus_pos
	away.y = 0.0
	if away.length() < 0.001:
		return
	var step_len := minf(profile.flee_speed * delta, _flee_left)
	if not _step_directional(away.normalized(), step_len):
		_flee_left = 0.0
		return
	_flee_left -= step_len


# Passo in una direzione con controllo muro davanti. False = bloccato.
func _step_directional(dir: Vector3, step_len: float) -> bool:
	if step_len <= 0.0 or dir.length() < 0.001:
		return true
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 0.5, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * 0.9)
	if not space.intersect_ray(q).is_empty():
		return false
	global_position += dir.normalized() * step_len
	return true


func _move_toward_point(point: Vector3, speed: float, delta: float, stop_dist: float) -> bool:
	var to := point - global_position
	to.y = 0.0
	var dist := to.length()
	if dist <= stop_dist or dist < 0.001:
		return false
	return _step_directional(to.normalized(), minf(speed * delta, dist - stop_dist))


func _update_chain() -> void:
	if _chain_at_msec <= 0 or Time.get_ticks_msec() < _chain_at_msec:
		return
	_chain_at_msec = 0
	var stim := _chain_stim
	_chain_stim = {}
	for node in get_tree().get_nodes_in_group("npc_perception"):
		var other := node as Node3D
		if other == null or other == self or not is_instance_valid(other):
			continue
		if global_position.distance_to(other.global_position) <= 14.0 and other.has_method("receive_stimulus"):
			other.call("receive_stimulus", stim.duplicate())


# --- Conversazioni ambientali (Fase 6, T6.4) --------------------------------

func try_start_conversation(force: bool = false) -> bool:
	if state != State.ROUTINE or profile == null:
		return false
	var now := Time.get_ticks_msec()
	if _conv_partner != null and is_instance_valid(_conv_partner) and now < _conv_until_msec:
		return true
	var partner: Npc = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("npc"):
		var cand := node as Npc
		if cand == null or cand == self or not is_instance_valid(cand):
			continue
		if cand.state != State.ROUTINE:
			continue
		var d := global_position.distance_to(cand.global_position)
		if not force and (d < 1.5 or d > 14.0):
			continue
		if force and d > 25.0:
			continue
		if d < best_d:
			best_d = d
			partner = cand
	if partner == null:
		return false
	if not force:
		if not is_instance_valid(player):
			return false
		var mid := (global_position + partner.global_position) * 0.5
		if player.global_position.distance_to(mid) > 14.0:
			return false
	var pair_key := "%d:%d" % [mini(get_instance_id(), partner.get_instance_id()), maxi(get_instance_id(), partner.get_instance_id())]
	if not force and now < int(_pair_conv_ready.get(pair_key, 0)):
		return false
	_conv_partner = partner
	_conv_until_msec = now + 13000
	_conv_next_msec = now
	_conv_line = 0
	_conv_turn_id = get_instance_id()
	partner._conv_partner = self
	partner._conv_until_msec = _conv_until_msec
	partner._conv_next_msec = _conv_next_msec
	partner._conv_line = 0
	partner._conv_turn_id = _conv_turn_id
	DebugLog.push(&"conv", "%s<->%s" % [profile.display_name, partner.profile.display_name if partner.profile != null else "?"])
	return true


func _update_conversation() -> void:
	if _conv_partner == null or not is_instance_valid(_conv_partner):
		_conv_partner = null
		return
	var now := Time.get_ticks_msec()
	if now >= _conv_until_msec or state != State.ROUTINE:
		_end_conversation()
		return
	if get_instance_id() != _conv_turn_id or now < _conv_next_msec:
		return
	var line := str(CONV_LINES[_conv_line % CONV_LINES.size()])
	_conv_line += 1
	_conv_next_msec = now + 3200
	_conv_turn_id = _conv_partner.get_instance_id()
	_conv_partner._conv_line = _conv_line
	_conv_partner._conv_next_msec = _conv_next_msec
	_conv_partner._conv_turn_id = _conv_turn_id

	if _blip_player != null:
		_blip_player.pitch_scale = 0.9 + float(get_instance_id() % 5) * 0.08
		_blip_player.play()


func _end_conversation() -> void:
	if _conv_partner != null and is_instance_valid(_conv_partner):
		var pair_key := "%d:%d" % [mini(get_instance_id(), _conv_partner.get_instance_id()), maxi(get_instance_id(), _conv_partner.get_instance_id())]
		_pair_conv_ready[pair_key] = Time.get_ticks_msec() + 25000
		_conv_partner._conv_partner = null
		_conv_partner._conv_until_msec = 0
	_conv_partner = null
	_conv_until_msec = 0


func _build_model() -> void:
	# Cassa di legno su cui e' seduto, busto, testa, barba bianca e coppola
	_part(PlayerSkins.box(Vector3(0.4, 0.22, 0.4)), "wood", Vector3(0.0, 0.11, 0.0))
	_part(PlayerSkins.box(Vector3(0.26, 0.3, 0.15)), "coat", Vector3(0.0, 0.37, 0.0))
	head = _part(PlayerSkins.ball(0.1), "skin", Vector3(0.0, 0.6, 0.0))
	_part(PlayerSkins.box(Vector3(0.14, 0.09, 0.04)), "beard", Vector3(0.0, 0.54, -0.08))
	_part(PlayerSkins.cylinder(0.1, 0.11, 0.04), "coat", Vector3(0.0, 0.69, 0.0))
	# Cosce in avanti, stinchi in giu, braccia sulle ginocchia
	for x in [-0.06, 0.06]:
		_part(PlayerSkins.box(Vector3(0.09, 0.09, 0.26)), "coat", Vector3(x, 0.27, -0.17))
		_part(PlayerSkins.box(Vector3(0.09, 0.26, 0.09)), "coat", Vector3(x, 0.13, -0.3))
	for x in [-0.17, 0.17]:
		_part(PlayerSkins.box(Vector3(0.07, 0.07, 0.24)), "coat", Vector3(x, 0.32, -0.1))


func _part(mesh: Mesh, role: String, pos: Vector3) -> MeshInstance3D:
	var node := PlayerSkins.part(self, mesh, NoirTokens.npc_color(role), pos)
	return node
