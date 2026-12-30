shader_type sky;

// Cielo Noir/Jazz: gradiente tramonto, banda calda all'orizzonte, nubi fbm lente,
// stelle e luna. Il tempo usa il built-in TIME: nessun uniform cambia ogni frame,
// così la radiance INCREMENTAL dello sky non si riavvia in continuo.

uniform sampler2D panorama : filter_linear, repeat_enable;
uniform vec3 sky_top : source_color = vec3(0.16, 0.12, 0.20);
uniform vec3 sky_horizon : source_color = vec3(0.72, 0.36, 0.20);
uniform vec3 ground_color : source_color = vec3(0.08, 0.06, 0.08);
uniform vec3 warm_orange : source_color = vec3(0.85, 0.42, 0.20);
uniform vec3 warm_red : source_color = vec3(0.50, 0.24, 0.30);
uniform vec3 cloud_light : source_color = vec3(0.62, 0.52, 0.48);
uniform vec3 cloud_dark : source_color = vec3(0.16, 0.12, 0.16);
uniform float glow = 0.65;
uniform float cloud_cover = 0.55;
uniform float stars = 0.0;
uniform float cinematic = 0.0;
uniform vec2 wind = vec2(0.008, 0.003);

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
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 d = EYEDIR;
	float up = d.y;
	float t = clamp(up, 0.0, 1.0);
	vec3 col = up >= 0.0
		? mix(sky_horizon, sky_top, pow(t, 0.55))
		: mix(sky_horizon, ground_color, clamp(-up * 3.0, 0.0, 1.0));
	if (cinematic > 0.001) {
		vec3 storm_top = vec3(0.04, 0.035, 0.07);
		vec3 storm_hor = vec3(0.15, 0.10, 0.17);
		vec3 storm = up >= 0.0
			? mix(storm_hor, storm_top, pow(t, 0.42))
			: mix(storm_hor, vec3(0.05, 0.04, 0.07), clamp(-up * 3.0, 0.0, 1.0));
		col = mix(col, storm, cinematic);
	}
	vec3 warm = mix(warm_orange, warm_red, smoothstep(0.0, 0.16, t));
	float band = (1.0 - smoothstep(0.0, 0.55, t)) * glow;
	col = mix(col, warm, clamp(band, 0.0, 0.92));
	if (up < 0.0) {
		col = mix(col, warm_orange * 0.55, exp(-abs(up) * 14.0) * glow * 0.6);
	}
	// Variazione naturale: il tono cambia con l'azimut (foschia/nubi non uniformi)
	// e si scalda dalla parte del sole, basso sull'orizzonte.
	float az_noise = fbm(vec2(atan(d.z, d.x) * 2.0, up * 3.0 + 7.0));
	col = mix(col, col * vec3(1.07, 0.94, 0.88), az_noise * 0.20 * (1.0 - t));
	if (LIGHT0_ENABLED) {
		vec2 dh = normalize(d.xz + vec2(0.0001));
		vec2 lh = normalize(LIGHT0_DIRECTION.xz + vec2(0.0001));
		float sun_side = pow(clamp(dot(dh, lh) * 0.5 + 0.5, 0.0, 1.0), 3.0);
		col += warm_orange * sun_side * (1.0 - smoothstep(0.0, 0.45, t)) * glow * 0.30;
	}
	if (LIGHT0_ENABLED) {
		float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
		col += LIGHT0_COLOR * min(LIGHT0_ENERGY, 2.0) * (pow(s, 220.0) * 0.9 + pow(s, 14.0) * 0.12);
	}
	if (LIGHT1_ENABLED && LIGHT1_ENERGY > 0.01) {
		float md = dot(d, LIGHT1_DIRECTION);
		float msize = mix(0.022, 0.034, cinematic);
		float disc = smoothstep(cos(msize), cos(msize * 0.8), md);
		float halo = pow(max(md, 0.0), mix(180.0, 110.0, cinematic)) * mix(0.22, 0.6, cinematic);
		col = mix(col, vec3(0.72, 0.74, 0.80), disc * 0.92);
		col += vec3(0.28, 0.31, 0.42) * halo;
	}
	if (!AT_CUBEMAP_PASS && up > 0.0) {
		float fade = smoothstep(0.0, 0.2, up);
		vec2 uv = d.xz / (up + 0.2);
		vec2 p = uv * 1.05 + wind * TIME;
		float n = fbm(p);
		float n2 = fbm(p * 2.3 + vec2(TIME * 0.006, 3.7));
		float cover = mix(cloud_cover, 0.78, cinematic);
		float dens = smoothstep(1.0 - cover - 0.2, 1.0 - cover + 0.2, n * 0.75 + n2 * 0.25);
		vec2 toward = LIGHT0_ENABLED ? LIGHT0_DIRECTION.xz : vec2(0.0);
		float lit = clamp(0.55 + (fbm(p + toward * 0.12) - n) * 2.4, 0.0, 1.0);
		vec3 cl = mix(cloud_dark, cloud_light, lit);
		cl = mix(cl, warm, (1.0 - smoothstep(0.0, 0.35, up)) * glow * 0.6);
		cl = mix(cl, cl * (0.55 + 0.9 * lit) + vec3(0.10, 0.11, 0.14) * lit, cinematic * 0.75);
		col = mix(col, cl, dens * fade * 0.9);
		// Blend the daylight panorama out at dusk. Keep the game sun as the only disc.
		float daylight = (1.0-cinematic)*smoothstep(.005,.095,up);
		vec2 uv_sky = SKY_COORDS;
		uv_sky.x = fract(uv_sky.x+TIME*.00036);
		vec3 photo = texture(panorama,uv_sky).rgb;
		float mask_sun = smoothstep(.01,.055,length((uv_sky-vec2(.60034,.22314))*vec2(1.3,1.)));
		photo = mix(vec3(.18,.24,.31),min(photo,vec3(.95)),mask_sun);
		photo *= vec3(2.15,2.38,2.52);
		col = mix(col,photo,daylight*.90);
		col = mix(col,vec3(.90,.94,1.0),daylight*smoothstep(.43,.75,n*.68+n2*.32)*fade*.46);
		if (LIGHT0_ENABLED) {
			float facing = max(dot(d,LIGHT0_DIRECTION),0.0);
			col += daylight*LIGHT0_COLOR*(pow(facing,480.)*.72+smoothstep(.99991,.99997,facing)*1.6);
		}
		if (stars > 0.01) {
			vec3 qs = floor(d * 170.0);
			float h = fract(sin(dot(qs, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			float tw = 0.6 + 0.4 * sin(TIME * 2.0 + h * 60.0);
			col += vec3(0.85, 0.85, 1.0) * step(0.9965, h) * tw * stars * (1.0 - dens) * smoothstep(0.02, 0.25, up);
		}
		col += vec3(0.78, 0.35, 0.18) * cinematic * exp(-t * 12.0) * 0.30;
	}
	COLOR = col;
}
