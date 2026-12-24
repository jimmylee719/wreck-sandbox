shader_type spatial;
// Distant buildings: one box each, windows drawn by the shader.
varying vec3 wpos;
varying vec3 wn;
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec3 c = lin(COLOR.rgb);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	if (abs(wn.y) < 0.5) {
		float u = abs(wn.x) > 0.5 ? wpos.z : wpos.x;
		vec2 g = vec2(fract(u / 2.4), fract(wpos.y / 3.0));
		float w = fwidth(u) / 2.4;
		float win = smoothstep(0.22 - w, 0.22 + w, g.x) * (1.0 - smoothstep(0.78 - w, 0.78 + w, g.x)) * step(0.3, g.y) * step(g.y, 0.78);
		c = mix(c, lin(vec3(0.28, 0.42, 0.55)), win * (1.0 - smoothstep(0.4, 1.2, w)));
		c = mix(c, c * 0.8, step(0.92, g.y));
		ROUGHNESS = mix(0.85, 0.2, win);
	}
	ALBEDO = c;
}
