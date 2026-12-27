shader_type spatial;
// Farm and zoo animals, many of a kind in one go. UV.x: what it is (0 body, 1 leg, 2 head and neck, 3 tail, 4 wing or ear),
// UV.y: phase or side, UV2: the joint (height, z). INSTANCE_CUSTOM: x stride, y how fast 0..1, z head down 0..1, w lying down 0..1.
uniform float hip = 1.0;       // how long the legs are
uniform float graze = 1.2;     // how far the head goes down
varying vec3 col;
void vertex() {
	float a = 0.0;
	if (UV.x == 1.0) { a = sin(INSTANCE_CUSTOM.x + UV.y) * 0.62 * INSTANCE_CUSTOM.y; }
	else if (UV.x == 2.0) { a = INSTANCE_CUSTOM.z * graze + sin(INSTANCE_CUSTOM.x) * 0.07 * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.z * 0.05 * sin(TIME * 5.0 + INSTANCE_CUSTOM.x); }
	if (UV.x == 3.0 || UV.x == 4.0) {
		float s = UV.x == 3.0 ? sin(TIME * 2.6 + INSTANCE_CUSTOM.x) * 0.35 : UV.y * (0.10 + 0.10 * sin(TIME * 1.7 + INSTANCE_CUSTOM.x) + INSTANCE_CUSTOM.y * 0.5 * abs(sin(TIME * 14.0)));
		float cs = cos(s); float sn = sin(s);
		vec2 q = vec2(VERTEX.x, VERTEX.y - UV2.x);
		VERTEX.xy = vec2(q.x * cs - q.y * sn, q.x * sn + q.y * cs + UV2.x);
		NORMAL.xy = vec2(NORMAL.x * cs - NORMAL.y * sn, NORMAL.x * sn + NORMAL.y * cs);
	} else if (a != 0.0) {
		float cs = cos(a); float sn = sin(a);
		vec2 q = VERTEX.yz - UV2;
		VERTEX.yz = vec2(q.x * cs + q.y * sn, q.y * cs - q.x * sn) + UV2;
		NORMAL.yz = vec2(NORMAL.y * cs + NORMAL.z * sn, NORMAL.z * cs - NORMAL.y * sn);
	}
	if (UV.x == 1.0) { VERTEX.y *= 1.0 - 0.8 * INSTANCE_CUSTOM.w; }
	else { VERTEX.y += (abs(sin(INSTANCE_CUSTOM.x)) * 0.05 * INSTANCE_CUSTOM.y - 0.8 * INSTANCE_CUSTOM.w) * hip; }
	col = pow(COLOR.rgb, vec3(2.2));
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.8; SPECULAR = 0.2; }
