class_name RadioPlayer
extends Node

# Radio del telefono. Suona le tracce che metti in assets/audio/radio/ (.ogg .mp3 .wav):
# la cartella viene riletta ogni volta che apri l'app RADIO, quindi basta aggiungere i file.
# Mentre la radio e' accesa la musica di gioco sta zitta; la radio continua anche col telefono
# in tasca e si ferma da sola nel menu di pausa (come tutto il resto).
# I testi dell'interfaccia stanno in locale/testi.csv (chiavi PHONE_RADIO_*).

signal changed
# Emessa quando finisce l'ultima traccia della playlist: la radio si ferma e
# serve un'interazione del giocatore per ripartire (vedi PhoneUI.replay_btn).
signal playlist_ended

enum State { STOPPED, PLAYING, PAUSED }

# true quando la radio e' accesa: il menu di pausa non deve far ripartire la musica di gioco
static var active := false

var tracks: Array[String] = []
var index := -1
var state: State = State.STOPPED
var player: AudioStreamPlayer
var base_volume_db: float = -3.0
var duck_tween: Tween
var background_initialized: bool = false
# Fine della progressione: true dopo l'ultima traccia. Non si riavvolge da solo.
var playlist_finished := false

# Override temporaneo per la musica narrativa: usa lo stesso player, bus e
# gestione di ducking/pausa della radio normale, senza cambiare la playlist.
var story_override_active := false
var _story_track_path := ""
var _story_saved_state: State = State.STOPPED
var _story_saved_index := -1
var _story_saved_stream: AudioStream
var _story_saved_position := 0.0
var _story_saved_stream_paused := false
var _story_saved_volume_db := -3.0
var _story_saved_now_playing := ""
var _story_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = AudioStreamPlayer.new()
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.bus = GameSettings.BUS_MUSIC
	player.volume_db = base_volume_db
	player.add_to_group("music")
	player.finished.connect(_on_finished)
	add_child(player)
	refresh()
	# Musica radio fermata centralmente al via di una nuova missione (mai dai menu).
	# Il segnale vive nel mission manager (figlio di StoryManager).
	var story := get_tree().root.get_node_or_null("StoryManager")
	var missions: Node = (story.get("mission_manager") as Node) if story != null else null
	if missions != null and missions.has_signal("mission_state_changed"):
		missions.connect("mission_state_changed", _on_mission_state_changed)


func _on_mission_state_changed(_mission_id: String, state: String) -> void:
	if state == "active":
		stop_with_fade(0.35)


# Dissolvenza breve poi stop: la musica non riparte da sola dopo la missione.
func stop_with_fade(seconds: float = 0.35) -> void:
	if player == null or not player.playing:
		stop()
		return
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(player, "volume_db", -40.0, seconds)
	tw.tween_callback(func() -> void:
		stop()
		player.volume_db = base_volume_db)




func _process(_delta: float) -> void:
	# Dopo la pausa del menu Godot riavvia da solo i player: una radio messa in pausa da te resta in pausa
	if state == State.PAUSED and not player.stream_paused:
		player.stream_paused = true


# Rilegge la cartella. La traccia in corso resta tale se il file esiste ancora.
func refresh() -> void:
	if story_override_active:
		return
	var current := current_path()
	tracks = GamePaths.radio_tracks()
	index = tracks.find(current) if current != "" else -1
	if index == -1 and state != State.STOPPED:
		if tracks.is_empty():
			stop()
		else:
			play_index(0)
		return
	changed.emit()


func current_path() -> String:
	return tracks[index] if index >= 0 and index < tracks.size() else ""


func current_title() -> String:
	if story_override_active:
		return title_of(_story_track_path)
	return title_of(current_path())


static func title_of(path: String) -> String:
	return path.get_file().get_basename().replace("_", " ").replace("-", " ").strip_edges()


func start_background() -> void:
	if story_override_active:
		return
	refresh()
	if state == State.STOPPED and not tracks.is_empty():
		play_index(0)
	background_initialized = state != State.STOPPED


func play_story_track(path: String, fade_in: float = 0.16, start_at: float = 0.0) -> bool:
	if player == null or path.is_empty() or not ResourceLoader.exists(path):
		push_warning("Radio: traccia narrativa non trovata: " + path)
		return false

	var stream := load(path) as AudioStream
	if stream == null:
		push_warning("Radio: traccia narrativa non valida: " + path)
		return false
	stream = GamePaths.with_loop(stream)

	if story_override_active:
		_restore_story_track()

	_story_saved_state = state
	_story_saved_index = index
	_story_saved_stream = player.stream
	_story_saved_position = player.get_playback_position() if state != State.STOPPED else 0.0
	_story_saved_stream_paused = player.stream_paused
	_story_saved_volume_db = player.volume_db
	_story_saved_now_playing = GamePaths.now_playing

	if _story_tween != null and _story_tween.is_valid():
		_story_tween.kill()

	player.stop()
	player.stream = stream
	player.stream_paused = false
	player.volume_db = -40.0 if fade_in > 0.0 else base_volume_db
	# Parte dal punto richiesto, ma mai oltre la fine della traccia.
	var length := stream.get_length()
	var offset := maxf(0.0, start_at)
	if length > 0.0 and offset >= length:
		offset = 0.0
	player.play(offset)

	story_override_active = true
	_story_track_path = path
	state = State.PLAYING
	_set_active(true)
	GamePaths.now_playing = title_of(path)
	changed.emit()

	if fade_in > 0.0:
		_story_tween = create_tween()
		_story_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_story_tween.set_ignore_time_scale(true)
		_story_tween.tween_property(player, "volume_db", base_volume_db, fade_in)
	return true


func stop_story_track(fade_out: float = 0.18) -> void:
	if not story_override_active:
		return
	if _story_tween != null and _story_tween.is_valid():
		_story_tween.kill()

	if fade_out <= 0.0:
		_restore_story_track()
		return

	_story_tween = create_tween()
	_story_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_story_tween.set_ignore_time_scale(true)
	_story_tween.tween_property(player, "volume_db", -60.0, fade_out)
	_story_tween.tween_callback(_restore_story_track)


func _restore_story_track() -> void:
	if not story_override_active:
		return

	if _story_tween != null and _story_tween.is_valid():
		_story_tween.kill()

	player.stop()
	player.stream = _story_saved_stream
	player.volume_db = _story_saved_volume_db
	player.stream_paused = false
	index = _story_saved_index
	state = _story_saved_state

	if state != State.STOPPED and player.stream != null:
		player.play(_story_saved_position)
		if state == State.PAUSED or _story_saved_stream_paused:
			player.stream_paused = true
	else:
		player.stop()

	story_override_active = false
	_story_track_path = ""
	GamePaths.now_playing = _story_saved_now_playing
	_set_active(state == State.PLAYING)
	changed.emit()


func play_index(i: int) -> void:
	if story_override_active:
		_restore_story_track()
	if tracks.is_empty():
		return
	playlist_finished = false
	index = wrapi(i, 0, tracks.size())
	var stream := load(tracks[index]) as AudioStream
	if stream == null:
		push_warning("Radio: traccia non valida: " + tracks[index])
		tracks.remove_at(index)
		if tracks.is_empty():
			stop()
		else:
			play_index(index)
		return
	player.stream_paused = false
	player.stream = stream
	player.play()
	state = State.PLAYING
	GamePaths.now_playing = title_of(tracks[index])
	_set_active(true)
	changed.emit()


# Salta avanti/indietro dentro la traccia corrente (barra del telefono).
func seek(position: float) -> void:
	if story_override_active or player == null or player.stream == null:
		return
	var total := player.stream.get_length()
	if total <= 0.0:
		return
	if state == State.STOPPED:
		if tracks.is_empty():
			return
		play_index(maxi(index, 0))
	playlist_finished = false
	player.stream_paused = false
	player.play(clampf(position, 0.0, maxf(0.0, total - 0.05)))
	state = State.PLAYING
	_set_active(true)
	changed.emit()


# Play/pausa: se e' spenta parte dalla traccia scelta (o dalla prima)
func toggle() -> void:
	if story_override_active:
		return
	if playlist_finished:
		restart()  # a playlist finita il tasto play riavvolge e riparte
		return
	match state:
		State.PLAYING:
			player.stream_paused = true
			state = State.PAUSED
			_set_active(false)  # in pausa la radio lascia tornare la musica di gioco
			changed.emit()
		State.PAUSED:
			player.stream_paused = false
			state = State.PLAYING
			_set_active(true)
			changed.emit()
		_:
			play_index(maxi(index, 0))


func next() -> void:
	if playlist_finished:
		restart()
		return
	play_index(index + 1)


# Riparti dall'inizio della playlist (usato dai pulsanti a fine progressione).
func restart() -> void:
	playlist_finished = false
	if tracks.is_empty():
		stop()
		return
	play_index(0)


func previous() -> void:
	# Dopo i primi secondi "indietro" riparte dalla stessa traccia, come in un lettore vero
	if state != State.STOPPED and elapsed() > 3.0:
		play_index(index)
	else:
		play_index(index - 1 if index >= 0 else tracks.size() - 1)


func stop() -> void:
	if story_override_active:
		_restore_story_track()
	player.stop()
	player.stream_paused = false
	playlist_finished = false
	state = State.STOPPED
	GamePaths.now_playing = ""
	_set_active(false)
	changed.emit()


func elapsed() -> float:
	return player.get_playback_position() if state != State.STOPPED else 0.0


func duration() -> float:
	return player.stream.get_length() if player.stream != null else 0.0


func duck(hold: float = 1.5, amount_db: float = 18.0) -> void:
	if player == null or state == State.STOPPED:
		return
	if duck_tween != null and duck_tween.is_valid():
		duck_tween.kill()
	duck_tween = create_tween()
	duck_tween.set_ignore_time_scale(true)
	duck_tween.tween_property(player, "volume_db", base_volume_db - amount_db, 0.12)
	duck_tween.tween_interval(hold)
	duck_tween.tween_property(player, "volume_db", base_volume_db, 0.8)


func _on_finished() -> void:
	if story_override_active:
		stop_story_track(0.08)
	elif state == State.PLAYING:
		if not tracks.is_empty() and index >= tracks.size() - 1:
			# Ultima traccia finita: la radio si ferma e chiede un'interazione
			# (▶ / ▶▶ / "RIPARTI DALL'INIZIO") invece di ricominciare da capo da sola.
			playlist_finished = true
			player.stream_paused = true
			state = State.PAUSED
			_set_active(false)
			changed.emit()
			playlist_ended.emit()
		else:
			next()


# Con la radio accesa la musica di gioco viene messa in pausa (e ripresa allo spegnimento)
func _set_active(on: bool) -> void:
	active = on
	for node in get_tree().get_nodes_in_group("music"):
		var music := node as AudioStreamPlayer
		if music != null and music != player:
			music.stream_paused = on
