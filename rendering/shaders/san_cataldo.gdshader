shader_type spatial;
render_mode cull_disabled;
uniform sampler2D survey : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D broad_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D broad_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D broad_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_r : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D density : filter_linear, repeat_disable;
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terrain : filter_linear, repeat_disable;
varying vec3 pos;
varying vec3 up;
void vertex(){
	pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
float segment(vec2 p, vec2 a, vec2 b){
	vec2 ab=b-a;
	return length(p-a-ab*clamp(dot(p-a,ab)/dot(ab,ab),0.0,1.0));
}
void fragment(){
	vec3 base = texture(survey,UV).rgb;
	vec3 n = normalize(up);
	vec3 m = pos/0.376;
	float near_mix = 1.0-.52*smoothstep(60.0,190.0,length(VERTEX));
	float rough = 0.88;
	vec3 relief = vec3(0.0);
	float canopy = 0.0;
	if (near_mix>0.0){
		vec2 local = m.xz-vec2(17.5,-25.5);
		vec2 plaza = vec2(dot(local,vec2(.901,.434)),dot(local,vec2(-.434,.901)));
		vec2 edge = abs(plaza)-vec2(14.4,22.2);
		float border = max(edge.x,edge.y);
		float ground = smoothstep(.62,.92,abs(n.y));
		float square = (1.0-smoothstep(-.4,.15,border))*ground;
		float streets = min(segment(m.xz,vec2(6.5,-1.0),vec2(-24.5,62.0)),segment(m.xz,vec2(22.5,2.0),vec2(28.0,61.0)));
		float ring = (1.0-smoothstep(6.5,8.0,border))*smoothstep(-.15,.4,border);
		streets = min(streets,segment(plaza,vec2(4.,28.),vec2(36.,38.)));
		float south = (1.0-smoothstep(6.7,8.0,abs(plaza.x-1.0)))*smoothstep(22.0,23.0,plaza.y)*(1.0-smoothstep(64.,72.,plaza.y));
		float lane = max(south,max(ring,1.0-smoothstep(4.4,5.3,streets)))*ground*(1.0-smoothstep(1.7,3.8,abs(m.y)));
		float grey = 1.0-smoothstep(.04,.16,max(base.r,max(base.g,base.b))-min(base.r,min(base.g,base.b)));
		// Red stores height above nearby ground, green vegetation and blue exposed soil.
		vec3 cover = texture(terrain, m.xz/3120.0 + vec2(.5)).rgb;
		// Building density, tree density and prominence above a 9 m neighbourhood.
		vec3 region = texture(density,m.xz/3120.0 + vec2(.5)).rgb;
		float rural = 1.0-smoothstep(.04,.75,region.r);
		float woodland = rural*smoothstep(.02,.58,region.g)*(1.0-max(square,lane));
		float flatness = smoothstep(.40,.86,abs(n.y));
		float outside = (1.0-max(square,lane))*flatness;
		canopy = woodland*max(smoothstep(.16,.76,region.b),1.0-flatness);
		float green = smoothstep(.01,.08,base.g-max(base.r,base.b));
		float vegetation = max(max(green,smoothstep(.10,.60,cover.g)),woodland*.76);
		float warm = smoothstep(.01,.12,base.r-base.b);
		float elevated = smoothstep(.22,.62,cover.r)*(1.0-rural);
		float grass = (1.0-max(square,lane))*vegetation;
		float roof = outside*(1.0-vegetation)*elevated*(.56+.44*warm);
		float soil = outside*(1.0-vegetation)*(1.0-elevated)*max(smoothstep(.15,.80,cover.b),warm*.70);
		float road = lane + outside*(1.0-vegetation)*(1.0-elevated)*grey*(1.0-soil);
		float track = rural*(1.0-warm)*.56;
		soil += (road-lane)*track;
		road -= (road-lane)*track;
		// Reduce ground stains on buildings, keep natural slopes out of the wall mask.
		float urban = 1.0-rural;
		float hardscape = urban*ground*(1.0-elevated)*(1.0-vegetation)*(1.0-max(square,lane));
		float wall = (1.0-flatness)*(1.0-vegetation)*(1.0-.85*rural);
		vec2 ruv = m.xz/3.2;
		vec2 suv = plaza/3.0;
		vec2 wuv = vec2(abs(n.x)>abs(n.z)?m.z:m.x, m.y)/2.2;
		// Every pixel has a material, including neutral rock and shaded ground.
		float residual = max(0.0,outside-roof-soil-road-grass);
		road += residual*grey*(1.0-elevated);
		soil += residual*(1.0-grey)*(1.0-elevated);
		roof += residual*elevated;
		road = max(road,hardscape*.92);
		soil *= 1.0-hardscape;
		soil += (1.0-flatness)*(1.0-vegetation)*.85*rural;
		vec3 detailed = base;
		if (road>.001){
			vec2 span = vec2(dot(m.xz,vec2(.8,.6)),dot(m.xz,vec2(-.6,.8)))/11.0;
			vec3 pavement = texture(broad_d,span).rgb;
			vec3 asphalt = mix(texture(road_d,ruv).rgb,pavement*vec3(.86,.87,.82),.46);
			detailed = mix(detailed,asphalt,road*mix(.85,.93,lane));
			relief.xz += (texture(road_n,ruv).rg-.5)*road*.68;
			vec2 grains = texture(broad_n,span).rg-.5;
			relief.xz += vec2(.8*grains.x-.6*grains.y,.6*grains.x+.8*grains.y)*road*.55;
			rough = mix(rough,mix(texture(road_r,ruv).r,texture(broad_r,span).r,.48),road);
		}
		if (square>.001){
			detailed = mix(detailed,texture(stone_d,suv).rgb,square*.86);
			vec2 c = (texture(stone_n,suv).rg-.5)*square*.95;
			relief.xz += vec2(.901*c.x-.434*c.y,.434*c.x+.901*c.y);
			rough = mix(rough,texture(stone_r,suv).r,square);
		}
		if (wall>.001){
			vec2 facade = wuv*.36;
			vec3 lime = texture(paint_d,facade).rgb;
			vec3 stucco = texture(wall_d,wuv).rgb;
			stucco *= clamp(.53+lime*1.1,vec3(.6),vec3(1.28));
			// Retain the local pigment while covering smeared shadows of old windows.
			vec3 pigment = clamp(vec3(.45,.34,.23)+.55*(base-vec3(.23)),vec3(.28),vec3(.84));
			vec3 render_color = pigment*clamp(stucco*2.0+.19,vec3(.42),vec3(1.4));
			detailed = mix(detailed,render_color,wall*.94);
			vec2 plaster = ((texture(wall_n,wuv).rg-.5)*.62+(texture(paint_n,facade).rg-.5)*.39)*wall;
			relief += abs(n.x)>abs(n.z)?vec3(0.,plaster.y,plaster.x):vec3(plaster.x,plaster.y,0.);
			rough = mix(rough,mix(texture(wall_r,wuv).r,texture(paint_r,facade).r,.46),wall);
		}
		if (grass>.001){
			vec2 uv = (m.xz+vec2(.39,.61)*m.y)/3.3;
			detailed = mix(detailed,texture(grass_d,uv).rgb,grass*.81);
			vec2 bump = (texture(grass_n,uv).rg-.5)*grass*.8;
			relief.xz += bump;
			rough = mix(rough,texture(grass_r,uv).r,grass);
		}
		if (soil>.001){
			vec2 uv = (abs(n.y)>.62?m.xz:(abs(n.x)>abs(n.z)?m.zy:m.xy))/3.6;
			detailed = mix(detailed,texture(soil_d,uv).rgb*vec3(1.16,.94,.71),soil*.78);
			vec2 bump = (texture(soil_n,uv).rg-.5)*soil*.8;
			relief.xz += bump;
			rough = mix(rough,texture(soil_r,uv).r,soil);
		}
		if (roof>.001){
			vec2 uv = plaza/3.4;
			detailed = mix(detailed,texture(roof_d,uv).rgb*vec3(1.18,.86,.66),roof*.87);
			vec2 bump = (texture(roof_n,uv).rg-.5)*roof*.8;
			relief.xz += vec2(.901*bump.x-.434*bump.y,.434*bump.x+.901*bump.y);
			rough = mix(rough,texture(roof_r,uv).r,roof);
		}
		if (canopy>.005){
			vec3 blend = pow(abs(n),vec3(4.0));
			blend /= max(.001,blend.x+blend.y+blend.z);
			vec3 leaf_pos = m/3.6;
			vec3 foliage = texture(leaves,leaf_pos.zy).rgb*blend.x
				+ texture(leaves,leaf_pos.xz).rgb*blend.y
				+ texture(leaves,leaf_pos.xy).rgb*blend.z;
			float leaf = dot(foliage,vec3(.26,.64,.10));
			vec3 olive = vec3(.075,.112,.036)*(.51+leaf*2.7);
			detailed = mix(detailed,olive,canopy);
			rough = mix(rough,.88,canopy);
			relief *= 1.0-canopy*.78;
		}
		base = mix(base,detailed,near_mix);
	}
	NORMAL = normalize(mix(NORMAL,mat3(VIEW_MATRIX)*vec3(0.,1.,0.),canopy*.42) + mat3(VIEW_MATRIX)*relief*near_mix);
	ALBEDO = base;
	ROUGHNESS = mix(.88,clamp(rough,.4,1.),near_mix);
	SPECULAR = .22;
}
