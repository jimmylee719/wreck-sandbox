shader_type spatial;
render_mode specular_disabled;   // the sun's highlight blew out to white blobs on the shallows; the sky still reflects
// Lagoon to deep ocean. UV.x = metres outside the coast (see island.gd). Every wave makes a whole
// number of cycles in one loop, so phase 1.0 looks exactly like phase 0.0.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float phase = 0.0;
uniform vec3 shallow : source_color = vec3(0.30, 0.70, 0.66);
uniform vec3 lagoon : source_color = vec3(0.05, 0.52, 0.60);
uniform vec3 deep : source_color = vec3(0.03, 0.25, 0.48);
varying vec3 wpos;
varying float d_out;
varying float crest;
varying vec2 swell;

// direction, wavelength (m), whole cycles per loop, height (m)
const int N = 5;
const vec4 W[5] = vec4[5](vec4(0.8, 0.6, 21.0, 5.0), vec4(-0.5, 0.87, 15.0, 6.0), vec4(0.97, -0.24, 10.5, 7.0),
	vec4(0.2, 0.98, 6.2, 9.0), vec4(-0.9, -0.44, 3.9, 12.0));
const float H[5] = float[5](0.12, 0.09, 0.06, 0.03, 0.017);

float height(vec2 p) {
	float h = 0.0;
	for (int i = 0; i < N; i++) {
		h += H[i] * sin(TAU * (dot(p, W[i].xy) / W[i].z - W[i].w * phase));
	}
	return h;
}

vec2 slope(vec2 p, int i, float dist) {
	float keep = 1.0 - smoothstep(W[i].z * 12.0, W[i].z * 45.0, dist);
	return W[i].xy * (H[i] * TAU / W[i].z * keep * cos(TAU * (dot(p, W[i].xy) / W[i].z - W[i].w * phase)));
}
float noise(vec2 p) { return texture(noise_tex, p / 64.0).r; }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	d_out = UV.x;
	crest = height(wpos.xz);
	// the three long swells are smooth enough to shade per vertex; ripples are done per pixel
	float far = length(CAMERA_POSITION_WORLD - wpos);
	swell = (slope(wpos.xz, 0, far) + slope(wpos.xz, 1, far) + slope(wpos.xz, 2, far)) * (1.0 - smoothstep(140.0, 260.0, d_out));
	float calm = smoothstep(6.0, 40.0, d_out) * (1.0 - smoothstep(140.0, 260.0, d_out));
	// near the beach the whole edge breathes in and out instead of rippling
	VERTEX.y += crest * calm + 0.10 * sin(TAU * 4.0 * phase) * (1.0 - smoothstep(6.0, 40.0, d_out));
}

void fragment() {
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	// slope of the waves, finer ones fade out with distance (no shimmer at the horizon)
	vec2 g = swell;
	if (dist < 280.0) {
		g += slope(wpos.xz, 3, dist) + slope(wpos.xz, 4, dist);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x, 1.0, -g.y)), 0.0)).xyz);
	float n = noise(wpos.xz * 0.11) * 0.6 + noise(wpos.xz * 0.31) * 0.4;
	float d = d_out + (n - 0.5) * 9.0;
	vec3 c = mix(shallow, lagoon, smoothstep(12.0, 34.0, d));
	c = mix(c, deep, smoothstep(34.0, 120.0, d + (n - 0.5) * 24.0));
	c += 0.05 * smoothstep(0.05, 0.22, crest) * (1.0 - smoothstep(150.0, 400.0, dist));
	float foam = 0.0;
	if (d_out < 34.0) {
		// foam: the wash line on the sand, and two breakers rolling in (4 per loop)
		float wash = 1.0 - smoothstep(0.0, 1.5, d_out - 11.2 + (n - 0.5) * 2.2 + 1.2 * sin(TAU * 4.0 * phase));
		wash *= smoothstep(3.0, 8.0, d_out);      // the water at the bottom of a hole dug near the sea lies still
		float roll = fract(d_out / 11.0 + 4.0 * phase + n * 0.35);
		float breaker = smoothstep(0.86, 0.97, roll) * smoothstep(1.0, 0.985, roll) * smoothstep(33.0, 15.0, d_out) * smoothstep(0.35, 0.6, noise(wpos.xz * 0.17 + 7.0));
		foam = clamp(max(wash, breaker * 0.8), 0.0, 1.0);
	}
	ALBEDO = mix(c, vec3(0.88), foam);
	ROUGHNESS = mix(0.16, 0.9, max(foam, smoothstep(100.0, 700.0, dist) * 0.45));
	SPECULAR = 0.45;
}
