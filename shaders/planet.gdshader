// Planet surface from the equirect maps made by blender/scripts/make_planets.py
// albedo_tex: colour; data_tex: R height, G roughness, B emission (city lights / lava).
// Seam-free lookup from the object-space direction (same mapping as lib_tex.equirect_dirs).
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D data_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(1.0, 0.0, 0.0);   // world space, toward the star
uniform float spin = 0.0;
uniform float hue_shift = 0.0;
uniform float bump = 2.5;
uniform float lava = 0.0;                       // 1 = emission glows on the day side too
uniform vec3 night_color : source_color = vec3(1.0, 0.72, 0.38);
uniform float night_strength = 2.2;
uniform float tex_px = 2048.0;

varying vec3 odir;

void vertex() {
	odir = normalize(VERTEX);
}

vec2 dir_uv(vec3 d) {
	float lon = atan(d.z, d.x) + spin;
	float lat = asin(clamp(d.y, -1.0, 1.0));
	return vec2(lon / (2.0 * PI) + 0.5, 0.5 - lat / PI);
}

vec3 hue(vec3 c, float h) {
	const vec3 k = vec3(0.57735);
	float ca = cos(h * 6.2831), sa = sin(h * 6.2831);
	return c * ca + cross(k, c) * sa + k * dot(k, c) * (1.0 - ca);
}

void fragment() {
	vec3 d = normalize(odir);
	vec2 uv = dir_uv(d);
	vec2 uv2 = vec2(fract(uv.x + 0.5) - 0.5, uv.y);
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	vec2 dx2 = dFdx(uv2), dy2 = dFdy(uv2);
	if (abs(dx2.x) < abs(dx.x)) { dx.x = dx2.x; }
	if (abs(dy2.x) < abs(dy.x)) { dy.x = dy2.x; }
	vec3 alb = textureGrad(albedo_tex, uv, dx, dy).rgb;
	vec4 dat = textureGrad(data_tex, uv, dx, dy);
	// bump from the height channel (finite differences in texel steps)
	float e = 1.5 / tex_px;
	float hx = textureGrad(data_tex, uv + vec2(e, 0.0), dx, dy).r - textureGrad(data_tex, uv - vec2(e, 0.0), dx, dy).r;
	float hy = textureGrad(data_tex, uv + vec2(0.0, e), dx, dy).r - textureGrad(data_tex, uv - vec2(0.0, e), dx, dy).r;
	vec3 east = normalize(cross(vec3(0.0, 1.0, 0.0), d) + vec3(1e-5, 0.0, 0.0));
	vec3 north = cross(d, east);
	// the east/north frame degenerates at the poles (cross(up, d) -> 0): fade the bump out there, or the normals
	// there jump from pixel to pixel and the pole sparkles as the planet turns
	float pole_fade = 1.0 - smoothstep(0.93, 0.995, abs(d.y));
	vec3 n_obj = normalize(d - bump * pole_fade * (hx * east - hy * north));
	vec3 n_world = normalize((MODEL_MATRIX * vec4(n_obj, 0.0)).xyz);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	ALBEDO = hue(alb, hue_shift);
	ROUGHNESS = clamp(dat.g, 0.08, 1.0);
	SPECULAR = mix(0.6, 0.2, dat.g);
	float day = dot(normalize((MODEL_MATRIX * vec4(d, 0.0)).xyz), normalize(sun_dir));
	float night = smoothstep(0.08, -0.25, day);
	EMISSION = dat.b * night_color * night_strength * max(night, lava);
}
