class_name DayNight
extends Node

# Ciclo giorno/notte. Si parte all'alba; dopo DAY_LENGTH (22 minuti) cala la notte,
# che dura NIGHT_LENGTH, poi torna l'alba. Colori morbidi e chiari, con tante sfumature.

signal night_fell
signal dawn_broke

const DAY_LENGTH := 22.0 * 60.0
const NIGHT_LENGTH := 8.0 * 60.0
const CYCLE := DAY_LENGTH + NIGHT_LENGTH

# Look gotico: tutto piu' scuro e piu' spento (0 = com'era, piu' alto = piu' cupo)
const GLOOM_DARKEN := 0.18
const GLOOM_DESAT := 0.35

# Tappe del ciclo: [secondi, cielo alto, orizzonte, terreno, sole/luna, energia sole, ambiente, nebbia]
# Palette viola/lilla: l'alba e' rosa-viola, il giorno lavanda, il tramonto magenta, la notte indaco.
const STOPS := [
	[0.0,    Color(0.34, 0.24, 0.58), Color(0.95, 0.62, 0.74), Color(0.26, 0.18, 0.34), Color(1.00, 0.78, 0.70), 0.9, 0.85, Color(0.74, 0.52, 0.70)],
	[240.0,  Color(0.38, 0.28, 0.68), Color(0.80, 0.62, 0.86), Color(0.30, 0.24, 0.38), Color(1.00, 0.90, 0.86), 1.3, 1.00, Color(0.66, 0.54, 0.78)],
	[660.0,  Color(0.36, 0.26, 0.70), Color(0.74, 0.62, 0.90), Color(0.30, 0.25, 0.40), Color(1.00, 0.95, 0.92), 1.5, 1.10, Color(0.62, 0.54, 0.80)],
	[1080.0, Color(0.38, 0.24, 0.62), Color(0.92, 0.62, 0.78), Color(0.28, 0.20, 0.34), Color(1.00, 0.82, 0.72), 1.2, 1.00, Color(0.78, 0.54, 0.72)],
	[1240.0, Color(0.28, 0.16, 0.48), Color(0.95, 0.46, 0.62), Color(0.20, 0.12, 0.26), Color(1.00, 0.60, 0.50), 0.8, 0.80, Color(0.70, 0.40, 0.58)],
	[1320.0, Color(0.14, 0.09, 0.34), Color(0.50, 0.28, 0.56), Color(0.12, 0.08, 0.20), Color(0.80, 0.50, 0.60), 0.0, 0.62, Color(0.34, 0.20, 0.46)],
	[1440.0, Color(0.06, 0.04, 0.20), Color(0.20, 0.14, 0.40), Color(0.07, 0.05, 0.14), Color(0.62, 0.62, 1.00), 0.0, 0.50, Color(0.14, 0.10, 0.30)],
	[1700.0, Color(0.07, 0.05, 0.22), Color(0.22, 0.15, 0.42), Color(0.07, 0.05, 0.14), Color(0.62, 0.62, 1.00), 0.0, 0.50, Color(0.15, 0.11, 0.32)],
	[1780.0, Color(0.20, 0.14, 0.42), Color(0.62, 0.38, 0.62), Color(0.16, 0.11, 0.26), Color(1.00, 0.66, 0.62), 0.0, 0.66, Color(0.50, 0.34, 0.56)],
]

# Cielo viola con nubi: shader procedurale (nubi che scorrono lente, stelle di notte, alone di sole/luna).
# Nel passaggio "cubemap" (luce ambientale) le nubi e le stelle sono saltate: costa poco anche su Android.
const SKY_SHADER := """
shader_type sky;
uniform vec3 sky_top : source_color = vec3(0.3, 0.2, 0.5);
uniform vec3 sky_horizon : source_color = vec3(0.7, 0.5, 0.8);
uniform vec3 ground_color : source_color = vec3(0.15, 0.1, 0.22);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.85, 0.95);
uniform vec3 cloud_dark : source_color = vec3(0.3, 0.2, 0.45);
uniform vec3 warm_orange : source_color = vec3(1.0, 0.5, 0.14);   // orizzonte arancione (come i lampioni)
uniform vec3 warm_red : source_color = vec3(0.9, 0.2, 0.22);      // sfumatura rossa sopra l'arancio
uniform vec3 tint_pink : source_color = vec3(1.0, 0.55, 0.78);    // macchie rosa
uniform vec3 tint_azure : source_color = vec3(0.35, 0.7, 1.0);    // macchie azzurre
uniform float glow = 0.6;          // forza dell'orizzonte caldo (0..1)
uniform float cloud_cover = 0.52;
uniform float cloud_soft = 0.2;
uniform float stars = 0.0;
// Il tempo per nubi/stelle usa il built-in TIME: nessun uniform cambia ogni
// frame, cosi' la radiance INCREMENTAL dello sky puo' convergere e non si
// riavvia continuamente (che su D3D12 portava a crash dopo pochi secondi).
uniform vec2 wind = vec2(0.010, 0.004);
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return s;
}
void sky() {
	vec3 d = EYEDIR;
	float up = d.y;
	float t = clamp(up, 0.0, 1.0);
	// Base: viola dominante, dall'orizzonte lilla allo zenit
	vec3 col = up >= 0.0 ? mix(sky_horizon, sky_top, pow(t, 0.55)) : mix(sky_horizon, ground_color, clamp(-up * 3.0, 0.0, 1.0));
	// Orizzonte caldo: arancione sul filo, rosso subito sopra, poi sfuma nel viola
	vec3 warm = mix(warm_orange, warm_red, smoothstep(0.0, 0.16, t));
	float band = (1.0 - smoothstep(0.0, 0.42, t)) * glow;
	col = mix(col, warm, clamp(band, 0.0, 0.92));
	if (up < 0.0) {
		col = mix(col, warm_orange * 0.55, exp(-abs(up) * 14.0) * glow * 0.6);   // l'arancio scende appena sotto la linea
	}
	// Alone di sole e luna (ognuno col suo colore)
	if (LIGHT0_ENABLED) {
		float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
		col += LIGHT0_COLOR * min(LIGHT0_ENERGY, 2.0) * (pow(s, 220.0) * 0.9 + pow(s, 14.0) * 0.12);
	}
	if (LIGHT1_ENABLED) {
		float s = max(dot(d, LIGHT1_DIRECTION), 0.0);
		col += LIGHT1_COLOR * min(LIGHT1_ENERGY, 2.0) * (pow(s, 220.0) * 0.9 + pow(s, 14.0) * 0.12);
	}
	// Disco lunare: luna piena velata, legata alla direzione della luce notturna.
	if (LIGHT1_ENABLED && LIGHT1_ENERGY > 0.01) {
		float moon_dot = dot(d, LIGHT1_DIRECTION);
		float moon_disc = smoothstep(cos(0.022), cos(0.017), moon_dot);
		float moon_halo = pow(max(moon_dot, 0.0), 180.0) * 0.22;
		vec2 moon_uv = d.xz / max(d.y, 0.001);
		float craters = fbm(moon_uv * 420.0 + vec2(12.0, 7.0));
		vec3 moon_col = mix(vec3(0.40, 0.43, 0.52), vec3(0.82, 0.83, 0.78), craters);
		col = mix(col, moon_col, moon_disc * 0.92);
		col += vec3(0.28, 0.31, 0.42) * moon_halo;
	}
	if (!AT_CUBEMAP_PASS && up > 0.0) {
		float fade = smoothstep(0.0, 0.2, up);
		vec2 uv = d.xz / (up + 0.2);
		// Macchie di rosa e azzurro, appena accennate, che si spostano lentissime nel cielo alto
		vec2 q = uv * 0.55 + vec2(TIME * 0.002, -TIME * 0.0015);
		float mp = smoothstep(0.55, 0.85, fbm(q + vec2(4.3, 1.7)));
		float ma = smoothstep(0.58, 0.88, fbm(q * 1.2 + vec2(-8.1, 5.9)));
		col = mix(col, tint_pink, mp * 0.08 * smoothstep(0.08, 0.5, up));
		col = mix(col, tint_azure, ma * 0.06 * smoothstep(0.25, 0.7, up));
		// Nubi
		vec2 p = uv * 1.05 + wind * TIME;
		float n = fbm(p);
		float n2 = fbm(p * 2.3 + vec2(TIME * 0.008, 3.7));
		float dens = smoothstep(1.0 - cloud_cover - cloud_soft, 1.0 - cloud_cover + cloud_soft, n * 0.75 + n2 * 0.25);
		vec2 toward = LIGHT0_ENABLED ? LIGHT0_DIRECTION.xz : (LIGHT1_ENABLED ? LIGHT1_DIRECTION.xz : vec2(0.0));
		float lit = clamp(0.55 + (fbm(p + toward * 0.12) - n) * 2.4, 0.0, 1.0);
		// Vicino all'orizzonte le nubi prendono il colore caldo (arancio/rosso), come illuminate dal basso
		vec3 cl = mix(cloud_dark, cloud_light, lit);
		cl = mix(cl, warm, (1.0 - smoothstep(0.0, 0.35, up)) * glow * 0.65);
		col = mix(col, cl, dens * fade * 0.9);
		if (stars > 0.01) {
			vec3 qs = floor(d * 170.0);
			float h = fract(sin(dot(qs, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			float tw = 0.6 + 0.4 * sin(TIME * 2.0 + h * 60.0);
			col += vec3(0.85, 0.85, 1.0) * step(0.9965, h) * tw * stars * (1.0 - dens) * smoothstep(0.02, 0.25, up);
		}
	}
	COLOR = col;
}
"""

@export var world_environment: WorldEnvironment
@export var sun: DirectionalLight3D
@export var time_scale: float = 1.0

var moon: DirectionalLight3D
var time: float = 0.0
var was_night := false
var cycle_enabled := true
var sky_material: ShaderMaterial
var clock := 0.0
var visual_update_timer := 0.0
var darkness: float = 0.0   # 0 = giorno pieno, 1 = notte fonda


func _ready() -> void:
	add_to_group("day_night")
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.62, 1.0)
	moon.light_energy = 0.0
	moon.shadow_enabled = false   # ottimizzazione: la luna non proietta ombre
	moon.light_angular_distance = 1.2
	moon.shadow_blur = 2.0
	moon.light_specular = 0.0
	add_child(moon)
	if sun != null:
		sun.light_specular = 0.25
		sun.light_angular_distance = 0.8   # ombre morbide, piu' realistiche
		sun.shadow_blur = 1.6
		sun.directional_shadow_max_distance = 120.0
		sun.directional_shadow_blend_splits = true
	var env := world_environment.environment
	var shader := Shader.new()
	shader.code = SKY_SHADER
	sky_material = ShaderMaterial.new()
	sky_material.shader = shader
	env.sky.sky_material = sky_material
	# INCREMENTAL aggiorna la radiance a pezzi in piu' frame: REALTIME la
	# ricalcolerebbe OGNI frame e su D3D12 esaurisce la VRAM (crash dopo secondi).
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# NOTA: adjustment_*/glow_*/fog_* non si impostano qui. lighting_fx.gd e
	# main.gd sono i proprietari di quei valori; scriverli qui li faceva
	# sovrascrivere a vicenda (contrast 1.0 vs 1.16, glow 0.22 vs 0.3, ...).
	was_night = is_night()
	apply(time)


func _process(delta: float) -> void:
	clock += delta
	if cycle_enabled:
		time = fposmod(time + delta * time_scale, CYCLE)
	visual_update_timer += delta
	if visual_update_timer >= 0.05:
		visual_update_timer = fposmod(visual_update_timer, 0.05)
		apply(time)
	var night := time >= DAY_LENGTH
	if night and not was_night:
		night_fell.emit()
	elif was_night and not night:
		dawn_broke.emit()
	was_night = night


func is_night() -> bool:
	return time >= DAY_LENGTH


func set_time_of_day(value: float) -> void:
	time = fposmod(value, CYCLE)
	was_night = is_night()
	apply(time)


func set_night(enabled: bool) -> void:
	set_time_of_day(DAY_LENGTH + NIGHT_LENGTH * 0.25 if enabled else DAY_LENGTH * 0.5)


func toggle_cycle() -> bool:
	cycle_enabled = not cycle_enabled
	return cycle_enabled


# Ora del giorno come testo: il giorno va dalle 05:30 alle 19:30, la notte dalle 19:30 alle 05:30
func clock_text() -> String:
	var minutes: float
	if time < DAY_LENGTH:
		minutes = 330.0 + time / DAY_LENGTH * 840.0
	else:
		minutes = 1170.0 + (time - DAY_LENGTH) / NIGHT_LENGTH * 600.0
	var m := int(minutes) % 1440
	return "%02d:%02d" % [m / 60, m % 60]


# Leggero scurimento: i colori restano lilla e morbidi
func _tint(c: Color, amount: float = 0.4) -> Color:
	var g := c.get_luminance()
	return c.lerp(Color(g, g, g), GLOOM_DESAT).darkened(0.12 * amount + GLOOM_DARKEN)


func apply(t: float) -> void:
	var tt := t
	# Dopo l'ultima tappa si torna all'alba (interpolazione verso la prima tappa a fine ciclo)
	var a: Array = STOPS[STOPS.size() - 1]
	var b: Array = STOPS[0]
	var span := CYCLE - float(a[0])
	var k := 0.0
	var found := false
	for i in range(STOPS.size() - 1):
		if tt >= float(STOPS[i][0]) and tt < float(STOPS[i + 1][0]):
			a = STOPS[i]
			b = STOPS[i + 1]
			span = float(b[0]) - float(a[0])
			k = (tt - float(a[0])) / span
			found = true
			break
	if not found:
		k = (tt - float(a[0])) / span
	k = smoothstep(0.0, 1.0, k)

	var env := world_environment.environment
	var top := _tint((a[1] as Color).lerp(b[1], k))
	var horizon := _tint((a[2] as Color).lerp(b[2], k), 0.5)
	var ground := _tint((a[3] as Color).lerp(b[3], k), 0.5)
	var sun_color: Color = ((a[4] as Color).lerp(b[4], k)).lerp(Color(1.0, 0.9, 0.97), 0.25)
	var sun_energy: float = lerpf(float(a[5]), float(b[5]), k) * 0.42
	env.ambient_light_energy = lerpf(float(a[6]), float(b[6]), k) * 0.6
	# Ora d'oro: 1 quando il sole e' basso (alba/tramonto), 0 a mezzogiorno e a notte fonda
	var golden := 0.0
	if t < DAY_LENGTH:
		golden = 1.0 - smoothstep(0.0, 0.35, sin(t / DAY_LENGTH * PI))
	else:
		var nn := (t - DAY_LENGTH) / NIGHT_LENGTH
		golden = 1.0 - smoothstep(0.0, 0.15, minf(nn, 1.0 - nn))
	darkness = clampf(1.0 - (env.ambient_light_energy - 0.4) / 0.6, 0.0, 1.0)
	# Di giorno arancio chiaro; di notte arancio "sodio" dei lampioni di paese, piu' saturo e piu' scuro
	var orange := Color(1.0, 0.56, 0.2).lerp(Color(1.0, 0.42, 0.1), darkness).darkened(0.4 * darkness)
	var red := Color(0.92, 0.22, 0.24).darkened(0.35 * darkness)
	var glow := clampf(0.5 + 0.4 * golden + 0.18 * darkness, 0.0, 1.0)
	# Nubi: chiare e rosate di giorno, scure e viola di notte; stelle solo quando e' buio
	var day := 1.0 - darkness
	sky_material.set_shader_parameter("warm_orange", orange)
	sky_material.set_shader_parameter("warm_red", red)
	sky_material.set_shader_parameter("tint_pink", Color(1.0, 0.55, 0.78).darkened(0.4 * darkness))
	sky_material.set_shader_parameter("tint_azure", Color(0.35, 0.7, 1.0).darkened(0.45 * darkness))
	sky_material.set_shader_parameter("glow", glow)
	sky_material.set_shader_parameter("sky_top", top)
	sky_material.set_shader_parameter("sky_horizon", horizon)
	sky_material.set_shader_parameter("ground_color", ground)
	sky_material.set_shader_parameter("cloud_light", horizon.lerp(Color(1.0, 0.92, 0.97), 0.5 * day + 0.1).darkened(0.35 * darkness))
	sky_material.set_shader_parameter("cloud_dark", top.lerp(horizon, 0.25).darkened(0.1))
	sky_material.set_shader_parameter("cloud_cover", lerpf(0.62, 0.58, darkness))   # cielo coperto
	sky_material.set_shader_parameter("stars", clampf((darkness - 0.45) * 2.2, 0.0, 1.0))
	# time_v non esiste piu': le nubi usano il built-in TIME, cosi' gli uniform
	# cambiano solo col ciclo giorno/notte e la radiance incrementale converge.

	if t < DAY_LENGTH:
		# Il sole sale dall'orizzonte e ci ritorna alla fine del giorno
		var d := t / DAY_LENGTH
		var elev := maxf(deg_to_rad(2.5), sin(d * PI) * deg_to_rad(62.0))
		var azim := lerpf(deg_to_rad(110.0), deg_to_rad(-110.0), d)
		sun.rotation = Vector3(-elev, azim, 0.0)
		sun.light_color = sun_color
		sun.light_energy = sun_energy * clampf(sin(d * PI) * 4.0, 0.15, 1.0)
		sun.visible = true
		moon.light_energy = 0.0
		moon.visible = false
	else:
		# Di notte il sole scompare e sale una luna azzurra e morbida
		var n := (t - DAY_LENGTH) / NIGHT_LENGTH
		sun.visible = false
		moon.visible = true
		var m_elev := maxf(deg_to_rad(8.0), sin(n * PI) * deg_to_rad(55.0))
		moon.rotation = Vector3(-m_elev, lerpf(deg_to_rad(100.0), deg_to_rad(-100.0), n), 0.0)
		moon.light_energy = 0.42 * smoothstep(0.0, 0.12, n) * (1.0 - smoothstep(0.88, 1.0, n))
	if t >= DAY_LENGTH - 20.0 and t < DAY_LENGTH:
		sun.light_energy *= (DAY_LENGTH - t) / 20.0
