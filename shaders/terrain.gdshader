shader_type spatial;
// 0.2.36: planet surface around a spaceport. Four ground layers (low / mid / rock on slopes / top on heights),
// tiled twice at different scales against repetition, tinted per biome. A forest mask (the same map the trees are
// scattered by) darkens the ground under woods, so forests read from far beyond the range the trees are drawn at.
// A beach band near the water level. Detail normal maps only near the camera (they cost on phones).

// 0.2.47: CHEAP_LIGHT (the web build) draws it unshaded with the sun and the sky light worked out here: Godot's lit
// shader takes seconds to compile in Chrome on Direct3D, this one a fraction of a second.
#ifdef CHEAP_LIGHT
render_mode unshaded;
uniform vec3 cheap_sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 cheap_sun : source_color = vec3(1.0);
uniform vec3 cheap_amb : source_color = vec3(0.3);
uniform vec3 cheap_sky : source_color = vec3(0.0);   // the sky's sheen (Godot's lit path reflects the sky a little)
#endif

uniform sampler2D t_low : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_mid : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_top : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_beach : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D n_low : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D n_rock : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mask : filter_linear, repeat_disable;   // r = forest density, g = mid-layer amount, b = dry, a = light
uniform vec4 mask_rect = vec4(-14000.0, -14000.0, 28000.0, 28000.0);
uniform vec3 c_low : source_color = vec3(1.0);
uniform vec3 c_mid : source_color = vec3(1.0);
uniform vec3 c_rock : source_color = vec3(1.0);
uniform vec3 c_top : source_color = vec3(1.0);
uniform vec3 c_beach : source_color = vec3(1.0);
uniform vec3 c_forest : source_color = vec3(0.18, 0.28, 0.12);
uniform vec3 c_dry : source_color = vec3(1.0);   // 0.2.38: tint of the dry areas
uniform sampler2D t_canopy : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // woods seen from above
uniform vec3 c_canopy : source_color = vec3(1.0);
uniform bool canopy_on = false;
uniform bool canopy_mono = false;   // 0.2.51: the canopy photo's brightness times c_canopy (alien woods: magenta)
uniform float forest_dark = 0.65;
uniform float top_h = 600.0;
uniform float top_amount = 1.0;
uniform float water_h = -1000.0;
uniform float tile = 9.0;
uniform bool detail_normals = true;
uniform bool one_scale = false;   // phones: one sample per layer instead of two
uniform vec3 lava_glow : source_color = vec3(0.0);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 two_scale(sampler2D t, vec2 p) {
	if (one_scale) {
		return texture(t, p / (tile * 2.2)).rgb;
	}
	return mix(texture(t, p / tile).rgb, texture(t, p / (tile * 5.3) + vec2(0.37, 0.71)).rgb, 0.45);
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 muv = (p - mask_rect.xy) / mask_rect.zw;
	vec4 m = texture(mask, muv);
	float slope = 1.0 - clamp(wnrm.y, 0.0, 1.0);
	vec3 low = two_scale(t_low, p) * c_low;
	vec3 mid = two_scale(t_mid, p) * c_mid;
	vec3 rock = two_scale(t_rock, p * 0.8) * c_rock;
	vec3 top = two_scale(t_top, p) * c_top;
	vec3 col = mix(low, mid, smoothstep(0.35, 0.75, m.g));
	// 0.2.38: wide swings so the land is not one carpet: dry and lush areas, lighter and darker patches, and the
	// mid layer sampled at 300 m (relative to its own average, the last mip) against visible tiling from above
	col = mix(col, col * c_dry, smoothstep(0.3, 0.85, m.b) * 0.85);
	float lum_avg = max(dot(textureLod(t_mid, vec2(0.5), 14.0).rgb, vec3(0.333)), 0.03);
	float macro = dot(texture(t_mid, p / 310.0 + vec2(0.13, 0.57)).rgb, vec3(0.333)) / lum_avg;
	col *= mix(1.0, macro, 0.5) * (0.8 + 0.4 * m.a);
	// forests: darker, greener ground (and from afar the woods themselves)
	if (canopy_on) {
		// 0.2.38: the woods are a canopy photo on the ground (the drawn trees stand on it near the camera)
		vec3 can0 = texture(t_canopy, p / 150.0).rgb;
		vec3 can1 = texture(t_canopy, p / 610.0 + vec2(0.41, 0.17)).rgb;
		if (canopy_mono) {
			can0 = vec3(dot(can0, vec3(0.3, 0.5, 0.2)) * 1.6);
			can1 = vec3(dot(can1, vec3(0.3, 0.5, 0.2)) * 1.6);
		}
		vec3 can = mix(can0 * c_canopy, can1 * c_canopy, 0.35);
		// near the camera the drawn trees take over and the woods' floor shows (darker ground) instead
		float far = smoothstep(500.0, 1800.0, length(VERTEX));
		vec3 floor_col = col * c_forest * 2.2;
		col = mix(col, mix(floor_col, can, far), smoothstep(0.05, 0.6, m.r));
	} else {
		col = mix(col, col * c_forest * 2.2, m.r * forest_dark);
	}
	float beach = 1.0 - smoothstep(2.0, 14.0, wpos.y - water_h);
	col = mix(col, two_scale(t_beach, p) * c_beach, beach);
	float wr = smoothstep(0.22, 0.42, slope + (m.g - 0.5) * 0.08);
	col = mix(col, rock, wr);
	float th = smoothstep(top_h - 90.0, top_h + 60.0, wpos.y + (m.g - 0.5) * 160.0) * top_amount;
	col = mix(col, top, th * (1.0 - smoothstep(0.45, 0.7, slope)));
	ALBEDO = col;
	ROUGHNESS = 0.93;
	float dist = length(VERTEX);
	if (detail_normals && dist < 900.0) {
		vec3 nl = texture(n_low, p / tile).rgb;
		vec3 nr = texture(n_rock, p * 0.8 / tile).rgb;
		NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), mix(nl, nr, wr), 1.0 - smoothstep(500.0, 900.0, dist));
	}
	EMISSION = lava_glow * (1.0 - smoothstep(0.0, 18.0, wpos.y - water_h));
#ifdef CHEAP_LIGHT
	vec3 cn = normalize(wnrm);
	float ndl = max(dot(cn, cheap_sun_dir), 0.0);
	float fr = pow(1.0 - max(dot(cn, normalize(CAMERA_POSITION_WORLD - wpos)), 0.0), 5.0);
	ALBEDO = col * (cheap_amb + cheap_sun * ndl) + cheap_sky * (0.3 + 0.7 * fr) + EMISSION;
#endif
}
