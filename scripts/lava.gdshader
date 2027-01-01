shader_type spatial;
// Lava on a slope: bright with dark crusts that drift downhill; `heat` 1 to 0 turns it to stone, then it sinks into the ground.
uniform float heat = 1.0;
varying vec3 at;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y -= (1.0 - smoothstep(0.0, 0.25, heat)) * 1.2;
}
void fragment() {
	float crust = 0.5 + 0.5 * sin(at.x * 0.7 + sin(at.z * 0.5) * 2.0) * sin(at.z * 0.6 - TIME * 0.8 + sin(at.y * 0.4) * 2.0);
	float hot = smoothstep(0.25, 0.75, crust) * smoothstep(0.35, 1.0, heat) ;
	ALBEDO = mix(vec3(0.030, 0.022, 0.022), vec3(0.25, 0.03, 0.0), hot);
	EMISSION = mix(vec3(0.32, 0.03, 0.0) * heat, vec3(1.9, 0.52, 0.05), hot) * smoothstep(0.1, 0.5, heat);
	ROUGHNESS = 0.9;
}
