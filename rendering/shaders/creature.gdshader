shader_type spatial;
uniform vec4 albedo_color : source_color;
uniform float flash = 0.0;
uniform float dissolve = 0.0;
void fragment() {
	if (dissolve > fract(sin(dot(floor(UV * 64.0), vec2(12.98, 78.23))) * 43758.5)) discard;
	ALBEDO = albedo_color.rgb;
	EMISSION = vec3(flash);
}
