shader_type spatial;

// Cono di luce dei lampioni: additivo, bordi sfumati col fresnel (niente
// triangolo solido), più denso in alto vicino alla lampada. Il cilindro è
// unitario (altezza 1, centrato): v_y 0 = fondo, 1 = cima.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 cone_color : source_color = vec4(1.0, 0.72, 0.35, 0.10);
uniform float rain_density = 1.0;

varying float v_y;

void vertex() {
	v_y = VERTEX.y + 0.5;
}

void fragment() {
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float soft = pow(ndv, 1.8);
	float along = mix(0.35, 1.0, clamp(v_y, 0.0, 1.0));
	ALBEDO = cone_color.rgb;
	ALPHA = cone_color.a * soft * along * rain_density;
}
