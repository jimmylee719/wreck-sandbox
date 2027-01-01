shader_type spatial;
// The skin of giants: vertex colours like lowpoly.gdshader, but what has alpha 0 shines in its own colour and breathes a little.
render_mode cull_disabled;
void fragment() {
	vec3 c = COLOR.rgb;
	vec3 a = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	float glow = 1.0 - COLOR.a;
	ALBEDO = a * (1.0 - 0.7 * glow);
	EMISSION = a * glow * (1.25 + 0.25 * sin(TIME * 2.6));
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
