extends MeshInstance3D

# Sostituisce la nebbia: come la distanza di rendering di Minecraft, oltre una certa distanza dal
# giocatore la geometria lontana (l'orizzonte della citta') si sfalda in un glitch discreto:
# righe che scivolano, scarto cromatico, rumore, un velo scuro. Il cielo NON viene toccato.
# Funziona su un quad a schermo intero che legge profondita' e immagine gia' disegnata.
# Tutte le manopole sono le costanti qui sotto.

const GLITCH_START := 38.0     # metri: da qui comincia a comparire
const GLITCH_FULL := 68.0      # metri: qui l'effetto e' al massimo
const INTENSITY := 0.75        # forza massima (0..1): piu' basso = piu' subdolo
const HIDE_LAYER := 1 << 18    # livello grafico del quad: le camere delle mappe lo escludono

const SHADER_CODE := """
shader_type spatial;
// transparent + depth_draw_never: il quad si disegna DOPO la geometria opaca
// (la screen texture e' completa) e non scrive profondita' ne' la nasconde.
render_mode unshaded, fog_disabled, depth_test_disabled, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D screen_tex : source_color, hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float start_d = 42.0;
uniform float full_d = 72.0;
uniform float intensity = 0.75;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	if (depth <= 0.00001) {
		discard;   // cielo: nessun effetto
	}
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float dist = -view.z / view.w;
	float k = smoothstep(start_d, full_d, dist) * intensity;
	if (k <= 0.003) {
		discard;
	}
	float t = floor(TIME * 7.0);
	float row = floor(SCREEN_UV.y * 70.0);
	float r1 = hash(vec2(row, t));
	float r2 = hash(vec2(row * 1.7, t + 13.0));
	// Solo alcune righe scivolano di lato, a scatti
	float slip = step(0.82 - 0.25 * k, r1) * (r2 - 0.5) * 0.05 * k;
	vec2 uv = SCREEN_UV + vec2(slip, 0.0);
	float split = 0.004 * k + abs(slip) * 0.3;
	vec3 col;
	col.r = texture(screen_tex, uv + vec2(split, 0.0)).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - vec2(split, 0.0)).b;
	// Blocchetti di rumore e righe scure
	vec2 cell = floor(SCREEN_UV * vec2(160.0, 90.0));
	float n = hash(cell + t);
	col = mix(col, col * vec3(0.55, 0.45, 0.7), step(0.93, n) * k);
	col *= 1.0 - 0.18 * k * step(0.5, fract(SCREEN_UV.y * 180.0));
	col = mix(col, vec3(0.05, 0.03, 0.09), 0.35 * k);
	ALBEDO = col;
	// Scrivere ALPHA mette il quad nel passaggio trasparente di Godot: parte dopo
	// la geometria opaca, cosi' la screen texture contiene gia' tutta la citta'.
	ALPHA = 0.999;
}
"""


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	var shader := Shader.new()
	shader.code = SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("start_d", GLITCH_START)
	mat.set_shader_parameter("full_d", GLITCH_FULL)
	mat.set_shader_parameter("intensity", INTENSITY)
	material_override = mat
	extra_cull_margin = 16384.0
	# Il vertex shader ignora la trasformazione, ma il culling usa l'AABB: senza
	# questo il quad veniva scartato appena la camera si girava o si allontanava.
	custom_aabb = AABB(Vector3(-16384.0, -16384.0, -16384.0), Vector3(32768.0, 32768.0, 32768.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = HIDE_LAYER
