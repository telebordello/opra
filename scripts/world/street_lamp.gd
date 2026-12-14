class_name StreetLamp
extends Node3D

# Lampione di provincia: palo verde scuro, braccio, lanterna con luce al sodio (arancio caldo).
# Si accende al calare del buio (segue DayNight.darkness) e ha un leggerissimo ronzio di luce.
# Uso: var l := StreetLamp.new(); add_child(l); l.global_position = punto_a_terra
# Manopole: ColorMood.street_light(), ENERGY, RANGE.


const ENERGY := 3.4
const RANGE := 15.0
const HEIGHT := 3.4
const MAX_SHADER_LAMPS := 16      # quanti lampioni passano agli shader (riflessi, nebbia)

var light: SpotLight3D
var bulb: MeshInstance3D
var halo: MeshInstance3D
var bulb_mat: StandardMaterial3D
var halo_light: OmniLight3D
var halo_mat: StandardMaterial3D
var day_night: DayNight
var level := 0.0
var t := randf() * 50.0
var dip := 0.0
var _update_timer := 0.0


func _ready() -> void:
	add_to_group("street_lamps")
	var pole := Color(0.1, 0.16, 0.13)
	_part(PlayerSkins.cylinder(0.05, 0.075, HEIGHT), pole, Vector3(0.0, HEIGHT * 0.5, 0.0))
	_part(PlayerSkins.cylinder(0.11, 0.11, 0.12), pole, Vector3(0.0, 0.06, 0.0))
	_part(PlayerSkins.box(Vector3(0.5, 0.05, 0.05)), pole, Vector3(0.2, HEIGHT, 0.0))
	_part(PlayerSkins.box(Vector3(0.34, 0.07, 0.3)), pole.darkened(0.2), Vector3(0.42, HEIGHT + 0.08, 0.0))
	_part(PlayerSkins.cylinder(0.04, 0.17, 0.16), pole.darkened(0.2), Vector3(0.42, HEIGHT - 0.01, 0.0))
	bulb = MeshInstance3D.new()
	bulb.mesh = PlayerSkins.ball(0.09)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.1, 0.06, 0.03)
	bm.emission_enabled = true
	bm.emission = ColorMood.street_light()
	bm.emission_energy_multiplier = 0.1
	bulb.material_override = bm
	bulb_mat = bm
	bulb.position = Vector3(0.42, HEIGHT - 0.12, 0.0)
	add_child(bulb)
	# Spot caldo: il fascio scende sul marciapiede, senza billboard o alone artificiale.
	light = SpotLight3D.new()
	light.light_color = ColorMood.street_light()
	light.light_energy = ENERGY
	light.spot_range = RANGE
	light.spot_angle = 58.0
	light.spot_angle_attenuation = 1.35
	light.light_specular = 0.12
	light.distance_fade_enabled = true
	light.distance_fade_begin = 34.0
	light.distance_fade_shadow = 24.0
	light.distance_fade_length = 12.0
	light.shadow_enabled = false   # ottimizzazione: 16 spot con ombre pesavano molto
	light.position = bulb.position + Vector3(0.0, -0.12, 0.0)
	light.rotation.x = -PI * 0.5
	add_child(light)
	_apply(0.0)
	GameSettings.color_mood_changed.connect(_apply_mood_now)


# Riapplica subito il colore quando si muove lo slider (anche a gioco in pausa).
func _apply_mood_now() -> void:
	var mood_color := ColorMood.street_light()
	light.light_color = mood_color
	bulb_mat.emission = mood_color


func _part(mesh: Mesh, color: Color, pos: Vector3) -> void:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	n.material_override = m
	n.position = pos
	add_child(n)


func _process(delta: float) -> void:
	_update_timer += delta
	if _update_timer < 0.1:
		return
	var step_delta := _update_timer
	_update_timer = 0.0
	if day_night == null:
		day_night = get_tree().get_first_node_in_group("day_night") as DayNight
		if day_night == null:
			return
	t += step_delta
	var target := smoothstep(0.3, 0.65, day_night.darkness)
	level = move_toward(level, target, step_delta * 0.25)   # si accende piano, come una lampada al sodio
	# Ronzio: ogni tanto la luce cala per un attimo
	dip = move_toward(dip, 0.0, step_delta * 3.0)
	if randf() < 0.0015:
		dip = randf_range(0.15, 0.35)
	_apply(1.0 + sin(t * 1.7) * 0.025 + sin(t * 6.3) * 0.012 - dip)


func _apply(wobble: float) -> void:
	var mood_color := ColorMood.street_light()
	light.light_color = mood_color
	bulb_mat.emission = mood_color
	light.light_energy = ENERGY * level * wobble
	light.visible = level > 0.01
	bulb_mat.emission_energy_multiplier = lerpf(0.1, 7.0, level) * clampf(wobble, 0.0, 1.5)
	if halo_light != null:
		halo_light.light_energy = 0.2 * level * wobble
		halo_light.visible = level > 0.01



# Posizione (xyz = lampadina) e accensione (w, 0..1) di tutti i lampioni, per gli shader
# (riflessi sul bagnato, bagliore nella nebbia). I posti non usati restano a zero.
static func pack_lamps(tree: SceneTree) -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(MAX_SHADER_LAMPS)
	var i := 0
	for n in tree.get_nodes_in_group("street_lamps"):
		if i >= MAX_SHADER_LAMPS:
			break
		var lamp := n as StreetLamp
		if lamp == null or lamp.bulb == null or not lamp.is_inside_tree():
			continue
		var p := lamp.bulb.global_position
		out[i] = Vector4(p.x, p.y, p.z, lamp.level)
		i += 1
	return out
