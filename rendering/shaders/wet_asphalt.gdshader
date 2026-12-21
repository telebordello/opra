shader_type spatial;

// Asfalto bagnato Noir (spec 02_SPEC_RENDERING.md): base antracite, metallic 0,
// zone asciutte/umide/pozzanghere da noise procedurale sul mondo (niente ripetizioni
// da UV del kit), roughness 0.75 / 0.38 / 0.20, normal a bassa frequenza.
// Vertex-snap PSX opzionale (uniform), default spento: vedi psx_flat per la città.

uniform vec4 albedo_color : source_color = vec4(0.10, 0.09, 0.095, 1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform float wet_scale = 0.32;
uniform float rough_dry : hint_range(0.0, 1.0) = 0.75;
uniform float rough_wet : hint_range(0.0, 1.0) = 0.38;
uniform float rough_puddle : hint_range(0.0, 1.0) = 0.16;
uniform float normal_strength : hint_range(0.0, 1.0) = 0.35;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.80;
uniform float rain_amount : hint_range(0.0, 1.0) = 0.0;
uniform float snap_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec2 snap_grid = vec2(960.0, 540.0);

varying vec3 world_pos;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * noise(p);
		p = p * 2.11 + vec2(19.7, 7.3);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (snap_amount > 0.001) {
		vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
		vec2 snapped = floor(clip.xy / clip.w * snap_grid) / snap_grid;
		clip.xy = snapped * clip.w;
		VERTEX = (inverse(MODEL_MATRIX) * inverse(VIEW_MATRIX) * inverse(PROJECTION_MATRIX) * clip).xyz;
	}
}

void fragment() {
	vec2 wp = world_pos.xz * wet_scale;
	float n = fbm(wp);
	float n2 = fbm(wp * 2.7 + 31.4);
	float wet = smoothstep(0.38, 0.62, n * 0.8 + n2 * 0.35);
	float puddle = smoothstep(0.64, 0.74, n * 0.8 + n2 * 0.35);
	vec4 tex = texture(albedo_tex, UV);
	ALBEDO = tex.rgb * albedo_color.rgb;
	// Chiaze naturali a grande scala + scurimento dove è bagnato: mai uniforme.
	float patch = fbm(world_pos.xz * 0.055 + 4.7);
	ALBEDO *= mix(0.78, 1.18, patch);
	ALBEDO *= mix(1.0, 0.86, wet);
	float rough = mix(rough_dry, rough_wet, wet);
	rough = mix(rough, rough_puddle, puddle);
	rough = clamp(rough + (n2 - 0.5) * 0.10, 0.05, 1.0);
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = specular_amount;
	// Perturbazione normale a bassa frequenza: solo il gradiente del noise,
	// mai onde da acqua. Epoca piccola: scala mondo (unità di gioco).
	float e = 0.18;
	float nx = fbm((world_pos.xz + vec2(e, 0.0)) * wet_scale);
	float nz = fbm((world_pos.xz + vec2(0.0, e)) * wet_scale);
	vec2 grad = vec2(nx - n, nz - n) * normal_strength * 6.0;
	NORMAL_MAP = normalize(vec3(0.5 - grad.x, 0.5 - grad.y, 1.0));
	NORMAL_MAP_DEPTH = normal_strength;
	// Increspature da pioggia nelle pozzanghere: anelli in espansione per cella.
	if (rain_amount > 0.01) {
		vec2 cell = floor(world_pos.xz * 2.2);
		vec2 cpos = cell + vec2(hash(cell), hash(cell + 19.19));
		vec2 wp2 = world_pos.xz * 2.2;
		float dist = length(wp2 - cpos);
		float ph = fract(TIME * 0.9 + hash(cell + 7.7));
		float ring = sin((dist - ph) * 28.0) * exp(-ph * 6.0) * exp(-dist * 2.0);
		NORMAL_MAP = normalize(NORMAL_MAP + vec3(ring * 0.4 * rain_amount, 0.0, ring * 0.4 * rain_amount));
	}
}
