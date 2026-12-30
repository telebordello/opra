shader_type spatial;
render_mode cull_disabled;
uniform sampler2D original : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bump : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.);
uniform float frequency = 1.0;
uniform float strength = .6;
uniform bool colored = false;
uniform float metal = 0.;
varying vec3 world;
varying vec3 axis;
void vertex(){
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz*frequency;
	axis = normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	vec3 w = abs(axis);
	bool top = w.y>max(w.x,w.z);
	bool side = w.x>w.z;
	vec2 coord = top?world.xz:(side?world.zy:world.xy);
	vec3 paint = texture(original,UV).rgb*tint.rgb;
	if(colored){paint *= COLOR.rgb;}
	vec3 detail = texture(grain,coord).rgb;
	float luma = dot(detail,vec3(.2126,.7152,.0722));
	vec3 modulation = clamp(vec3(.71+1.65*luma)+.3*(detail-vec3(luma)),vec3(.52),vec3(1.48));
	ALBEDO = paint*mix(vec3(1.),modulation,strength);
	METALLIC = metal;
	ROUGHNESS = mix(.74,texture(rough,coord).r,strength);
	vec2 xy = (texture(bump,coord).rg-.5)*strength*.85;
	vec3 relief = top?vec3(xy.x,0.,xy.y):(side?vec3(0.,xy.y,xy.x):vec3(xy,0.));
	NORMAL = normalize(NORMAL+mat3(VIEW_MATRIX)*relief);
}
