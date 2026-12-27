shader_type spatial;
// Cars, scooters, bicycles: like lowpoly.gdshader, with lamps that work. The colour of a box says which lamp it is.
render_mode cull_disabled;
global uniform float night;
instance uniform vec2 lamps = vec2(0.0);      // x: 1 braking; y: -1 / 1 turning left / right, 2 both blink
varying float side;
void vertex() { side = VERTEX.x; }
bool is(vec3 c, vec3 want) { return distance(c, want) < 0.035; }
void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	float dark = smoothstep(0.2, 0.5, night);
	float glow = (1.0 - COLOR.a) * dark;
	ALBEDO *= 1.0 - 0.9 * smoothstep(0.0, 0.5, glow);
	EMISSION = vec3(1.0, 0.72, 0.38) * glow * 1.3;
	if (is(c, vec3(0.78, 0.08, 0.06))) {
		EMISSION = vec3(1.0, 0.05, 0.03) * max(0.55 * dark, lamps.x * 2.2);
	} else if (is(c, vec3(0.98, 0.60, 0.12)) && (lamps.y > 1.5 || lamps.y * side > 0.1)) {
		EMISSION = vec3(1.0, 0.42, 0.03) * 2.6 * step(fract(TIME * 1.5), 0.5);
	}
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
}
