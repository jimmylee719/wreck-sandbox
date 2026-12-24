shader_type spatial;
// The ground, painted by where it is: street markings on top, then asphalt, gravel, soil, clay and rock.
// A hole cuts through the paint and shows the layers. The same shader covers the city around the site.
uniform vec4 burn[16];           // craters: xyz centre, w radius (soot)
uniform float block = 68.0;      // distance between two streets
uniform vec2 parks[4];           // middle of each park
uniform sampler2D power_tex : filter_nearest, repeat_disable;      // one pixel per block: has it electricity?
uniform vec4 cut = vec4(0.0);     // the part of the street taken off to look below: half width, z from, z to
global uniform float night;
varying vec3 wpos;
varying vec3 wnrm;

const float ROAD = 5.4;          // half width of a street
const float WALK = 9.2;          // outer edge of the pavement

float hash(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float vnoise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
float band(float x, float a, float b, float w) { return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x)); }

const float EDGE = 272.0;        // the outermost streets (City.EDGE)

// distance to the nearest street, each way; there are none beyond the ring road
vec2 streets(vec2 p) {
	vec2 q = abs(p - clamp(round(p / block), -4.0, 4.0) * block);
	vec2 a = abs(p);
	if (a.y > EDGE + WALK) { q.x = 1000.0; }
	if (a.x > EDGE + WALK) { q.y = 1000.0; }
	return q;
}

// metres outside the edge of the land (City.shore)
float shore(vec2 p) {
	float r = length(p);
	vec2 d = abs(p) / max(r, 1.0);
	float a = atan(p.y, p.x);
	return r - (345.0 / pow(pow(d.x, 5.0) + pow(d.y, 5.0), 0.2) + 5.0 * sin(a * 5.0 + 0.6) + 3.0 * sin(a * 9.0 + 2.0));
}

vec3 sand(float n, float d) {
	return mix(lin(vec3(0.93, 0.84, 0.64)), lin(vec3(0.74, 0.63, 0.45)), smoothstep(11.0, 17.0, d)) * (0.92 + 0.14 * n);
}

vec3 lawn(float n) { return mix(lin(vec3(0.45, 0.66, 0.28)), lin(vec3(0.55, 0.74, 0.34)), n); }

// inside a block: lawn, a paved yard, or a park with paths and a pond
vec3 yard(vec2 p, float n, float w) {
	vec2 id = floor(p / block);
	for (int i = 0; i < 4; i++) {
		vec2 c = p - parks[i];
		if (max(abs(c.x), abs(c.y)) < block * 0.5) {
			float r = length(c);
			vec3 g = lawn(n);
			vec3 path = lin(vec3(0.90, 0.82, 0.64));
			g = mix(g, path, max(band(min(abs(c.x), abs(c.y)), -1.0, 1.3, w), band(r, 7.0, 9.4, w)));
			g = mix(g, lin(vec3(0.55, 0.56, 0.58)), band(r, 6.3, 7.0, w));
			return mix(g, lin(vec3(0.24, 0.62, 0.82)), 1.0 - smoothstep(6.3 - w, 6.3 + w, r));
		}
	}
	if (max(abs(p.x), abs(p.y)) < EDGE && hash(vec3(id, 3.0)) > 0.45) {
		vec2 g = abs(fract(p / 3.4) - 0.5);
		vec3 c = lin(vec3(0.80, 0.75, 0.65)) * (0.93 + 0.12 * n);
		return c * (1.0 - 0.12 * smoothstep(0.485, 0.49, max(g.x, g.y)) * (1.0 - smoothstep(0.03, 0.12, w)));
	}
	return lawn(n);
}

vec3 street(vec2 p, float n, float w) {
	vec2 q = streets(p);
	float near = min(q.x, q.y);
	if (near < ROAD) {
		vec3 c = lin(vec3(0.27, 0.29, 0.33)) * (0.88 + 0.24 * n);
		float along = q.x < q.y ? p.y : p.x;     // metres along the street
		float across = near;
		float far = max(q.x, q.y);
		vec2 out_there = abs(p) - EDGE;      // no road leads away from the ring road
		if ((out_there.x > 0.0 && q.x < q.y) || (out_there.y > 0.0 && q.y < q.x)) { far = max(far, 0.0); }
		if (far > WALK + 3.8) {
			c = mix(c, lin(vec3(0.95, 0.76, 0.2)), band(across, 0.12, 0.26, w));
			c = mix(c, lin(vec3(0.86)), band(across, ROAD - 0.5, ROAD - 0.36, w));
		} else if (far > ROAD + 0.6 && far < WALK - 0.2) {      // zebra crossing
			c = mix(c, lin(vec3(0.9)), band(abs(fract(across / 1.2 + 0.25) - 0.5), -1.0, 0.25, w) );
		} else if (far > WALK + 1.0 && far < WALK + 1.6) {
			c = mix(c, lin(vec3(0.9)), 0.95);
		}
		return c;
	}
	if (near < WALK) {
		vec3 c = lin(vec3(0.70, 0.69, 0.67)) * (0.9 + 0.2 * n);
		vec2 g = abs(fract(p / 1.6) - 0.5);
		c *= 1.0 - 0.22 * smoothstep(0.48 - w * 0.5, 0.49, max(g.x, g.y)) * (1.0 - smoothstep(0.03, 0.12, w));
		c = mix(c, lin(vec3(0.50)), band(near, ROAD - 0.1, ROAD + 0.22, w));     // kerb
		return c;
	}
	return yard(p, n, w);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

void fragment() {
	if (abs(wpos.x) < cut.x && wpos.z > cut.y && wpos.z < cut.z) { discard; }
	float n = vnoise(wpos * 0.45) * 0.6 + vnoise(wpos * 1.7) * 0.4;
	vec2 q = streets(wpos.xz);
	float near = min(q.x, q.y);
	vec3 c;
	float rough = 0.95;
	float w = fwidth(wpos.x) + fwidth(wpos.z);
	float d = -100.0;
	if (max(abs(wpos.x), abs(wpos.z)) > 285.0) { d = shore(wpos.xz) + (n - 0.5) * 5.0; }
	if (d > -9.0 && wpos.y > -6.0 - 0.1 * d && wnrm.y > 0.3) {
		c = mix(yard(wpos.xz, n, w), sand(n, d), smoothstep(-9.0, -8.0, d));
	} else if (d > -9.0) {
		c = sand(n, 14.0 - wpos.y) * (0.75 + 0.2 * vnoise(wpos * vec3(0.5, 3.0, 0.5)));
	} else if (wpos.y > -0.05 && wpos.y < 0.06 && wnrm.y > 0.8) {
		c = street(wpos.xz, n, w);
	} else {
		float fine = vnoise(wpos * 6.0);
		float y = wpos.y + (n - 0.5) * 0.9 * smoothstep(-0.8, -3.0, wpos.y);
		float top = near < ROAD ? 0.5 : (near < WALK ? 0.28 : 0.0);      // slab thickness
		vec3 slab = near < ROAD ? lin(vec3(0.17, 0.18, 0.20)) : lin(vec3(0.66, 0.65, 0.63));
		vec3 gravel = lin(vec3(0.62, 0.59, 0.54)) * (0.65 + 0.6 * step(0.5, vnoise(wpos * 5.0)));
		vec3 loam = lin(vec3(0.33, 0.22, 0.15));
		vec3 soil = lin(vec3(0.52, 0.34, 0.21));
		vec3 clay = lin(vec3(0.70, 0.45, 0.27));
		vec3 rock = lin(vec3(0.55, 0.55, 0.57)) * (0.75 + 0.5 * vnoise(wpos * vec3(0.5, 2.6, 0.5)));
		vec3 stones = mix(vec3(1.0), vec3(1.5), smoothstep(0.80, 0.84, vnoise(wpos * 2.3 + 9.0)));
		float gravel_y = near < WALK ? -1.15 : -0.05;
		c = rock;
		c = mix(c, clay * stones, smoothstep(-10.6, -10.3, y));
		c = mix(c, soil * stones, smoothstep(-5.6, -5.2, y));
		c = mix(c, loam, smoothstep(-2.3, -2.0, y));
		c = mix(c, gravel, smoothstep(gravel_y - 0.05, gravel_y + 0.05, wpos.y));
		if (wpos.y > -top && wpos.y < 0.06) { c = slab; }
		if (wpos.y >= 0.05) { c = mix(soil, loam, n) * stones; }      // soil thrown out of a hole
		c *= 0.86 + 0.28 * fine;
	}
	float soot = 0.0;
	for (int i = 0; i < 16; i++) {
		float d = distance(wpos, burn[i].xyz) / max(burn[i].w, 0.1);
		soot = max(soot, (1.0 - smoothstep(0.55, 1.75, d + (n - 0.5) * 0.9)) * 0.62);
	}
	ALBEDO = mix(c, c * 0.22, soot);
	// street lamps too far away to be real lights: their light is painted on the ground
	float far = smoothstep(95.0, 135.0, length(CAMERA_POSITION_WORLD - wpos)) * smoothstep(0.55, 0.8, night);
	if (far > 0.0 && near < WALK + 4.0) {
		vec2 m = mod(wpos.xz, block);
		vec2 a = vec2(min(abs(m.y - 34.0), min(abs(m.y - 11.0), abs(m.y - 57.0))), min(abs(m.x - 22.0), abs(m.x - 46.0)));
		vec2 s = vec2(length(vec2(q.x - 4.5, a.x)), length(vec2(q.y - 4.5, a.y)));
		float lamp = max(exp(-s.x * s.x / 22.0), exp(-s.y * s.y / 22.0));
		EMISSION = ALBEDO * vec3(1.0, 0.66, 0.34) * lamp * far * 2.2 * texture(power_tex, (floor(wpos.xz / block) + 5.5) / 10.0).r;
	}
	ROUGHNESS = rough;
	SPECULAR = 0.15;
}
