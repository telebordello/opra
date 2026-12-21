class_name MissionBeacon
extends Node3D

# Faro di missione: colonna luminosa che appare nel mondo 3D sul segnaposto attivo.
# Puro visuale (nessuna collisione): la logica di arrivo resta in Player._check_waypoint().

const HEIGHT := 7.0

var _t := 0.0
var _beam: MeshInstance3D
var _ring: MeshInstance3D


func _ready() -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(NoirTokens.OCRA, 0.45)
	glow.emission_enabled = true
	glow.emission = NoirTokens.OCRA
	glow.emission_energy_multiplier = 2.4
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
# glow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALPHA_PREPASS

	var pillar := CylinderMesh.new()
	pillar.top_radius = 0.10
	pillar.bottom_radius = 0.32
	pillar.height = HEIGHT
	pillar.radial_segments = 12
	_beam = MeshInstance3D.new()
	_beam.mesh = pillar
	_beam.material_override = glow
	_beam.position.y = HEIGHT * 0.5
	add_child(_beam)

	var disc := TorusMesh.new()
	disc.inner_radius = 0.75
	disc.outer_radius = 0.95
	disc.rings = 16
	disc.ring_segments = 24
	_ring = MeshInstance3D.new()
	_ring.mesh = disc
	_ring.material_override = glow
	_ring.rotation_degrees.x = 90.0
	_ring.position.y = 0.06
	add_child(_ring)


func _process(delta: float) -> void:
	_t += delta
	_beam.position.y = HEIGHT * 0.5 + sin(_t * 1.8) * 0.12
	_ring.rotation.z += delta * 0.9
	var pulse: float = 0.85 + sin(_t * 2.6) * 0.15
	_ring.scale = Vector3.ONE * pulse
