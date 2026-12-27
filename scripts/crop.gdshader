shader_type spatial;
// Plants in a field: they come up, turn from green to ripe and sway in the wind.
render_mode cull_disabled;
uniform float grow = 1.0;
uniform vec3 young : source_color = vec3(0.36, 0.66, 0.26);
uniform vec3 ripe : source_color = vec3(0.93, 0.76, 0.28);
varying float up;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	up = VERTEX.y;
	VERTEX *= mix(vec3(0.5, 0.12, 0.5), vec3(1.0), grow);
	VERTEX.x += sin(TIME * 1.6 + at.x * 0.22 + at.z * 0.13) * 0.10 * VERTEX.y;
}
void fragment() {
	ALBEDO = mix(young, ripe, smoothstep(0.55, 1.0, grow)) * (0.62 + 0.42 * clamp(up, 0.0, 1.0)) * pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.9; SPECULAR = 0.1;
}
