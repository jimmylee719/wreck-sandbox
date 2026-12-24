shader_type spatial;
// Lamp and traffic-light lenses: dull when off, glowing in their own colour when lit.
instance uniform float lit = 0.0;
global uniform float night;
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c * mix(0.28, 0.9, lit);
	EMISSION = c * lit * mix(1.4, 3.2, night);
	ROUGHNESS = 0.4;
}
