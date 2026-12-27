class_name AmbienceSynth
extends RefCounted

# Loop ambientali sintetici (T4.1/T4.2 del piano overhaul): nessun asset
# esterno, tutto generato a codice come i passi del player. Ogni loop e'
# reso continuo incrociando la coda con la testa. Cache statica per kind.

static var _cache := {}
static var _shot_cache := {}


static func make_loop(kind: StringName) -> AudioStreamWAV:
	if _cache.has(kind):
		return _cache[kind]
	var rate := 22050
	var duration := 2.0
	match kind:
		&"crackle", &"fan", &"crt", &"drip":
			duration = 3.0
		&"city", &"radio", &"tension":
			duration = 4.0
	var count := int(rate * duration)
	var data := PackedFloat32Array()
	data.resize(count)
	var pops: Array = []
	if kind == &"crackle":
		for i in range(70):
			pops.append([randf() * duration, randf_range(0.2, 0.9)])
	var brown := 0.0
	for i in range(count):
		var t := float(i) / rate
		var v := 0.0
		match kind:
			&"hum":
				v = sin(TAU * 100.0 * t) * 0.3 + sin(TAU * 200.0 * t) * 0.12 + randf_range(-1.0, 1.0) * 0.02
			&"crackle":
				brown = (brown + 0.02 * randf_range(-1.0, 1.0)) * 0.98
				v = brown * 3.2
				for p in pops:
					var dt: float = t - float(p[0])
					if dt >= 0.0 and dt < 0.05:
						v += float(p[1]) * exp(-dt * 90.0) * randf_range(-1.0, 1.0)
				v *= 0.75 + 0.25 * sin(TAU * t * 0.7)
			&"fridge":
				var gate := 0.8 + 0.2 * sin(TAU * t * 0.5)
				v = (sin(TAU * 120.0 * t) * 0.3 + sin(TAU * 240.0 * t) * 0.14
					+ sin(TAU * 360.0 * t) * 0.06) * gate
			&"fan":
				brown = (brown + 0.05 * randf_range(-1.0, 1.0)) * 0.96
				var blade := 0.75 + 0.25 * sin(TAU * t * 3.7) * sin(TAU * t * 0.9)
				v = brown * 2.6 * blade + sin(TAU * 100.0 * t) * 0.05
			&"crt":
				v = sin(TAU * 7900.0 * t) * 0.035 + sin(TAU * 100.0 * t) * 0.08
				if randf() < 0.0006:
					v += randf_range(-1.0, 1.0) * 0.25
			&"radio":
				brown = (brown + 0.08 * randf_range(-1.0, 1.0)) * 0.9
				var notes := [220.0, 262.0, 330.0, 262.0, 196.0, 247.0]
				var note: float = notes[int(t * 2.0) % notes.size()]
				var gate2 := 0.55 + 0.45 * sin(TAU * t * 2.0)
				v = brown * 0.9 + sin(TAU * note * t) * 0.12 * gate2 + sin(TAU * note * 2.0 * t) * 0.04 * gate2
			&"drip":
				brown = (brown + 0.02 * randf_range(-1.0, 1.0)) * 0.98
				v = brown * 0.35
				var ph := fmod(t, 0.75)
				if ph < 0.09:
					var env3 := exp(-ph * 45.0)
					v += sin(TAU * lerpf(950.0, 420.0, ph / 0.09) * t) * env3 * 0.4
			&"mucus_charge":
				# Gorgoglia umido: basso viscido + bollicine che salgono.
				brown = (brown + 0.04 * randf_range(-1.0, 1.0)) * 0.97
				v = brown * 2.4 + sin(TAU * (95.0 + 45.0 * sin(TAU * t * 1.7)) * t) * 0.16
				if randf() < 0.004:
					v += sin(TAU * randf_range(300.0, 700.0) * t) * 0.10
			&"tension":
				var trem := 0.75 + 0.25 * sin(TAU * t * 0.27)
				v = (sin(TAU * 55.0 * t) * 0.32 + sin(TAU * 58.3 * t) * 0.22
					+ sin(TAU * 82.4 * t) * 0.14) * trem
			_:
				# city: rumore marrone basso + ronzio lontano, lento respiro
				brown = (brown + 0.03 * randf_range(-1.0, 1.0)) * 0.995
				var lfo := 0.8 + 0.2 * sin(TAU * t * 0.23)
				v = (brown * 2.4 + sin(TAU * 55.0 * t) * 0.05) * lfo
		data[i] = v
	# Incrocio di cucitura: la coda sfuma nella testa, il loop non clicca.
	var fade := int(rate * 0.25)
	for j in range(fade):
		var idx := count - fade + j
		var a := float(j) / float(fade)
		data[idx] = lerpf(data[idx], data[j], a)
	var wav := _finish(data, rate, true)
	_cache[kind] = wav
	return wav


static func _finish(data: PackedFloat32Array, rate: int, loop: bool) -> AudioStreamWAV:
	var samples := PackedByteArray()
	for i in range(data.size()):
		var sample := int(clampf(data[i], -1.0, 1.0) * 32767.0)
		samples.append(sample & 0xff)
		samples.append((sample >> 8) & 0xff)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = samples
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = data.size()
	return wav


# One-shot sintetici (manipolazioni armi, colpi nemici, eventi lontani, blip).
static func make_one_shot(kind: StringName) -> AudioStreamWAV:
	if _shot_cache.has(kind):
		return _shot_cache[kind]
	var rate := 22050
	var duration := 0.4
	match kind:
		&"pistol_reload":
			duration = 0.55
		&"siren":
			duration = 1.8
		&"shout", &"glass":
			duration = 0.6
		&"blip":
			duration = 0.09
	var count := int(rate * duration)
	var data := PackedFloat32Array()
	data.resize(count)
	var brown := 0.0
	for i in range(count):
		var t := float(i) / rate
		var frac := float(i) / float(maxi(count, 1))
		var v := 0.0
		match kind:
			&"blip":
				v = sin(TAU * 720.0 * t) * exp(-t * 30.0) * 0.35
			&"pistol_draw":
				v = _click(t, 0.0) * 0.5 + _noise_burst(t, 0.03, 0.05, 0.3)
			&"pistol_reload":
				v = _click(t, 0.02) * 0.5 + _click(t, 0.18) * 0.4 + _click(t, 0.38) * 0.6
			&"fists_whoosh":
				brown = (brown + 0.15 * randf_range(-1.0, 1.0)) * 0.85
				v = brown * 2.2 * sin(PI * frac)
			&"clunk":
				v = sin(TAU * 95.0 * t) * exp(-t * 22.0) * 0.7 + _noise_burst(t, 0.0, 0.06, 0.4)
			&"creak":
				var env := sin(PI * clampf(frac * 1.15, 0.0, 1.0))
				v = sin(TAU * (190.0 + 70.0 * sin(t * 38.0)) * t) * env * 0.3
			&"siren":
				var f := 650.0 + 480.0 * absf(sin(PI * t / 0.9))
				v = (sin(TAU * f * t) * 0.3 + sin(TAU * f * 2.0 * t) * 0.1) * (1.0 - frac * 0.5)
			&"glass":
				brown = (brown + 0.3 * randf_range(-1.0, 1.0)) * 0.7
				v = brown * 3.0 * exp(-t * 7.0) + sin(TAU * 3400.0 * t) * exp(-t * 10.0) * 0.2
			&"shout":
				var f2 := lerpf(320.0, 170.0, frac)
				v = (sin(TAU * f2 * t) * 0.45 + sin(TAU * f2 * 2.7 * t) * 0.15) * sin(PI * frac) + randf_range(-1.0, 1.0) * 0.08 * sin(PI * frac)
			&"grunt_hit":
				brown = (brown + 0.2 * randf_range(-1.0, 1.0)) * 0.8
				v = brown * 2.0 * exp(-t * 14.0) + sin(TAU * 130.0 * t) * exp(-t * 18.0) * 0.4
			&"spitter_hit":
				v = sin(TAU * lerpf(420.0, 110.0, frac) * t) * exp(-t * 9.0) * 0.5
			&"charger_hit":
				v = sin(TAU * 72.0 * t) * exp(-t * 11.0) * 0.8 + _noise_burst(t, 0.0, 0.05, 0.35)
			&"lighter_click":
				v = _click(t, 0.0) * 0.6 + _click(t, 0.09) * 0.45
			&"switch_click":
				v = _click(t, 0.0) * 0.55
			&"mucus_spit":
				brown = (brown + 0.25 * randf_range(-1.0, 1.0)) * 0.75
				v = brown * 2.6 * exp(-t * 6.0) + sin(TAU * lerpf(520.0, 130.0, frac) * t) * exp(-t * 7.0) * 0.4
			&"mucus_splat":
				brown = (brown + 0.2 * randf_range(-1.0, 1.0)) * 0.8
				v = brown * 2.2 * exp(-t * 9.0) + sin(TAU * lerpf(210.0, 65.0, frac) * t) * exp(-t * 10.0) * 0.45
			_:
				v = sin(TAU * 440.0 * t) * exp(-t * 8.0) * 0.3
		data[i] = v
	var wav := _finish(data, rate, false)
	_shot_cache[kind] = wav
	return wav


static func _click(t: float, start: float) -> float:
	var dt := t - start
	if dt < 0.0 or dt > 0.06:
		return 0.0
	return (sin(TAU * 2400.0 * dt) * 0.5 + randf_range(-1.0, 1.0) * 0.5) * exp(-dt * 70.0)


static func _noise_burst(t: float, start: float, dur: float, amp: float) -> float:
	var dt := t - start
	if dt < 0.0 or dt > dur:
		return 0.0
	var env := sin(PI * dt / dur)
	return randf_range(-1.0, 1.0) * env * amp
