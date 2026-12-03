shader_type spatial;
// The surface inside the Gate: a slow spiral of light that brightens towards the rim and when the Gate wakes.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 color : source_color = vec4(0.45, 0.8, 1.0, 1.0);
uniform vec4 color2 : source_color = vec4(0.75, 0.4, 1.0, 1.0);
uniform float wake = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x);
	float spiral = 0.5 + 0.5 * sin(a * 5.0 - log(r + 0.02) * 6.0 + TIME * (0.8 + wake * 3.0));
	float rings = 0.5 + 0.5 * sin(r * 30.0 - TIME * 2.0);
	float edge = smoothstep(0.55, 1.0, r);
	vec3 c = mix(color2.rgb, color.rgb, spiral);
	float k = (0.12 + 0.35 * spiral * rings * (1.0 - r) + edge * 0.5) * (0.35 + wake * 1.4);
	ALBEDO = c * k;
}
