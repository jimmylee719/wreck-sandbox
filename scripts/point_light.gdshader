shader_type spatial;
// Small lamps one sees from far away: along the runway, on aircraft. Each is a quad that faces the camera and never
// gets smaller than about two pixels. VERTEX: where it is, UV: which corner, UV2.x: radius in metres,
// UV2.y: how it burns (0 always at night, 1 strobe, 2 beacon, 3 running towards the runway, 4 landing light) + phase
// COLOR.a: how bright it is by day.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform, fog_disabled;
global uniform float night;
instance uniform float power = 1.0;
varying vec3 c;
varying vec2 q;
void vertex() {
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = max(length(v), 0.01);
	float mode = floor(UV2.y);
	float phase = fract(UV2.y);
	float on = 1.0;
	if (mode == 1.0) {
		float t = fract(TIME * 0.85 + phase);
		on = step(t, 0.05) + step(0.13, t) * step(t, 0.18);
	} else if (mode == 2.0) {
		on = pow(max(sin((TIME * 0.8 + phase) * 6.2832), 0.0), 6.0);
	} else if (mode == 3.0) {
		on = 0.25 + 3.0 * step(fract(TIME * 1.6 + phase), 0.09);
	}
	float dark = smoothstep(0.15, 0.6, night);
	c = COLOR.rgb * on * mix(COLOR.a, 1.0, dark) * power;
	float r = max(UV2.x * mix(0.6, 1.0, dark), d * 0.0026);
	v -= v / d * min(0.7, d * 0.3);
	VERTEX = v + vec3(UV * r, 0.0) * step(0.004, max(c.r, max(c.g, c.b)));
	NORMAL = vec3(0.0, 0.0, 1.0);
	q = UV;
}
void fragment() {
	float r = length(q);
	float a = pow(max(1.0 - r, 0.0), 2.0) * 0.9 + 1.4 * smoothstep(0.42, 0.18, r);
	ALBEDO = pow(c, vec3(2.2)) * a * 1.6;
	ALPHA = clamp(a, 0.0, 1.0);
}
