shader_type spatial;
render_mode specular_disabled, cull_disabled;
// The river: calm green-blue on the plain, white where it falls down the mountain. UV and UV2 see Land.river_mesh.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float at = 0.0;          // seconds, 0..256
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fall = clamp(UV2.x * 3.0, 0.0, 1.0);
	float speed = mix(0.03125, 0.125, step(0.12, fall));      // whole turns of the noise in 256 s
	vec2 p = vec2(UV.x * 0.22, UV.y / 48.0 - at * speed);
	float n = texture(noise_tex, p).r * 0.6 + texture(noise_tex, p * vec2(3.0, 2.0) + 0.3).r * 0.4;
	vec3 c = mix(vec3(0.16, 0.50, 0.50), vec3(0.05, 0.34, 0.44), 1.0 - smoothstep(0.35, 1.0, abs(UV.x)));
	c *= 0.92 + 0.2 * n;
	float streak = smoothstep(0.60, 0.66, n) * 0.25;
	float white = smoothstep(0.62 - fall * 0.32, 0.70 - fall * 0.25, n) * smoothstep(0.05, 0.3, fall);
	ALBEDO = mix(c, vec3(0.9), max(streak, white));
	ROUGHNESS = 0.2 + 0.6 * white;
	SPECULAR = 0.45;
}
