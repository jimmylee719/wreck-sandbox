shader_type spatial;
// An untouched building with a plan (works.gd): its outside baked into one mesh, one node per building.
// wall = wall paint of this one, alpha = share of the windows with a light on.
// CUSTOM0 = colour of the box, alpha 0: a window (for painted boxes .r = shade). UV = (when its light is on, 0 plain / 1 wall / 2 trim)
render_mode cull_back;
global uniform float night;
instance uniform vec4 wall = vec4(1.0);
instance uniform vec4 trim = vec4(1.0);
instance uniform float upto = 9999.0;      // under construction: it is only this high so far
varying flat vec4 c;
varying flat float lit;
vec3 lin(vec3 v) { return mix(pow((v + 0.055) / 1.055, vec3(2.4)), v / 12.92, lessThan(v, vec3(0.04045))); }
void vertex() {
	c = CUSTOM0;
	if (UV.y > 0.5) c = vec4(min((UV.y < 1.5 ? wall.rgb : trim.rgb) * CUSTOM0.r / 0.75, vec3(1.0)), 1.0);
	lit = UV.x < wall.a ? 1.0 : 0.0;
	VERTEX.y = min(VERTEX.y, upto);
}
void fragment() {
	ALBEDO = lin(c.rgb);
	float glow = (1.0 - c.a) * smoothstep(0.2, 0.5, night) * lit;
	ALBEDO *= 1.0 - 0.9 * smoothstep(0.0, 0.5, glow);
	EMISSION = vec3(1.0, 0.56, 0.17) * glow * 1.05;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
