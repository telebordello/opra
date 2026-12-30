class_name StoryNpc
extends StaticBody3D

# Personaggio rudimentale con cui parlare (F). Compare dopo i primi cinque nemici.
# - "roger": Roger Waters, dice le sue battute (a rotazione).
# - "lucio": Lucio Corsi. Al primo dialogo si apre la finestrella che spiega la sua abilita' (come per
#   Aldo); poi ogni volta che gli parli (F) ti suona un pezzo e abbassa lo sfaso. Ricarica: CALM_COOLDOWN.
# - "aldo": Aldo Bellanca. Dopo due dialoghi generici propone la battaglia a soglie di marmo:
#   il gioco va in pausa con la schermata dei suoi attacchi, poi la sfida parte. Le soglie si
#   schivano; durante la sfida si puo' colpirlo con le armi: a vita zero si arrende.

const DISPLAY_NAMES := {&"aldo": "Aldo Bellanca", &"roger": "Roger Waters", &"lucio": "Lucio Corsi", &"turiddu": "Turiddu Scanzu"}
const VOICE_DIRS := {&"aldo": GamePaths.VOICE_ALDO_DIR, &"roger": GamePaths.VOICE_ROGER_DIR, &"lucio": GamePaths.VOICE_LUCIO_DIR, &"turiddu": GamePaths.VOICE_TURIDDU_DIR}
const MODEL_SCALE := 0.45   # fallback se non si trova il giocatore (vecchia citta', player 0.64 m)
# Modello GLB per ogni NPC di storia (tutti con clip idle/locomozione incluse).
# Il personaggio giocabile non ha modello: lo fornira' l'utente.
const MODEL_PATHS := {
	&"aldo": "res://assets/models/characters/psx/syndicate-psx-sampler/models/sy_boss/sy_boss_skin0.glb",
	&"lucio": "res://assets/models/characters/psx/csaf-low-poly-characters/models/pg_butler/pg_butler_skin0.glb",
	&"roger": "res://assets/models/characters/psx/csaf-low-poly-characters/models/ct_tourist/ct_tourist_skin0.glb",
	&"turiddu": "res://assets/models/characters/psx/speakeasy-gangster/model.glb",
}
# Dialoghi: chiavi in locale/testi.csv (ogni lista e' un dialogo, le righe si leggono una dopo l'altra)
const ROGER_TALKS := [["ROGER_L1", "ROGER_L2"], ["ROGER_L3"], ["ROGER_L4", "ROGER_L5"]]
const ALDO_TALKS := [["ALDO_L1", "ALDO_L2"], ["ALDO_L3"], ["ALDO_L4"]]   # il terzo introduce la sfida
const LUCIO_INTRO := ["LUCIO_L1", "LUCIO_L2"]
const CALM_AMOUNT := 0.4          # quanto abbassa lo sfaso (0..1)
const CALM_COOLDOWN := 25000      # millisecondi tra un pezzo e l'altro
const TALK_RANGE := 2.0
const THROW_RANGE := 35.0
const THROW_EVERY := 2.4
const SLAB_DAMAGE := 8
const MAX_HEALTH := 60

var kind: StringName = &"aldo"
var player: Player
var arm_r: Node3D
var head: Node3D
var _visual: CharacterModel
var near := false
var fighting := false
var health := MAX_HEALTH
var throw_timer := 1.5
var talk_index := 0
var busy := false
var info_shown := false
var calm_ready_at := 0
# Gli NPC non reagiscono sempre in modo perfettamente continuo: ogni tanto esitano.
var idle_clock := 0.0
var idle_pause_left := 0.0
var next_idle_pause := 4.0
var idle_phase := 0.0


func _ready() -> void:
	add_to_group("story_npc")
	scale = Vector3.ONE * _scale_matched_to_player()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	shape.shape = cap
	shape.position.y = 0.85
	add_child(shape)
	if MODEL_PATHS.has(kind) and _attach_model(str(MODEL_PATHS[kind])):
		pass
	elif kind == &"aldo":
		_build_model(Color(0.50, 0.22, 0.42), Color(0.28, 0.20, 0.34), Color(0.78, 0.62, 0.58))
	elif kind == &"lucio":
		_build_model(Color(0.72, 0.52, 0.22), Color(0.88, 0.76, 0.42), Color(0.85, 0.70, 0.64))   # giacca dorata, capelli biondi
	else:
		_build_model(Color(0.12, 0.09, 0.17), Color(0.72, 0.64, 0.86), Color(0.78, 0.62, 0.55))
	# Nome sopra la testa, sempre rivolto verso la camera
	var tag := Label3D.new()
	tag.text = _display_name()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.pixel_size = 0.012
	tag.outline_size = 10
	tag.modulate = NoirTokens.OCRA
	tag.position = Vector3(0.0, 1.95, 0.0)
	add_child(tag)


# Scala radice ABBINATA al giocatore presente in scena: nel Sanatorio il
# player e' scalato x2.25 (capsula effettiva 1.8 m), fissare 0.45 rendeva gli
# NPC grandi la meta' del protagonista. Fallback: MODEL_SCALE (vecchia citta').
func _scale_matched_to_player() -> float:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return MODEL_SCALE
	return clampf(0.8 * p.scale.y / 1.7, 0.25, 3.0)


# Evoca Roger in una scena: crea lo StoryNpc con kind "roger" (nome, dialogo
# e collisione invariati), lo aggiunge a host e lo posiziona nel punto globale
# indicato. Il kind va impostato prima di add_child, come in _ready.
static func spawn_roger(host: Node, at: Vector3) -> StoryNpc:
	var roger := StoryNpc.new()
	roger.kind = &"roger"
	host.add_child(roger)
	roger.global_position = at
	return roger


# Modello GLB tramite CharacterModel. I pivot head/arm_r restano nodi vuoti:
# head continua a scandire il ritmo idle in _process e arm_r il tween del
# lancio, ma il gesto visibile lo fanno le ossa del GLB (play_throw usa la
# clip di pugno). Nessun mesh e' agganciato ai pivot.
func _attach_model(path: String) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var packed := load(path) as PackedScene
	if packed == null:
		return false
	var visual := CharacterModel.new()
	# Altezza della capsula di collisione (1.7) in unita' locali: la radice e'
	# gia' scalata da MODEL_SCALE, quindi il modello combacia col collider.
	visual.target_height = 1.7
	# Il GLB guarda +Z; StoryNpc ruota assumendo -Z in avanti (standard Godot).
	visual.yaw_offset_deg = 180.0
	visual.add_child(packed.instantiate())
	add_child(visual)
	_visual = visual
	head = Node3D.new()
	head.position = Vector3(0.0, 1.5, 0.0)
	add_child(head)
	arm_r = Node3D.new()
	arm_r.position = Vector3(0.25, 1.3, 0.0)
	add_child(arm_r)
	return true


func _build_model(coat: Color, hair: Color, skin: Color) -> void:
	var legs := coat.darkened(0.4)
	PlayerSkins.part(self, PlayerSkins.box(Vector3(0.36, 0.55, 0.22)), coat, Vector3(0.0, 1.05, 0.0))
	for x in [-0.09, 0.09]:
		PlayerSkins.part(self, PlayerSkins.box(Vector3(0.15, 0.75, 0.17)), legs, Vector3(x, 0.38, 0.0))
	PlayerSkins.part(self, PlayerSkins.box(Vector3(0.1, 0.5, 0.1)), coat, Vector3(-0.25, 1.05, 0.0))
	arm_r = Node3D.new()
	arm_r.position = Vector3(0.25, 1.3, 0.0)
	add_child(arm_r)
	PlayerSkins.part(arm_r, PlayerSkins.box(Vector3(0.1, 0.5, 0.1)), coat, Vector3(0.0, -0.22, 0.0))
	head = Node3D.new()
	head.position = Vector3(0.0, 1.5, 0.0)
	add_child(head)
	PlayerSkins.part(head, PlayerSkins.ball(0.15), skin, Vector3.ZERO)
	PlayerSkins.part(head, PlayerSkins.box(Vector3(0.28, 0.07, 0.28)), hair, Vector3(0.0, 0.13, 0.0))


func _display_name() -> String:
	return DISPLAY_NAMES.get(kind, "?")


func _say(key: String) -> void:
	if player != null and not DialogueBox.is_open:
		await _talk([key])


func _process(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
		return
	idle_phase += delta
	idle_clock += delta
	if idle_pause_left > 0.0:
		idle_pause_left = maxf(0.0, idle_pause_left - delta)
	elif idle_clock >= next_idle_pause:
		idle_pause_left = randf_range(0.22, 0.55)
		idle_clock = 0.0
		next_idle_pause = randf_range(3.8, 7.2)
	if idle_pause_left <= 0.0:
		head.position.y = 1.5 + sin(idle_phase * 1.7) * 0.006
		head.rotation.z = sin(idle_phase * 0.63) * 0.008
	else:
		# Durante l'esitazione resta quasi immobile, ma non diventa una statua perfetta.
		head.rotation.z = lerpf(head.rotation.z, 0.0, delta * 2.0)
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	if to_p.length() > 0.1 and idle_pause_left <= 0.0:
		rotation.y = lerp_angle(rotation.y, atan2(-to_p.x, -to_p.z), delta * 2.8)
	if DialogueBox.is_open or busy:
		return
	var now_near := not player.is_dead and to_p.length() <= TALK_RANGE and _is_closest(to_p.length())
	if now_near != near:
		near = now_near

	if near and Input.is_action_just_pressed("interact"):
		_interact()
	if fighting:
		if player.is_dead:
			fighting = false
			return
		throw_timer -= delta
		if throw_timer <= 0.0 and to_p.length() < THROW_RANGE:
			throw_timer = THROW_EVERY
			_throw_slab()


# Solo il personaggio piu' vicino al giocatore risponde alla F (cosi' parlare con Roger
# non fa avanzare i dialoghi di Aldo, e viceversa)
func _is_closest(my_dist: float) -> bool:
	for other in get_tree().get_nodes_in_group("story_npc"):
		if other != self and (other as Node3D).global_position.distance_to(player.global_position) < my_dist:
			return false
	return true


func _talk(keys: Array) -> void:
	var texts: Array = []
	for k in keys:
		texts.append(tr(k))
	var box := DialogueBox.get_box(self)
	box.open(_display_name(), texts, player, VOICE_DIRS.get(kind, ""))
	await box.closed


func _interact() -> void:
	var box := DialogueBox.get_box(self)
	if Time.get_ticks_msec() - box.closed_msec < 300:
		return   # la F che ha chiuso il dialogo non ne apre uno nuovo
	busy = true
	if kind == &"roger":
		await _talk(ROGER_TALKS[talk_index % ROGER_TALKS.size()])
		talk_index += 1
	elif kind == &"turiddu":
		_play_kind_voice()   # Turiddu: solo voce, come Lucio
	elif kind == &"lucio":
		await _lucio_interact()
	elif fighting:
		fighting = false
		health = MAX_HEALTH
		await _say("ALDO_STOP")
	elif talk_index < 2:
		await _talk(ALDO_TALKS[talk_index])
		talk_index += 1
	else:
		await _talk(ALDO_TALKS[2])
		if not info_shown:
			info_shown = true
			var screen := AttackInfoScreen.open(self)
			await screen.closed
		fighting = true
		throw_timer = 1.2
		await _say("ALDO_START")
	near = false   # cosi' il suggerimento "F - Parla" riappare
	busy = false


# Lucio: niente riquadro di dialogo, parla solo l'audio (a caso da VOICE_LUCIO_DIR) a ogni F, e lo sfaso scende.
# Alla terza interazione si apre la finestrella con la sua abilita'; poi un pezzo ogni CALM_COOLDOWN.
func _lucio_interact() -> void:
	var n := talk_index
	talk_index += 1
	if n >= 3 and Time.get_ticks_msec() < calm_ready_at:
		return
	if n >= 3 and player.sfaso < 0.05:
		return
	_lucio_voice()
	if n == 2:
		info_shown = true
		var screen := AttackInfoScreen.open(self, &"lucio")
		await screen.closed
	player.sfaso = maxf(0.0, player.sfaso - CALM_AMOUNT)
	player.ui.update_vitals(player.money, player.drunkenness, player.sfaso)
	if info_shown:
		calm_ready_at = Time.get_ticks_msec() + CALM_COOLDOWN


func _lucio_voice() -> void:
	_play_kind_voice()


# Una battuta vocale a caso dalla cartella del personaggio (se esiste).
func _play_kind_voice() -> void:
	var path := GamePaths.random_voice_in(str(VOICE_DIRS.get(kind, "")))
	var stream := GamePaths.load_sfx(path) if path != "" else null
	if stream == null:
		return
	var a := AudioStreamPlayer.new()
	a.stream = stream
	a.bus = GameSettings.BUS_SFX
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()


# Colpito con le armi: conta solo durante il combattimento amichevole.
# Gli altri NPC reagiscono con la loro voce, mai con le battute di Aldo.
func take_damage(amount: int) -> void:
	if kind != &"aldo":
		_play_kind_voice()
		return
	if not fighting:
		_say("ALDO_HIT")
		return
	health -= amount
	if is_instance_valid(_visual):
		_visual.play_oneshot(["hit"])
	if health <= 0:
		fighting = false
		health = MAX_HEALTH
		_say("ALDO_DEFEAT")


# La soglia di marmo vola verso il punto dove si trovava il giocatore: si puo' schivare
func _throw_slab() -> void:
	if is_instance_valid(_visual):
		_visual.play_throw()   # clip del modello se c'è, altrimenti finta procedurale
	if arm_r != null:
		var arm := create_tween()
		arm.tween_property(arm_r, "rotation:x", -2.0, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		arm.tween_property(arm_r, "rotation:x", 0.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var slab := Node3D.new()
	PlayerSkins.part(slab, PlayerSkins.box(Vector3(0.8, 0.12, 0.5)), Color(0.88, 0.88, 0.84), Vector3.ZERO)
	get_tree().current_scene.add_child(slab)
	slab.global_position = global_position + Vector3(0.0, 1.3, 0.0)
	var target := player.global_position + Vector3(0.0, 1.0, 0.0)
	var time := maxf(slab.global_position.distance_to(target) / 14.0, 0.2)
	var tw := slab.create_tween()
	tw.set_parallel(true)
	tw.tween_property(slab, "global_position", target, time)
	tw.tween_property(slab, "rotation", Vector3(0.5, PI, 0.25), time)
	tw.chain().tween_callback(_slab_landed.bind(slab, target))


func _slab_landed(slab: Node3D, target: Vector3) -> void:
	if is_instance_valid(player) and not player.is_dead and player.global_position.distance_to(target - Vector3(0.0, 1.0, 0.0)) < 1.4:
		if player.health > 15:
			player.take_damage(SLAB_DAMAGE)
	slab.queue_free()
