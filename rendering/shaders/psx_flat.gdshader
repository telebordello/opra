shader_type spatial;

// Materiale PSX generico per la scena test e i prop semplici: texture nearest,
// tinta + vertex color, roughness/metallic uniform, vertex-snap regolabile.
// (Sulla città questo shader NON sostituisce i materiali del kit: perderebbe
// le emission; vedi 05_MAPPA_SOSTITUZIONE.md.)

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform sampler2D emission_tex : source_color, filter_nearest, repeat_enable;
uniform float emission_strength : hint_range(0.0, 4.0) = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.9;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float snap_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec2 snap_grid = vec2(960.0, 540.0);

void vertex() {
	if (snap_amount > 0.001) {
		vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
		vec2 ndc = clip.xy / clip.w;
		vec2 snapped = floor(ndc * snap_grid) / snap_grid;
		clip.xy = mix(ndc, snapped, snap_amount) * clip.w;
		VERTEX = (inverse(MODEL_MATRIX) * inverse(VIEW_MATRIX) * inverse(PROJECTION_MATRIX) * clip).xyz;
	}
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALBEDO = tex.rgb * albedo_color.rgb * COLOR.rgb;
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
	SPECULAR = 0.35;
	EMISSION = texture(emission_tex, UV).rgb * emission_color.rgb * emission_strength;
}
