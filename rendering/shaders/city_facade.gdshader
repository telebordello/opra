shader_type spatial;
uniform vec3 tint : source_color;
varying vec3 world;
varying vec3 normal_world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_world = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment() {
	vec2 grid = vec2(abs(normal_world.x) > 0.5 ? world.z : world.x, world.y - 0.07) / vec2(1.6, 1.2);
	vec2 uv = fract(grid);
	float seed = fract(sin(dot(floor(grid), vec2(17.16, 43.82))) * 31753.0);
	ALBEDO = tint * (uv.y < 0.08 ? 0.68 : 1.0);
	if (abs(normal_world.y) < 0.5 && abs(uv.x - 0.5) < 0.22 && uv.y > 0.28 && uv.y < 0.85) {
		ALBEDO = vec3(0.025, 0.028, 0.04);
		if (seed > 0.66 && abs(uv.x - 0.5) > 0.015) EMISSION = vec3(0.82, 0.42, 0.17) * seed;
	}
}
