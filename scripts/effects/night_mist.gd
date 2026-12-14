class_name NightMist
extends Node3D

# Foschia bassa e luminosa: un volume di nebbia (FogVolume) che striscia sul selciato e si addensa
# di notte. Essendo nebbia volumetrica, cattura la luce dei lampioni e della luna: aloni attorno alle
# lampade, coni di luce visibili, bagliore arancio nella bruma. Funziona con Forward+ e con
# "Effetti grafici avanzati" attivi; senza, ci pensa GroundFog (piani di nebbia).
# Tutte le manopole sono le costanti qui sotto.

const HEIGHT := 4.0                  # altezza del volume in metri
const SCALE_HEIGHT := 0.9            # piu' basso = la nebbia resta incollata a terra
const DENSITY_DAY := 0.010
const DENSITY_NIGHT := 0.065
const EDGE_FADE := 0.14              # dissolvenza ai bordi del volume (frazione della sua larghezza)
const ALBEDO_DAY := Color(0.72, 0.62, 0.82)
const ALBEDO_NIGHT := Color(0.42, 0.42, 0.52)   # grigio-bluastro: i lampioni la tingono d'arancio da soli
const GLOBAL_DENSITY_DAY := 0.003
const GLOBAL_DENSITY_NIGHT := 0.002  # foschia uniforme leggera; il resto lo fa il volume basso
const ANISOTROPY := 0.62             # piu' alto = aloni piu' marcati guardando verso le luci

const SHADER_CODE := """
shader_type fog;

uniform float density = 0.2;
uniform vec3 albedo : source_color = vec3(0.56, 0.54, 0.64);
uniform float ground_y = 0.0;
uniform float scale_height = 1.15;
uniform float edge_fade = 0.14;
uniform float time_v = 0.0;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x),
                   mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
               mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x),
                   mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void fog() {
	vec3 wp = WORLD_POSITION;
	float h = max(wp.y - ground_y, 0.0);
	float layer = exp(-h / scale_height);
	// Banchi di nebbia che scivolano piano
	vec3 q = wp * vec3(0.085, 0.24, 0.085) + vec3(time_v * 0.035, time_v * 0.008, -time_v * 0.025);
	float n = noise(q) * 0.65 + noise(q * 2.3 + vec3(4.1, 1.7, 8.3)) * 0.35;
	float edge = smoothstep(0.0, edge_fade, min(min(UVW.x, 1.0 - UVW.x), min(UVW.z, 1.0 - UVW.z)));
	DENSITY = density * layer * (0.3 + 1.2 * n) * edge;
	ALBEDO = albedo;
}
"""

var fog_volume: FogVolume
var fog_material: ShaderMaterial
var world_env: WorldEnvironment
var day_night: DayNight
var elapsed := 0.0
var _active := false


func _ready() -> void:
	# Aspetta che mappa e giocatore siano pronti
	await get_tree().process_frame
	world_env = get_parent().get("world_environment") as WorldEnvironment
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	if map == null:
		push_warning("NightMist: nodo nel gruppo 'game_map' non trovato; foschia non creata.")
		return
	var rect := map.get_bounds()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var ground_y := player.global_position.y if player != null else 0.0

	var shader := Shader.new()
	shader.code = SHADER_CODE
	fog_material = ShaderMaterial.new()
	fog_material.shader = shader
	fog_material.set_shader_parameter("ground_y", ground_y)
	fog_material.set_shader_parameter("scale_height", SCALE_HEIGHT)
	fog_material.set_shader_parameter("edge_fade", EDGE_FADE)

	fog_volume = FogVolume.new()
	fog_volume.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fog_volume.size = Vector3(rect.size.x + 20.0, HEIGHT, rect.size.y + 20.0)
	fog_volume.material = fog_material
	add_child(fog_volume)
	var c := rect.get_center()
	fog_volume.global_position = Vector3(c.x, ground_y + HEIGHT * 0.5 - 0.3, c.y)
	GameSettings.settings_changed.connect(_apply_visibility)
	_apply_visibility()


func _apply_visibility() -> void:
	# La foschia volumetrica e' un effetto pesante: serve sia "Effetti grafici
	# avanzati" sia l'interruttore dedicato "Nebbia atmosferica".
	_active = GameSettings.advanced_graphics and GameSettings.atmospheric_fog
	if fog_volume != null:
		fog_volume.visible = _active
	if world_env != null and world_env.environment != null:
		world_env.environment.volumetric_fog_enabled = _active
		if _active:
			world_env.environment.volumetric_fog_anisotropy = ANISOTROPY


func _process(delta: float) -> void:
	if fog_material == null or not _active:
		return
	elapsed += delta
	if day_night == null:
		day_night = get_tree().get_first_node_in_group("day_night") as DayNight
	var dark := day_night.darkness if day_night != null else 0.0
	var k := smoothstep(0.0, 1.0, dark)
	fog_material.set_shader_parameter("time_v", elapsed)
	fog_material.set_shader_parameter("density", lerpf(DENSITY_DAY, DENSITY_NIGHT, k))
	fog_material.set_shader_parameter("albedo", ALBEDO_DAY.lerp(ALBEDO_NIGHT, k))
	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		env.volumetric_fog_density = lerpf(GLOBAL_DENSITY_DAY, GLOBAL_DENSITY_NIGHT, k)
		env.volumetric_fog_anisotropy = ANISOTROPY
