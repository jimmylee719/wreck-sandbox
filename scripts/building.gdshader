shader_type spatial;
// A building nobody has touched: one box. Everything on it (columns, windows, bands, slabs) is drawn here, at
// the same places as the real blocks of structure.gd, so the swap to the breakable one cannot be seen.
// COLOR = wall, alpha = share of the windows with a light on.  INSTANCE_CUSTOM = band colour, .a = home seed * 2 + (1: wide bays)
global uniform float night;
varying vec3 at;                 // metres from the corner at the ground
varying vec3 n;
varying flat vec3 size;
varying flat vec4 info;
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
float band(float x, float a, float b, float w) { return clamp((x - a) / w + 0.5, 0.0, 1.0) * clamp((b - x) / w + 0.5, 0.0, 1.0); }

void vertex() {
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	at = (VERTEX + 0.5) * size;
	n = NORMAL;
	info = INSTANCE_CUSTOM;
}

void fragment() {
	float code = floor(info.a + 0.5);
	bool wide = mod(code, 2.0) > 0.5;
	float bay = wide ? 4.0 : 3.0;
	float storey = wide ? 3.6 : 3.0;
	int seed = int(code) / 2;
	vec3 wall = lin(COLOR.rgb);
	vec3 stripe = lin(info.rgb);
	vec3 sill = lin(vec3(0.80, 0.84, 0.88));
	vec3 c = wall;
	float rough = 0.85;
	if (n.y > 0.5) {
		vec2 u = (at.xz - 0.25) / bay;
		vec2 e = min(fract(u), 1.0 - fract(u)) * bay;
		float w = fwidth(at.x) + fwidth(at.z) + 1e-4;
		c = mix(lin(mix(vec3(0.62, 0.61, 0.59), COLOR.rgb, 0.4)), lin(mix(vec3(0.62, 0.61, 0.59), COLOR.rgb, 0.4) * 0.8), (1.0 - clamp((min(e.x, e.y) - 0.02) / w + 0.5, 0.0, 1.0)) * clamp(0.12 / w, 0.0, 1.0));
	} else {
		bool x_side = abs(n.x) < 0.5;
		float u = (x_side ? at.x : at.z) - 0.25;      // from the first column's middle
		int face = x_side ? (n.z < 0.0 ? 0 : 1) : (n.x < 0.0 ? 2 : 3);
		float wu = fwidth(u) + 1e-4;
		float wy = fwidth(at.y) + 1e-4;
		float level = floor(at.y / storey);
		float y = at.y - level * storey;
		float bay_i = floor(u / bay);
		float b = u - bay_i * bay;
		float half_bay = bay * 0.5;
		float part = step(half_bay, b);
		float clear = bay - 0.5;
		float mid = 0.25 + clear * (0.25 + 0.5 * part);
		float ww = clear * 0.125 - 0.005;            // half the window's width
		float high = storey - 0.32;
		float wh = high * 0.21;
		float my = (storey - 0.3) * 0.5 + 0.12;
		float column = 1.0 - band(b, 0.25, bay - 0.25, wu);
		float win = band(b, mid - ww, mid + ww, wu) * band(y, my - wh, my + wh, wy);
		float ledge = band(b, mid - ww - 0.08, mid + ww + 0.08, wu) * band(y, my - wh - 0.08, my - wh, wy);
		c = mix(c, stripe, band(y, storey - 0.63, storey + 1.0, wy) * (1.0 - column * step(y, storey - 0.3)));
		c = mix(c, sill, ledge);
		c = mix(c, lin(vec3(0.36, 0.62, 0.88)), win);
		c *= 1.0 - 0.13 * (1.0 - column) * step(y, storey - 0.3);      // the walls sit a little behind the columns
		int k = int(level);
		int i = int(bay_i) * 2 + int(part);
		uint h = uint(seed) * 73856093u ^ uint(face) * 19349663u ^ uint(i) * 83492791u ^ uint(k) * 49979687u;
		h ^= h >> 13u;
		h *= 1274126177u;
		h ^= h >> 16u;
		float home = (float(h % 101u) + 0.5) / 101.0 < COLOR.a ? 1.0 : 0.0;
		float glow = win * home * smoothstep(0.2, 0.5, night);
		c *= 1.0 - 0.9 * smoothstep(0.0, 0.5, glow);
		EMISSION = vec3(1.0, 0.56, 0.17) * glow * 1.05;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.2;
}
