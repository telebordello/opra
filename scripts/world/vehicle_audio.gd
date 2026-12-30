extends Node

const OPEN := preload("res://assets/audio/interfaccia/apertura.wav")
const CLOSE := preload("res://assets/audio/interfaccia/portiera.wav")
var layers: Array[AudioStreamPlayer] = []
var door: AudioStreamPlayer
var starter: AudioStreamPlayer
var delay := 0.0

func _player(stream: AudioStream, level: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = GameSettings.BUS_SFX
	p.volume_db = level
	add_child(p)
	return p

func _ready() -> void:
	door = _player(CLOSE,-7)

func door_sound(entering: bool) -> void:
	door.stream = CLOSE if entering else OPEN
	door.play()

func start() -> void:
	door_sound(true)
	if layers.is_empty():
		starter = _player(preload("res://vehicles/punto/Starter.wav"),-10)
		for rpm in range(1000,6001,1000):
			var stream := load("res://vehicles/punto/%d_In.wav" % rpm) as AudioStream
			layers.append(_player(GamePaths.with_loop(stream),-80))
	delay = .45
	starter.play()

func update_engine(rpm: float, delta: float) -> void:
	if delay > 0:
		delay -= delta
		if delay > 0:return
		for layer in layers:layer.play()
	var rev := clampf(rpm,950,6000)
	for i in layers.size():
		var reference := (i+1)*1000.0
		var strength := maxf(.0001,1.0-absf(reference-rev)/1000.0)
		layers[i].pitch_scale = clampf(rev/reference,.5,2)
		layers[i].volume_linear = lerpf(layers[i].volume_linear,sqrt(strength)*.38,minf(delta*20,1))

func stop() -> void:
	delay = 0
	if starter:starter.stop()
	for layer in layers:
		layer.stop()
		layer.volume_db = -80
	door_sound(false)
