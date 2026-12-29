shader_type spatial;
// Farm and zoo animals, many of a kind in one go. UV.x: what it is (0 body, 1 leg, 2 head and neck, 3 tail, 4 wing or ear),
// UV.y: phase or side, UV2: the joint (height, z). INSTANCE_CUSTOM: x stride, y how fast 0..1, z head down 0..1, w lying down 0..1.
uniform float hip = 1.0;       // how long the legs are
uniform float graze = 1.2;     // how far the head goes down
uniform float light = 1.0;     // 0: too heavy to gallop
varying vec3 col;
// Where a hoof is (Animals.gait has the same numbers): how far back, how high. A hoof on the ground stays where it was put
// down; hip and knee follow from it. Walk: one after the other; trot: crosswise; gallop: the fore legs, then the hind legs.
vec2 hoof(float x, float base, bool hind, float go, float l) {
	float trot = smoothstep(0.45, 0.70, go);
	float gallop = clamp(go * 3.0 - 2.0, 0.0, 1.0) * light;
	float p = base + (hind ? 1.5708 * (1.0 - trot) : 0.0);
	p = mix(p, (hind ? 3.3 : 0.0) + (base > 1.0 ? 0.7 : 0.0), gallop);
	float u = fract((x + p + 1.5708) / 6.28319);
	float d = mix(0.68, 0.42, go);
	float s = l * 0.5 * pow(go, 0.4);
	if (u < d) { return vec2(s * (2.0 * u / d - 1.0), 0.0); }
	float w = (u - d) / (1.0 - d);
	return vec2(s * cos(3.14159 * w), sin(3.14159 * pow(w, 0.8)) * l * mix(0.16, 0.34, go) * min(go * 6.0, 1.0));
}
float reach(vec2 f, float l) { return max(l - f.y - sqrt(max(l * l * 0.985 - f.x * f.x, 0.04 * l * l)), 0.0); }
vec2 turn(vec2 v, vec2 at, float a) {      // (y, z) about a joint; backwards is positive
	float c = cos(a); float s = sin(a);
	vec2 q = v - at;
	return at + vec2(q.x * c + q.y * s, q.y * c - q.x * s);
}
void vertex() {
	float a = 0.0;
	float x = INSTANCE_CUSTOM.x;
	float go = INSTANCE_CUSTOM.y;
	float gallop = clamp(go * 3.0 - 2.0, 0.0, 1.0) * light;
	float fore = 0.0; float rear = 0.0;
	if (go > 0.01) {
		fore = max(reach(hoof(x, 0.0, false, go, hip), hip), reach(hoof(x, 3.14159, false, go, hip), hip));
		rear = max(reach(hoof(x, 0.0, true, go, hip), hip), reach(hoof(x, 3.14159, true, go, hip), hip));
	}
	float hop = hip * 0.10 * gallop * max(sin(x * 1.0 + 2.4), 0.0);
	if (UV.x == 1.0 && go > 0.01) {
		bool hind = UV2.y >= 0.0;
		float l = UV2.x;
		vec2 f = hoof(x, UV.y, hind, go, l);
		float shin = 0.505 * l; float t = l - shin;      // below and above the knee: where the boxes meet
		vec2 to = vec2(f.x, l - (hind ? rear : fore) * l / hip - f.y);
		float r = clamp(length(to), 0.05 * l, 0.999 * l);
		float inner = acos(clamp((t * t + r * r - shin * shin) / (2.0 * t * r), -1.0, 1.0));
		float knee = 3.14159 - acos(clamp((t * t + shin * shin - r * r) / (2.0 * t * shin), -1.0, 1.0));
		float way = hind ? 1.0 : -1.0;      // the knee of a fore leg gives forwards, the hock of a hind leg backwards
		a = atan(to.x, to.y) + way * inner;
		if (VERTEX.y < shin * 1.001) {
			VERTEX.yz = turn(VERTEX.yz, vec2(shin, UV2.y), -way * knee);
			if (VERTEX.y < 0.0) { VERTEX.y *= 0.5; }
		}
	}
	else if (UV.x == 2.0) { a = INSTANCE_CUSTOM.z * graze + sin(x + 1.0) * 0.07 * go + INSTANCE_CUSTOM.z * 0.05 * sin(TIME * 5.0 + x); }
	if (UV.x == 3.0 || UV.x == 4.0) {
		float s = UV.x == 3.0 ? sin(TIME * 2.6 + x) * 0.35 : UV.y * (0.10 + 0.10 * sin(TIME * 1.7 + x) + go * 0.5 * abs(sin(TIME * 14.0)));
		float cs = cos(s); float sn = sin(s);
		vec2 q = vec2(VERTEX.x, VERTEX.y - UV2.x);
		VERTEX.xy = vec2(q.x * cs - q.y * sn, q.x * sn + q.y * cs + UV2.x);
		NORMAL.xy = vec2(NORMAL.x * cs - NORMAL.y * sn, NORMAL.x * sn + NORMAL.y * cs);
	} else if (a != 0.0) {
		VERTEX.yz = turn(VERTEX.yz, UV2, a);
		NORMAL.yz = turn(NORMAL.yz, vec2(0.0), a);
	}
	float low = UV.x == 1.0 ? (UV2.y >= 0.0 ? rear : fore) : mix(fore, rear, clamp(VERTEX.z / (hip * 1.4) + 0.5, 0.0, 1.0));
	VERTEX.y += hop - low;
	if (UV.x != 1.0) { VERTEX.y += VERTEX.z * sin(x + 0.6) * 0.06 * gallop; }      // the back rocks
	VERTEX.x += sin(x + VERTEX.z * 2.0) * 0.022 * go * hip * (UV.x == 1.0 ? 0.0 : 1.0);
	if (UV.x == 0.0) { VERTEX.x *= 1.0 + 0.015 * sin(TIME * 1.6 + x); }
	if (UV.x == 1.0) { VERTEX.y *= 1.0 - 0.8 * INSTANCE_CUSTOM.w; }
	else { VERTEX.y -= 0.8 * INSTANCE_CUSTOM.w * hip; }
	col = pow(COLOR.rgb, vec3(2.2));
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.8; SPECULAR = 0.2; }
