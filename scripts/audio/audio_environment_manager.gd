extends Node

# AudioEnvironmentManager (autoload AudioEnv): decide l'ambiente acustico del
# giocatore tra le AcousticZone attive e applica il profilo al bus Reverb con
# una transizione morbida. Regola deterministica per aree sovrapposte:
# priorità più alta vince; a parità, vince l'id d'istanza più basso.

const DEFAULT_PROFILE := "esterno"
const FADE_SEC := 0.4

const PROFILES := {
	"esterno": {"wet": 0.0, "room": 0.4, "damping": 0.7},
	"stanza_piccola": {"wet": 0.15, "room": 0.35, "damping": 0.6},
	"stanza_grande": {"wet": 0.32, "room": 0.65, "damping": 0.5},
	"corridoio": {"wet": 0.22, "room": 0.55, "damping": 0.45},
	"tunnel": {"wet": 0.45, "room": 0.8, "damping": 0.35},
	"sotterraneo": {"wet": 0.5, "room": 0.85, "damping": 0.3},
}

var _active_zones: Array = []
var _current := DEFAULT_PROFILE
var _fade: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func enter_zone(zone: AcousticZone) -> void:
	if zone == null or _active_zones.has(zone):
		return
	_active_zones.append(zone)
	_select()


func exit_zone(zone: AcousticZone) -> void:
	_active_zones.erase(zone)
	_select()


func active_profile() -> String:
	return _current


func profile(name: String) -> Dictionary:
	return (PROFILES.get(name, PROFILES[DEFAULT_PROFILE]) as Dictionary).duplicate()


func _select() -> void:
	var best: AcousticZone = null
	for z in _active_zones:
		if not is_instance_valid(z):
			continue
		if best == null or int(z.priority) > int(best.priority) \
				or (int(z.priority) == int(best.priority) and z.get_instance_id() < best.get_instance_id()):
			best = z
	var wanted := DEFAULT_PROFILE if best == null else str(best.ac_profile)
	if wanted == _current:
		return
	_current = wanted
	_apply(profile(_current))


func _apply(data: Dictionary) -> void:
	var idx := AudioServer.get_bus_index(GameSettings.BUS_REVERB)
	if idx == -1:
		return
	var effect: AudioEffectReverb = null
	for i in AudioServer.get_bus_effect_count(idx):
		effect = AudioServer.get_bus_effect(idx, i) as AudioEffectReverb
		if effect != null:
			break
	if effect == null:
		return
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween().set_parallel(true)
	_fade.set_ignore_time_scale(true)
	_fade.tween_property(effect, "wet", float(data["wet"]), FADE_SEC)
	_fade.tween_property(effect, "room_size", float(data["room"]), FADE_SEC)
	_fade.tween_property(effect, "damping", float(data["damping"]), FADE_SEC)
