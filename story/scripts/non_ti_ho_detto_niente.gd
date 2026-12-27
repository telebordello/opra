extends StoryMissionBase

## 2. Non ti ho detto niente (demo narrativa).
## Catena: chiamata di Totò -> incontro da Lupo -> rissa in tre atti con i
## Maonzesi -> consegna dell'auto -> viaggio con la radio e la notizia della
## turista belga -> attivazione di «Porco Di, Sandrine».
## Rissa: atto 1 (agguato, 2 uomini) -> atto 2 (cambio di fronte, altri 2)
## -> atto 3 (epilogo con Totò e passaggio dell'auto). Gli atti seguono il
## conteggio kill dell'obiettivo JSON, non timer: se il giocatore scappa,
## il fronte non cambia.
## Obiettivi JSON: waypoint_reached:non_ti_ho_detto_niente, kill x4,
## vehicle_entered, radio_news_heard.

const SPOT_FRACTION := 0.5
# La rissa è divisa in due ondate. ATTACKERS resta il totale dell'obiettivo
# JSON `defeat_maonzesi` (target 4): se cambiano le ondate, cambiano insieme.
const ACT_ONE_ATTACKERS := 2
const ACT_TWO_ATTACKERS := 2
const ATTACKERS := ACT_ONE_ATTACKERS + ACT_TWO_ATTACKERS
const RADIO_MUSIC := "res://assets/audio/radio/Angelo.mp3"
const NEWS_VOICE := "res://assets/audio/su_evento/notiziario_sandrine.wav"
const NEWS_TEXT := "…interrompiamo le trasmissioni. Una turista belga è scomparsa da ieri sera. La polizia chiede a chiunque abbia informazioni di farsi avanti…"
const NEXT_MISSION := "porco_di_sandrine"

# Stadi salvati: 0 waypoint, 1 dialogo da Lupo, 2 rissa (atti 1-2),
# 3 epilogo della rissa, 4 auto, 5 sequenza radio.
var _stage := 0
var _act_two_started := false
var _toto: MissionActor


func _begin(_ctx: Dictionary) -> void:
	_connect_manager()
	if _stage > 0:
		return
	_act_two_started = false
	set_waypoint(pick_floor_spot(SPOT_FRACTION))
	caption("Totò ha chiamato: «Da Lupo, adesso». Non è il tipo che ripete le cose due volte.", 5.0)


func _connect_manager() -> void:
	if _manager == null:
		return
	if not _manager.mission_progress_changed.is_connected(_on_progress):
		_manager.mission_progress_changed.connect(_on_progress)


func _on_waypoint(world_position: Vector3) -> void:
	super._on_waypoint(world_position)
	if _stage != 0:
		return
	_stage = 1
	_meet_toto(world_position)


func _meet_toto(at: Vector3) -> void:
	_toto = MissionActor.new()
	mission_world().add_child(_toto)
	_toto.global_position = at + Vector3(1.0, 0.05, 0.0)
	_toto.setup("Totò Matricer", Color(0.32, 0.10, 0.12), Color(0.12, 0.10, 0.10), Color(0.78, 0.62, 0.55))
	_toto.face_player(_player)
	await talk("Totò Matricer", [
		"Pe', finalmente. Siediti, che qua c'è da parlare.",
		"Sto paese è 'na polveriera. Quelli di Maonza girano da giorni e ti stanno cercando.",
	])
	await talk("Peppe", [
		"E perché cercano me?",
	])
	await talk("Totò Matricer", [
		"Perché sei l'unico scemo che non abbassa la testa. E adesso abbassala, che arrivano.",
	])
	if _stage != 1:
		return
	_start_brawl()


# Atto 1: l'agguato. Due Maonzesi alla porta principale, Totò alle spalle.
func _start_brawl() -> void:
	if _stage >= 2:
		return
	_stage = 2
	_act_two_started = false
	caption("Una banda di Maonzesi irrompe nel locale. Totò si alza: «Pe', tieni la porta. Io ti copro le spalle».", 5.0)
	spawn_attackers(ACT_ONE_ATTACKERS)
	Tutorial.hint_once("combat", "Combatti con il tasto sinistro del mouse; Q cambia arma. Elimina i Maonzesi.", 6.0)


# Atto 2: il cambio di fronte. Scatta quando cadono i due dell'agguato, letto
# dal conteggio kill dell'obiettivo JSON: dagli altri ingressi entra il resto
# della banda. Il mondo non espone uno spawn a posizione fissa (sceglie un
# punto pavimento libero), quindi "da un'altra porta" resta bark + timing.
func _start_act_two() -> void:
	if _act_two_started or _stage != 2:
		return
	_act_two_started = true
	spawn_attackers(ACT_TWO_ATTACKERS)
	caption("Da un'altra porta: altri due Maonzesi. Totò: «Pe', mo' so' dappertutto! Non te girà».", 5.0)


func _on_progress(mission: String, objective: String, progress: int, target: int) -> void:
	if mission != mission_id:
		return
	if objective == "defeat_maonzesi" and _stage == 2:
		if progress >= target:
			# Atto 3: la banda è caduta, si torna a parlare e all'auto.
			_stage = 3
			_after_brawl()
		elif progress >= ACT_ONE_ATTACKERS:
			_start_act_two()
	elif objective == "take_ride" and progress >= target and _stage == 4:
		_stage = 5
		_radio_ride()


func _after_brawl() -> void:
	await talk("Totò Matricer", [
		"Bravo, Pe'. Li hai fatti pentire di essere entrati.",
		"Adesso andiamo. La tua è dal meccanico, vero? Prendi la mia.",
	])
	await talk("Peppe", [
		"E domani come ti muovi?",
	])
	await talk("Totò Matricer", [
		"Domani mi vieni a prendere. Presto però... verso mezzogiorno.",
	])
	_stage = 4
	_go_to_car()


func _go_to_car() -> void:
	var car := _story_vehicle()
	if car != null:
		set_waypoint(car.global_position)
		caption("La macchina di Totò è qui vicino. Sali a bordo.", 5.0)
	else:
		caption("La macchina di Totò ti aspetta fuori.", 5.0)
	Tutorial.hint_once("vehicle", "Avvicinati alla macchina e premi F per entrare. WASD per guidare, V per la camera.", 6.0)
	# Se il giocatore è già salito prima (o lo stato arriva da un salvataggio),
	# la sequenza radio parte subito: l'evento non verrebbe ripetuto.
	if _objective_progress("take_ride") >= 1:
		_stage = 5
		_radio_ride()


func _radio_ride() -> void:
	await _timer(1.0)
	GameRadio.play_story_track(RADIO_MUSIC, 0.4)
	Tutorial.hint_once("radio_news", "In auto la radio è accesa: ascolta la notizia fino alla fine.", 6.0)
	caption("La radio si accende da sola. La strada verso casa è lunga.", 4.0)
	await _timer(5.0)
	GameRadio.stop_story_track(0.5)
	await _timer(0.6)
	var length := AudioDirector.play(NEWS_VOICE, -1.0, 1.0, 3)
	caption(NEWS_TEXT, maxf(length, 3.0))
	await _timer(maxf(length, 3.0))
	# Il completamento aspetta la fine reale della voce, non solo il timer.
	while AudioDirector.voice_busy():
		await _timer(0.25)
	var lines := ["Una turista belga sparita...", "E il paese che tace. Non mi piace."]
	if StoryManager.story_flags.get("panda_sandrine_news_seen", false):
		lines.append("Le immagini al porto, giorni fa... ora la scomparsa. Non è una coincidenza.")
	await talk("Peppe", lines)
	_stage = 6
	report("radio_news_heard")
	# La catena non si chiude in auto: Peppe parcheggia e scende, come da storia.
	await _wait_for_park()
	report("car_parked")
	_start_next.call_deferred()


# Attende l'uscita dal veicolo (se il giocatore è ancora a bordo).
func _wait_for_park() -> void:
	if _player == null:
		return
	var car := _player.current_vehicle
	if car == null:
		return
	caption("Parcheggia e scendi dall'auto.", 5.0)
	if car.has_signal("exited"):
		await car.exited
	else:
		while _player != null and _player.current_vehicle != null:
			await _timer(0.5)


func _start_next() -> void:
	if _manager == null:
		return
	if str(_manager.mission_states.get(NEXT_MISSION, "")) != "available":
		return
	if _player != null and is_instance_valid(_player.phone_ui):
		_player.phone_ui.clear_story_reminder()
	_manager.start_story_mission(NEXT_MISSION)


func _objective_progress(objective_id: String) -> int:
	if _manager == null:
		return 0
	var progress: Dictionary = _manager.objective_progress.get(mission_id, {})
	return int(progress.get(objective_id, 0))


func _story_vehicle() -> Node3D:
	var world := mission_world()
	if world != null:
		var story_car := world.get_node_or_null("StoryVehicle") as Node3D
		if story_car != null:
			return story_car
	if _player == null:
		return null
	var vehicles := _player.get_tree().get_nodes_in_group("drivable_vehicle")
	for vehicle: Node in vehicles:
		# Solo veicoli costruiti davvero (un modello mancante lascia body nullo).
		if vehicle is Node3D and (vehicle as Node3D).get("body") != null:
			return vehicle as Node3D
	return null


func _timer(seconds: float) -> void:
	if _player == null:
		return
	await _player.get_tree().create_timer(seconds, true, false, true).timeout


func serialize() -> Dictionary:
	var data := super.serialize()
	data["stage"] = _stage
	return data


func restore(data: Dictionary) -> void:
	super.restore(data)
	_stage = int(data.get("stage", 0))


func _on_restored(data: Dictionary) -> void:
	_connect_manager()
	_stage = int(data.get("stage", _stage))
	if _stage <= 1:
		_stage = 0
		_act_two_started = false
		set_waypoint(pick_floor_spot(SPOT_FRACTION))
	elif _stage == 2:
		# Rissa in corso: il conteggio kill dice da quale atto ripartire.
		var done := _objective_progress("defeat_maonzesi")
		if done >= ATTACKERS:
			_stage = 3
			_after_brawl()
		elif done >= ACT_ONE_ATTACKERS:
			# Atto 1 già caduto: il fronte è cambiato, si ricompone il resto.
			_act_two_started = true
			spawn_attackers(ATTACKERS - done)
		else:
			_act_two_started = false
			spawn_attackers(ACT_ONE_ATTACKERS - done)
	elif _stage == 3:
		_after_brawl()
	elif _stage == 4:
		_go_to_car()
	elif _stage == 5:
		_radio_ride()


func _cleanup() -> void:
	if _manager != null and _manager.mission_progress_changed.is_connected(_on_progress):
		_manager.mission_progress_changed.disconnect(_on_progress)
	super._cleanup()
