extends "res://scripts/world/drivable_vehicle.gd"

# Pandino: usa il controller veicoli universale e aggiunge solo cio' che e' specifico
# di questa auto e della storia (Freddy Munnizza, notiziario, missione Sandrine).

const PANDA_PATH := "res://assets/models/panda.glb"
const MUNNIZZA_PATH := "res://assets/models/freddymunnizza.glb"
const NEWS_VOICE := "res://assets/audio/su_evento/notiziario_sandrine.wav"
const SANDRINE_NOTIFICATION := "res://assets/audio/su_evento/sandrine_notification.wav"
const MISSION_ID := "porco_di_sandrine"
const NEWS_DELAY := 2.0   # secondi tra l'ingresso nel Pandino e l'inizio del notiziario
# Il protagonista e' molto piccolo (~0,7): una Panda reale (3,65 m) rispetto a lui e' lunga circa 1,5.
# 1,8 lascia ancora spazio comodo al posto di guida; 2,25 = 1,8 +25% su richiesta.
const PANDA_LENGTH := 2.25
const NEWS_FLAG := "panda_sandrine_news_seen"
const NEWS_TEXT := "Ultime notizie: si sono diffuse immagini intime non consensuali attribuite a una turista belga scomparsa di recente. Le autorità invitano a non condividerle e chiedono di segnalare ogni informazione utile."

var news_running := false


func _ready() -> void:
	display_name = "PANDINO"
	# Il modello dedicato del Pandino può mancare: senza modello il veicolo non
	# verrebbe nemmeno costruito e la sequenza del notiziario resterebbe morta.
	model_path = PANDA_PATH if ResourceLoader.exists(PANDA_PATH) else "res://assets/packs/suv/suv.glb"
	if model_path != PANDA_PATH:
		push_warning("Pandino: manca %s, uso il modello SUV." % PANDA_PATH)
	target_length = PANDA_LENGTH
	model_yaw = PI
	spawn_position = Vector3(-27.0, 0.0, 25.5)
	await super._ready()


func _build_extra() -> void:
	if not ResourceLoader.exists(MUNNIZZA_PATH):
		return
	var munnizza := (load(MUNNIZZA_PATH) as PackedScene).instantiate() as Node3D
	munnizza.name = "FreddyMunnizza"
	munnizza.scale = Vector3.ONE * _fit_model_scale(munnizza, 0.9)
	munnizza.rotation = Vector3.ZERO
	# Il nodo PandaController sta all'origine: qui servono coordinate di mondo, vicino al Pandino.
	munnizza.position = spawn_position + Vector3(2.8, 0.0, -0.8)
	_tune_materials(munnizza)
	add_child(munnizza)


func _after_build() -> void:
	# Se la notizia e' gia' stata ascoltata ma la missione non e' stata avviata,
	# l'opzione resta disponibile anche dopo aver ricaricato la partita.
	if is_instance_valid(player) and bool(StoryManager.story_flags.get(NEWS_FLAG, false)) and str(StoryManager.mission_manager.mission_states.get(MISSION_ID, "locked")) == "available":
		_prepare_mission_offer()


func _on_enter() -> void:
	# La radio del telefono e' la stessa radio persistente del gioco.
	if is_instance_valid(player) and is_instance_valid(player.radio):
		if player.radio.state == RadioPlayer.State.STOPPED:
			var papa := GamePaths.resolve_sfx(GamePaths.DEFAULT_RADIO_TRACK)
			if player.radio.tracks.is_empty() and papa != "":
				player.radio.tracks.append(papa)
			if not player.radio.tracks.is_empty():
				player.radio.play_index(0)
		elif player.radio.state == RadioPlayer.State.PAUSED:
			player.radio.toggle()

	if StoryManager.mission_manager.mission_states.get(MISSION_ID, "locked") == "available":
		if not bool(StoryManager.story_flags.get(NEWS_FLAG, false)) and not news_running:
			news_running = true
			_play_first_entry_news()


func _fit_model_scale(root: Node3D, target_height: float) -> float:
	# Scala compatta di supporto per l'oggetto Munnizza rimasto nella scena.
	var max_height := 0.0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mesh_node := node as MeshInstance3D
			if mesh_node.mesh != null:
				var mesh_size := mesh_node.get_aabb().size * mesh_node.scale
				max_height = maxf(max_height, maxf(mesh_size.x, maxf(mesh_size.y, mesh_size.z)))
		for child in node.get_children():
			stack.append(child)
	return target_height / max_height if max_height > 0.001 else 1.0


func _play_first_entry_news() -> void:
	# L'annuncio parte NEWS_DELAY secondi dopo l'ingresso nel Pandino (il WAV dura circa 15 s).
	if not is_instance_valid(player):
		news_running = false
		return
	StoryManager.story_flags[NEWS_FLAG] = true
	StoryManager.save_progress()
	await get_tree().create_timer(NEWS_DELAY, true, false, true).timeout
	if not is_instance_valid(player):
		news_running = false
		return
	var voice_duration := AudioDirector.play(NEWS_VOICE, -1.0, 1.0, 3)
	# Un solo pannello di dialogo per tutto il gioco: il notiziario usa quello comune
	# e resta visibile per tutta la durata della voce.
	DialogueBox.get_box(self).show_caption("Notiziario", NEWS_TEXT, maxf(voice_duration, 2.0))
	_fade_out_music_for_news(1.0)
	if voice_duration > 0.0:
		await get_tree().create_timer(voice_duration, true, false, true).timeout

	# La notifica viene riprodotta prima della musica: cosi' young_lust non subisce
	# il duck automatico dell'effetto e parte al volume normale.
	var notification_duration := 0.0
	notification_duration = AudioDirector.play(SANDRINE_NOTIFICATION, -4.0, 1.0, 2)
	if notification_duration > 0.0:
		await get_tree().create_timer(notification_duration + 0.05, true, false, true).timeout
	_prepare_mission_offer()
	if is_instance_valid(player.phone_ui):
		player.phone_ui.show_toast("NUOVA MISSIONE DISPONIBILE")
	_play_young_lust_after_news()
	news_running = false


func _fade_out_music_for_news(fade_duration: float) -> void:
	# AudioDirector applica gia' un duck automatico; lo sostituiamo con una dissolvenza
	# che termina fermando davvero la traccia, senza rialzarla a meta' annuncio.
	for node in get_tree().get_nodes_in_group("music"):
		if node is MusicPlayer:
			var music := node as MusicPlayer
			if music.volume_tween != null and music.volume_tween.is_valid():
				music.volume_tween.kill()
			var music_tween := create_tween()
			music_tween.set_ignore_time_scale(true)
			music_tween.tween_property(music, "volume_db", -55.0, fade_duration)
			music_tween.tween_callback(func():
				if is_instance_valid(music):
					music.stop()
					music.volume_db = music.base_volume_db
			)
	if is_instance_valid(player.radio) and is_instance_valid(player.radio.player) and player.radio.player.playing:
		if player.radio.duck_tween != null and player.radio.duck_tween.is_valid():
			player.radio.duck_tween.kill()
		var radio_player := player.radio.player
		var radio_tween := create_tween()
		radio_tween.set_ignore_time_scale(true)
		radio_tween.tween_property(radio_player, "volume_db", -55.0, fade_duration)
		radio_tween.tween_callback(func():
			# Prima ferma anche i player di sottofondo eventualmente messi in pausa
			# dalla radio; cosi' non ripartono quando la radio viene stoppata.
			for music_node in get_tree().get_nodes_in_group("music"):
				if music_node is MusicPlayer:
					var background := music_node as MusicPlayer
					background.stop()
					background.volume_db = background.base_volume_db
			if is_instance_valid(player) and is_instance_valid(player.radio):
				player.radio.stop()
				radio_player.volume_db = player.radio.base_volume_db
		)


func _play_young_lust_after_news() -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.radio):
		return
	player.radio.refresh()
	var found := -1
	for i in range(player.radio.tracks.size()):
		if player.radio.tracks[i].get_file().get_basename().to_lower() == "young_lust":
			found = i
			break
	if found >= 0:
		player.radio.play_index(found)
	else:
		push_warning("Pandino: aggiungi young_lust.ogg (o .mp3/.wav) in res://assets/audio/radio/ per riprodurla dopo l'annuncio.")


func _prepare_mission_offer() -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.phone_ui):
		return
	player.phone_ui.prepare_story_mission(
		"PORCO DI, SANDRINE",
		"Si sono diffuse immagini intime non consensuali di una turista belga scomparsa. Avvia la missione per indagare sulla vicenda."
	)
	var accepted := Callable(self, "_on_mission_accepted")
	if not player.phone_ui.mission_accepted.is_connected(accepted):
		player.phone_ui.mission_accepted.connect(accepted, CONNECT_ONE_SHOT)


func _on_mission_accepted() -> void:
	if not is_instance_valid(StoryManager.mission_manager):
		return
	var state := str(StoryManager.mission_manager.mission_states.get(MISSION_ID, "locked"))
	if state == "available":
		StoryManager.mission_manager.activate_mission(MISSION_ID)
	if is_instance_valid(player.phone_ui):
		player.phone_ui.clear_story_mission_offer()
