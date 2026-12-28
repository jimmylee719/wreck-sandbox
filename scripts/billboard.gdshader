shader_type spatial;
render_mode unshaded, cull_disabled;
// A big screen on a house: four moving pictures one after another, on a grid of lamps.
uniform float kind = 0.0;
uniform vec2 size = vec2(8.0, 5.0);
global uniform float night;
vec3 hsv(float h, float s, float v) { return v * mix(vec3(1.0), clamp(abs(fract(h + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0), s); }
void fragment() {
	vec2 g = floor(clamp(size * 8.0, vec2(24.0), vec2(150.0)));
	vec2 u = (floor(UV * g) + 0.5) / g;
	float t = TIME * 0.5 + kind * 3.7;
	float show = mod(floor(t / 5.0) + kind * 3.0, 8.0);
	vec2 p = (u - 0.5) * size / min(size.x, size.y);
	vec3 c;
	if (show < 0.5) {                        // sun, waves and a palm coast
		c = mix(vec3(1.0, 0.55, 0.30), vec3(0.98, 0.84, 0.36), u.y);
		c = mix(c, vec3(1.0, 0.96, 0.75), step(length(p - vec2(0.0, -0.05 + 0.05 * sin(t))), 0.22));
		float w = 0.62 + 0.03 * sin(u.x * 18.0 + t * 4.0);
		c = mix(c, vec3(0.10, 0.52, 0.72) + 0.12 * step(0.5, fract(u.y * 9.0 + 0.1 * sin(u.x * 20.0 + t * 3.0))), step(w, u.y));
	} else if (show < 1.5) {                 // bouncing balls
		c = hsv(0.55 + 0.05 * kind, 0.75, 0.55);
		for (float k = 0.0; k < 5.0; k += 1.0) {
			vec2 q = vec2((k - 2.0) * 0.3, 0.32 - abs(sin(t * 2.2 + k * 0.7)) * 0.6);
			c = mix(c, hsv(k * 0.19 + 0.02, 0.8, 1.0), step(length(p - q), 0.12));
		}
	} else if (show < 2.5) {                 // rays round a star
		float a = atan(p.y, p.x);
		c = mix(hsv(0.92, 0.75, 0.95), hsv(0.13, 0.8, 1.0), step(0.5, fract(a / 6.2832 * 12.0 + t * 0.4)));
		float r = length(p);
		c = mix(c, vec3(1.0), step(r, 0.20 + 0.10 * cos(a * 5.0 + t)));
	} else if (show < 3.5) {                 // two huge eyes look about, and blink
		c = hsv(0.33 + 0.07 * mod(kind, 5.0), 0.65, 0.85);
		float lid = step(0.06, abs(fract(t * 0.35) - 0.5));
		for (float s = -1.0; s < 2.0; s += 2.0) {
			vec2 e = p - vec2(s * 0.24, -0.06);
			vec2 o = vec2(sin(t * 0.9), cos(t * 0.6) * 0.5) * 0.07;
			float in_eye = step(length(e * vec2(1.0, mix(9.0, 1.0, lid))), 0.19);
			c = mix(c, vec3(1.0), in_eye);
			c = mix(c, vec3(0.08, 0.07, 0.12), in_eye * lid * step(length(e - o), 0.09));
			c = mix(c, vec3(1.0), in_eye * lid * step(length(e - o + vec2(0.03, 0.03)), 0.025));
		}
		c = mix(c, vec3(0.75, 0.15, 0.25), step(abs(length(p - vec2(0.0, 0.10)) - 0.17), 0.02) * step(0.17, p.y));
	} else if (show < 4.5) {                 // a doughnut turns
		c = mix(vec3(0.20, 0.75, 0.80), vec3(0.95, 0.90, 0.55), step(0.5, fract((p.x + p.y) * 3.0 - t * 0.25)));
		float r = length(p);
		float a = atan(p.y, p.x) + t * 0.5;
		c = mix(c, vec3(0.80, 0.52, 0.26), step(r, 0.40) * step(0.12, r));
		c = mix(c, vec3(1.0, 0.45, 0.68), step(r, 0.36 + 0.02 * sin(a * 9.0)) * step(0.15, r));
		vec2 s = vec2(a * 3.0, r * 14.0);
		c = mix(c, hsv(fract(sin(dot(floor(s), vec2(12.9, 78.2))) * 43758.5), 0.7, 1.0), step(length(fract(s) - 0.5), 0.22) * step(r, 0.34) * step(0.17, r));
	} else if (show < 5.5) {                 // fishes swim across
		c = mix(vec3(0.05, 0.30, 0.55), vec3(0.10, 0.62, 0.75), 1.0 - u.y);
		for (float k = 0.0; k < 6.0; k += 1.0) {
			vec2 f = p - vec2(mod(t * (0.20 + 0.05 * k) + k * 0.5, 2.6) - 1.3, (k - 2.5) * 0.17 + 0.03 * sin(t * 3.0 + k));
			float b = step(length(f * vec2(1.0, 1.9)), 0.11) + step(abs(f.y), (-f.x - 0.08) * 0.8) * step(-0.19, f.x);
			c = mix(c, hsv(0.02 + k * 0.13, 0.85, 1.0), min(b, 1.0));
			c = mix(c, vec3(0.05), step(length(f - vec2(0.055, -0.015)), 0.014));
		}
	} else if (show < 6.5) {                 // cow spots and a big arrow
		vec2 w = p * 3.0 + vec2(sin(p.y * 7.0), cos(p.x * 6.0)) * 0.35 + t * 0.05;
		c = mix(vec3(0.98), vec3(0.10), step(0.45, sin(w.x * 2.3) * sin(w.y * 2.1 + 1.0)));
		c = mix(c, vec3(0.95, 0.25, 0.30), step(abs(p.x) + abs(p.y + 0.06 * sin(t * 4.0)), 0.22));
	} else {                                 // a skyline that lights up
		c = vec3(0.10, 0.08, 0.28) + 0.25 * vec3(0.5, 0.2, 0.6) * u.y;
		float n = floor(u.x * 12.0);
		float h = 0.25 + 0.5 * fract(sin(n * 12.9) * 43758.5);
		float in_ = step(1.0 - h, u.y);
		float lit = step(0.45, fract(sin(dot(floor(vec2(u.x * 36.0, u.y * 24.0)), vec2(12.9, 78.2)) + floor(t * 1.5)) * 43758.5));
		c = mix(c, mix(vec3(0.16, 0.30, 0.55), vec3(1.0, 0.85, 0.40), lit), in_);
	}
	vec2 d = abs(fract(UV * g) - 0.5);
	c *= 0.72 + 0.34 * (1.0 - smoothstep(0.30, 0.5, max(d.x, d.y)));
	ALBEDO = c * mix(0.95, 1.6, night);
}
