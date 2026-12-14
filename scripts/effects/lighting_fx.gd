class_name LightingFX
extends Node

# Atmosfera e illuminazione: la parte "calda e immersiva" del look.
#  - Colore: LUT morbida (luci color crema, ombre violacee), glow leggero, SSIL, fumo con raggi
#  - Schermo: shader con alone delicato sulle zone chiare, aberrazione appena accennata, vignetta
#    viola scuro, S-curve e dithering ordinato (maschera le bande dei gradienti)
#  - Lanterna del giocatore (player.lantern): UNICA luce calda sulla camera, morbida e stabile,
#    piu' forte col buio. Regolala con le costanti LANTERN_* qui sotto.
#  - Pulviscolo dorato nell'aria attorno al giocatore
# Tutte le manopole sono le costanti qui sotto.

const WARM := Vector3(1.04, 0.97, 0.93)     # tinta moltiplicata sull'immagine (quasi neutra)
const VIGNETTE := 0.42                       # 0 = niente, 1 = molto marcata
const BLOOM := 0.0                          # alone sulle zone chiare

# --- LANTERNA (regola qui) ---

const LANTERN_DAY := 0.25                    # energia di giorno...
const LANTERN_NIGHT := 1.2                  # ...e di notte (sale piano con il buio)
const LANTERN_RANGE := 14.0                 # portata in metri (cono davanti a te)
const LANTERN_ANGLE := 48.0                 # apertura del cono in gradi
const LANTERN_EDGE := 3.2                   # bordo del cono: piu' alto = sfuma piu' dolce
const LANTERN_ATTENUATION := 1.35            # >1 = luce piu' concentrata vicino a te, falloff piu' dolce
const LANTERN_FLICKER := 0.07                # tremolio (0 = fiamma ferma)
const LANTERN_FLICKER_SPEED := 2.2
const LANTERN_SPECULAR := 0.05               # riflessi lucidi (0 = opaca)
const MOTES_AMOUNT := 14

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float time_v = 0.0;
uniform float darkness = 0.0;
// Tono colori: 1 = look originale, 0 = cupo con la palette dell'interfaccia.
uniform float mood = 1.0;
uniform vec3 warm = vec3(1.02, 0.97, 0.95);
uniform float vignette = 0.28;
uniform float bloom = 0.18;
float bayer(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i.x + i.y * 4] / 16.0 - 0.5;
}
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);
	vec2 off = vec2(0.0);
	// Un solo campionamento quando il bloom e' disattivato (impostazione corrente).
	vec3 col = texture(screen_tex, uv).rgb;
	if (bloom > 0.001) {
		vec3 halo = vec3(0.0);
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			vec3 s = texture(screen_tex, uv + vec2(cos(a), sin(a)) * px * 7.0).rgb;
			halo += max(s - vec3(0.72), vec3(0.0));
		}
		col += (halo / 8.0) * bloom * vec3(1.0, 0.85, 0.85);
	}
	float breathe = 1.0 + sin(time_v * 1.3) * 0.015;
	col *= mix(vec3(1.0), warm, 0.55 + 0.45 * darkness) * breathe;
	col = mix(col, col * col * (3.0 - 2.0 * col), 0.12);
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, col * vec3(0.92, 0.9, 1.08), (1.0 - smoothstep(0.0, 0.35, lum)) * 0.5);
	// Gradazione gotico-americana con calore Twin Peaks: ombre ardesia,
	// mezzi toni grigio-caldo, luci crema, rosso tenda e ambra delle lampade.
	// Il cielo segue la tavolozza: notte blu-grigia, orizzonte velato.
	float mood_k = 1.0 - clamp(mood, 0.0, 1.0);
	if (mood_k > 0.001) {
		float ml = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 shadow = vec3(0.05, 0.065, 0.08);
		vec3 mid = vec3(0.44, 0.45, 0.46);
		vec3 high = vec3(0.94, 0.89, 0.79);
		vec3 palette = ml < 0.5 ? mix(shadow, mid, ml * 2.0) : mix(mid, high, (ml - 0.5) * 2.0);
		// Luminosita' quasi conservata: freddo e desaturato, non piatto.
		vec3 graded = palette * (0.74 + 0.36 * ml);
		// Rosso tenda: neon, sangue e tramonto restano accesi ma cupi.
		float red_like = smoothstep(0.02, 0.12, col.r - max(col.g, col.b));
		vec3 curtain_red = vec3(0.58, 0.27, 0.25) * (0.68 + 0.50 * ml);
		graded = mix(graded, curtain_red, red_like * 0.52);
		// Ambra calda per lampade e finestre: interni caldi nel bosco freddo.
		float amber_like = smoothstep(0.02, 0.10, min(col.r, col.g) - col.b) * (1.0 - red_like);
		vec3 amber = vec3(0.94, 0.70, 0.38) * (0.68 + 0.50 * ml);
		graded = mix(graded, amber, amber_like * 0.32);
		col = mix(col, graded, mood_k);
	}
	float v = smoothstep(0.18, 0.85, r2 * 1.6);
	vec3 vig = mix(vec3(0.42, 0.34, 0.5), vec3(0.30, 0.31, 0.34), mood_k);
	col = mix(col, col * vig, v * (vignette + 0.15 * darkness));
	col += bayer(FRAGCOORD.xy) / 96.0;
	COLOR = vec4(col, 1.0);
}
"""

var material: ShaderMaterial
var player: Player
var day_night: DayNight
var lantern   # FlickerSpot (scripts/effects/flicker_spot.gd)
var motes: CPUParticles3D
var leaves: CPUParticles3D
var t := 0.0
var _visual_update_timer := 0.0
var env: Environment


func _ready() -> void:
	var layer := CanvasLayer.new()
	# Dopo retro_post(1), prima di psx_style(3): gradazione/vignetta sul già pixelato.
	layer.layer = 2
	add_child(layer)
	var shader := Shader.new()
	shader.code = SHADER_CODE
	material = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("warm", WARM)
	material.set_shader_parameter("vignette", VIGNETTE)
	material.set_shader_parameter("bloom", BLOOM)
	material.set_shader_parameter("mood", GameSettings.color_mood)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = material
	layer.add_child(rect)
	GameSettings.settings_changed.connect(_apply_environment)
	GameSettings.color_mood_changed.connect(_apply_mood)
	# Dopo che main.gd ha applicato le impostazioni grafiche
	await get_tree().process_frame
	_apply_environment()


# Riapplica subito il tono colori e il colore della lanterna quando si muove lo slider.
func _apply_mood() -> void:
	if material != null:
		material.set_shader_parameter("mood", GameSettings.color_mood)
	if is_instance_valid(lantern):
		lantern.light_color = ColorMood.lantern()


# Ambiente 3D: LUT calda, glow morbido, luce indiretta e raggi nel fumo
func _apply_environment() -> void:
	var world_env := get_parent().get("world_environment") as WorldEnvironment
	if world_env == null or world_env.environment == null:
		return
	env = world_env.environment
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([Color(0.02, 0.0, 0.05), Color(0.42, 0.40, 0.47), Color(0.96, 0.92, 0.90)])
	var lut := GradientTexture1D.new()
	lut.gradient = gradient
	lut.width = 256
	env.adjustment_enabled = true
	env.adjustment_color_correction = lut
	env.adjustment_contrast = 1.16
	env.adjustment_saturation = 0.86
	# Alone vero attorno ai lampioni e ai riflessi: le lampadine sono emissive (HDR), il glow le raccoglie
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = 0.3
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	env.ssil_enabled = false   # ottimizzazione: l'illuminazione indiretta a schermo costa molto


func _process(delta: float) -> void:
	t += delta
	_visual_update_timer += delta
	if _visual_update_timer < 0.05:
		return
	_visual_update_timer = fposmod(_visual_update_timer, 0.05)
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Player
		day_night = get_tree().get_first_node_in_group("day_night") as DayNight
		if player != null:
			_tune_lantern()
			_build_motes()
		return
	var dark := day_night.darkness if day_night != null else 0.0
	material.set_shader_parameter("time_v", t)
	material.set_shader_parameter("darkness", dark)
	# Di notte l'alone e' piu' ampio e sensibile (lampioni, riflessi); di giorno resta discreto
	if env != null:
		var k := smoothstep(0.0, 1.0, dark)
		env.glow_intensity = lerpf(0.14, 0.45, k)
		env.glow_hdr_threshold = lerpf(1.5, 1.0, k)
	# Sale piano col buio (smoothstep: niente salti di luminosita')
	lantern.base_energy = lerpf(LANTERN_DAY, LANTERN_NIGHT, smoothstep(0.0, 1.0, dark))
	lantern.light_color = ColorMood.lantern()


# Una sola lanterna: quella creata dal Player. Qui la si regola (colore, raggio, tremolio).
func _tune_lantern() -> void:
	lantern = player.lantern
	lantern.light_color = ColorMood.lantern()
	lantern.spot_range = LANTERN_RANGE
	lantern.spot_angle = LANTERN_ANGLE
	lantern.spot_angle_attenuation = LANTERN_EDGE
	lantern.spot_attenuation = LANTERN_ATTENUATION
	lantern.light_specular = LANTERN_SPECULAR
	lantern.shadow_enabled = false
	lantern.flicker_amount = LANTERN_FLICKER
	lantern.flicker_speed = LANTERN_FLICKER_SPEED
	lantern.base_energy = LANTERN_DAY


# Pulviscolo che resta fermo nell'aria (coordinate di mondo) mentre ci si muove in mezzo
func _build_motes() -> void:
	# Pulviscolo caldo, visibile solo quando attraversa la luce: dà profondità all'aria.
	# È volutamente rado e poco contrastato, così non diventa neve o rumore sullo schermo.
	motes = CPUParticles3D.new()
	motes.name = "WarmAirMotes"
	motes.amount = MOTES_AMOUNT
	motes.lifetime = 7.0
	motes.preprocess = 3.0
	motes.local_coords = true
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(4.2, 2.2, 5.0)
	motes.direction = Vector3(0.12, 0.18, 0.0)
	motes.spread = 180.0
	motes.initial_velocity_min = 0.015
	motes.initial_velocity_max = 0.055
	motes.gravity = Vector3(0.0, 0.012, 0.0)
	motes.scale_amount_min = 0.65
	motes.scale_amount_max = 1.35
	motes.color = Color(1.0, 0.88, 0.66, 0.28)
	var mote_mesh := QuadMesh.new()
	mote_mesh.size = Vector2(0.018, 0.018)
	var mote_mat := StandardMaterial3D.new()
	mote_mat.albedo_color = Color(1.0, 0.82, 0.56, 0.26)
	mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mote_mat.roughness = 1.0
	mote_mesh.material = mote_mat
	motes.mesh = mote_mesh
	motes.position = Vector3(0.0, 0.0, -3.0)
	player.camera.add_child(motes)

	# Foglie scure rade, trascinate lentamente dal vento: dettaglio ambientale, non particelle luminose.
	leaves = CPUParticles3D.new()
	leaves.amount = 12
	leaves.lifetime = 11.0
	leaves.preprocess = 5.0
	leaves.local_coords = true
	leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(8.0, 3.5, 8.0)
	leaves.direction = Vector3(0.8, -0.25, 0.2)
	leaves.spread = 32.0
	leaves.initial_velocity_min = 0.12
	leaves.initial_velocity_max = 0.32
	leaves.gravity = Vector3(0.0, -0.025, 0.0)
	leaves.angular_velocity_min = -35.0
	leaves.angular_velocity_max = 35.0
	leaves.scale_amount_min = 0.65
	leaves.scale_amount_max = 1.15
	leaves.color = Color(0.24, 0.055, 0.07, 0.82)
	var leaf_mesh := QuadMesh.new()
	leaf_mesh.size = Vector2(0.075, 0.035)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.22, 0.045, 0.055, 0.88)
	leaf_mat.roughness = 1.0
	leaf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	leaf_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	leaf_mesh.material = leaf_mat
	leaves.mesh = leaf_mesh
	player.camera.add_child(leaves)