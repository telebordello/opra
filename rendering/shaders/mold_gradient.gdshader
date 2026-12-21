shader_type spatial;

// Muffa/umido da applicare come next_pass ai moduli parete del Sanatorio:
// risalita dal basso (vale per piano terra e seminterrato insieme),
// isole di blotch scuri e colature verticali, in coordinate mondo.
render_mode blend_mix, depth_draw_never, cull_disabled;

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
		p = p * 2.13 + vec2(17.3, 9.2);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = clamp(world_pos.y, -2.8, 3.0);
	float damp = 1.0 - smoothstep(-3.0, 2.4, h);
	float blotch = fbm(vec2((world_pos.x + world_pos.z) * 0.45, world_pos.y * 0.55));
	float islands = smoothstep(0.50, 0.78, blotch);
	float streak = fbm(vec2((world_pos.x - world_pos.z) * 2.4, world_pos.y * 0.22));
	float m = clamp(damp * (0.30 + 0.90 * islands + 0.55 * smoothstep(0.58, 0.85, streak)), 0.0, 1.0);
	ALBEDO = vec3(0.030, 0.052, 0.036);
	ALPHA = m * 0.72;
	// Riga scura orizzontale a meta' parete della foto di riferimento
	// (piano terra y=1.1, seminterrato y=-1.6: stessa altezza dal pavimento).
	float band = max(1.0 - smoothstep(0.05, 0.20, abs(h - 1.1)), 1.0 - smoothstep(0.05, 0.20, abs(h + 1.6)));
	if (band > 0.01 && h > -2.6) {
		ALBEDO = mix(ALBEDO, vec3(0.035, 0.030, 0.026), band * 0.8);
		ALPHA = max(ALPHA, band * 0.55);
	}
}
