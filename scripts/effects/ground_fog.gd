class_name GroundFog
extends Node3D

# Nebbia bassa, perlacea e romantica: si muove lentamente come una foschia mattutina.
# Ai bordi resta abbastanza densa da nascondere il limite della mappa, ma la transizione
# interna e la trama sono morbide per non creare un muro o macchie troppo evidenti.

const FADE_DIST := 26.0
const KNEE_HEIGHT := 0.55
const EDGE_HEIGHT := 0.98
const BASE_DENSITY := 0.028
const EDGE_DENSITY := 1.0
const OUTER_MARGIN := 320.0
const LAYER_HEIGHTS := [0.08, 0.16, 0.24, 0.32, 0.40, 0.48, 0.56, 0.64, 0.72, 0.80, 0.88, 0.96]

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 fog_col : source_color = vec3(0.34, 0.29, 0.42);
uniform vec4 bounds = vec4(0.0, 0.0, 100.0, 100.0);
uniform float ground_y = 0.0;
uniform float fade_dist = 26.0;
uniform float knee_height = 0.55;
uniform float edge_height = 0.98;
uniform float base_density = 0.045;
uniform float edge_density = 1.0;
uniform float time_v = 0.0;
uniform vec4 lamps[16];
uniform vec3 lamp_col : source_color = vec3(1.0, 0.55, 0.2);

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
        mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
        f.y
    );
}

void fragment() {
    vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
    float height_above_ground = world_pos.y - ground_y;

    // Distanza dal bordo più vicino del rettangolo della mappa (piano XZ).
    float edge_distance = min(
        min(world_pos.x - bounds.x, bounds.z - world_pos.x),
        min(world_pos.z - bounds.y, bounds.w - world_pos.z)
    );
    float edge = 1.0 - smoothstep(0.0, fade_dist, edge_distance);
    edge = clamp(edge, 0.0, 1.0);

    // La nebbia resta bassa all'interno e sale solo fino a circa un metro sul bordo.
    float edge_blend = smoothstep(0.0, 1.0, edge);
    float fog_height = mix(knee_height, edge_height, edge_blend);
    float vertical_fade = 1.0 - smoothstep(fog_height * 0.60, fog_height * 1.12, height_above_ground);

    // Nuvole ampie e lentissime: una trama morbida, senza macchie troppo nette.
    float n = noise(world_pos.xz * 0.075 + vec2(time_v * 0.012, -time_v * 0.009));
    float wisps = noise(world_pos.xz * 0.16 + vec2(-time_v * 0.014, time_v * 0.010));
    float interior_density = base_density * (0.86 + 0.18 * n + 0.06 * wisps);
    float density = mix(interior_density, edge_density, edge_blend);

    // Dissolvenza morbida contro la geometria, per evitare tagli netti sui personaggi.
    float scene_depth = texture(depth_tex, SCREEN_UV).r;
    vec4 view_pos = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV * 2.0 - 1.0, scene_depth), 1.0);
    view_pos.xyz /= max(view_pos.w, 0.0001);
    float depth_fade = clamp((-view_pos.z + VERTEX.z) / 1.1, 0.0, 1.0);
    float near_fade = smoothstep(0.4, 3.0, length(VERTEX));

    // Bagliore dei lampioni nella foschia (la nebbia a piani non riceve luce: lo si dipinge qui)
    vec3 lamp_glow = vec3(0.0);
    for (int i = 0; i < 16; i++) {
        float lv = lamps[i].w;
        if (lv > 0.001) {
            vec3 dl = world_pos - lamps[i].xyz;
            lamp_glow += lamp_col * lv * exp(-dot(dl, dl) / 45.0);
        }
    }

    ALBEDO = fog_col + lamp_glow * 0.9;
    ALPHA = clamp(density * vertical_fade * depth_fade * near_fade, 0.0, 1.0);
}
"""

var mat: ShaderMaterial
var world_env: WorldEnvironment
var elapsed := 0.0
var day_night: DayNight


func _ready() -> void:
    # Aspetta che mappa e giocatore siano entrati nei rispettivi gruppi.
    await get_tree().process_frame
    var map := get_tree().get_first_node_in_group("game_map") as GameMap
    if map == null:
        push_warning("GroundFog: nodo nel gruppo 'game_map' non trovato; nebbia non creata.")
        return

    var player := get_tree().get_first_node_in_group("player") as Node3D
    var ground_y := player.global_position.y if player != null else 0.0
    var bounds_rect := map.get_bounds()
    if bounds_rect.size.x <= 0.0 or bounds_rect.size.y <= 0.0:
        push_warning("GroundFog: limiti della mappa non validi; nebbia non creata.")
        return

    world_env = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment

    var shader := Shader.new()
    shader.code = SHADER
    var material := ShaderMaterial.new()
    material.shader = shader
    material.set_shader_parameter("bounds", Vector4(
        bounds_rect.position.x,
        bounds_rect.position.y,
        bounds_rect.end.x,
        bounds_rect.end.y
    ))
    material.set_shader_parameter("ground_y", ground_y)
    material.set_shader_parameter("fade_dist", FADE_DIST)
    material.set_shader_parameter("knee_height", KNEE_HEIGHT)
    material.set_shader_parameter("edge_height", EDGE_HEIGHT)
    material.set_shader_parameter("base_density", BASE_DENSITY)
    material.set_shader_parameter("edge_density", EDGE_DENSITY)

    # Un unico piano molto esteso per ogni quota: il bordo del piano resta lontano
    # dall'area visibile e la nebbia continua oltre il limite fisico della mappa.
    var outer := bounds_rect.grow(OUTER_MARGIN)
    var plane := PlaneMesh.new()
    plane.size = outer.size
    var center := outer.get_center()
    for layer_height in LAYER_HEIGHTS:
        var fog_plane := MeshInstance3D.new()
        fog_plane.mesh = plane
        fog_plane.material_override = material
        fog_plane.position = Vector3(center.x, ground_y + float(layer_height), center.y)
        fog_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        fog_plane.extra_cull_margin = OUTER_MARGIN
        add_child(fog_plane)

    mat = material


func _process(delta: float) -> void:
    if mat == null or not visible:
        return
    elapsed += delta
    mat.set_shader_parameter("time_v", elapsed)
    if world_env != null and world_env.environment != null:
        var environment_mist: Color = world_env.environment.fog_light_color
        var moonlit_plum := environment_mist.lerp(Color(0.39, 0.32, 0.48), 0.62)
        # Di notte la nebbia a piani (non illuminata) deve scurirsi, altrimenti sembra latte nel buio
        if day_night == null:
            day_night = get_tree().get_first_node_in_group("day_night") as DayNight
        var dark := day_night.darkness if day_night != null else 0.0
        moonlit_plum = moonlit_plum.lerp(Color(0.12, 0.10, 0.16), dark * 0.85)
        mat.set_shader_parameter("fog_col", moonlit_plum)
    mat.set_shader_parameter("lamps", StreetLamp.pack_lamps(get_tree()))
