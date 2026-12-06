shader_type canvas_item;
// 0.2.36: atmospheric entry seen from the cockpit: plasma glow pouring round the nose, streaks racing outward,
// the middle of the view stays clearer. strength 0..1; at 1 the screen is nearly white-orange.
uniform float strength = 0.0;
uniform vec4 hot : source_color = vec4(1.0, 0.55, 0.18, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.92, 0.75, 1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV - 0.5;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float r = length(uv);
	float a = atan(uv.y, uv.x);
	float t = TIME;
	float streak = vnoise(vec2(a * 9.0, r * 3.0 - t * 6.0)) * vnoise(vec2(a * 23.0 + 1.7, r * 6.0 - t * 9.0));
	float edge = smoothstep(0.15, 0.75, r);
	float flick = 0.85 + 0.15 * sin(t * 37.0) * sin(t * 23.0);
	float glow = (edge * 0.8 + streak * 1.4 * edge) * strength * flick;
	vec3 col = mix(hot.rgb, core.rgb, clamp(streak * strength, 0.0, 1.0));
	float whiteout = smoothstep(0.85, 1.0, strength);
	COLOR = vec4(mix(col, core.rgb, whiteout), clamp(glow + whiteout * 0.9 + strength * 0.12, 0.0, 1.0));
}
