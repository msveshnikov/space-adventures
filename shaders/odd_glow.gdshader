shader_type spatial;
// Glowing rim for the strange things in deep space (creatures, crystal halo, beacon rings): bright at the edges,
// almost clear face-on, pulsing. Additive and unshaded, so it reads as light even far from the star.
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec4 color : source_color = vec4(0.65, 0.35, 1.0, 1.0);
uniform float power = 2.2;
uniform float base = 0.12;
uniform float pulse_speed = 1.4;
uniform float pulse_amount = 0.3;
uniform float phase = 0.0;
uniform float fade = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), power);
	float p = 1.0 - pulse_amount + pulse_amount * sin(TIME * pulse_speed + phase);
	ALBEDO = color.rgb * (rim + base) * p * 2.0 * fade;
}
