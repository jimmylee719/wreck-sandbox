shader_type spatial;
// Fish, sharks, rays, dolphins: the whole body bends as they swim, more towards the tail. UV.x: 1 for fins that flap up and down.
// INSTANCE_CUSTOM: x phase, y how hard it beats, z 1: bends up and down like a dolphin.
uniform float len = 2.0;
varying vec3 col;
void vertex() {
	float t = TIME * (3.0 + 5.0 * INSTANCE_CUSTOM.y) + INSTANCE_CUSTOM.x;
	if (UV.x == 1.0) {
		VERTEX.y += sin(TIME * 2.2 + INSTANCE_CUSTOM.x) * abs(VERTEX.x) * 0.42;
	} else {
		float k = VERTEX.z / len + 0.5;
		float s = sin(t - VERTEX.z * 3.6 / len) * 0.11 * len * k * k * (0.4 + INSTANCE_CUSTOM.y);
		if (INSTANCE_CUSTOM.z > 0.5) { VERTEX.y += s; } else { VERTEX.x += s; }
	}
	col = pow(COLOR.rgb, vec3(2.2));
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.45; SPECULAR = 0.4; }
