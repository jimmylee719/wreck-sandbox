shader_type spatial;
// A soap bubble: almost nothing in the middle, rainbow at the rim.
render_mode cull_back, depth_draw_never, shadows_disabled;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float band = rim * 5.0 + UV.y * 2.0 + TIME * 0.25;
	vec3 c = 0.6 + 0.4 * cos(6.2832 * (band + vec3(0.0, 0.33, 0.67)));
	ALBEDO = mix(vec3(0.85, 0.95, 1.0), c, 0.7);
	EMISSION = c * rim * 0.35;
	ALPHA = 0.10 + 0.62 * rim;
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
}
