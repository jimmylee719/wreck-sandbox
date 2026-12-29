shader_type spatial;
// One mesh for everybody. UV.x: which limb (+-1 legs, +-2 arms, 0 body), UV.y: height of its joint,
// UV2.x: which colour, UV2.y: 1 below the knee or the elbow, 2 below the ankle.
// The foot on the ground stays where it was put down: hip, knee and ankle follow from where it is (People.gait has the same numbers).
instance uniform vec3 shirt : source_color = vec3(0.8, 0.2, 0.2);
instance uniform vec3 trousers : source_color = vec3(0.2, 0.25, 0.4);
instance uniform vec3 skin : source_color = vec3(0.85, 0.65, 0.5);
instance uniform vec3 hair : source_color = vec3(0.15, 0.1, 0.08);
instance uniform vec4 pose = vec4(0.0);      // stride phase, swing + 4 * how much on the spot (0..50), arms up 0..1, sitting 0..1 (on the ground), ..2 (on a chair); below 0: limp, thrown about: legs, spread, arms
varying vec3 col;
void bend(inout vec3 v, inout vec3 n, vec2 at, float a) {      // about the x axis; forwards is positive
	float c = cos(a); float s = sin(a);
	vec2 q = v.yz - at;
	v.yz = at + vec2(q.x * c - q.y * s, q.x * s + q.y * c);
	n.yz = vec2(n.y * c - n.z * s, n.y * s + n.z * c);
}
const float THIGH = 0.36;
const float SHIN = 0.32;
const float HIP = 0.78;
// where the ankle is at this point of the stride: how far ahead, how high, how much the heel is up (below 0: the toes)
vec3 foot(float ph, float swing, float run, float on) {
	float u = fract((ph - 1.5708) / 6.28319);
	float d = mix(0.62, 0.38, run) - 0.8 * max(swing - 0.95, 0.0);
	float s = 0.60 * swing * (1.0 - 0.35 * run) * on;
	float strike = -0.32 * (1.0 - run) * min(swing * 2.0, 1.0) * on;
	float push = 0.80 * min(swing * 2.0, 1.0) * on;
	float z; float y = 0.0; float up;
	if (u < d) {                 // it stands, the body goes over it
		float k = u / d;
		z = s * (1.0 - 2.0 * k);
		up = strike * (1.0 - smoothstep(0.0, 0.2, k)) + 0.22 * run * smoothstep(0.0, 0.3, k) * (1.0 - smoothstep(0.5, 1.0, k)) + push * smoothstep(0.5, 1.0, k);
	} else {                     // it swings ahead, the heel comes up behind first
		float w = (u - d) / (1.0 - d);
		z = -s * cos(3.14159 * w);
		y = sin(3.14159 * pow(w, 0.75)) * swing * mix(0.14, 0.36, run);
		up = mix(push + 0.5 * run * sin(3.14159 * w), strike, smoothstep(0.1, 0.9, w));
	}
	float c = cos(up); float n = sin(up);
	if (up > 0.0) { z += 0.19 - 0.19 * c + 0.10 * n; y += 0.10 * c + 0.19 * n; }      // over the toes
	else { z += 0.11 * c + 0.10 * n - 0.11; y += 0.10 * c - 0.11 * n; }                 // on the heel
	return vec3(z, y, up);
}
float reach(vec3 f) {            // how far the hips must come down for this leg
	float l = 0.672;
	return max(HIP - f.y - sqrt(max(l * l - f.x * f.x, 0.04)), 0.0);
}
void vertex() {
	float limb = UV.x;
	float side = sign(limb);
	float limp = step(pose.w, -0.5);
	float spot = floor(pose.y * 0.25) * 0.02;
	float swing = mix(mod(pose.y, 4.0), 0.0, limp);
	float sit = clamp(pose.w, 0.0, 1.0);
	float run = clamp(swing * 2.0 - 1.1, 0.0, 1.0);
	float still = clamp(1.0 - swing * 3.0, 0.0, 1.0) * (1.0 - sit) * (1.0 - limp);
	float own = dot(shirt + hair, vec3(31.0, 57.0, 83.0));      // everybody fidgets in their own time
	float ph = pose.x + (side < 0.0 ? 3.14159 : 0.0);
	vec3 one = foot(pose.x, swing, run, 1.0 - spot);
	vec3 two = foot(pose.x + 3.14159, swing, run, 1.0 - spot);
	float down = max(reach(one), reach(two)) * (1.0 - sit) * (1.0 - limp);
	if (abs(limb) > 1.5) {
		float up = pose.z;
		float back = -sin(ph) * swing * 0.85;
		float elbow = 0.16 + 0.35 * swing + 0.9 * run + max(-sin(ph), 0.0) * 0.35 * swing;
		elbow = mix(elbow, 0.55 + 0.3 * sin(pose.x * 0.9 + side * 1.4), clamp(up * 2.0, 0.0, 1.0));
		float shoulder = mix(back + 0.03 * sin(TIME * 1.1 + own) * still, 2.5 + 0.35 * sin(pose.x * 1.3 + side), up);
		if (limp > 0.5) { shoulder = pose.z + side * 0.25; elbow = 0.35 + 0.25 * abs(pose.y) + 0.15 * side; }
		if (UV2.y > 0.5) { bend(VERTEX, NORMAL, vec2(1.04, 0.0), elbow); }
		bend(VERTEX, NORMAL, vec2(UV.y, 0.0), shoulder);
		VERTEX.x += side * (UV.y - VERTEX.y) * (0.06 + 0.05 * run) + limp * side * abs(UV.y - VERTEX.y) * (0.25 + pose.y);
	} else if (abs(limb) > 0.5) {
		vec3 f = side < 0.0 ? two : one;
		vec2 to = vec2(f.x, HIP - down - f.y);      // ahead, down
		float r = clamp(length(to), 0.14, 0.6785);
		float a = atan(to.x, to.y) + acos(clamp((THIGH * THIGH + r * r - SHIN * SHIN) / (2.0 * THIGH * r), -1.0, 1.0));
		float knee = 3.14159 - acos(clamp((THIGH * THIGH + SHIN * SHIN - r * r) / (2.0 * THIGH * SHIN), -1.0, 1.0));
		float heel = f.z * (1.0 - sit);
		a = mix(a, 1.45, sit);
		knee = mix(knee, 0.12 + 1.35 * clamp(pose.w - 1.0, 0.0, 1.0), sit);
		float ankle = knee - a - heel;
		if (limp > 0.5) { a = pose.x + side * 0.22; knee = 0.45 + 0.5 * max(a, 0.0) + side * 0.15; ankle = -0.5; }
		if (UV2.y > 1.5) { bend(VERTEX, NORMAL, vec2(0.10, 0.0), ankle); }
		if (UV2.y > 0.5) { bend(VERTEX, NORMAL, vec2(0.42, 0.0), -knee); }
		bend(VERTEX, NORMAL, vec2(UV.y, 0.0), a);
		VERTEX.x += limp * side * (UV.y - VERTEX.y) * (0.12 + pose.y);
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
	VERTEX.y -= down;
	int id = int(UV2.x + 0.5);
	col = id == 0 ? skin : (id == 1 ? shirt : (id == 2 ? trousers : (id == 3 ? hair : vec3(0.02))));
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.9; SPECULAR = 0.15; }
