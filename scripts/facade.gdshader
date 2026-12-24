shader_type spatial;
// Distant buildings: one box each, windows drawn by the shader.
global uniform float night;
uniform vec3 power = vec3(1.0);      // north, east and south side of town; the west is where it comes from
varying vec3 wpos;
varying vec3 wn;
float hash(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec3 c = lin(COLOR.rgb);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	if (abs(wn.y) < 0.5) {
		float u = abs(wn.x) > 0.5 ? wpos.z : wpos.x;
		vec2 g = vec2(fract(u / 2.4), fract(wpos.y / 3.0));
		float w = fwidth(u) / 2.4;
		float win = smoothstep(0.22 - w, 0.22 + w, g.x) * (1.0 - smoothstep(0.78 - w, 0.78 + w, g.x)) * step(0.3, g.y) * step(g.y, 0.78);
		c = mix(c, lin(vec3(0.28, 0.42, 0.55)), win * (1.0 - smoothstep(0.4, 1.2, w)));
		c = mix(c, c * 0.8, step(0.92, g.y));
		ROUGHNESS = mix(0.85, 0.2, win);
		// two windows out of five have a light on at night, while their side of town has electricity
		float home = step(0.6, hash(vec3(floor(u / 2.4), floor(wpos.y / 3.0), floor(dot(wpos, abs(wn)) + 0.5))));
		float on = abs(wpos.z) > abs(wpos.x) ? (wpos.z < 0.0 ? power.x : power.z) : (wpos.x > 0.0 ? power.y : 1.0);
		float glow = win * home * on * smoothstep(0.45, 0.9, night);
		c *= 1.0 - 0.9 * glow;
		EMISSION = vec3(1.0, 0.56, 0.17) * glow * 0.85;
	}
	ALBEDO = c;
}
