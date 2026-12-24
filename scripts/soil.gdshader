shader_type spatial;
// The ground, painted by where it is: street markings on top, then asphalt, gravel, soil, clay and rock.
// A hole cuts through the paint and shows the layers. The same shader covers the city around the site.
uniform vec4 burn[16];           // craters: xyz centre, w radius (soot)
uniform float block = 68.0;      // distance between two streets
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

vec3 street(vec2 p, float n, float w) {
	vec2 q = abs(mod(p + block * 0.5, block) - block * 0.5);      // distance to the nearest street, each way
	float near = min(q.x, q.y);
	if (near < ROAD) {
		vec3 c = lin(vec3(0.27, 0.29, 0.33)) * (0.88 + 0.24 * n);
		float along = q.x < q.y ? p.y : p.x;     // metres along the street
		float across = near;
		float far = max(q.x, q.y);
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
	return mix(lin(vec3(0.34, 0.47, 0.24)), lin(vec3(0.45, 0.55, 0.30)), n);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

void fragment() {
	float n = vnoise(wpos * 0.45) * 0.6 + vnoise(wpos * 1.7) * 0.4;
	vec2 q = abs(mod(wpos.xz + block * 0.5, block) - block * 0.5);
	float near = min(q.x, q.y);
	vec3 c;
	float rough = 0.95;
	if (wpos.y > -0.05 && wpos.y < 0.06 && wnrm.y > 0.8) {
		c = street(wpos.xz, n, fwidth(wpos.x) + fwidth(wpos.z));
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
	ROUGHNESS = rough;
	SPECULAR = 0.15;
}
