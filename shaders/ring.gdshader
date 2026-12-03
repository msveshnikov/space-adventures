// Planet rings on a flat plane mesh (size = 2 * outer radius). ring_N.png = radial strip (u = radius).
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, unshaded;

uniform sampler2D ring_tex : source_color, filter_linear_mipmap, repeat_disable;   // mipmaps: no shimmer far away
uniform float inner = 0.56;          // inner radius / outer radius
uniform vec3 sun_dir = vec3(1.0, 0.0, 0.0);
uniform vec3 planet_center;          // world
uniform float planet_radius = 1.0;   // world units (scaled)
uniform float bright = 1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	if (r > 1.0 || r < inner) { discard; }
	float u = (r - inner) / (1.0 - inner);
	vec4 c = texture(ring_tex, vec2(u, 0.5));
	// planet shadow: is the segment from this point toward the sun blocked by the planet sphere?
	vec3 L = normalize(sun_dir);
	vec3 oc = wpos - planet_center;
	float b = dot(oc, L);
	float cc = dot(oc, oc) - planet_radius * planet_radius;
	float shadow = (b < 0.0 && b * b - cc > 0.0) ? 0.15 : 1.0;
	ALBEDO = c.rgb * bright * shadow;
	ALPHA = c.a * 0.9;
}
