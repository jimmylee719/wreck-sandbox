shader_type spatial;
// One mesh for everybody. UV.x: which limb (+-1 legs, +-2 arms, 0 body), UV.y: height of its joint,
// UV2.x: which colour. Limbs swing in the shader.
instance uniform vec3 shirt : source_color = vec3(0.8, 0.2, 0.2);
instance uniform vec3 trousers : source_color = vec3(0.2, 0.25, 0.4);
instance uniform vec3 skin : source_color = vec3(0.85, 0.65, 0.5);
instance uniform vec3 hair : source_color = vec3(0.15, 0.1, 0.08);
instance uniform vec4 pose = vec4(0.0);      // stride phase, swing, arms up 0..1, sitting 0..1
varying vec3 col;
void vertex() {
	float limb = UV.x;
	if (limb != 0.0) {
		float side = sign(limb);
		float a = sin(pose.x) * pose.y * side;
		if (abs(limb) > 1.5) { a = mix(-a, 2.7 + 0.35 * sin(pose.x * 1.3 + side), pose.z); }
		else { a += 1.45 * pose.w; }
		vec2 q = vec2(VERTEX.y - UV.y, VERTEX.z);
		VERTEX.y = UV.y + q.x * cos(a) - q.y * sin(a);
		VERTEX.z = q.x * sin(a) + q.y * cos(a);
		NORMAL.yz = vec2(NORMAL.y * cos(a) - NORMAL.z * sin(a), NORMAL.y * sin(a) + NORMAL.z * cos(a));
	}
	VERTEX.y += abs(cos(pose.x)) * 0.05 * pose.y;
	int id = int(UV2.x + 0.5);
	col = id == 0 ? skin : (id == 1 ? shirt : (id == 2 ? trousers : (id == 3 ? hair : vec3(0.02))));
}
void fragment() { ALBEDO = col; ROUGHNESS = 0.9; SPECULAR = 0.15; }
