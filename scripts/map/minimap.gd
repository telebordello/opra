class_name MiniMap
extends Control

# Radar tondo (minimappa) coi colori del gioco: vista dall'alto che ruota col giocatore (davanti = su).
# Indicatori: cono di visuale, "N" sul bordo che indica sempre il nord, bussola con gradi,
# segnaposto con distanza (freccia sul bordo se e' fuori portata), nemici e personaggi.
# La mappa a schermo intero e' in full_map.gd (tasto M).

const RANGE_M := 38.0
const DIAMETER := 230.0

var player: Player
var cam: Camera3D
var view: SubViewport
var update_timer := 0.0
var mat: ShaderMaterial
var _atlas_key := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(DIAMETER, DIAMETER)
	size = custom_minimum_size
	view = SubViewport.new()
	view.size = Vector2i(256, 256)
	view.world_3d = player.get_world_3d()
	view.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	view.positional_shadow_atlas_size = 0
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED   # lo aggiorniamo a mano ~25 volte al secondo
	view.transparent_bg = false
	add_child(view)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = RANGE_M * 2.0
	cam.near = 0.05
	cam.far = 60.0
	cam.cull_mask = 0xFFFFFFFF ^ (1 << 18)   # niente glitch d'orizzonte nella minimappa
	# Ambiente minimo: niente nebbia volumetrica, SSAO o glow nella minimappa
	var bare := Environment.new()
	bare.background_mode = Environment.BG_CLEAR_COLOR
	cam.environment = bare
	view.add_child(cam)
	var tex := TextureRect.new()
	tex.texture = view.get_texture()
	tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mat = MapStyle.make_material(true)
	mat.set_shader_parameter("mode", 1.0)
	mat.set_shader_parameter("pl_span", RANGE_M * 2.0)
	_atlas_key = MapAtlas.active_key(get_tree())
	MapAtlas.bind(mat, get_tree())
	tex.material = mat
	add_child(tex)


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	# Paese, diner e distributore hanno un atlas ciascuno: lo cambiamo in volo.
	var key := MapAtlas.active_key(get_tree())
	if key != _atlas_key:
		_atlas_key = key
		MapAtlas.bind(mat, get_tree())
	if not MapAtlas.using_atlas(mat):
		update_timer -= delta
		if update_timer <= 0.0:
			update_timer = 0.04
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
	else:
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var p := player.global_position
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	cam.look_at_from_position(p + Vector3(0.0, 3.5, 0.0), p, fwd.normalized())
	if FogOfWar.instance != null:
		FogOfWar.instance.bind(mat)
		var f := fwd.normalized()
		var r := f.cross(Vector3.UP)
		mat.set_shader_parameter("pl_pos", Vector2(p.x, p.z))
		mat.set_shader_parameter("pl_fwd", Vector2(f.x, f.z))
		mat.set_shader_parameter("pl_right", Vector2(r.x, r.z))
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	var c := size / 2.0
	var r := DIAMETER / 2.0
	var basis := player.global_transform.basis.orthonormalized()

	# Cono di visuale (dove stai guardando)
	var cone := PackedVector2Array([c, c + Vector2(-0.43, -0.61) * r * 1.15, c + Vector2(0.43, -0.61) * r * 1.15])
	draw_colored_polygon(cone, Color(GameStyle.BIANCO, 0.10))

	# Cornice e cerchio di riferimento
	draw_arc(c, r, 0.0, TAU, 64, Color(GameStyle.OCRA, 0.95), 3.0)
	draw_arc(c, r * 0.5, 0.0, TAU, 48, Color(GameStyle.OCRA, 0.2), 1.5)

	# Luoghi, personaggi, nemici
	for m in get_tree().get_nodes_in_group("map_marker"):
		var marker := m as MapMarker
		if marker != null and marker.on_radar:
			_blip(marker, c, r, basis, marker.color, 5.5)
	for n in get_tree().get_nodes_in_group("npc"):
		_blip(n as Node3D, c, r, basis, GameStyle.GOLD, 4.5)
	for e in get_tree().get_nodes_in_group("enemy"):
		_blip(e as Node3D, c, r, basis, GameStyle.BLOOD, 6.0)

	_waypoint_blip(c, r, basis)

	# Nord: la "N" sul bordo ruota mentre ti giri
	var north := basis.inverse() * Vector3(0.0, 0.0, -1.0)
	var nv := Vector2(north.x, north.z)
	if nv.length() > 0.001:
		var np := c + nv.normalized() * (r - 1.0)
		draw_circle(np, 12.0, Color(GameStyle.NERO, 0.95))
		draw_arc(np, 12.0, 0.0, TAU, 20, Color(GameStyle.OCRA, 0.95), 1.5)
		MapStyle.text(self, "N", np + Vector2(0.0, 6.0), 16, GameStyle.OCRA)

	# Giocatore: freccia al centro, punta verso l'alto
	MapStyle.arrow(self, c, Vector2.UP, 11.0, GameStyle.BIANCO)

	# Bussola e distanza dal segnaposto, dentro il bordo in basso
	MapStyle.text(self, MapStyle.compass_text(-player.global_transform.basis.z), c + Vector2(0.0, r * 0.62), 17, GameStyle.BIANCO)
	if player.has_waypoint:
		var d := Vector2(player.map_waypoint.x - player.global_position.x, player.map_waypoint.z - player.global_position.z)
		MapStyle.text(self, "%d m" % roundi(d.length()), c + Vector2(0.0, r * 0.62 + 21.0), 16, GameStyle.OCRA)


# Posizione sul radar di un punto del mondo (coordinate del radar, centro = giocatore)
func _radar_vec(world: Vector3, basis: Basis, r: float) -> Vector2:
	var diff := world - player.global_position
	diff.y = 0.0
	var rel := basis.inverse() * diff
	return Vector2(rel.x, rel.z) / RANGE_M * r


func _blip(n: Node3D, c: Vector2, r: float, basis: Basis, color: Color, radius: float) -> void:
	if n == null or not is_instance_valid(n):
		return
	var v := _radar_vec(n.global_position, basis, r)
	if v.length() > r - 6.0:
		v = v.normalized() * (r - 6.0)
		radius *= 0.7
	draw_circle(c + v, radius + 1.5, Color(GameStyle.INK, 0.9))
	draw_circle(c + v, radius, color)


# Segnaposto: rombo bianco/ocra se e' nel radar, freccia sul bordo se e' lontano
func _waypoint_blip(c: Vector2, r: float, basis: Basis) -> void:
	if not player.has_waypoint:
		return
	var v := _radar_vec(player.map_waypoint, basis, r)
	if v.length() > r - 12.0:
		var dir := v.normalized()
		MapStyle.arrow(self, c + dir * (r - 12.0), dir, 9.0, GameStyle.OCRA)
	else:
		MapStyle.diamond(self, c + v, 8.0, GameStyle.BIANCO, GameStyle.OCRA)
