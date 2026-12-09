shader_type spatial;
// 0.2.36: the sea / lava / frozen lake plane of a planet surface. kind 0 = water, 1 = lava, 2 = ice, 3 = acid (0.2.51).
// 0.2.47: CHEAP_LIGHT (the web build): unshaded, the light worked out here (see terrain.gdshader)
#ifdef CHEAP_LIGHT
render_mode cull_disabled, unshaded;
uniform vec3 cheap_sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 cheap_sun : source_color = vec3(1.0);
uniform vec3 cheap_amb : source_color = vec3(0.3);
uniform vec3 cheap_sky : source_color = vec3(0.0);
#else
render_mode cull_disabled;
#endif

uniform int kind = 0;
uniform vec3 deep : source_color = vec3(0.03, 0.18, 0.32);
uniform vec3 shallow : source_color = vec3(0.1, 0.55, 0.6);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	float n1 = texture(noise_tex, p / 140.0 + vec2(t * 0.004, t * 0.002)).r;
	float n2 = texture(noise_tex, p / 37.0 - vec2(t * 0.006, -t * 0.003)).r;
	float fres = pow(1.0 - clamp(dot(normalize(VIEW), vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 4.0);
	if (kind == 1) {
		float crust = smoothstep(0.45, 0.62, n1 * 0.6 + n2 * 0.4);
		ALBEDO = mix(vec3(0.35, 0.06, 0.0), vec3(0.06, 0.04, 0.04), crust);
		EMISSION = mix(vec3(3.2, 0.9, 0.12), vec3(0.15, 0.03, 0.0), crust) * (0.8 + 0.4 * sin(t * 0.7 + n1 * 9.0));
		ROUGHNESS = 0.8;
	} else if (kind == 3) {
		// acid pools: murky green with a sickly glow that breathes, a thin bright scum
		float scum = smoothstep(0.55, 0.7, n1 * 0.5 + n2 * 0.5);
		ALBEDO = mix(mix(deep, shallow, n1 * 0.6), vec3(0.75, 0.8, 0.3), scum * 0.6);
		EMISSION = shallow * (0.22 + 0.1 * sin(t * 0.9 + n2 * 7.0)) * (1.0 - scum * 0.7);
		ROUGHNESS = 0.25 + scum * 0.5;
		SPECULAR = 0.5;
		NORMAL_MAP = normalize(vec3(n1 - 0.5, n2 - 0.5, 4.0)) * 0.5 + 0.5;
	} else if (kind == 2) {
		ALBEDO = mix(vec3(0.62, 0.8, 0.9), vec3(0.85, 0.93, 0.98), n1);
		ROUGHNESS = 0.12;
		METALLIC = 0.0;
		SPECULAR = 0.7;
	} else {
		ALBEDO = mix(deep, shallow, n1 * 0.5) + vec3(fres * 0.25);
		ROUGHNESS = 0.06 + n2 * 0.1;
		SPECULAR = 0.8;
		NORMAL_MAP = normalize(vec3(n1 - 0.5, n2 - 0.5, 2.5)) * 0.5 + 0.5;
	}
#ifdef CHEAP_LIGHT
	// flat water facing up: the sun's share, the sky light, and a sun glint off the ripples at low roughness
	vec3 wn = normalize(vec3(n1 - 0.5, 4.0, n2 - 0.5));
	vec3 vdir = normalize(CAMERA_POSITION_WORLD - wpos);
	float spec = pow(max(dot(reflect(-cheap_sun_dir, wn), vdir), 0.0), 80.0) * (kind == 1 ? 0.0 : 1.5);
	float wfr = pow(1.0 - max(dot(wn, vdir), 0.0), 5.0);
	ALBEDO = ALBEDO * (cheap_amb + cheap_sun * max(cheap_sun_dir.y, 0.0)) * (kind == 2 ? 1.4 : 1.0) + cheap_sky * (0.5 + 2.0 * wfr) + cheap_sun * spec + EMISSION;
#endif
}
