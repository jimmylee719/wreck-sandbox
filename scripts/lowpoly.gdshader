shader_type spatial;
// Every box-built mesh: plain vertex colours, both sides drawn.
// Colour alpha below 1 marks a window with a light on behind it: it glows warm at night.
// Alpha 0.97 marks the inside of a room: lamplight falls on it at night while there is electricity.
render_mode cull_disabled;
global uniform float night;
uniform float indoor = 0.0;     // 1: underground, lit all day
uniform float power = 1.0;      // 0: a building without electricity
void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	float glow = (1.0 - COLOR.a) * max(smoothstep(0.2, 0.5, night), indoor) * power;
	ALBEDO *= 1.0 - 0.9 * smoothstep(0.0, 0.5, glow);     // the blue pane would tint the lamplight pink
	EMISSION = vec3(1.0, 0.56, 0.17) * glow * 1.05;
	if (COLOR.a > 0.95 && COLOR.a < 0.99) {
		EMISSION = ALBEDO * vec3(1.0, 0.72, 0.42) * 0.7 * smoothstep(0.2, 0.5, night) * power;
	}
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
