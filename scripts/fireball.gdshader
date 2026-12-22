shader_type spatial;
// Rolling fireball: white-hot core, orange lobes, sooty edges, breaking up into holes as it ages (0..1).
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float age = 0.0;
uniform float seed = 0.0;
varying vec3 op;
float lumps(vec3 p) {
	p += seed;
	return sin(p.x * 3.1 + sin(p.y * 2.7 + age * 4.0)) * sin(p.y * 3.7 - age * 5.0 + p.z) * sin(p.z * 3.3 + p.x * 1.3) * 0.6
		+ sin(p.x * 7.3 + p.z * 2.0) * sin(p.y * 6.1 - age * 8.0) * sin(p.z * 6.7) * 0.4;
}
void vertex() {
	op = VERTEX;
	VERTEX += NORMAL * lumps(VERTEX) * 0.35;
}
void fragment() {
	float n = lumps(op * 1.6) * 0.5 + 0.5;
	if (n < age * 1.25 - 0.35) { discard; }
	float heat = clamp(dot(NORMAL, VIEW) * 0.55 + n * 0.75 - age * 1.1, 0.0, 1.0);
	vec3 c = mix(vec3(0.10, 0.05, 0.04), vec3(0.85, 0.16, 0.02), smoothstep(0.05, 0.35, heat));
	c = mix(c, vec3(1.0, 0.50, 0.06), smoothstep(0.35, 0.62, heat));
	c = mix(c, vec3(1.0, 0.92, 0.62), smoothstep(0.66, 0.95, heat));
	ALBEDO = c;
}
