class_name Beach
extends Node3D
## A07 — palm trees around the coast and along the streets, and a main beach with a boardwalk, sun
## umbrellas, loungers, surfboards and a lifeguard tower. Everything is made of small separate pieces
## (the build clip places them one by one); merge() draws them as a few meshes while playing.

const BEACH_A := 225.0        # degrees: the main beach lies in the island's -x -z corner
const BEACH_ARC := 23.0       # half its width, degrees
const WALK_D := 3.1           # boardwalk centre line, metres outside the coast
const WALK_W := 3.0
const WALK_Y := 0.30          # top of the planks
const PLANK := 0.62
const TRUNK_SEGS := 5
const FRONDS := 9
const VARIANTS := 3
const C_WOOD := Color(0.72, 0.52, 0.33)
const C_WOOD2 := Color(0.64, 0.45, 0.28)
const C_POST := Color(0.93, 0.90, 0.82)
const C_BARK := Color(0.66, 0.52, 0.38)
const C_BARK2 := Color(0.55, 0.42, 0.30)
const C_FROND := Color(0.20, 0.56, 0.24)
const C_FROND2 := Color(0.33, 0.68, 0.27)
const C_TIP := Color(0.62, 0.78, 0.30)
const C_NUT := Color(0.42, 0.28, 0.16)
const GAY := [Color(0.93, 0.27, 0.25), Color(0.98, 0.78, 0.20), Color(0.10, 0.68, 0.72), Color(0.96, 0.45, 0.62), Color(0.98, 0.55, 0.18)]
const C_CLOTH := Color(0.97, 0.96, 0.92)

var palms: Array = []         # [{pos, parts, mesh, seed, bend, vel, kicks}, ...]
var _palm_mat: ShaderMaterial
var _body: StaticBody3D       # everything on the beach that stands still

func _ready() -> void:
	_palm_mat = ShaderMaterial.new()
	_palm_mat.shader = load("res://scripts/palm.gdshader")
	_body = StaticBody3D.new()
	add_child(_body)
	_boardwalk()
	_plant_palms()
	_lifeguard_tower()
	_umbrellas()
	_surfboards()

## Point `d` metres outside the coast in direction `a`, on the ground.
static func at(a: float, d: float) -> Vector3:
	return Vector3(cos(a), 0, sin(a)) * (Island.coast(a) + d) + Vector3(0, Island.beach_y(d), 0)

## Rotation whose +z looks straight out to sea at direction `a` (+x runs along the coast).
static func seaward(a: float) -> Basis:
	var along := (at(a - 0.01, 0.0) - at(a + 0.01, 0.0))
	along.y = 0.0
	return Basis(along.normalized(), Vector3.UP, along.normalized().cross(Vector3.UP))

## Wave/wind clock 0..1 (same loop as the sea).
func set_clock(sec: float) -> void:
	RenderingServer.global_shader_parameter_set("wind_phase", fposmod(sec / Island.WAVE_LOOP, 1.0))

func _piece(mesh: Mesh, xf: Transform3D, order: float, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	parent.add_child(mi)
	Town.tag(mi, "A07")
	mi.set_meta("build_order", order)
	return mi

func _solid(xf: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	_body.add_child(cs)

# ---------------------------------------------------------------- boardwalk

func _boardwalk() -> void:
	var a := deg_to_rad(BEACH_A - BEACH_ARC)
	var end := deg_to_rad(BEACH_A + BEACH_ARC)
	var i := 0
	var last_post := Vector3.INF
	var first := get_child_count()
	while a < end:
		var p := at(a, WALK_D)
		p.y = WALK_Y - 0.06
		var b := seaward(a)
		var col := C_WOOD if (i * 7) % 3 else C_WOOD2
		_piece(MeshUtil.box_mesh(Vector3(PLANK - 0.07, 0.12, WALK_W), col), Transform3D(b, p), i * 0.01)
		if i % 4 == 0:
			_solid(Transform3D(b, p + b.x * -1.5 * PLANK), Vector3(PLANK * 4.4, 0.12, WALK_W))
			# joists under the planks reach down into the sand
			var j := p + Vector3(0, -0.36, 0)
			_piece(MeshUtil.box_mesh(Vector3(0.14, 0.6, WALK_W - 0.3), C_WOOD2), Transform3D(b, j), i * 0.01 - 0.005)
		if i % 6 == 0:
			var post := p + b.z * (WALK_W * 0.5 - 0.12) + Vector3(0, 0.06 + 0.45, 0)
			_piece(MeshUtil.box_mesh(Vector3(0.15, 0.9, 0.15), C_POST), Transform3D(b, post), i * 0.01 + 0.02)
			if last_post != Vector3.INF:
				_rope(last_post + Vector3(0, 0.36, 0), post + Vector3(0, 0.36, 0), i * 0.01 + 0.03)
			last_post = post
		a += PLANK / (at(a + 0.005, WALK_D) - at(a - 0.005, WALK_D)).length() * 0.01
		i += 1
	# built from the middle to both ends
	var mid := at(deg_to_rad(BEACH_A), WALK_D)
	for c in get_children().slice(first):
		c.set_meta("build_order", c.position.distance_to(mid) * 0.06 + (0.04 if c.position.y > WALK_Y else 0.0))

## A rope that hangs a little between two posts.
func _rope(p0: Vector3, p1: Vector3, order: float) -> void:
	var mid := (p0 + p1) * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev := p0 - mid
	for k in 6:
		var f := (k + 1) / 6.0
		var q := p0.lerp(p1, f) - mid - Vector3(0, 0.22 * 4.0 * f * (1.0 - f), 0)
		var d := q - prev
		MeshUtil.add_box(st, (q + prev) * 0.5, Vector3(0.05, 0.05, d.length() + 0.02), C_POST.darkened(0.12), Basis.looking_at(d))
		prev = q
	st.set_material(MeshUtil.material())
	_piece(st.commit(), Transform3D(Basis.IDENTITY, mid), order)

# ---------------------------------------------------------------- palms

func _plant_palms() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var spots: Array = []
	# two loose rows on the main beach: behind the boardwalk and between the umbrellas
	for i in 9:
		var a := deg_to_rad(BEACH_A + lerpf(-BEACH_ARC, BEACH_ARC, (i + 0.5) / 9.0))
		spots.append(at(a, -1.6 + rng.randf_range(-1.0, 0.5)))
	for i in 5:
		var a := deg_to_rad(BEACH_A + lerpf(-BEACH_ARC, BEACH_ARC, (i + 0.5) / 5.0) + 2.5)
		var d := 6.0 + rng.randf_range(-0.2, 0.4)
		spots.append(at(a + (deg_to_rad(4.6) if i == 2 else 0.0), d))     # its crown keeps clear of the lifeguard tower
	# along the pavements of the two big streets
	for s in [-1.0, 1.0]:
		for u in [30.0, 38.0, 46.0]:
			for w in [-1.0, 1.0]:
				spots.append(Vector3(w * 22.0, 0.06, s * u))
				spots.append(Vector3(s * u, 0.06, w * 21.5))
	spots.append(Vector3(22.0, 0.06, 4.8))
	spots.append(Vector3(-22.0, 0.06, -0.5))
	# and round the rest of the coast
	for i in 26:
		var deg := BEACH_A + BEACH_ARC + 6.0 + i * (360.0 - 2.0 * BEACH_ARC - 12.0) / 25.0
		var a := deg_to_rad(deg + rng.randf_range(-2.0, 2.0))
		spots.append(at(a, rng.randf_range(-2.0, 4.5)))
	for p in spots:
		if _free(p):
			_palm(p, rng)

func _free(p: Vector3) -> bool:
	for off in [Vector3.ZERO, Vector3(1.2, 0, 0), Vector3(-1.2, 0, 0), Vector3(0, 0, 1.2), Vector3(0, 0, -1.2)]:
		if Town.is_road(p + off):
			return false
	if CoastRoad.covers(p, 0.6):
		return false
	for q in CoastRoad.lamp_spots():
		if Vector2(q[0].x - p.x, q[0].z - p.z).length() < 1.4:
			return false
	for t in Town.TREES:
		if Vector2(t.x - p.x, t.z - p.z).length() < 3.5:
			return false
	for b in Town.BLOCKS:
		if absf(p.x - b[0].x) < b[1].x * 0.5 + 2.5 and absf(p.z - b[0].z) < b[1].z * 0.5 + 2.5:
			return false
	return true

func _palm(p: Vector3, rng: RandomNumberGenerator) -> void:
	var v := palms.size() % VARIANTS
	var s := rng.randf_range(0.85, 1.12)
	var root := Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * s), p - Vector3(0, 0.1, 0))
	var palm := {"pos": p, "xf": root, "variant": v, "seed": rng.randf(), "parts": [], "bend": Vector3.ZERO, "vel": Vector3.ZERO, "kicks": [], "drawn": []}
	# the main beach's 14 palms are spread over the clip, the others go up behind them meanwhile
	var n := palms.size()
	# (the middle one goes first, next to the first planks)
	var tree := 0.05 if n == 4 else (1.6 + n * 0.5 if n < 14 else 3.0 + (n - 14) * 0.15)
	var box := AABB(p - Vector3(3.5, 0, 3.5), Vector3(7, 11, 7))
	var parts := palm_parts(v)
	for i in parts.size():
		var pc := parts[i] as Array      # [mesh, centre]
		var mi := _piece(pc[0], root * Transform3D(Basis.IDENTITY, pc[1]), tree + i * 0.045)
		mi.material_override = _palm_mat
		mi.set_instance_shader_parameter("bend", Vector4(0, 0, 0, palm.seed))
		mi.set_meta("hide_box", box)
		mi.set_meta("build_drop", 6.0 if i < TRUNK_SEGS else 3.5)
		mi.set_meta("build_spin", 0.5)
		palm.parts.append(mi)
	palm.drawn = palm.parts
	palms.append(palm)
	var top: Vector3 = trunk_point(v, 1.0)
	var mid := root * (trunk_point(v, 0.5) * 0.9)
	_solid(Transform3D(Basis(Quaternion(Vector3.UP, (root.basis * top).normalized())), mid), Vector3(0.45, top.length() * s, 0.45))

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

func _box(pieces: Array, base: Transform3D, order: float) -> void:
	for i in pieces.size():
		var q: Array = pieces[i]       # [centre, size, colour, (basis)]
		var b: Basis = q[3] if q.size() > 3 else Basis.IDENTITY
		_piece(MeshUtil.box_mesh(q[1], q[2]), base * Transform3D(b, q[0]), order + i * 0.06)

func _lifeguard_tower() -> void:
	var a := deg_to_rad(BEACH_A + 3.0)
	var base := Transform3D(seaward(a), at(a, 9.0))
	base.origin.y -= 0.15
	var red: Color = GAY[0]
	var yel: Color = GAY[1]
	var l: Array = []
	for sx in [-1.2, 1.2]:
		for sz in [-1.2, 1.2]:
			l.append([Vector3(sx, 1.1, sz), Vector3(0.2, 2.6, 0.2), C_POST])
	for sz in [-1.2, 1.2]:
		for r in [-1.0, 1.0]:
			l.append([Vector3(0, 1.15, sz), Vector3(0.09, 3.0, 0.09), C_POST, Basis(Vector3.BACK, r * 0.88)])
	l.append([Vector3(0, 2.45, 0.35), Vector3(3.2, 0.16, 3.9), C_WOOD])            # deck
	for sx in [-1.52, 1.52]:
		l.append([Vector3(sx, 2.95, 1.7), Vector3(0.09, 0.95, 0.09), C_POST])
		l.append([Vector3(sx, 3.4, 0.95), Vector3(0.09, 0.09, 1.6), red])
	l.append([Vector3(0, 3.4, 2.22), Vector3(3.1, 0.09, 0.09), red])
	for sx in [-1.2, 1.2]:                                                        # hut
		l.append([Vector3(sx, 3.6, -0.55), Vector3(0.12, 2.1, 1.9), yel])
	l.append([Vector3(0, 3.6, -1.48), Vector3(2.5, 2.1, 0.12), yel])
	l.append([Vector3(0, 2.98, 0.36), Vector3(2.5, 0.86, 0.12), yel])             # front wall below the window
	l.append([Vector3(0, 4.7, -0.4), Vector3(3.1, 0.14, 3.0), red, Basis(Vector3.RIGHT, 0.09)])
	l.append([Vector3(0, 1.1, -3.05), Vector3(0.9, 0.1, 3.9), C_WOOD, Basis(Vector3.RIGHT, -0.75)])   # ramp down to the boardwalk side
	l.append([Vector3(1.25, 5.6, -1.2), Vector3(0.07, 1.8, 0.07), C_POST])        # flag
	l.append([Vector3(0.78, 6.2, -1.2), Vector3(0.9, 0.55, 0.04), red])
	_box(l, base, 6.6)
	_solid(base * Transform3D(Basis.IDENTITY, Vector3(0, 2.45, 0.35)), Vector3(3.2, 0.16, 3.9))
	_solid(base * Transform3D(Basis.IDENTITY, Vector3(0, 3.6, -0.55)), Vector3(2.5, 2.1, 1.95))
	for sx in [-1.2, 1.2]:
		for sz in [-1.2, 1.2]:
			_solid(base * Transform3D(Basis.IDENTITY, Vector3(sx, 1.1, sz)), Vector3(0.2, 2.6, 0.2))
	_solid(base * Transform3D(Basis(Vector3.RIGHT, -0.75), Vector3(0, 1.1, -3.05)), Vector3(0.9, 0.1, 3.9))

## Umbrellas and loungers are loose: anything heavy knocks them over (they sleep until then).
func _umbrellas() -> void:
	var n := 12
	for i in n:
		var deg := BEACH_A + lerpf(-BEACH_ARC + 2.0, BEACH_ARC - 2.0, float(i) / (n - 1))
		if absf(deg - BEACH_A - 3.0) < 2.6:
			continue      # the lifeguard's view stays clear
		var a := deg_to_rad(deg)
		var g := Transform3D(seaward(a) * Basis(Vector3.UP, 0.25 * sin(i * 2.4)), at(a, 8.6 + 0.9 * (i % 2)))
		var o := 2.6 + ((i * 5) % n) * 0.55
		var col: Color = GAY[i % GAY.size()]
		var um := _loose(g, 3.0, [[Vector3(0, 0.12, 0), Vector3(0.7, 0.24, 0.7)], [Vector3(0, 1.4, 0), Vector3(0.12, 2.6, 0.12)], [Vector3(0, 2.6, 0), Vector3(2.6, 0.3, 2.6)]])
		_piece(MeshUtil.box_mesh(Vector3(0.7, 0.24, 0.7), C_CLOTH.darkened(0.15)), Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0)), o, um)
		_piece(MeshUtil.box_mesh(Vector3(0.09, 2.7, 0.09), C_POST), Transform3D(Basis.IDENTITY, Vector3(0, 1.45, 0)), o + 0.02, um)
		for k in 4:
			_piece(_canopy(k, col), Transform3D(Basis(Vector3.UP, k * PI * 0.5), Vector3(0, 2.5, 0)), o + 0.04 + k * 0.02, um)
		for sx in [-1.5, 1.5]:
			var lb := _loose(g * Transform3D(Basis.IDENTITY, Vector3(sx, 0.0, 0.3)), 3.0, [[Vector3(0, 0.22, 0), Vector3(0.75, 0.44, 2.0)]])
			_piece(MeshUtil.box_mesh(Vector3(0.75, 0.1, 1.4), C_CLOTH), Transform3D(Basis.IDENTITY, Vector3(0, 0.38, 0.3)), o + 0.14, lb)
			_piece(MeshUtil.box_mesh(Vector3(0.75, 0.1, 0.8), col), Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0, 0.58, -0.7)), o + 0.15, lb)
			for sz in [-0.3, 0.9]:
				_piece(MeshUtil.box_mesh(Vector3(0.65, 0.36, 0.08), C_POST), Transform3D(Basis.IDENTITY, Vector3(0, 0.18, sz)), o + 0.13, lb)

func _loose(g: Transform3D, mass: float, boxes: Array) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = mass
	b.transform = g
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = Vector3(0, 0.2, 0)
	for q in boxes:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = q[1]
		cs.shape = bs
		cs.position = q[0]
		b.add_child(cs)
	b.sleeping = true
	add_child(b)
	return b

## A quarter of an eight-sided umbrella, two stripes.
static func _canopy(_k: int, col: Color) -> ArrayMesh:
	return MeshUtil.cached("canopy_%s" % col.to_html(), func(st: SurfaceTool):
		for j in 2:
			var a0 := j * PI / 4.0
			var a1 := (j + 1) * PI / 4.0
			var top := Vector3(0, 0.62, 0)
			var p0 := Vector3(cos(a0) * 1.55, 0, sin(a0) * 1.55)
			var p1 := Vector3(cos(a1) * 1.55, 0, sin(a1) * 1.55)
			var c := col if j == 0 else C_CLOTH
			var nn := (p0 - top).cross(p1 - top).normalized()
			nn = nn if nn.y > 0.0 else -nn
			for q in [top, p0, p1]:
				st.set_color(c)
				st.set_normal(nn)
				st.add_vertex(q)
			var rim := (p0 + p1).normalized()
			for q in [p0, p0 - Vector3(0, 0.22, 0), p1, p1, p0 - Vector3(0, 0.22, 0), p1 - Vector3(0, 0.22, 0)]:
				st.set_color(c.darkened(0.06))
				st.set_normal(rim)
				st.add_vertex(q))

func _surfboards() -> void:
	for i in 5:
		var a := deg_to_rad(BEACH_A - 4.0 - i * 0.75)
		var g := Transform3D(seaward(a), at(a, 5.6))
		var col: Color = GAY[(i + 2) % GAY.size()]
		var mesh := MeshUtil.cached("board_%d" % i, func(st: SurfaceTool):
			for k in 9:      # slices that follow the outline of a board
				var f := (k + 0.5) / 9.0
				var w := 0.62 * pow(sin(PI * (0.08 + 0.88 * f)), 0.6)
				MeshUtil.add_box(st, Vector3(0, (f - 0.5) * 2.4, 0), Vector3(w, 0.268, 0.09), C_CLOTH if k in [3, 5] else col))
		_piece(mesh, g * Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 0.98, 0)), 6.5 + i * 0.2)
		_solid(g * Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 0.98, 0)), Vector3(0.6, 2.4, 0.1))

# ---------------------------------------------------------------- playing

## One mesh per palm and one for everything that stands still (hundreds of draw calls less).
func merge() -> void:
	var whole := []
	for v in VARIANTS:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for pc in palm_parts(v):
			st.append_from(pc[0], 0, Transform3D(Basis.IDENTITY, pc[1]))
		whole.append(st.commit())
	for p in palms:
		for mi in p.parts:
			mi.visible = false
		var one := MeshInstance3D.new()
		one.mesh = whole[p.variant]
		one.material_override = _palm_mat
		one.transform = p.xf
		one.set_instance_shader_parameter("bend", Vector4(0, 0, 0, p.seed))
		add_child(one)
		p.drawn = [one]
	var still := SurfaceTool.new()
	still.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in get_children():
		if c is MeshInstance3D and c.visible and c.material_override == null:
			still.append_from(c.mesh, 0, c.transform)
			c.visible = false
	still.set_material(MeshUtil.material())
	var mi := MeshInstance3D.new()
	mi.mesh = still.commit()
	add_child(mi)

## Shock wave from a blast: it reaches each palm a little later and pushes the crown away.
func blast(from: Vector3, power: float) -> void:
	for p in palms:
		var off: Vector3 = p.pos - from
		off.y = 0.0
		var d := off.length()
		p.kicks.append([d / 110.0, off / maxf(d, 0.1) * minf(power / 2600.0, 1.5) * 4.0 / (1.0 + d / 30.0)])

const SWAY_W := 4.6           # crown swings back in about 1.4 s
const SWAY_DAMP := 1.9
const SWAY_MAX := 2.6         # metres

func _process(dt: float) -> void:
	for p in palms:
		if p.kicks.is_empty() and p.bend == Vector3.ZERO:
			continue
		for k in p.kicks:
			k[0] -= dt
			if k[0] <= 0.0:
				p.vel += k[1]
		p.kicks = p.kicks.filter(func(k): return k[0] > 0.0)
		p.vel += (-p.bend * SWAY_W * SWAY_W - p.vel * SWAY_DAMP) * dt
		p.bend = (p.bend + p.vel * dt).limit_length(SWAY_MAX)
		if p.kicks.is_empty() and p.bend.length() < 0.004 and p.vel.length() < 0.02:
			p.bend = Vector3.ZERO
			p.vel = Vector3.ZERO
		_show_bend(p)

func _show_bend(p: Dictionary) -> void:
	for mi in p.drawn:
		mi.set_instance_shader_parameter("bend", Vector4(p.bend.x, 0, p.bend.z, p.seed))

## The rewind of the release demo: palms ease back upright (k = 1 -> 0 of what was left).
func relax(k: float) -> void:
	set_process(false)
	for p in palms:
		if not p.has("left"):
			p.left = p.bend
			p.kicks = []
		if p.left != Vector3.ZERO:
			p.bend = p.left * k
			_show_bend(p)
