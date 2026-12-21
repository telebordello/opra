class_name ArmaliSpawner
extends RefCounted

# Logica comune dell'ondata ARMALI (telefono debug), condivisa da citta'
# (scripts/world/main.gd) e Sanatorio (scenes/sanatorio/sanatorio_main.gd):
# le due scene mantengono solo spawn positionale e handler del timer.

const WAVE_SIZE := 10
const MAX_ACTIVE := 12
const WAVE_INTERVAL := 10.0


static func can_spawn(ready: bool, player: Player) -> bool:
	return ready and is_instance_valid(player) and not player.is_dead


static func spawn_wave(requested: int, alive_count: Callable, spawn_one: Callable) -> int:
	var spawned := 0
	var amount := clampi(requested, 1, WAVE_SIZE)
	for i in range(amount):
		if int(alive_count.call()) >= MAX_ACTIVE:
			break
		if bool(spawn_one.call()):
			spawned += 1
	return spawned


static func make_timer(host: Node, interval: float, on_timeout: Callable) -> Timer:
	var timer := Timer.new()
	timer.name = "ArmaliAutoSpawnTimer"
	timer.wait_time = interval
	timer.one_shot = false
	timer.timeout.connect(on_timeout)
	host.add_child(timer)
	return timer


static func tick(can: bool, timer: Timer, spawn_wave_now: Callable) -> void:
	# Fine partita / morte del giocatore: l'ondata automatica si ferma da sola.
	if not can:
		if is_instance_valid(timer):
			timer.stop()
		return
	spawn_wave_now.call()
