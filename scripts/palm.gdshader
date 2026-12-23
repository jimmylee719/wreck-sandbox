shader_type spatial;
// Palm trees: vertex colours plus sway. UV.x = how far up the tree (0 root .. 1 crown), UV.y = 0 at the
// frond's stem .. 1 at its tip. bend.xz = metres the crown is pushed aside (blast), bend.w = own rhythm.
// The wind makes whole cycles per loop, so phase 1.0 looks exactly like phase 0.0.
render_mode cull_disabled;
global uniform float wind_phase;
instance uniform vec4 bend = vec4(0.0);
void vertex() {
	float s = bend.w;
	vec3 off = vec3(sin(TAU * (5.0 * wind_phase + s)), 0.0, sin(TAU * (4.0 * wind_phase + s * 1.7))) * 0.16;
	off.xz += bend.xz;
	off *= UV.x * UV.x;
	off.y -= dot(off.xz, off.xz) * 0.07;           // a bent trunk is not longer than a straight one
	float tip = UV.y * UV.y;
	off.y += tip * 0.22 * sin(TAU * (9.0 * wind_phase + s * 3.0) + VERTEX.x * 0.8 + VERTEX.z * 0.6);
	off += vec3(bend.x, 0.35 * length(bend.xz), bend.z) * tip * 0.45;   // fronds stream away from the blast
	VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
}
void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.35 * step(0.001, UV.y);
}
