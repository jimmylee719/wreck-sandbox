shader_type spatial;
// The ground, painted by where it is: street markings on top, then asphalt, gravel, soil, clay and rock.
// A hole cuts through the paint and shows the layers. Outside the city, maps from land.gd say what lies there.
uniform vec4 burn[16];           // craters: xyz centre, w radius (soot)
uniform vec4 burn_mark[16];           // to each: cracks, a number of its own, which way it is drawn out, how much
uniform float block = 68.0;      // distance between two streets
uniform vec2 parks[4];           // middle of each park
uniform sampler2D power_tex : filter_nearest, repeat_disable;      // one pixel per block: has it electricity?
uniform vec4 cut = vec4(0.0);     // the part of the street taken off to look below: half width, z from, z to
uniform sampler2D road_tex : filter_linear, repeat_disable;         // r: distance to a country road / 16 m, g: which side of its middle, b: distance to the river
uniform sampler2D cover_tex : filter_nearest, repeat_disable;       // what grows there
uniform sampler2D shore_tex : filter_linear, repeat_disable;        // metres outside the coast
uniform sampler2D slope_tex : filter_linear, repeat_disable;        // how much the ground faces up, evened out
uniform sampler2D glow_tex : filter_linear, repeat_disable;         // light of the lamps outside the city
global uniform float night;
const float HALF = 1216.0;       // Land.HALF
const float LANE = 4.2;          // Land.ROAD
varying vec3 wpos;
varying vec3 wnrm;
varying float dep;               // metres above the untouched land (below it: negative)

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

// distance to the nearest crack between plates of road
float crack(vec2 p) {
	vec2 g = floor(p); vec2 f = fract(p);
	float a = 9.0; float b = 9.0;
	for (int i = -1; i <= 1; i++) {
		for (int k = -1; k <= 1; k++) {
			vec2 o = vec2(float(i), float(k));
			vec3 s = vec3(g + o, 5.0);
			float d = length(o + vec2(hash(s), hash(s + 7.0)) - f);
			if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
		}
	}
	return b - a;
}

const float EDGE = 272.0;        // the outermost streets (City.EDGE)

// distance to the nearest street, each way; there are none beyond the ring road
vec2 streets(vec2 p) {
	vec2 q = abs(p - clamp(round(p / block), -4.0, 4.0) * block);
	vec2 a = abs(p);
	if (a.y > EDGE + WALK) { q.x = 1000.0; }
	if (a.x > EDGE + WALK) { q.y = 1000.0; }
	return q;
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

vec3 asphalt(float n) { return lin(vec3(0.27, 0.29, 0.33)) * (0.88 + 0.24 * n); }

// Metres to the edge of the runway and the taxiway (minus: on them), as airport.gd lays them out. The map only has a
// pixel every 2 m, which is too coarse for the bends.
float paved(vec2 p) {
	vec2 r = abs(p - vec2(565.0, 690.0)) - vec2(427.0, 20.0);
	float taxi = abs(p.y - 620.0);
	if (p.x < 280.0) {
		taxi = abs(length(p - vec2(280.0, 655.0)) - 35.0);
	} else if (p.x > 940.0) {
		taxi = abs(length(p - vec2(940.0, 655.0)) - 35.0);
	}
	return min(max(r.x, r.y), taxi - 10.0);
}

// fields, woods, bare rock, country roads
vec3 country(vec2 p, float high, float up, float n, float w) {
	vec2 uv = (p + HALF) / (HALF * 2.0);
	vec4 m = texture(road_tex, uv);
	float road = m.r * 16.0;
	if (road < LANE) {
		vec3 c = asphalt(n);
		float side = abs(m.g - 0.5) * 8.0;
		if (road < 1.0) { c = mix(c, lin(vec3(0.95, 0.76, 0.2)), band(side, 0.10, 0.24, w)); }
		return mix(c, lin(vec3(0.86)), band(road, LANE - 0.45, LANE - 0.28, w));
	}
	int kind = int(texture(cover_tex, uv).r * 255.0 + 0.5);
	vec3 c = lawn(n);
	float near = 1.0 - smoothstep(0.1, 0.5, w);
	if (kind == 1) {          // wheat
		c = mix(lin(vec3(0.93, 0.78, 0.30)), lin(vec3(0.80, 0.62, 0.20)), smoothstep(0.3, 0.7, abs(fract(p.x / 1.8) - 0.5) * 2.0) * mix(0.5, 1.0, near));
	} else if (kind == 2) {   // rice standing in water
		c = mix(lin(vec3(0.36, 0.70, 0.30)), lin(vec3(0.42, 0.62, 0.62)), smoothstep(0.55, 0.75, abs(fract(p.y / 1.5) - 0.5) * 2.0) * mix(0.4, 1.0, near));
	} else if (kind == 3) {   // ploughed
		c = mix(lin(vec3(0.50, 0.33, 0.21)), lin(vec3(0.38, 0.24, 0.15)), smoothstep(0.35, 0.65, abs(fract(p.x / 2.0) - 0.5) * 2.0) * mix(0.5, 1.0, near));
	} else if (kind == 4) {   // cabbages
		vec2 q = fract(p / 1.6) - 0.5;
		c = mix(lin(vec3(0.46, 0.32, 0.20)), lin(vec3(0.44, 0.74, 0.40)), mix(0.6, 1.0 - smoothstep(0.28, 0.36, length(q)), near));
	} else if (kind == 11) {  // just sown: green lines
		c = mix(lin(vec3(0.46, 0.33, 0.20)), lin(vec3(0.42, 0.68, 0.30)), smoothstep(0.35, 0.65, abs(fract(p.x / 0.9) - 0.5) * 2.0) * mix(0.7, 1.0, near));
	} else if (kind == 12) {  // stubble
		c = mix(lin(vec3(0.84, 0.72, 0.42)), lin(vec3(0.66, 0.52, 0.30)), smoothstep(0.35, 0.65, abs(fract(p.x / 0.9) - 0.5) * 2.0) * mix(0.5, 1.0, near));
	} else if (kind == 6 || kind == 8) {      // concrete yard
		vec2 g = abs(fract(p / 6.0) - 0.5);
		c = lin(vec3(0.60, 0.61, 0.61)) * (0.92 + 0.14 * n) * (1.0 - 0.15 * smoothstep(0.485, 0.492, max(g.x, g.y)) * near);
	} else if (kind == 9) {   // a pool
		c = lin(vec3(0.30, 0.74, 0.86)) * (0.94 + 0.12 * n);
	} else if (kind == 10) {  // runway: broad strips of asphalt, one paved next to the other
		vec3 g = lin(vec3(0.33, 0.35, 0.38)) * (0.90 + 0.18 * n) * (1.0 - 0.10 * smoothstep(0.485, 0.495, abs(fract(p.y / 5.0) - 0.5)) * near);
		c = mix(c, g, 1.0 - smoothstep(-0.12, 0.12, paved(p)));
	} else if (kind == 7) {
		c = lin(vec3(0.72, 0.66, 0.55)) * (0.86 + 0.26 * n);
	} else {                  // the higher and the steeper, the more rock looks out
		up = texture(slope_tex, ((p + HALF + 0.5) / 4.0 + 0.5) / 609.0).r;
		float rock = smoothstep(0.80, 0.72, up + (n - 0.5) * 0.06 - smoothstep(60.0, 150.0, high) * 0.16);
		vec3 stone = mix(lin(vec3(0.50, 0.50, 0.53)), lin(vec3(0.62, 0.60, 0.58)), smoothstep(0.3, 0.7, vnoise(vec3(p.x, high * 3.0, p.y) * 0.12)));
		c = mix(mix(c, c * vec3(0.72, 0.84, 0.70), smoothstep(6.0, 40.0, high)), stone * (0.9 + 0.2 * n), rock);
	}
	c = mix(c, lin(vec3(0.66, 0.60, 0.48)) * (0.85 + 0.3 * n), (1.0 - smoothstep(LANE + 0.5, LANE + 1.0, road)) * 0.8);      // shoulder
	float river = m.b * 64.0 - 32.0 + (n - 0.5) * 2.0;
	return mix(c, mix(lin(vec3(0.44, 0.42, 0.34)), lin(vec3(0.80, 0.73, 0.56)), smoothstep(-3.0, 0.5, river)) * (0.85 + 0.3 * n), 1.0 - smoothstep(2.0, 2.8, river));
}

vec3 street(vec2 p, float n, float w) {
	vec2 q = streets(p);
	float near = min(q.x, q.y);
	if (max(abs(p.x), abs(p.y)) > EDGE + ROAD - 0.5 && texture(road_tex, (p + HALF) / (HALF * 2.0)).r * 16.0 < LANE) { return asphalt(n); }      // a country road begins
	if (near < ROAD) {
		vec3 c = lin(vec3(0.27, 0.29, 0.33)) * (0.88 + 0.24 * n);
		bool ns = q.x < q.y;                     // the street runs north and south
		vec2 rel = p - clamp(round(p / block), -4.0, 4.0) * block;
		float across = near;
		float far = max(q.x, q.y);
		float s = ns ? sign(rel.x) * sign(rel.y) : -sign(rel.x) * sign(rel.y);      // 1: cars here drive towards the crossing
		vec2 out_there = abs(p) - EDGE;      // no road leads away from the ring road
		if ((out_there.x > 0.0 && ns) || (out_there.y > 0.0 && !ns)) { far = max(far, 0.0); }
		vec3 white = lin(vec3(0.88));
		vec3 green = lin(vec3(0.20, 0.52, 0.36)) * (0.90 + 0.2 * n);
		// where a trench was dug and filled again the asphalt is darker
		vec2 cell = floor(vec2(ns ? p.x : p.y, ns ? p.y : p.x) / vec2(2.7, 9.0));
		if (hash(vec3(cell, ns ? 4.0 : 9.0)) > 0.86) { c *= 0.84; }
		if (far > WALK + 3.8) {
			c = mix(c, green, band(across, 3.80, 4.92, w));
			c = mix(c, lin(vec3(0.95, 0.76, 0.2)), band(across, 0.12, 0.24, w));
			c = mix(c, white, max(band(across, 3.70, 3.82, w), band(across, 4.92, 5.02, w)));
			if (w < 0.6) {
				float x = across - 2.2;
				if (s > 0.0) {                   // arrow towards the stop line
					float shaft = band(x, -0.09, 0.09, w) * band(far, 17.6, 20.4, w);
					float tip = band(abs(x), -1.0, (far - 16.0) * 0.30, w) * band(far, 16.0, 17.7, w);
					c = mix(c, white, max(shaft, tip) * 0.92);
				}
				float y = (s > 0.0 ? far - 24.0 : 30.0 - far);      // a bicycle on the green lane; its wheels one behind the other
				vec2 b = vec2(across - 4.36, y);
				if (abs(b.y) < 1.3) {
					float r1 = length(b - vec2(0.0, 0.52)); float r2 = length(b + vec2(0.0, 0.52));
					float mark = max(band(r1, 0.24, 0.34, w), band(r2, 0.24, 0.34, w));
					mark = max(mark, band(b.x - 0.10, -0.05, 0.05, w) * band(b.y, -0.55, 0.45, w));
					mark = max(mark, band(b.x, -0.05, 0.30, w) * band(b.y + 0.42, -0.05, 0.05, w));
					c = mix(c, white, mark * 0.92);
				}
			}
		} else if (far > ROAD + 0.6 && far < WALK - 0.2) {      // zebra crossing
			c = mix(c, lin(vec3(0.9)), band(abs(fract(across / 1.2 + 0.25) - 0.5), -1.0, 0.25, w) );
		} else if (far > WALK) {
			float bike = band(across, 3.80, 4.92, w);
			c = mix(c, green, bike * step(WALK + 1.6, far));
			if (s > 0.0) { c = mix(c, lin(vec3(0.9)), 0.95 * band(far, WALK + 1.0, WALK + 1.6, w)); }
		} else if (far < ROAD + 0.4) {           // the cycle lanes go on across the middle
			float dash = 0.8 * step(0.5, fract((ns ? p.x : p.y) / 1.6));
			float dash2 = 0.8 * step(0.5, fract((ns ? p.y : p.x) / 1.6));
			c = mix(c, green, max(band(near, 3.80, 4.92, w) * dash2, band(far, 3.80, 4.92, w) * dash));
		}
		// a manhole on every north-south street (Curbside.MANHOLE)
		if (w < 0.8) {
			float m = length(rel - vec2(1.25, 24.0));
			if (m < 0.5) {
				vec2 g = abs(fract(rel * 5.0) - 0.5);
				c = mix(c, lin(vec3(0.20, 0.20, 0.21)) * (0.8 + 0.5 * step(0.3, max(g.x, g.y))), 1.0 - smoothstep(0.42 - w, 0.42 + w, m));
				c = mix(c, lin(vec3(0.45, 0.45, 0.46)), band(m, 0.40, 0.48, w));
			}
			// gutter grates beside the kerb
			vec2 e = vec2(near - 5.20, far - 13.0);
			if (abs(e.x) < 0.18 && abs(e.y) < 0.55) { c = mix(lin(vec3(0.08)), lin(vec3(0.42)), step(0.5, fract(e.y * 7.0))); }
		}
		return c;
	}
	if (near < WALK) {
		vec3 c = lin(vec3(0.70, 0.69, 0.67)) * (0.9 + 0.2 * n);
		vec2 g = abs(fract(p / 1.6) - 0.5);
		c *= 1.0 - 0.22 * smoothstep(0.48 - w * 0.5, 0.49, max(g.x, g.y)) * (1.0 - smoothstep(0.03, 0.12, w));
		c = mix(c, lin(vec3(0.50)), band(near, ROAD - 0.1, ROAD + 0.22, w));     // kerb
		float o = max(q.x, q.y);                 // the kerb is lowered at the zebra crossing, with a yellow studded strip
		if (o > ROAD + 0.5 && o < WALK - 0.1 && near < ROAD + 1.0) {
			vec2 k = fract(p * 5.0) - 0.5;
			c = lin(vec3(0.93, 0.72, 0.18)) * (1.0 - 0.25 * (1.0 - smoothstep(0.16, 0.30, length(k))) * (1.0 - smoothstep(0.03, 0.10, w)));
		}
		return c;
	}
	return yard(p, n, w);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
	dep = UV.x;
}

void fragment() {
	if (abs(wpos.x) < cut.x && wpos.z > cut.y && wpos.z < cut.z) { discard; }
	float n = vnoise(wpos * 0.45) * 0.6 + vnoise(wpos * 1.7) * 0.4;
	vec2 q = streets(wpos.xz);
	float near = min(q.x, q.y);
	vec3 c;
	float rough = 0.95;
	vec3 glow = vec3(0.0);
	float w = fwidth(wpos.x) + fwidth(wpos.z);
	float d = -100.0;
	bool town = max(abs(wpos.x), abs(wpos.z)) < 285.0;
	float road = 100.0;
	if (!town) {
		vec2 uv = (wpos.xz + HALF) / (HALF * 2.0);
		d = texture(shore_tex, uv).r + (n - 0.5) * 5.0;
		if (d < 30.0 && int(texture(cover_tex, uv).r * 255.0 + 0.5) == 6) { d = -100.0; }
		road = texture(road_tex, uv).r * 16.0;
	}
	if (d > -9.0 && dep > -0.6 && wnrm.y > 0.3) {
		c = mix(country(wpos.xz, wpos.y, wnrm.y, n, w), sand(n, d), smoothstep(-9.0, -8.0, d));
	} else if (!town && dep > -0.05 && dep < 0.06) {
		c = country(wpos.xz, wpos.y, wnrm.y, n, w);
	} else if (d > -9.0) {
		c = sand(n, 14.0 - dep) * (0.75 + 0.2 * vnoise(wpos * vec3(0.5, 3.0, 0.5)));
	} else if (dep > -0.05 && dep < 0.06 && wnrm.y > 0.8) {
		c = street(wpos.xz, n, w);
	} else {
		float fine = vnoise(wpos * 6.0);
		float y = dep + (n - 0.5) * 0.9 * smoothstep(-0.8, -3.0, dep);
		near = town ? near : (road < LANE ? 0.0 : 100.0);
		float top = near < ROAD ? 0.5 : (near < WALK ? 0.28 : 0.0);      // slab thickness
		vec3 slab = near < ROAD ? lin(vec3(0.17, 0.18, 0.20)) : lin(vec3(0.66, 0.65, 0.63));
		vec3 gravel = lin(vec3(0.62, 0.59, 0.54)) * (0.65 + 0.6 * step(0.5, vnoise(wpos * 5.0)));
		vec3 loam = lin(vec3(0.33, 0.22, 0.15));
		vec3 soil = lin(vec3(0.52, 0.34, 0.21));
		vec3 clay = lin(vec3(0.70, 0.45, 0.27));
		vec3 rock = lin(vec3(0.55, 0.55, 0.57)) * (0.75 + 0.5 * vnoise(wpos * vec3(0.5, 2.6, 0.5)));
		vec3 stones = mix(vec3(1.0), vec3(1.5), smoothstep(0.80, 0.84, vnoise(wpos * 2.3 + 9.0)));
		float gravel_y = near < WALK ? -1.15 : -0.05;
		// further down: bands of slate, warm brown rock, basalt
		vec3 grain = vec3(0.75 + 0.5 * vnoise(wpos * vec3(0.4, 3.4, 0.4)));
		rock = mix(rock, lin(vec3(0.50, 0.42, 0.37)) * grain, smoothstep(-20.5, -21.5, y));
		rock = mix(rock, lin(vec3(0.36, 0.40, 0.47)) * grain, smoothstep(-30.5, -31.5, y));
		rock = mix(rock, lin(vec3(0.24, 0.23, 0.26)) * grain, smoothstep(-41.0, -42.5, y));
		c = rock;
		c = mix(c, clay * stones, smoothstep(-10.6, -10.3, y));
		c = mix(c, soil * stones, smoothstep(-5.6, -5.2, y));
		c = mix(c, loam, smoothstep(-2.3, -2.0, y));
		c = mix(c, gravel, smoothstep(gravel_y - 0.05, gravel_y + 0.05, dep));
		if (dep > -top && dep < 0.06) { c = slab; }
		if (dep >= 0.05) { c = mix(soil, loam, n) * stones; }      // soil thrown out of a hole
		c *= 0.86 + 0.28 * fine;
		// the deeper, the hotter: glowing cracks, then lava
		float hot = smoothstep(-42.0, -54.0, y);
		if (hot > 0.0) {
			vec3 flow = wpos * 0.55 + vec3(0.0, 0.0, TIME * 0.12);
			float crack = 1.0 - smoothstep(0.02, 0.05 + hot * 0.34, abs(vnoise(flow) - 0.5));
			glow = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.62, 0.12), crack * hot) * crack * hot * 3.2;
		}
	}
	float soot = 0.0;
	float broken = 0.0;
	for (int i = 0; i < 16; i++) {
		vec3 o = wpos - burn[i].xyz;
		float r = max(burn[i].w, 0.1);
		if (dot(o, o) > r * r * 9.0 * burn_mark[i].w) { continue; }
		vec2 ax = vec2(cos(burn_mark[i].z), sin(burn_mark[i].z));
		o.xz = vec2(dot(o.xz, ax) / burn_mark[i].w, dot(o.xz, vec2(-ax.y, ax.x)));
		float d = length(o) / r;
		// blown out in tongues, not in a ring
		float tongue = vnoise(vec3(normalize(o.xz + vec2(0.001)) * 2.6, burn_mark[i].y)) - 0.5;
		soot = max(soot, (1.0 - smoothstep(0.55, 1.75, d - tongue * 1.3 + (n - 0.5) * 0.9)) * 0.66);
		broken = max(broken, burn_mark[i].x * (1.0 - smoothstep(1.0, 2.1, d - tongue * 1.1)));
	}
	if (broken > 0.0 && dep > -0.05 && dep < 0.06 && near < WALK && w < 0.6) {
		float line = 1.0 - smoothstep(0.02, 0.03 + broken * 0.09 + w * 0.5, crack(wpos.xz * 0.62));
		c = mix(c, c * 0.18, line * smoothstep(0.0, 0.25, broken));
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
	if (far > 0.0 && !town) {
		float lamp = texture(glow_tex, (wpos.xz + HALF) / (HALF * 2.0)).r;
		EMISSION = ALBEDO * vec3(1.0, 0.66, 0.34) * lamp * far * 2.2 * texture(power_tex, (clamp(floor(wpos.xz / block), -4.0, 3.0) + 5.5) / 10.0).r;
	}
	EMISSION += glow * (1.0 - soot * 0.6);
	ROUGHNESS = rough;
	SPECULAR = 0.15;
}
