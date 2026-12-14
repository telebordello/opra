class_name ColorMood
extends RefCounted

# Tono dei colori di mondo/effetti: 1 = originale, 0 = gotico americano
# con calore Twin Peaks (ardesia, azzurro freddo, crema, ambra, rosso tenda;
# neri profondi, verdi di bosco, gialli ocra).
# Il ciclo giorno/notte NON e' toccato: qui ci sono solo luci, VFX e oggetti.
#
# La blend e' lineare tra "dark" (palette gotica, slider a 0) e "bright"
# (palette originale, slider a 1). A 0 il mondo e' cupo ma caldo: marroni
# terrosi, verdi di sottobosco, gialli/ambra di lampada a gas, inquietante
# ma accogliente, mai bianco acceso.

static func blend(dark: Color, bright: Color) -> Color:
	return dark.lerp(bright, clampf(GameSettings.color_mood, 0.0, 1.0))


# --- Rebinding automatico -------------------------------------------------
# I materiali/le luci creati una volta resterebbero col colore del momento
# (di solito quello originale), anche quando lo slider cambia. Qui registriamo
# le proprieta' da ricalcolare; GameSettings le aggiorna quando il tono cambia.
static var _bindings: Array[Dictionary] = []

static func bind(target: Object, property: StringName, role: String, index: int = 0) -> void:
	if not is_instance_valid(target):
		return
	_bindings.append({"target": target, "property": property, "role": role, "index": index})


static func bind_shader(target: Object, param: StringName, role: String, index: int = 0) -> void:
	if not is_instance_valid(target):
		return
	_bindings.append({"target": target, "shader_param": param, "role": role, "index": index})


static func color_for_role(role: String, index: int = 0) -> Color:
	match role:
		"street_light": return street_light()
		"lantern": return lantern()
		"muzzle": return muzzle()
		"blood": return blood()
		"rage": return rage()
		"neon_red": return neon_red()
		"neon_green": return neon_green()
		"fire_glow": return fire_glow()
		"window": return window()
		"warm": return warm()
		"cold_white": return cold_white()
		"diner": return diner_light(index)
		"gas": return gas_light(index)
	return Color.WHITE


static func apply_all() -> void:
	var alive: Array[Dictionary] = []
	for entry in _bindings:
		var target: Object = entry["target"]
		if not is_instance_valid(target):
			continue
		alive.append(entry)
		var color := color_for_role(str(entry["role"]), int(entry["index"]))
		if entry.has("shader_param"):
			if target.has_method("set_shader_parameter"):
				target.call("set_shader_parameter", entry["shader_param"], color)
		else:
			target.set(entry["property"], color)
	_bindings = alive


static func neon_red() -> Color:
	return blend(Color(0.45, 0.12, 0.10), Color(1.0, 0.12, 0.16))


static func neon_green() -> Color:
	return blend(Color(0.08, 0.12, 0.08), Color(0.20, 1.0, 0.50))


static func cold_white() -> Color:
	return blend(Color(0.30, 0.28, 0.24), Color(0.62, 0.78, 1.0))


static func warm() -> Color:
	return blend(Color(0.45, 0.30, 0.18), Color(1.0, 0.60, 0.26))


static func window() -> Color:
	return blend(Color(0.50, 0.40, 0.22), Color(1.0, 0.70, 0.34))


static func rage() -> Color:
	return blend(Color(0.35, 0.08, 0.06), Color(1.0, 0.05, 0.04))


static func street_light() -> Color:
	return blend(Color(0.40, 0.28, 0.16), Color(1.0, 0.62, 0.26))


static func lantern() -> Color:
	return blend(Color(0.35, 0.25, 0.12), Color(1.0, 0.74, 0.42))


static func muzzle() -> Color:
	return blend(Color(0.50, 0.35, 0.15), Color(1.0, 0.85, 0.20))


static func blood() -> Color:
	return blend(Color(0.30, 0.06, 0.05), Color(0.55, 0.02, 0.02))


static func fire_glow() -> Color:
	return blend(Color(0.45, 0.25, 0.10), Color(1.0, 0.45, 0.10))


static func bark() -> Color:
	return blend(Color(0.08, 0.06, 0.04), Color(0.075, 0.045, 0.035))


static func foliage(index: int) -> Color:
	var dark := [Color(0.06, 0.09, 0.06), Color(0.07, 0.10, 0.07), Color(0.08, 0.09, 0.07)]
	var bright := [Color(0.025, 0.055, 0.043), Color(0.045, 0.065, 0.045), Color(0.09, 0.035, 0.055)]
	var i := index % 3
	return blend(dark[i], bright[i])


static func bush() -> Color:
	return blend(Color(0.06, 0.08, 0.05), Color(0.025, 0.055, 0.035))


static func diner_light(index: int) -> Color:
	var dark := [Color(0.45, 0.32, 0.16), Color(0.48, 0.35, 0.18)]
	var bright := [Color(1.0, 0.66, 0.35), Color(1.0, 0.84, 0.58)]
	return blend(dark[index % 2], bright[index % 2])


static func gas_light(index: int) -> Color:
	var dark := [Color(0.25, 0.28, 0.22), Color(0.28, 0.30, 0.24)]
	var bright := [Color(0.72, 0.86, 1.0), Color(1.0, 0.72, 0.32)]
	return blend(dark[index % 2], bright[index % 2])


static func npc_color(role: String) -> Color:
	match role:
		"wood": return blend(Color(0.20, 0.14, 0.10), Color(0.35, 0.22, 0.12))
		"skin": return blend(Color(0.45, 0.35, 0.28), Color(0.75, 0.55, 0.42))
		"coat": return blend(Color(0.10, 0.10, 0.12), Color(0.20, 0.20, 0.24))
		"beard": return blend(Color(0.55, 0.52, 0.48), Color(0.82, 0.82, 0.80))
	return Color.WHITE
