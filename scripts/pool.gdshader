shader_type spatial;
render_mode cull_disabled;
// Muddy water standing in a hole.
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	vec2 g = 0.10 * vec2(cos(p.x * 1.9 + TIME * 2.3 + sin(p.y * 1.1)), cos(p.y * 2.3 - TIME * 2.7 + sin(p.x * 1.4)))
		+ 0.06 * vec2(cos(p.x * 4.7 - TIME * 4.1 + p.y), cos(p.y * 5.3 + TIME * 3.6 - p.x));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x, 1.0, -g.y)), 0.0)).xyz);
	ALBEDO = vec3(0.09, 0.22, 0.26) + 0.10 * smoothstep(0.10, 0.17, g.x + g.y);
	ALPHA = 0.86;
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
}
