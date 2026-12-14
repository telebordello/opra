extends Node

# Regia audio (autoload). Evita che i suoni si accavallino:
#  - una sola "voce" alla volta (dialoghi, battute, bestemmie, banner): la piu' importante vince,
#    a parita' di importanza la nuova interrompe la vecchia con una breve dissolvenza;
#  - suoni di interfaccia/effetti: max 6 insieme, e lo stesso suono non si ripete a raffica;
#  - mentre parla una voce, gli altri suoni scendono di volume.
# Priorita' voce: 0 bestemmie random, 1 suoni generici, 2 dialoghi, 3 banner, 4 missione completata.

const MAX_OTHERS := 6
const SAME_SOUND_COOLDOWN_MS := 250          # non riesegue lo stesso suono troppo presto
const SAME_KIND_COOLDOWN_MS := 400           # stesso tipo (es. passi, colpi) si distanzia
const DUCK_DB := 5.0
const MUSIC_DUCK_DB := 7.0   # abbassamento della musica durante le voci (prima 18)

var voice_node: AudioStreamPlayer
var voice_prio := -1
var voice_until_ms := 0
var others: Array[AudioStreamPlayer] = []
var last_play := {}
var last_kind_play := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func voice_busy() -> bool:
	return Time.get_ticks_msec() < voice_until_ms


# Chiede la "voce". Se concessa, interrompe quella in corso (se c'e').
func claim(length_sec: float, prio: int) -> bool:
	if voice_busy():
		if prio < voice_prio or prio == 0:
			return false
		_stop_voice_node()
	voice_prio = prio
	voice_until_ms = Time.get_ticks_msec() + int(length_sec * 1000.0)
	return true


func kind_of(path: String) -> StringName:
	var f := path.get_file().to_lower()
	if path.contains("bastemii"):
		return &"voice_low"
	if f.begins_with("phone_") or f.begins_with("cash_"):
		return &"ui"
	if f.begins_with("smoke"):
		return &"fx"
	return &"voice"


# Riproduce un suono passando dalla regia. Restituisce la durata del file
# (anche se il suono viene scartato, cosi' i testi a schermo restano il tempo giusto).
func play(path: String, volume_db: float = 0.0, pitch: float = 1.0, priority: int = -1, duck_music: bool = true) -> float:
	var stream := GamePaths.load_sfx(path)
	if stream == null:
		return 0.0
	var length := stream.get_length()
	var now := Time.get_ticks_msec()
	if now - int(last_play.get(path, -100000)) < SAME_SOUND_COOLDOWN_MS:
		return length
	var kind := kind_of(path)
	# Anti-sfaso: stesso tipo di suono non si sovrappone a raffica (passi, colpi, clic)
	var last_kind := int(last_kind_play.get(kind, -100000))
	if now - last_kind < SAME_KIND_COOLDOWN_MS:
		return length
	# Solo le voci lunghe abbassano la musica: spari, passi e click no
	if kind == &"voice" or kind == &"voice_low":
		var prio := priority if priority >= 0 else (0 if kind == &"voice_low" else 1)
		if not claim(length / maxf(pitch, 0.1), prio):
			return length
		# Solo le voci lunghe abbassano la musica: spari, passi e click no
		if duck_music and length >= 1.2:
			duck_background_music(length / maxf(pitch, 0.1))
		voice_node = _spawn(stream, volume_db, pitch)
	else:
		others = others.filter(func(p): return is_instance_valid(p) and p.playing)
		if others.size() >= MAX_OTHERS:
			return length
		others.append(_spawn(stream, volume_db - (DUCK_DB if voice_busy() else 0.0), pitch))
	last_play[path] = now
	last_kind_play[kind] = now
	return length


func _spawn(stream: AudioStream, volume_db: float, pitch: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = GameSettings.BUS_SFX
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


func _stop_voice_node() -> void:
	if voice_node != null and is_instance_valid(voice_node):
		var old := voice_node
		var tw := create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(old, "volume_db", -40.0, 0.12)
		tw.tween_callback(old.queue_free)
	voice_node = null


func stop_all() -> void:
	_stop_voice_node()
	voice_until_ms = 0
	for p in others:
		if is_instance_valid(p):
			p.queue_free()
	others.clear()



func duck_background_music(hold: float) -> void:
	for node in get_tree().get_nodes_in_group("music"):
		if node is MusicPlayer:
			(node as MusicPlayer).duck(maxf(hold, 0.8), 0.3, 1.0)
	if is_instance_valid(GameRadio):
		GameRadio.duck(maxf(hold, 0.8), MUSIC_DUCK_DB)
