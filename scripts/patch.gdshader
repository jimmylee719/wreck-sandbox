shader_type spatial;
// The part of a street that is being made new: broken stone, pressed stone, hot asphalt, rolled asphalt. Where the lines
// have been painted it is gone, and the street itself shows.
render_mode depth_draw_opaque;
uniform float pressed[14];
uniform float paved[14];
uniform float rolled[14];
uniform float painted = -1000.0;
varying float along;
varying flat int strip;
varying vec2 at;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() {
	along = UV.x;
	strip = int(UV.y + 0.5);
	at = VERTEX.xz;
	if (along < paved[strip]) { VERTEX.y += along < rolled[strip] ? 0.015 : 0.05; }
}
void fragment() {
	if (along < painted) { discard; }
	float g = hash(floor(at * 5.0));
	float f = hash(floor(at * 13.0));
	vec3 c = mix(vec3(0.36, 0.31, 0.26), vec3(0.62, 0.58, 0.52), g) * (0.86 + 0.28 * f);
	float rough = 1.0;
	if (along < pressed[strip]) { c = mix(vec3(0.41, 0.38, 0.34), vec3(0.48, 0.45, 0.40), g); }
	if (along < paved[strip]) {
		float hot = clamp(1.0 - (paved[strip] - along) / 9.0, 0.0, 1.0);
		c = vec3(0.075) * (0.75 + 0.5 * f) + vec3(0.05, 0.018, 0.0) * hot;
		rough = 0.65;
	}
	if (along < rolled[strip]) { c = vec3(0.155, 0.16, 0.175) * (0.96 + 0.08 * f); rough = 0.5; }
	ALBEDO = pow(c, vec3(2.2)) * 1.35;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
