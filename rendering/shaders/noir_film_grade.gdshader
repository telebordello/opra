shader_type canvas_item;

// NoirFilmGrade — unico passaggio fullscreen del sistema FilmFX.
// Applicato dal CanvasLayer 0 (sotto HUD layer 10 e menu layer 1): il film
// sporca solo il mondo 3D, minimappa/testi/mirino restano nitidi.
// Principali: contrasto, saturation, split-tone ambra/freddo, vignetta
// morbida, aberrazione cromatica < 1px, halation
// delicata solo sulle luci intense. Secondari (burst occasionali pilotati
// dal controller): dust, scratches, micro-flicker. Gate instability solo
// fuori gameplay (gate_amount = 0 di default).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float intensity : hint_range(0.0, 1.5) = 1.0;
uniform float contrast : hint_range(0.5, 1.8) = 1.08;
uniform float saturation : hint_range(0.0, 1.6) = 0.88;
uniform float vignette : hint_range(0.0, 0.6) = 0.14;
uniform float warm_highlights : hint_range(0.0, 0.15) = 0.025;
uniform float cool_shadows : hint_range(0.0, 0.15) = 0.015;
uniform float chroma_px : hint_range(0.0, 2.0) = 0.20;
uniform float halation : hint_range(0.0, 2.0) = 0.40;
uniform float flicker_amount : hint_range(0.0, 0.05) = 0.003;
uniform float gate_amount : hint_range(0.0, 4.0) = 0.0;
uniform float dust_amount : hint_range(0.0, 1.0) = 0.0;
uniform float scratch_amount : hint_range(0.0, 1.0) = 0.0;
uniform float dust_seed : hint_range(0.0, 100.0) = 0.0;
// Eredita' locandina (ex NoirPost): posterizzazione, inchiostro, rossi domati.
uniform float poster_amount : hint_range(0.0, 1.0) = 0.35;
uniform float poster_steps : hint_range(3.0, 14.0) = 7.0;
uniform float ink_amount : hint_range(0.0, 1.0) = 0.30;
uniform float red_desat : hint_range(0.0, 1.0) = 0.35;
uniform float sfaso_aberration : hint_range(0.0, 1.0) = 0.0;
uniform float bullet_amount : hint_range(0.0, 1.0) = 0.0;
uniform float madness_amount : hint_range(0.0, 1.0) = 0.0;
uniform float scanline_amount : hint_range(0.0, 0.3) = 0.05;
// Foto 1: neri schiacciati, highlight che si espandono, pavimento bagnato
// globale (scie riflesse screen-space dalle luci, nessun setup per-mappa).
uniform float crush_amount : hint_range(0.0, 1.0) = 0.45;
uniform float highlight_gain : hint_range(0.0, 1.0) = 0.25;
uniform float wet_amount : hint_range(0.0, 1.0) = 0.55;
uniform float distort_amount : hint_range(0.0, 1.5) = 0.5;
uniform float soften_amount : hint_range(0.0, 1.0) = 0.3;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float lum_of(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 radial = uv - vec2(0.5);
	float t24 = floor(TIME * 24.0);
	// Gate instability (solo cinema/narrativa: 0 in gameplay).
	if (gate_amount > 0.001) {
		vec2 jitter = vec2(hash12(vec2(t24, 1.7)), hash12(vec2(t24, 9.1))) - 0.5;
		uv += jitter * 2.0 * gate_amount * SCREEN_PIXEL_SIZE;
		radial = uv - vec2(0.5);
	}
	// Barrel distortion stile tubo CRT (foto 1: i bordi porta si incurvano).
	if (distort_amount > 0.001) {
		float dl = length(radial);
		uv = vec2(0.5) + radial * (1.0 + distort_amount * 0.10 * dl * dl);
		radial = uv - vec2(0.5);
	}
	// Pazzia da sfaso: ondulazione liquida dell'immagine (oltre all'aberrazione).
	if (madness_amount > 0.001) {
		uv += vec2(sin(uv.y * 46.0 + TIME * 6.0), cos(uv.x * 38.0 - TIME * 5.0)) * 0.0016 * madness_amount;
		radial = uv - vec2(0.5);
	}
	// Aberrazione cromatica radiale: cresce coi bordi (pow 2, foto 1: angoli
	// sfrangiati, centro quasi pulito) + aberrazione da sfaso (feedback).
	float edge_pow = pow(clamp(length(radial) * 1.42, 0.0, 1.2), 2.0);
	vec2 ca_off = radial * edge_pow * chroma_px * SCREEN_PIXEL_SIZE * 3.0;
	vec2 sfaso_off = vec2(0.0035, 0.0012) * sfaso_aberration;
	vec3 raw;
	raw.r = texture(screen_tex, uv + ca_off + sfaso_off).r;
	raw.g = texture(screen_tex, uv).g;
	raw.b = texture(screen_tex, uv - ca_off - sfaso_off).b;
	vec3 col = raw;
	// Morbidezza ai bordi (foto 1: angoli sfocati dal tubo): 4 tap diagonali
	// pesati dalla distanza dal centro.
	if (soften_amount > 0.001) {
		float sw = soften_amount * 0.5 * pow(clamp(length(radial) * 1.42, 0.0, 1.0), 1.5);
		vec2 so = vec2(1.6) * SCREEN_PIXEL_SIZE;
		vec3 blur = (texture(screen_tex, uv + vec2(so.x, so.y)).rgb
			+ texture(screen_tex, uv + vec2(-so.x, so.y)).rgb
			+ texture(screen_tex, uv + vec2(so.x, -so.y)).rgb
			+ texture(screen_tex, uv + vec2(-so.x, -so.y)).rgb) * 0.25;
		col = mix(col, blur, clamp(sw, 0.0, 0.7));
	}
	float lum = lum_of(col);
	// Saturation + contrast (film).
	col = mix(vec3(lum), col, saturation);
	col = clamp((col - 0.5) * contrast + 0.5, 0.0, 1.0);
	// Foto 1: neri schiacciati (gamma > 1) e highlight che si espandono.
	if (crush_amount > 0.001) {
		col = pow(clamp(col, 0.0, 1.0), vec3(1.0 + crush_amount * 0.45));
	}
	if (highlight_gain > 0.001) {
		col += pow(clamp(col, 0.0, 1.0), vec3(3.0)) * highlight_gain * 0.5;
	}
	lum = lum_of(col);
	// Split-tone noir: ombre verdastre (foto 1, niente blu/viola), highlights ambrati.
	col *= mix(vec3(1.0), vec3(1.0 - cool_shadows * 1.4, 1.0 + cool_shadows * 0.9, 1.0 + cool_shadows * 1.2), pow(1.0 - lum, 2.0));
	col *= mix(vec3(1.0), vec3(1.0 + warm_highlights * 2.4, 1.0 + warm_highlights * 0.8, 1.0 - warm_highlights * 1.6), pow(lum, 2.0));
	// Rossi del kit domati verso la palette (ex NoirPost).
	float redness = clamp((col.r - max(col.g, col.b)) * 2.2, 0.0, 1.0);
	col = mix(col, vec3(lum), redness * red_desat);
	// Poster temperato ereditato (quantizzazione morbida + push complementari).
	if (poster_amount > 0.01) {
		float steps = max(poster_steps, 2.0);
		vec3 poster = floor(col * steps + 0.5) / steps;
		col = mix(col, poster, poster_amount * 0.65);
		float lum3 = lum_of(col);
		col *= mix(vec3(1.0), vec3(1.06, 1.0, 0.92), poster_amount * pow(lum3, 2.0));
		col = mix(col, col * vec3(0.94, 1.03, 0.99), (1.0 - lum3) * poster_amount * 0.6);
	}
	// Halation delicata: alone caldo solo sopra le luci intense (8 tap).
	if (halation > 0.01) {
		vec3 acc = vec3(0.0);
		vec2 o1 = vec2(4.0, 0.0) * SCREEN_PIXEL_SIZE;
		vec2 o2 = vec2(9.0, 0.0) * SCREEN_PIXEL_SIZE;
		acc += texture(screen_tex, uv + o1).rgb + texture(screen_tex, uv - o1).rgb;
		acc += texture(screen_tex, uv + o2).rgb + texture(screen_tex, uv - o2).rgb;
		acc += texture(screen_tex, uv + vec2(o1.y, o1.x)).rgb + texture(screen_tex, uv - vec2(o1.y, o1.x)).rgb;
		acc += texture(screen_tex, uv + vec2(o2.y, o2.x)).rgb + texture(screen_tex, uv - vec2(o2.y, o2.x)).rgb;
		vec3 halo = max(acc * 0.125 - vec3(0.72), vec3(0.0));
		col += halo * vec3(1.05, 0.82, 0.60) * halation * 0.55;
	}
	// wet_amount vive qui come parametro F9 ma il bagnato vero e' nel pass
	// spaziale wet_floor.gdshader (global param), non nel grade canvas.
	col *= 1.0 + wet_amount * 0.0;
	// Inchiostro bordi ereditato (scurisce i contrasti forti).
	if (ink_amount > 0.01) {
		vec2 e = SCREEN_PIXEL_SIZE * 2.0;
		float lr = lum_of(texture(screen_tex, uv + vec2(e.x, 0.0)).rgb);
		float ll = lum_of(texture(screen_tex, uv - vec2(e.x, 0.0)).rgb);
		float lu = lum_of(texture(screen_tex, uv + vec2(0.0, e.y)).rgb);
		float ld = lum_of(texture(screen_tex, uv - vec2(0.0, e.y)).rgb);
		float edge = clamp((abs(lr - ll) + abs(lu - ld)) * ink_amount * 2.2, 0.0, 0.85);
		col *= 1.0 - edge * 0.55;
	}
	// Dust occasionale: macchioline morbide in celle casuali (burst da controller).
	if (dust_amount > 0.01) {
		vec2 g = uv * vec2(10.0, 6.0);
		vec2 id = floor(g);
		vec2 f = fract(g);
		float h = hash12(id + dust_seed);
		vec2 c = vec2(hash12(id + dust_seed + 3.1), hash12(id + dust_seed + 7.7));
		float d = distance(f, c);
		float dust = smoothstep(0.12, 0.0, d) * step(0.93, h) * dust_amount;
		col = mix(col, vec3(0.75), dust * 0.35);
	}
	// Scratches occasionali: linee verticali sottili (burst da controller).
	if (scratch_amount > 0.01) {
		float px = floor(FRAGCOORD.x / 3.0);
		float hx = hash12(vec2(px, dust_seed));
		float line = step(0.997, hx) * scratch_amount;
		col += line * 0.22;
	}
	// Micro-flicker a 24 fps (secondario, quasi impercettibile).
	if (flicker_amount > 0.0001) {
		float f = hash12(vec2(t24, 3.7)) - 0.5;
		col *= 1.0 + f * 2.0 * flicker_amount;
	}
	// Scanline deboli sul mondo (riferimento): mai sull'HUD (layer separato).
	if (scanline_amount > 0.001) {
		float scan = 0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159 / 1.5);
		col *= 1.0 - scanline_amount * scan;
	}
	// Vignetta molto morbida.
	float edge_d = distance(uv, vec2(0.5)) * 1.42;
	if (vignette > 0.001) {
		col *= 1.0 - vignette * smoothstep(0.55, 1.05, edge_d);
	}
	// Pazzia: push rosso ai bordi + tinta febbrile.
	if (madness_amount > 0.001) {
		col *= mix(vec3(1.0), vec3(1.13, 0.90, 0.94), madness_amount * 0.5);
		col.r += madness_amount * smoothstep(0.5, 1.0, edge_d) * 0.10;
	}
	// Bullet-time (tuffo W+S): quasi buio + vignetta stretta.
	if (bullet_amount > 0.001) {
		col *= 1.0 - bullet_amount * 0.48;
		float bd = distance(uv, vec2(0.5)) * 1.42;
		col *= 1.0 - bullet_amount * 0.30 * smoothstep(0.35, 0.95, bd);
	}
	// Intensita' globale: mix verso la versione non gradita.
	col = mix(raw, col, clamp(intensity, 0.0, 1.0));
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
