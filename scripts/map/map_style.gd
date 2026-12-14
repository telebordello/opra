class_name MapStyle
extends RefCounted

# Stile comune di radar e mappa: inchiostro, riflessi d'ottone e segnali color vino.
# Convenzione: NORD = direzione -Z del mondo, EST = +X.

const SHADER := """
shader_type canvas_item;
uniform vec4 c_dark : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform vec4 c_light : source_color = vec4(0.5, 0.75, 0.6, 1.0);
uniform float circle = 0.0;
// Fog of war: maschera delle zone esplorate (1 = vista) in coordinate di mondo
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform vec2 fog_origin = vec2(0.0);
uniform vec2 fog_size = vec2(1.0);
uniform float fog_on = 0.0;
uniform float mode = 0.0;   // 0 = mappa intera (UV = area), 1 = radar (ruota col giocatore)
uniform vec2 map_origin = vec2(0.0);
uniform vec2 map_size = vec2(1.0);
uniform vec2 pl_pos = vec2(0.0);
uniform vec2 pl_right = vec2(1.0, 0.0);
uniform vec2 pl_fwd = vec2(0.0, -1.0);
uniform float pl_span = 76.0;
// Atlas statici (MapAtlas): se assenti si continua a usare il render 3D dal vivo.
uniform sampler2D atlas_tex : filter_linear, repeat_disable;
uniform float atlas_on = 0.0;
uniform vec2 atlas_origin = vec2(0.0);
uniform vec2 atlas_size = vec2(1.0);
void fragment() {
	vec2 c = UV - vec2(0.5);
	float d = length(c);
	vec2 w = mode < 0.5 ? map_origin + UV * map_size : pl_pos + pl_right * ((UV.x - 0.5) * pl_span) + pl_fwd * ((0.5 - UV.y) * pl_span);
	vec3 t = texture(TEXTURE, UV).rgb;
	if (atlas_on > 0.5) {
		vec2 auv = (w - atlas_origin) / atlas_size;
		if (auv.x >= 0.0 && auv.x <= 1.0 && auv.y >= 0.0 && auv.y <= 1.0) {
			t = texture(atlas_tex, auv).rgb;
		} else {
			t = vec3(0.0);
		}
	}
	float l = dot(t, vec3(0.299, 0.587, 0.114));
	vec3 col = mix(c_dark.rgb, c_light.rgb, clamp(l * 1.25, 0.0, 1.0));
	if (fog_on > 0.5) {
		vec2 fuv = (w - fog_origin) / fog_size;
		float seen = (fuv.x < 0.0 || fuv.y < 0.0 || fuv.x > 1.0 || fuv.y > 1.0) ? 0.0 : texture(fog_tex, fuv).r;
		float drift = sin(w.x * 0.28 + TIME * 0.18) * sin(w.y * 0.23 - TIME * 0.12);
		vec3 mist = vec3(0.035, 0.025, 0.075) + vec3(0.055, 0.018, 0.04) * drift;
		col = mix(mist, col, smoothstep(0.12, 0.8, seen));
	}
	float a = 1.0;
	if (circle > 0.5) {
		a = step(d, 0.5);
	}
	COLOR = vec4(col, a);
}
"""

const POINTS := ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]


# Materiale cartografico monocromatico: rilievi in osso su fondo d'inchiostro.
static func make_material(circle: bool) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("c_dark", GameStyle.NERO.darkened(0.18))
	mat.set_shader_parameter("c_light", GameStyle.BIANCO.darkened(0.10))
	mat.set_shader_parameter("circle", 1.0 if circle else 0.0)
	# Texture neutra: il samplatore deve essere valido anche prima di bindare l'atlas.
	var white := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	mat.set_shader_parameter("atlas_tex", ImageTexture.create_from_image(white))
	mat.set_shader_parameter("atlas_on", 0.0)
	mat.set_shader_parameter("atlas_origin", Vector2.ZERO)
	mat.set_shader_parameter("atlas_size", Vector2.ONE)
	return mat


# --- Dati di mondo --------------------------------------------------------

static func get_map(tree: SceneTree) -> GameMap:
	return tree.get_first_node_in_group("game_map") as GameMap


# Rettangolo (piano XZ, in metri) coperto dalla mappa. Senza mappa: 120 m attorno al punto dato.
static func get_bounds(tree: SceneTree, around: Vector3) -> Rect2:
	var m := get_map(tree)
	if m != null:
		return m.get_bounds()
	return Rect2(Vector2(around.x - 60.0, around.z - 60.0), Vector2(120.0, 120.0))


static func map_title(tree: SceneTree) -> String:
	var m := get_map(tree)
	var key := "MAP_TITLE" if m == null else m.map_name
	return TranslationServer.translate(key)


static func clock_line(tree: SceneTree) -> String:
	var dn := tree.get_first_node_in_group("day_night") as DayNight
	if dn == null:
		return ""
	var phase := TranslationServer.translate("STAT_NIGHT" if dn.is_night() else "STAT_DAY")
	return "%s  (%s)" % [dn.clock_text(), phase]


# Gradi 0-360 (0 = nord, 90 = est) di una direzione del mondo
static func bearing(dir: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)


static func compass_text(dir: Vector3) -> String:
	var b := bearing(dir)
	var idx := int(roundf(b / 45.0)) % 8
	return "%s  %03d°" % [POINTS[idx], int(roundf(b)) % 360]


# --- Disegno --------------------------------------------------------------

# Testo con contorno scuro, leggibile su qualsiasi sfondo. pos = punto sulla linea di base.
static func text(ci: CanvasItem, s: String, pos: Vector2, size: int, color: Color, centered: bool = true) -> void:
	var font := GameStyle.font(&"head")
	var p := pos
	if centered:
		p.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
	ci.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(GameStyle.NERO, 0.95))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func _outlined(ci: CanvasItem, center: Vector2, pts: PackedVector2Array, fill: Color, border: Color) -> void:
	var outer := PackedVector2Array()
	for p in pts:
		outer.append(center + (p - center) * 1.35)
	ci.draw_colored_polygon(outer, border)
	ci.draw_colored_polygon(pts, fill)


static func diamond(ci: CanvasItem, p: Vector2, r: float, fill: Color, border: Color = GameStyle.NERO) -> void:
	_outlined(ci, p, PackedVector2Array([p + Vector2(0.0, -r), p + Vector2(r, 0.0), p + Vector2(0.0, r), p + Vector2(-r, 0.0)]), fill, border)


static func square(ci: CanvasItem, p: Vector2, r: float, fill: Color, border: Color = GameStyle.NERO) -> void:
	_outlined(ci, p, PackedVector2Array([p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(r, r), p + Vector2(-r, r)]), fill, border)


static func dot(ci: CanvasItem, p: Vector2, r: float, fill: Color, border: Color = GameStyle.NERO) -> void:
	ci.draw_circle(p, r + 1.8, border)
	ci.draw_circle(p, r, fill)


# Punta di freccia (posizione del giocatore, indicatori sul bordo): dir = verso in cui punta
static func arrow(ci: CanvasItem, p: Vector2, dir: Vector2, size: float, fill: Color, border: Color = GameStyle.NERO) -> void:
	var d := Vector2.UP
	if dir.length() > 0.001:
		d = dir.normalized()
	var n := Vector2(-d.y, d.x)
	var pts := PackedVector2Array([
		p + d * size,
		p - d * size * 0.7 + n * size * 0.75,
		p - d * size * 0.25,
		p - d * size * 0.7 - n * size * 0.75,
	])
	_outlined(ci, p, pts, fill, border)


# Segnaposto fissi (MapMarker): forma a scelta
static func marker(ci: CanvasItem, p: Vector2, shape: String, r: float, color: Color) -> void:
	match shape:
		"circle":
			dot(ci, p, r, color)
		"square":
			square(ci, p, r, color)
		_:
			diamond(ci, p, r * 1.2, color)
