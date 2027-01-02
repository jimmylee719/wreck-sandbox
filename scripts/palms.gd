class_name Palms
extends RefCounted
## The shapes of a palm: three leans, trunk, nuts and fronds. They sway in palm.gdshader.

const TRUNK_SEGS := 5
const FRONDS := 9
const C_BARK := Color(0.66, 0.52, 0.38)
const C_BARK2 := Color(0.55, 0.42, 0.30)
const C_FROND := Color(0.20, 0.56, 0.24)
const C_FROND2 := Color(0.33, 0.68, 0.27)
const C_TIP := Color(0.62, 0.78, 0.30)
const C_NUT := Color(0.42, 0.28, 0.16)

## Trunk centre line of a palm shape, f = 0 root .. 1 crown.
static func trunk_point(v: int, f: float) -> Vector3:
	var h: float = [7.2, 8.4, 6.2][v]
	var lean: float = [1.5, 0.7, 2.3][v]
	return Vector3(lean * f * f, h * f, 0.25 * sin(f * PI))

static var _parts_cache := {}

## [[mesh, centre], ...]: trunk segments bottom to top, nuts, fronds. Vertices are relative to the centre;
## the UVs carry the height for the sway shader, so split and merged palms move the same.
static func palm_parts(v: int) -> Array:
	if _parts_cache.has(v):
		return _parts_cache[v]
	var out: Array = []
	for i in TRUNK_SEGS:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c := trunk_point(v, (i + 0.5) / TRUNK_SEGS)
		for r in 2:      # two flared rings per segment, like the scars on a real trunk
			var f0 := (i + r * 0.5) / TRUNK_SEGS
			var f1 := (i + r * 0.5 + 0.5) / TRUNK_SEGS
			_ring(st, trunk_point(v, f0) - c, trunk_point(v, f1) - c, lerpf(0.30, 0.17, f0), lerpf(0.36, 0.22, f1), f0, f1, C_BARK if r == 0 else C_BARK2)
		out.append([st.commit(), c])
	var crown := trunk_point(v, 1.0)
	var nuts := SurfaceTool.new()
	nuts.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a := i * TAU / 4.0 + 0.4
		nuts.set_uv(Vector2(1, 0))
		MeshUtil.add_box(nuts, Vector3(cos(a) * 0.26, -0.22, sin(a) * 0.26), Vector3.ONE * 0.3, C_NUT, Basis(Vector3(1, 1, 0).normalized(), 0.7 + i))
	out.append([nuts.commit(), crown])
	for i in FRONDS:
		out.append(_frond(crown, i, v))
	_parts_cache[v] = out
	return out

static func _ring(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, f0: float, f1: float, col: Color) -> void:
	var n := 7
	for k in n:
		var a0 := k * TAU / n
		var a1 := (k + 1) * TAU / n
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		for q in [[p0 + d0 * r0, f0, d0], [p1 + d1 * r1, f1, d1], [p1 + d0 * r1, f1, d0], [p0 + d0 * r0, f0, d0], [p0 + d1 * r0, f0, d1], [p1 + d1 * r1, f1, d1]]:
			st.set_color(col)
			st.set_uv(Vector2(q[1], 0))
			st.set_normal(q[2])
			st.add_vertex(q[0])

## One arching frond: a folded leaf with a saw-tooth edge.
static func _frond(crown: Vector3, i: int, v: int) -> Array:
	var a := i * TAU / FRONDS + v * 0.5
	var inner := i % 3 == 0
	var ln := 2.7 if inner else 3.5
	var rise := 1.25 if inner else 0.75
	var drop := 1.6 if inner else 2.7
	var out := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-sin(a), 0, cos(a))
	var n := 8
	var spine := func(f: float) -> Vector3:
		return out * (ln * (f - 0.16 * f * f)) + Vector3(0, rise * sin(minf(f * 1.7, 1.0) * PI * 0.5) - drop * f * f, 0)
	var c: Vector3 = spine.call(0.45)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in n:
		var f0 := float(k) / n
		var f1 := float(k + 1) / n
		var s0: Vector3 = spine.call(f0)
		var s1: Vector3 = spine.call(f1)
		var w0 := 0.16 + 0.62 * sin(minf(f0 * 1.25 + 0.12, 1.0) * PI)
		var w1 := (0.16 + 0.62 * sin(minf(f1 * 1.25 + 0.12, 1.0) * PI)) * 0.42
		var col := (C_FROND2 if inner else C_FROND).lerp(C_TIP, f0 * f0 * 0.8)
		for sg in [-1.0, 1.0]:
			# leaflets: wide at the front of each step, narrow at the back, folded down from the spine
			var e0: Vector3 = s0 + side * sg * w1 * 0.9 - Vector3(0, w1 * 0.35, 0)
			var e1: Vector3 = s0.lerp(s1, 1.35) + side * sg * w0 - Vector3(0, w0 * 0.5, 0)
			for t in [[s0, s1, e1], [s0, e1, e0]]:
				var nn: Vector3 = (t[1] - t[0]).cross(t[2] - t[0]).normalized()
				var vs: Array = t
				if nn.y < 0.0:
					nn = -nn
				else:
					vs = [t[0], t[2], t[1]]    # clockwise seen from above
				for q in vs:
					st.set_color(col if sg > 0 else col.lightened(0.07))
					st.set_uv(Vector2(1, clampf((q - s0).dot(out) / ln + f0, 0.01, 1.0)))
					st.set_normal(nn)
					st.add_vertex(q - c)
	return [st.commit(), crown + c]

# ---------------------------------------------------------------- things on the sand
