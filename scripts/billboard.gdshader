shader_type spatial;
render_mode unshaded, cull_disabled;
// A big screen on a house: four moving pictures one after another, on a grid of lamps.
uniform float kind = 0.0;
global uniform float night;
vec3 hsv(float h, float s, float v) { return v * mix(vec3(1.0), clamp(abs(fract(h + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0), s); }
void fragment() {
	vec2 g = vec2(72.0, 44.0);
	vec2 u = (floor(UV * g) + 0.5) / g;
	float t = TIME * 0.5 + kind * 3.7;
	float show = mod(floor(t / 5.0) + kind, 4.0);
	vec2 p = (u - 0.5) * vec2(1.6, 1.0);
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
