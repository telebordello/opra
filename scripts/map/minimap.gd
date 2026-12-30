class_name MiniMap
extends Control

# Radar tondo (minimappa) coi colori del gioco: vista dall'alto che ruota col giocatore (davanti = su).
# Indicatori: cono di visuale, "N" sul bordo che indica sempre il nord, bussola con gradi,
# segnaposto con distanza (freccia sul bordo se e' fuori portata), nemici e personaggi.
# La mappa a schermo intero e' in full_map.gd (tasto M).

const RANGE_M := 38.0
var range_m := RANGE_M   # nel Sanatorio scende a 14 m: i marker si distribuiscono
# Il diametro include lo spazio per l'anello valori attorno al radar (stile GTA4):
# due archi semitrasparenti sul bordo, ebbrezza (sodio) a sinistra e sfaso (aura)
# a destra, con lunghezza proporzionale al valore.
const DIAMETER := 266.0
const RADAR_MARGIN := 18.0   # fascia libera per l'anello valori, fuori dal cerchio radar

var player: Player
var cam: Camera3D
var view: SubViewport
var update_timer := 0.0
var mat: ShaderMaterial
var _atlas_key := ""
var _drunk_shown := 0.0   # valori smorzati mostrati sull'anello (niente salti secchi)
var _haze_shown := 0.0


func _ready() -> void:
	var cs := get_tree().current_scene
	if cs != null and cs.scene_file_path.contains("sanatorio"):
		range_m = 14.0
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
	cam.size = range_m * 2.0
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
	# La texture copre solo il cerchio radar: la fascia dell'anello valori resta libera
	# e l'overlay disegnato sopra non viene piu' coperto dalla mappa.
	var rr := DIAMETER / 2.0 - RADAR_MARGIN
	tex.set_anchors_preset(Control.PRESET_CENTER)
	tex.offset_left = -rr
	tex.offset_right = rr
	tex.offset_top = -rr
	tex.offset_bottom = rr
	tex.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tex.grow_vertical = Control.GROW_DIRECTION_BOTH
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mat = MapStyle.make_material(true)
	mat.set_shader_parameter("mode", 1.0)
	mat.set_shader_parameter("pl_span", range_m * 2.0)
	_atlas_key = MapAtlas.active_key(get_tree())
	MapAtlas.bind(mat, get_tree())
	tex.material = mat
	add_child(tex)
	var overlay := MinimapOverlay.new()
	overlay.map = self
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	# La citta' ha un solo atlas: lo riaggancia se cambia la mappa attiva.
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
	cam.look_at_from_position(p + Vector3.UP * (24.0 if _atlas_key == MapAtlas.TOWN else 3.5), p, fwd.normalized())
	var f := fwd.normalized()
	var r := f.cross(Vector3.UP)
	mat.set_shader_parameter("pl_pos", Vector2(p.x, p.z))
	mat.set_shader_parameter("pl_fwd", Vector2(f.x, f.z))
	mat.set_shader_parameter("pl_right", Vector2(r.x, r.z))

	# L'anello valori segue i valori veri con una corsa morbida.
	_drunk_shown = lerpf(_drunk_shown, clampf(float(player.drunkenness), 0.0, 1.0), minf(1.0, 5.0 * delta))
	_haze_shown = lerpf(_haze_shown, clampf(float(player.sfaso), 0.0, 1.0), minf(1.0, 5.0 * delta))
	queue_redraw()


func draw_overlay(ci: CanvasItem) -> void:
	if player == null:
		return
	var c := size / 2.0
	var r := DIAMETER / 2.0 - RADAR_MARGIN
	var basis := player.global_transform.basis.orthonormalized()

	_value_arcs(ci, c, r)

	# Cono di visuale (dove stai guardando)
	var cone := PackedVector2Array([c, c + Vector2(-0.43, -0.61) * r * 1.15, c + Vector2(0.43, -0.61) * r * 1.15])
	ci.draw_colored_polygon(cone, Color(NoirTokens.TEXT, 0.10))

	# Cornice e cerchio di riferimento
	ci.draw_arc(c, r, 0.0, TAU, 64, Color(NoirTokens.SPETTRO, 0.55), 2.0)
	ci.draw_arc(c, r * 0.5, 0.0, TAU, 48, Color(NoirTokens.SPETTRO, 0.14), 1.5)

	# Luoghi, personaggi, nemici
	for m in get_tree().get_nodes_in_group("map_marker"):
		var marker := m as MapMarker
		if marker != null and marker.on_radar:
			_blip(ci, marker, c, r, basis, marker.color, 5.5)
	for n in get_tree().get_nodes_in_group("npc"):
		_blip(ci, n as Node3D, c, r, basis, NoirTokens.SPETTRO, 4.5)
	for e in get_tree().get_nodes_in_group("enemy"):
		_blip(ci, e as Node3D, c, r, basis, NoirTokens.PERICOLO, 6.0)

	_waypoint_blip(ci, c, r, basis)

	# Nord: la "N" sul bordo ruota mentre ti giri
	var north := basis.inverse() * Vector3(0.0, 0.0, -1.0)
	var nv := Vector2(north.x, north.z)
	if nv.length() > 0.001:
		var np := c + nv.normalized() * (r - 1.0)
		ci.draw_circle(np, 12.0, Color(NoirTokens.INCHIOSTRO, 0.95))
		ci.draw_arc(np, 12.0, 0.0, TAU, 20, Color(NoirTokens.SPETTRO, 0.8), 1.5)
		MapStyle.text(ci, "N", np + Vector2(0.0, 6.0), 16, NoirTokens.SPETTRO)

	# Giocatore: freccia al centro, punta verso l'alto
	MapStyle.arrow(ci, c, Vector2.UP, 11.0, NoirTokens.TEXT)

	# Bussola e distanza dal segnaposto, dentro il bordo in basso
	MapStyle.text(ci, MapStyle.compass_text(-player.global_transform.basis.z), c + Vector2(0.0, r * 0.62), 17, NoirTokens.TEXT)
	if player.has_waypoint:
		var d := Vector2(player.map_waypoint.x - player.global_position.x, player.map_waypoint.z - player.global_position.z)
		MapStyle.text(ci, "%d m" % roundi(d.length()), c + Vector2(0.0, r * 0.62 + 21.0), 16, NoirTokens.SODIO)


# Anello valori stile GTA4, pulito: una traccia circolare appena visibile e
# due archi semitrasparenti che partono dall'alto.
#   Sinistra (sodio)  = ebbrezza: riempie la meta' sinistra da 0 a 1.
#   Destra   (aura)   = sfaso:     riempie la meta' destra da 0 a 1.
# Piu' il valore sale, piu' l'arco si allunga e diventa opaco.
func _value_arcs(ci: CanvasItem, c: Vector2, r: float) -> void:
	var base := r + 9.0
	var width := 7.0
	# Traccia spenta: l'anello si vede sempre, come in GTA.
	ci.draw_arc(c, base, 0.0, TAU, 72, Color(NoirTokens.INCHIOSTRO, 0.30), width, true)
	_value_arc(ci, c, base, width, _drunk_shown, true, NoirTokens.SODIO)
	_value_arc(ci, c, base, width, _haze_shown, false, NoirTokens.AURA)


# Arco di un valore. left=true: meta' sinistra dal basso verso l'alto (ebbrezza).
# left=false: meta' destra dall'alto verso il basso (sfaso).
func _value_arc(ci: CanvasItem, c: Vector2, base_r: float, width: float, value: float, left: bool, color: Color) -> void:
	if value < 0.01:
		return
	var top := -PI / 2.0
	var start_raw := top - value * PI if left else top
	var end_raw := top if left else top + value * PI
	# Trasparenza abbondante: l'arco si vede ma non copre mai la scena.
	var alpha := 0.18 + value * 0.42
	# Punti calcolati a mano: draw_arc con angoli fuori [0, TAU] qui non
	# disegnava nulla, la polilinea invece e' affidabile.
	var steps := maxi(4, int(48.0 * value))
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var a := lerpf(start_raw, end_raw, float(i) / float(steps))
		pts.append(c + Vector2(cos(a), sin(a)) * base_r)
	ci.draw_polyline(pts, Color(color.r, color.g, color.b, alpha), width, true)
	# Testa dell'arco: puntino pieno, si legge dove arriva il valore.
	# A sinistra l'arco cresce dal basso, a destra dall'alto.
	var head_a := start_raw if left else end_raw
	var head := c + Vector2(cos(head_a), sin(head_a)) * base_r
	ci.draw_circle(head, width * 0.5, Color(color.r, color.g, color.b, minf(1.0, alpha + 0.15)))


# Posizione sul radar di un punto del mondo (coordinate del radar, centro = giocatore)
func _radar_vec(world: Vector3, basis: Basis, r: float) -> Vector2:
	var diff := world - player.global_position
	diff.y = 0.0
	var rel := basis.inverse() * diff
	return Vector2(rel.x, rel.z) / range_m * r


func _blip(ci: CanvasItem, n: Node3D, c: Vector2, r: float, basis: Basis, color: Color, radius: float) -> void:
	if n == null or not is_instance_valid(n):
		return
	var v := _radar_vec(n.global_position, basis, r)
	if v.length() > r - 6.0:
		v = v.normalized() * (r - 6.0)
		radius *= 0.7
	ci.draw_circle(c + v, radius + 1.5, Color(NoirTokens.INCHIOSTRO, 0.9))
	ci.draw_circle(c + v, radius, color)


# Segnaposto: rombo bianco/ocra se e' nel radar, freccia sul bordo se e' lontano
func _waypoint_blip(ci: CanvasItem, c: Vector2, r: float, basis: Basis) -> void:
	if not player.has_waypoint:
		return
	var v := _radar_vec(player.map_waypoint, basis, r)
	if v.length() > r - 12.0:
		var dir := v.normalized()
		MapStyle.arrow(ci, c + dir * (r - 12.0), dir, 9.0, NoirTokens.SODIO)
	else:
		MapStyle.diamond(ci, c + v, 8.0, NoirTokens.TEXT, NoirTokens.SODIO)
