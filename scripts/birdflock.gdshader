shader_type spatial;
// Birds: one mesh for all of them, the wings beat in the shader. COLOR of the instance is the bird's; CUSTOM.x its phase, .y how hard it flaps.
render_mode cull_disabled;
varying vec3 col;
void vertex() {
	float side = VERTEX.x;
	float a = (sin(TIME * (9.0 + INSTANCE_CUSTOM.z * 4.0) + INSTANCE_CUSTOM.x) * 0.75 * INSTANCE_CUSTOM.y + 0.16) * sign(side);
	float l = max(abs(side) - 0.08, 0.0) * sign(side);
	VERTEX.x = clamp(side, -0.08, 0.08) + l * cos(a);
	VERTEX.y += l * sin(a);
	col = pow(COLOR.rgb, vec3(2.2));
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.9; }
