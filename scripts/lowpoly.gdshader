shader_type spatial;
// Every box-built mesh: plain vertex colours, both sides drawn.
render_mode cull_disabled;
// Up to 0.3.2 half of the box faces had their normals turned around, so flat roofs, pavements and sunny
// walls were lit as if the sun stood underneath. Faces beyond old_edge (metres along old_dir) replay that
// look: the release demo sweeps from "before" to "after". Off by default.
global uniform float old_light_edge;
const vec3 OLD_DIR = vec3(0.83, 0.0, -0.56);
varying float old_side;
varying float along;
void vertex() {
	old_side = NORMAL.x + NORMAL.y + NORMAL.z;
	along = dot((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, OLD_DIR);
}
void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	if (along > old_light_edge && old_side > 0.0) { NORMAL = -NORMAL; }
}
