class_name MusicPlayer
extends AudioStreamPlayer

# Musica di sottofondo in loop (sul bus "Music"). duck() la abbassa per un attimo e poi la fa risalire.
@export_file("*.wav", "*.ogg", "*.mp3") var track_path: String = ""
@export var base_volume_db: float = -6.0
@export var duck_amount_db: float = 7.0
# Se false il brano parte solo quando chiami start() (es. la musica del menu di pausa)
@export var auto_start: bool = true
# Le musiche nel gruppo "music" vengono messe in pausa dal menu di pausa e abbassate da duck()
@export var join_music_group: bool = true

var volume_tween: Tween


func _ready() -> void:
	bus = GameSettings.BUS_MUSIC
	if join_music_group:
		add_to_group("music")
	volume_db = base_volume_db
	_load_track()
	if auto_start:
		start()


func start() -> void:
	if stream != null and not playing:
		play()


# Abbassa la musica, la tiene bassa per "hold" secondi, poi la riporta al livello normale
func duck(hold: float = 1.5, fade_down: float = 0.15, fade_up: float = 0.8) -> void:
	if volume_tween != null and volume_tween.is_valid():
		volume_tween.kill()
	volume_tween = create_tween()
	volume_tween.tween_property(self, "volume_db", base_volume_db - duck_amount_db, fade_down)
	volume_tween.tween_interval(hold)
	volume_tween.tween_property(self, "volume_db", base_volume_db, fade_up)


func _load_track() -> void:
	var real := GamePaths.resolve_sfx(track_path)
	if real == "":
		push_warning("Musica non trovata: " + track_path)
		return
	var track := load(real) as AudioStream
	if track == null:
		return
	stream = _with_loop(track)
	# Rete di sicurezza: se il brano finisce comunque, riparte da capo
	finished.connect(play)


# I .wav non hanno il loop di default: ne uso una copia con il loop attivo
func _with_loop(track: AudioStream) -> AudioStream:
	if track is AudioStreamWAV:
		var wav := track.duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
		return wav
	if track is AudioStreamOggVorbis:
		var ogg := track.duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	if track is AudioStreamMP3:
		var mp3 := track.duplicate() as AudioStreamMP3
		mp3.loop = true
		return mp3
	return track
