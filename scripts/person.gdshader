shader_type spatial;
// One mesh for everybody. UV.x: which limb (+-1 legs, +-2 arms, 0 body), UV.y: height of its joint,
// UV2.x: which colour, UV2.y: 1 below the knee or the elbow. Everything bends here, the way weight makes it bend.
instance uniform vec3 shirt : source_color = vec3(0.8, 0.2, 0.2);
instance uniform vec3 trousers : source_color = vec3(0.2, 0.25, 0.4);
instance uniform vec3 skin : source_color = vec3(0.85, 0.65, 0.5);
instance uniform vec3 hair : source_color = vec3(0.15, 0.1, 0.08);
instance uniform vec4 pose = vec4(0.0);      // stride phase, swing, arms up 0..1, sitting 0..1 (on the ground), ..2 (on a chair)
varying vec3 col;
void bend(inout vec3 v, inout vec3 n, vec2 at, float a) {      // about the x axis; forwards is positive
	float c = cos(a); float s = sin(a);
	vec2 q = v.yz - at;
	v.yz = at + vec2(q.x * c - q.y * s, q.x * s + q.y * c);
	n.yz = vec2(n.y * c - n.z * s, n.y * s + n.z * c);
}
void vertex() {
	float limb = UV.x;
	float side = sign(limb);
	float swing = pose.y;
	float sit = min(pose.w, 1.0);
	float run = clamp(swing * 2.0 - 1.1, 0.0, 1.0);
	float still = clamp(1.0 - swing * 3.0, 0.0, 1.0) * (1.0 - sit);
	float own = dot(shirt + hair, vec3(31.0, 57.0, 83.0));      // everybody fidgets in their own time
	float ph = pose.x + (side < 0.0 ? 3.14159 : 0.0);
	if (abs(limb) > 1.5) {
		float up = pose.z;
		float back = -sin(ph) * swing * 0.85;
		float elbow = 0.16 + 0.35 * swing + 0.9 * run + max(-sin(ph), 0.0) * 0.35 * swing;
		elbow = mix(elbow, 0.55 + 0.3 * sin(pose.x * 0.9 + side * 1.4), clamp(up * 2.0, 0.0, 1.0));
		if (UV2.y > 0.5) { bend(VERTEX, NORMAL, vec2(1.04, 0.0), elbow); }
		bend(VERTEX, NORMAL, vec2(UV.y, 0.0), mix(back + 0.03 * sin(TIME * 1.1 + own) * still, 2.5 + 0.35 * sin(pose.x * 1.3 + side), up));
		VERTEX.x += side * (UV.y - VERTEX.y) * (0.06 + 0.05 * run);
	} else if (abs(limb) > 0.5) {
		float a = sin(ph) * swing * (0.92 + 0.12 * run) + 0.12 * run;
		float lift = max(cos(ph), 0.0);
		float knee = (0.10 + 1.25 * lift * lift + 0.55 * run * lift) * swing;
		a = mix(a + 0.30 * lift * swing, 1.45, sit);
		knee = mix(knee, 0.12 + 1.35 * clamp(pose.w - 1.0, 0.0, 1.0), sit);
		if (UV2.y > 0.5) { bend(VERTEX, NORMAL, vec2(0.42, 0.0), -knee); }
		bend(VERTEX, NORMAL, vec2(UV.y, 0.0), a);
	}
	float above = clamp((VERTEX.y - 0.55) * 1.4, 0.0, 1.0);
	if (abs(limb) < 0.5 || abs(limb) > 1.5) {
		float twist = sin(pose.x) * swing * (VERTEX.y > 1.38 && limb == 0.0 ? 0.02 : 0.16);      // the shoulders go against the hips, the head looks ahead
		VERTEX.xz = vec2(VERTEX.x * cos(twist) + VERTEX.z * sin(twist), VERTEX.z * cos(twist) - VERTEX.x * sin(twist));
		if (limb == 0.0 && VERTEX.y < 1.4) { VERTEX.z *= 1.0 + 0.035 * sin(TIME * 1.9 + own); }
		VERTEX.z -= (VERTEX.y - 0.78) * (0.05 * swing + 0.16 * run);
	}
	VERTEX.x -= cos(pose.x) * 0.030 * swing * above;      // the weight goes over the foot that stands
	VERTEX.x += sin(TIME * 0.45 + own) * 0.022 * still * above;
	VERTEX.y += (abs(cos(pose.x)) - 0.6) * 0.055 * swing * (1.0 - sit) - 0.02 * swing;
	int id = int(UV2.x + 0.5);
	col = id == 0 ? skin : (id == 1 ? shirt : (id == 2 ? trousers : (id == 3 ? hair : vec3(0.02))));
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.9; SPECULAR = 0.15; }
