class_name FullMap
extends Control

# Mappa a schermo intero (tasto M): vista dall'alto con nord in alto, il gioco va in pausa.
# - Trascina (o WASD) per spostarti, rotellina o +/- per lo zoom, Spazio per centrarti su di te
# - Clic su un punto: imposta il segnaposto (clic sul segnaposto o tasto destro/Canc: lo toglie)
# - Mostra giocatore con cono di visuale, segnaposto con distanza, luoghi (MapMarker), personaggi,
#   nemici vicini, bussola, scala, ora di gioco, posizione e direzione.
# Funziona con qualsiasi mappa: i confini vengono da GameMap.get_bounds().

signal opened
signal closed

const RENDER_MAX_SIDE := 1280.0
const START_ZOOM := 1.8
const ZOOM_MIN := 0.8
const ZOOM_MAX := 24.0
const ENEMY_SHOW_RANGE := 45.0
const PAN_SPEED := 520.0

var player: Player
var is_open := false
var bounds := Rect2()
var center_world := Vector2.ZERO
var ppm := 8.0            # pixel per metro
var fit_ppm := 8.0        # pixel per metro che fanno stare tutta la mappa nella cornice

var frame: Panel
var overlay: Control
var tex_rect: TextureRect
var map_mat: ShaderMaterial
var view: SubViewport
var cam: Camera3D
var title_label: Label
var info_label: Label
var header_bar: HBoxContainer
var side_panel: PanelContainer
var button_row: HBoxContainer

var _atlas_key := ""
var _saved_radar_visible := true
var _fit_size := Vector2.ZERO
var _dragging := false
var _drag_moved := false
var _drag_origin := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	# TOP_LEFT mantiene gli anchor opposti uguali: la size viene fissata a mano
	# qui sotto, e con FULL_RECT il motore avviserebbe che la sovrascrive.
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Essendo un Control figlio diretto di una CanvasLayer (la HUD del Player),
	# gli anchor NON gli danno una dimensione: va fissata a mano al viewport.
	_fit_viewport()
	get_viewport().size_changed.connect(_fit_viewport)
	var dim := ColorRect.new()
	dim.color = Color(NoirTokens.NERO, 0.95)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_build_header()
	_build_frame()
	_build_side_panel()
	_build_buttons()
	_build_viewport()
	_apply_safe_insets()


# --- Costruzione interfaccia ----------------------------------------------

func _fit_viewport() -> void:
	if is_inside_tree():
		set_deferred("size", get_viewport().get_visible_rect().size)


# Su telefoni con notch o angoli arrotondati tiene l'interfaccia (✕ compreso) dentro l'area visibile
func _apply_safe_insets() -> void:
	var ins := TouchControls.safe_insets(get_viewport().get_visible_rect().size)
	if ins == Vector4.ZERO:
		return
	# ins = sinistra, alto, destra, basso
	header_bar.offset_left += ins.x
	header_bar.offset_right -= ins.z
	header_bar.offset_top += ins.y
	header_bar.offset_bottom += ins.y
	frame.offset_left += ins.x
	frame.offset_top += ins.y
	frame.offset_right -= ins.z
	frame.offset_bottom -= ins.w
	side_panel.offset_left -= ins.z
	side_panel.offset_right -= ins.z
	side_panel.offset_top += ins.y
	side_panel.offset_bottom -= ins.w
	button_row.offset_left += ins.x
	button_row.offset_right -= ins.z
	button_row.offset_top -= ins.w
	button_row.offset_bottom -= ins.w


func _build_header() -> void:
	var bar := HBoxContainer.new()
	header_bar = bar
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 28.0
	bar.offset_right = -28.0
	bar.offset_top = 22.0
	bar.offset_bottom = 74.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 24)
	add_child(bar)
	title_label = UIStyle.make_label("", 40, NoirTokens.OCRA, &"head")
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title_label)
	bar.add_child(_small_button("✕", close, 64.0))


func _build_frame() -> void:
	frame = Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 28.0
	frame.offset_top = 84.0
	frame.offset_right = -308.0
	frame.offset_bottom = -96.0
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = NoirTokens.NERO.darkened(0.35)
	sb.border_color = Color(NoirTokens.OCRA, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(NoirTokens.RADIUS)
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)
	tex_rect = TextureRect.new()
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_mat = MapStyle.make_material(false)
	tex_rect.material = map_mat
	frame.add_child(tex_rect)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.draw.connect(_draw_overlay)
	overlay.gui_input.connect(_on_overlay_input)
	frame.add_child(overlay)


func _build_side_panel() -> void:
	var side := PanelContainer.new()
	side_panel = side
	side.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -288.0
	side.offset_right = -28.0
	side.offset_top = 84.0
	side.offset_bottom = -96.0
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_theme_stylebox_override("panel", UIStyle.panel_style(0.85))
	add_child(side)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	side.add_child(box)
	var head := UIStyle.make_label(tr("MAP_LEGEND"), 26, NoirTokens.OCRA, &"head")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(head)
	box.add_child(_legend_row("player", tr("MAP_YOU")))
	box.add_child(_legend_row("waypoint", tr("MAP_WAYPOINT")))
	box.add_child(_legend_row("place", tr("MAP_PLACE")))
	box.add_child(_legend_row("npc", tr("MAP_NPC")))
	box.add_child(_legend_row("enemy", tr("MAP_ENEMIES")))
	box.add_child(HSeparator.new())
	info_label = UIStyle.make_label("", 20, NoirTokens.BIANCO)
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	for key in ["MAP_HINT_CLICK", "MAP_HINT_MOVE", "MAP_HINT_ZOOM", "MAP_HINT_CLOSE"]:
		var hint := UIStyle.make_label(tr(key), 16, Color(NoirTokens.BIANCO, 0.75))
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)


func _build_buttons() -> void:
	var row := HBoxContainer.new()
	button_row = row
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 28.0
	row.offset_right = -28.0
	row.offset_top = -84.0
	row.offset_bottom = -28.0
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	row.add_child(_small_button("+", func(): _zoom_at(frame.size * 0.5, 1.3), 70.0))
	row.add_child(_small_button("-", func(): _zoom_at(frame.size * 0.5, 1.0 / 1.3), 70.0))
	row.add_child(_small_button(tr("MAP_BTN_CENTER"), center_on_player, 190.0))
	row.add_child(_small_button(tr("MAP_BTN_CLEAR"), func(): player.clear_waypoint(), 300.0))


func _small_button(text: String, cb: Callable, width: float) -> Button:
	var b := UIStyle.make_button(text)
	b.custom_minimum_size = Vector2(width, 50.0)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _legend_row(kind: String, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(30.0, 28.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func(): _draw_legend_icon(icon, kind))
	row.add_child(icon)
	var l := UIStyle.make_label(text, 22, NoirTokens.BIANCO)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(l)
	return row


func _draw_legend_icon(icon: Control, kind: String) -> void:
	var c := Vector2(15.0, 14.0)
	match kind:
		"player":
			MapStyle.arrow(icon, c, Vector2.UP, 9.0, NoirTokens.BIANCO)
		"waypoint":
			MapStyle.diamond(icon, c, 7.0, NoirTokens.BIANCO, NoirTokens.OCRA)
		"place":
			MapStyle.diamond(icon, c, 7.0, NoirTokens.OCRA)
		"npc":
			MapStyle.dot(icon, c, 5.5, NoirTokens.GOLD)
		"enemy":
			MapStyle.dot(icon, c, 5.5, NoirTokens.BLOOD)


func _build_viewport() -> void:
	view = SubViewport.new()
	view.size = Vector2i(512, 512)
	view.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	view.positional_shadow_atlas_size = 0
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.05
	cam.far = 80.0
	cam.cull_mask = 0xFFFFFFFF ^ (1 << 18)   # niente glitch d'orizzonte nella mappa
	view.add_child(cam)
	tex_rect.texture = view.get_texture()


# --- Apertura / chiusura --------------------------------------------------

func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> void:
	# Non si apre in pausa, da morto o col telefono in mano
	if is_open or player == null or player.is_dead or player.phone_out or get_tree().paused:
		return
	is_open = true
	bounds = MapAtlas.bounds_for(get_tree(), player.global_position)
	_atlas_key = MapAtlas.active_key(get_tree())
	MapAtlas.bind(map_mat, get_tree())
	var scale_px := RENDER_MAX_SIDE / maxf(maxf(bounds.size.x, bounds.size.y), 1.0)
	view.size = Vector2i(maxi(64, int(bounds.size.x * scale_px)), maxi(64, int(bounds.size.y * scale_px)))
	view.world_3d = player.get_world_3d()
	# Camera ortogonale che copre esattamente l'area: su = nord (-Z), destra = est (+X)
	cam.size = bounds.size.y
	var mid := bounds.get_center()
	var y := player.global_position.y
	cam.look_at_from_position(Vector3(mid.x, y + (24.0 if _atlas_key == MapAtlas.TOWN else 3.5), mid.y), Vector3(mid.x, y, mid.y), Vector3(0.0, 0.0, -1.0))
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED if MapAtlas.using_atlas(map_mat) else SubViewport.UPDATE_ALWAYS
	map_mat.set_shader_parameter("mode", 0.0)
	map_mat.set_shader_parameter("map_origin", bounds.position)
	map_mat.set_shader_parameter("map_size", bounds.size)
	title_label.text = MapAtlas.title_for(get_tree())
	_fit_size = Vector2.ZERO
	_dragging = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	if player.touch_ui != null:
		player.touch_ui.visible = false
	# Il radar in basso a sinistra resta sotto la mappa grande: si nasconde
	# mentre la mappa a schermo intero e' aperta (e' ridondante) e torna alla chiusura.
	for child in player.ui.get_children():
		if child is MiniMap:
			_saved_radar_visible = child.visible
			child.visible = false
			break
	visible = true
	UIStyle.pop_in(self, 0.25)
	center_on_player()
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_dragging = false
	if is_instance_valid(player) and is_instance_valid(player.ui):
		for child in player.ui.get_children():
			if child is MiniMap:
				child.visible = _saved_radar_visible
				break
	visible = false
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	get_tree().paused = false
	if player != null and not player.is_dead:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if player.touch_ui != null:
			player.touch_ui.visible = true
	closed.emit()


func center_on_player() -> void:
	if player == null:
		return
	center_world = Vector2(player.global_position.x, player.global_position.z)


# ESC chiude la mappa (e non apre il menu di pausa); Canc toglie il segnaposto
func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("map"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_DELETE:
		player.clear_waypoint()


func _process(delta: float) -> void:
	# L'apertura con M e' gestita da Player._input (evento): qui non va ripetuta,
	# altrimenti il tasto verrebbe letto due volte e la mappa si richiuderebbe.
	if not is_open:
		return
	if player == null or not is_instance_valid(player):
		close()
		return
	_update_fit()
	# WASD e frecce direzionali si sommano (entrambi premuti = pan piu' rapido).
	var pan := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	pan += Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if pan != Vector2.ZERO:
		center_world += pan * PAN_SPEED * delta / ppm
	if Input.is_action_just_pressed("jump"):
		center_on_player()
	center_world = Vector2(clampf(center_world.x, bounds.position.x, bounds.end.x), clampf(center_world.y, bounds.position.y, bounds.end.y))
	tex_rect.position = _world_to_screen(bounds.position)
	tex_rect.size = bounds.size * ppm
	_update_labels()
	overlay.queue_redraw()


# Calcola lo zoom "tutta la mappa nella cornice" quando la cornice cambia dimensione
func _update_fit() -> void:
	if frame.size.x < 10.0 or frame.size == _fit_size:
		return
	var old_fit := fit_ppm
	fit_ppm = minf(frame.size.x / maxf(bounds.size.x, 1.0), frame.size.y / maxf(bounds.size.y, 1.0))
	if _fit_size == Vector2.ZERO:
		ppm = fit_ppm * START_ZOOM
	else:
		ppm = ppm / old_fit * fit_ppm
	_fit_size = frame.size


func _update_labels() -> void:
	var p := player.global_position
	var lines := PackedStringArray()
	lines.append("%s: %d, %d" % [tr("MAP_POSITION"), roundi(p.x), roundi(p.z)])
	lines.append("%s: %s" % [tr("MAP_HEADING"), MapStyle.compass_text(-player.global_transform.basis.z)])
	if player.has_waypoint:
		var d := Vector2(player.map_waypoint.x - p.x, player.map_waypoint.z - p.z)
		lines.append("%s: %d m" % [tr("MAP_DISTANCE"), roundi(d.length())])
		lines.append("→ %d°" % roundi(StoryWaypointPlanner.bearing_degrees(p, player.map_waypoint)))
	info_label.text = "\n".join(lines)


# --- Coordinate e interazione ---------------------------------------------

func _world_to_screen(w: Vector2) -> Vector2:
	return frame.size * 0.5 + (w - center_world) * ppm


func _screen_to_world(s: Vector2) -> Vector2:
	return center_world + (s - frame.size * 0.5) / ppm


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := _screen_to_world(screen_pos)
	ppm = clampf(ppm * factor, fit_ppm * ZOOM_MIN, fit_ppm * ZOOM_MAX)
	var after := _screen_to_world(screen_pos)
	center_world += before - after


func _on_overlay_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			if not _drag_moved and mm.position.distance_to(_drag_origin) > 8.0:
				_drag_moved = true
			if _drag_moved:
				center_world -= mm.relative / ppm
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.2)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.2)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_moved = false
				_drag_origin = mb.position
			else:
				if _dragging and not _drag_moved:
					_click(mb.position)
				_dragging = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			player.clear_waypoint()


# Clic senza trascinare: sul segnaposto lo toglie, altrove lo mette (solo dentro i confini)
func _click(screen_pos: Vector2) -> void:
	if player.has_waypoint:
		var wp := _world_to_screen(Vector2(player.map_waypoint.x, player.map_waypoint.z))
		if wp.distance_to(screen_pos) <= 18.0:
			player.clear_waypoint()
			return
	var w := _screen_to_world(screen_pos)
	if bounds.has_point(w):
		var target := Vector3(w.x, player.global_position.y, w.y)
		var world := get_tree().get_first_node_in_group("game_world")
		if world != null and world.has_method("snap_waypoint_to_floor"):
			target = world.call("snap_waypoint_to_floor", target)
		player.set_waypoint(target)


# --- Disegno della mappa --------------------------------------------------

func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _draw_overlay() -> void:
	if not is_open or player == null:
		return
	var o := overlay
	_draw_grid()
	o.draw_rect(Rect2(_world_to_screen(bounds.position), bounds.size * ppm), Color(NoirTokens.OCRA, 0.45), false, 2.0)

	# Luoghi d'interesse
	for m in get_tree().get_nodes_in_group("map_marker"):
		var marker := m as MapMarker
		if marker == null:
			continue
		var mp := _world_to_screen(_flat(marker.global_position))
		MapStyle.marker(o, mp, marker.shape, 8.0, marker.color)
		if marker.label != "":
			MapStyle.text(o, tr(marker.label), mp + Vector2(0.0, 28.0), 17, NoirTokens.BIANCO)

	# Personaggi e nemici vicini
	for n in get_tree().get_nodes_in_group("npc"):
		var node := n as Node3D
		if node != null:
			MapStyle.dot(o, _world_to_screen(_flat(node.global_position)), 6.0, NoirTokens.GOLD)
	var pp := _world_to_screen(_flat(player.global_position))
	for e in get_tree().get_nodes_in_group("enemy"):
		var en := e as Node3D
		if en != null and en.global_position.distance_to(player.global_position) <= ENEMY_SHOW_RANGE:
			MapStyle.dot(o, _world_to_screen(_flat(en.global_position)), 5.5, NoirTokens.BLOOD)

	# Segnaposto: linea tratteggiata dal giocatore, rombo e distanza
	if player.has_waypoint:
		var wp := _world_to_screen(_flat(player.map_waypoint))
		o.draw_dashed_line(pp, wp, Color(NoirTokens.OCRA, 0.7), 2.0, 9.0)
		MapStyle.diamond(o, wp, 10.0, NoirTokens.BIANCO, NoirTokens.OCRA)
		var dist := _flat(player.map_waypoint).distance_to(_flat(player.global_position))
		MapStyle.text(o, "%d m" % roundi(dist), wp + Vector2(0.0, -20.0), 17, NoirTokens.OCRA)

	# Giocatore: cono di visuale + freccia orientata come il personaggio
	var f := _flat(-player.global_transform.basis.z).normalized()
	var cone := PackedVector2Array([pp, pp + f.rotated(-0.6) * 72.0, pp + f.rotated(0.6) * 72.0])
	o.draw_colored_polygon(cone, Color(NoirTokens.BIANCO, 0.16))
	MapStyle.arrow(o, pp, f, 13.0, NoirTokens.BIANCO)
	MapStyle.text(o, tr("MAP_YOU"), pp + Vector2(0.0, -24.0), 17, NoirTokens.BIANCO)

	# Se sono fuori dalla cornice: frecce sul bordo che indicano dove sono
	_edge_indicator(_flat(player.global_position), NoirTokens.BIANCO, NoirTokens.NERO)
	if player.has_waypoint:
		_edge_indicator(_flat(player.map_waypoint), NoirTokens.OCRA, NoirTokens.NERO)

	_draw_compass()
	_draw_scale()


func _draw_grid() -> void:
	var step := 10.0
	while step * ppm < 28.0:
		step *= 2.0
	var col := Color(NoirTokens.OCRA, 0.10)
	var x := ceilf(bounds.position.x / step) * step
	while x <= bounds.end.x:
		overlay.draw_line(_world_to_screen(Vector2(x, bounds.position.y)), _world_to_screen(Vector2(x, bounds.end.y)), col, 1.0)
		x += step
	var z := ceilf(bounds.position.y / step) * step
	while z <= bounds.end.y:
		overlay.draw_line(_world_to_screen(Vector2(bounds.position.x, z)), _world_to_screen(Vector2(bounds.end.x, z)), col, 1.0)
		z += step


func _edge_indicator(world: Vector2, color: Color, border: Color) -> void:
	var s := _world_to_screen(world)
	if Rect2(Vector2.ZERO, frame.size).has_point(s):
		return
	var center := frame.size * 0.5
	var dir := s - center
	var half := center - Vector2(24.0, 24.0)
	var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	MapStyle.arrow(overlay, center + dir * k, dir.normalized(), 12.0, color, border)


# Rosa dei venti fissa in alto a destra: la mappa ha sempre il nord in alto
func _draw_compass() -> void:
	var c := Vector2(frame.size.x - 62.0, 66.0)
	overlay.draw_circle(c, 32.0, Color(NoirTokens.NERO, 0.8))
	overlay.draw_arc(c, 32.0, 0.0, TAU, 40, Color(NoirTokens.OCRA, 0.9), 2.0)
	MapStyle.text(overlay, "N", c + Vector2(0.0, -10.0), 18, NoirTokens.OCRA)
	MapStyle.text(overlay, "S", c + Vector2(0.0, 24.0), 13, Color(NoirTokens.BIANCO, 0.7))
	MapStyle.text(overlay, "E", c + Vector2(20.0, 7.0), 13, Color(NoirTokens.BIANCO, 0.7))
	MapStyle.text(overlay, "O", c + Vector2(-20.0, 7.0), 13, Color(NoirTokens.BIANCO, 0.7))


# Barra della scala in basso a sinistra
func _draw_scale() -> void:
	var meters := 100.0
	for m in [5.0, 10.0, 20.0, 50.0, 100.0]:
		if float(m) * ppm >= 70.0:
			meters = float(m)
			break
	var px := meters * ppm
	var y := frame.size.y - 22.0
	var x0 := 24.0
	overlay.draw_line(Vector2(x0, y), Vector2(x0 + px, y), Color(NoirTokens.NERO, 0.9), 6.0)
	overlay.draw_line(Vector2(x0, y), Vector2(x0 + px, y), NoirTokens.BIANCO, 3.0)
	overlay.draw_line(Vector2(x0, y - 7.0), Vector2(x0, y + 7.0), NoirTokens.BIANCO, 3.0)
	overlay.draw_line(Vector2(x0 + px, y - 7.0), Vector2(x0 + px, y + 7.0), NoirTokens.BIANCO, 3.0)
	MapStyle.text(overlay, "%d m" % int(meters), Vector2(x0 + px * 0.5, y - 12.0), 16, NoirTokens.BIANCO)
