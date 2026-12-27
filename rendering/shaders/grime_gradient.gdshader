shader_type spatial;

// Grime da applicare come next_pass sui materiali città (edifici): scurisce
// la base delle pareti e lascia strisce verticali di sporco in discesa.
// Lavora in coordinate mondo: fascia bassa 0..0,55u + striature da noise
// anisotropo (coordinate orizzontali x/z mescolate, Y compressa).
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform float amount : hint_range(0.0, 1.0) = 1.0;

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
	for (int i = 0; i < 3; i++) {
		s += a * noise(p);
		p = p * 2.07 + vec2(13.7, 9.1);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float base = smoothstep(0.55, 0.0, world_pos.y);
	float streak = fbm(vec2((world_pos.x + world_pos.z) * 3.0, world_pos.y * 0.35));
	float patch = fbm(world_pos.xz * 0.8);
	float m = clamp(base * (0.55 + 0.65 * streak) + smoothstep(0.62, 0.85, patch) * base * 0.7, 0.0, 1.0);
	ALBEDO = vec3(0.045, 0.038, 0.032);
	ALPHA = m * 0.5 * amount;
}
