shader_type spatial;
// 0.2.36: the sea / lava / frozen lake plane of a planet surface. kind 0 = water, 1 = lava, 2 = ice.
render_mode cull_disabled;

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
}
