shader_type spatial;
// Many of the same animal. UV.x: which leg (0 none, sign = side), UV.y: its phase. INSTANCE_CUSTOM: x stride, y speed 0..1, z glow.
varying vec3 col;
varying float glow;
uniform float leg = 0.9;      // how far the legs swing
void vertex() {
	if (UV.x != 0.0) {
		float u = fract((INSTANCE_CUSTOM.x + UV.y + 1.5708) / 6.28319);      // half the time the foot stands and the body goes on over it
		float a = (u < 0.5 ? 4.0 * u - 1.0 : cos(6.28319 * (u - 0.5))) * leg * INSTANCE_CUSTOM.y;
		VERTEX.z += a * (0.12 + abs(UV.x) * 0.25) * clamp(1.0 - VERTEX.y * 2.2, 0.0, 1.0);
		VERTEX.y += (u < 0.5 ? 0.0 : sin(6.28319 * (u - 0.5))) * 0.14 * INSTANCE_CUSTOM.y * clamp(1.0 - VERTEX.y * 3.0, 0.0, 1.0);
	} else {
		VERTEX.y += abs(sin(INSTANCE_CUSTOM.x)) * 0.05 * INSTANCE_CUSTOM.y;
	}
	float beat = INSTANCE_CUSTOM.y;
	VERTEX.x += sin(INSTANCE_CUSTOM.x * 0.5 + VERTEX.z * 5.0) * 0.045 * beat;      // the back winds, the head nods
	VERTEX.y += VERTEX.z * sin(INSTANCE_CUSTOM.x) * 0.10 * beat;
	VERTEX.xz *= 1.0 - 0.05 * cos(INSTANCE_CUSTOM.x * 2.0) * beat;
	glow = COLOR.a < 0.5 ? 1.0 : 0.0;
	col = pow(COLOR.rgb, vec3(2.2));
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.55; SPECULAR = 0.3; EMISSION = col * glow * 1.6; }
