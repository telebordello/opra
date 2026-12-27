shader_type canvas_item;

// VHS sopra HUD (foto 1): l'interfaccia prende le stesse aberrazioni del
// mondo — frange RGB ai bordi, scanline, vignetta, tracking orizzontale a
// bande occasionali — ma in forma leggera: i testi restano leggibili.
// Layer 110 sopra HUD (10) e menu (90); il telefono (SubViewport) non e'
// raggiunto e resta nitido.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float vhs_intensity : hint_range(0.0, 1.5) = 0.85;
uniform float vhs_chroma : hint_range(0.0, 5.0) = 2.6;
uniform float vhs_scanline : hint_range(0.0, 0.3) = 0.16;
uniform float vhs_tracking : hint_range(0.0, 1.5) = 0.8;
uniform float vhs_vignette : hint_range(0.0, 0.5) = 0.28;
uniform float vhs_distort : hint_range(0.0, 1.5) = 0.8;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 radial = uv - vec2(0.5);
	float amt = clamp(vhs_intensity, 0.0, 1.5);
	// Barrel distortion: l'interfaccia stessa si incurva col tubo (foto 1).
	if (vhs_distort > 0.001) {
		float dl = length(radial);
		uv = vec2(0.5) + radial * (1.0 + vhs_distort * 0.10 * dl * dl * amt);
		radial = uv - vec2(0.5);
	}
	// Tracking: bande orizzontali frequenti che slittano lateralmente.
	float bt = floor(TIME * 8.0);
	float row = floor(uv.y * 18.0);
	float bh = hash12(vec2(row, bt));
	float band_off = step(0.93, bh) * (hash12(vec2(row * 3.1, bt * 1.7)) - 0.5) * 0.035 * vhs_tracking * amt;
	uv.x += band_off;
	// Aberrazione radiale accentuata verso gli angoli (pow 2 come foto 1).
	float edge_pow = pow(clamp(length(radial) * 1.42, 0.0, 1.2), 2.0);
	vec2 ca_off = radial * edge_pow * vhs_chroma * SCREEN_PIXEL_SIZE * 2.2 * amt;
	vec3 aberr;
	aberr.r = texture(screen_tex, uv + ca_off).r;
	aberr.g = texture(screen_tex, uv).g;
	aberr.b = texture(screen_tex, uv - ca_off).b;
	vec3 raw = texture(screen_tex, SCREEN_UV).rgb;
	vec3 col = mix(raw, aberr, clamp(amt, 0.0, 1.0));
	// Scanline deboli anche sull'HUD (l'HUD e' dentro il tubo: foto 1).
	float scan = 0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159 / 1.5);
	col *= 1.0 - vhs_scanline * amt * scan;
	// Angoli affondati, come la vignetta del mondo ma piu' dolce al centro.
	float edge_d = distance(SCREEN_UV, vec2(0.5)) * 1.42;
	col *= 1.0 - vhs_vignette * amt * smoothstep(0.45, 1.05, edge_d);
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
