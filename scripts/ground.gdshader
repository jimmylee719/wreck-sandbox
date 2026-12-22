shader_type spatial;
// Blue-grey asphalt with a faint 2 m grid, like the channel's Day 2 look.
uniform vec3 base_col : source_color = vec3(0.24, 0.29, 0.38);
uniform vec3 line_col : source_color = vec3(0.33, 0.39, 0.5);
uniform float line_amount = 0.6;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = abs(fract(wpos.xz / 2.0 + 0.5) - 0.5) * 2.0;
	float w = fwidth(wpos.x) * 0.5 + 0.02;
	float line = 1.0 - smoothstep(0.0, w, min(g.x, g.y) - 0.0);
	line *= 1.0 - smoothstep(0.15, 0.6, fwidth(wpos.x) + fwidth(wpos.z));   // no moire far away
	vec3 c = mix(base_col, line_col, line * line_amount);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.08;
}
