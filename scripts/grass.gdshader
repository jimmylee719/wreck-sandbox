shader_type spatial;
// Lawn with soft two-tone patches; cut off along the coastline.
render_mode cull_disabled;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D coast_tex : filter_linear, repeat_enable;
uniform vec3 col_a : source_color = vec3(0.27, 0.54, 0.24);
uniform vec3 col_b : source_color = vec3(0.34, 0.61, 0.28);
varying vec3 lpos;
void vertex() { lpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float noise(vec2 p) { return texture(noise_tex, p / 64.0).r; }
void fragment() {
	float r = texture(coast_tex, vec2(atan(lpos.z, lpos.x) / TAU, 0.5)).r;
	float n = noise(lpos.xz * 0.35);
	if (length(lpos.xz) > r - 0.6 + (n - 0.5) * 1.6) { discard; }
	ALBEDO = mix(col_a, col_b, smoothstep(0.35, 0.65, n * 0.6 + noise(lpos.xz * 0.09) * 0.4));
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
