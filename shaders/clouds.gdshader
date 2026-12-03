// Cloud layer: a slightly bigger sphere, alpha from clouds_N.png (equirect), slow independent spin.
shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, diffuse_lambert, specular_disabled;

uniform sampler2D clouds_tex : filter_linear_mipmap, repeat_enable;
uniform float spin = 0.0;
uniform float opacity = 0.9;
uniform vec3 tint : source_color = vec3(1.0);

varying vec3 odir;

void vertex() {
	odir = normalize(VERTEX);
	// Pull the shell toward the camera in depth only (view-space scale keeps the screen position): it sits just
	// above the surface, and a 24-bit depth buffer (GL Compatibility: phones, web) at tens of km can't tell them apart,
	// so the layer flickered in and out of the surface frame to frame.
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz *= 0.975;
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	vec3 d = normalize(odir);
	float lon = atan(d.z, d.x) + spin;
	float lat = asin(clamp(d.y, -1.0, 1.0));
	vec2 uv = vec2(lon / (2.0 * PI) + 0.5, 0.5 - lat / PI);
	vec2 uv2 = vec2(fract(uv.x + 0.5) - 0.5, uv.y);
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	vec2 dx2 = dFdx(uv2), dy2 = dFdy(uv2);
	if (abs(dx2.x) < abs(dx.x)) { dx.x = dx2.x; }
	if (abs(dy2.x) < abs(dy.x)) { dy.x = dy2.x; }
	float c = textureGrad(clouds_tex, uv, dx, dy).r;
	ALBEDO = tint;
	ALPHA = clamp(c * opacity, 0.0, 1.0);
	ROUGHNESS = 1.0;
}
