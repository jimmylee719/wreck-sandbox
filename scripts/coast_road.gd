class_name CoastRoad
extends Node3D
signal lamp_on(pos: Vector3)
## A08 — a road around the whole island that joins the ends of the two streets, street lamps and traffic
## lights at the crossings. Like the beach it is made of small separate pieces (the build clip lays them
## one by one); merge() draws them as a few meshes while playing.
## Lamps and traffic lights are loose, heavy bodies: they stand until something knocks them over.

const D_IN := -12.5           # road edges, metres outside the coast (negative = inland)
const D_OUT := -4.5
const PATH_W := 2.0           # footpath on the sea side
const TOP := 0.08
const TILES := 120
const COAST_LAMPS := 28
const START_A := 170.0        # degrees: the paving crews start here and go both ways round
const SWITCH_A := -44.0       # degrees: the lamps come on from here, both ways round
const C_ASPHALT := Color(0.20, 0.23, 0.30)
const C_KERB := Color(0.80, 0.80, 0.78)
const C_PATH := Color(0.70, 0.68, 0.64)
const C_PATH2 := Color(0.64, 0.62, 0.59)
const C_POLE := Color(0.16, 0.24, 0.30)
const C_LAMP := Color(1.0, 0.74, 0.40)
const SIGNAL := [Color(0.95, 0.12, 0.10), Color(1.0, 0.68, 0.08), Color(0.10, 0.90, 0.40)]
const LAMP_H := 5.4

var bodies: Array[RigidBody3D] = []
var lamps: Array = []          # [{lens, light, at}, ...]   at 0..1 = when it comes on
var signals: Array = []        # [{lens: [red, amber, green], axis}, ...]
var _glow: ShaderMaterial

static func _pt(a: float, d: float, y := 0.0) -> Vector3:
	return Vector3(cos(a), 0, sin(a)) * (Island.coast(a) + d) + Vector3(0, y, 0)

## Is `p` on the coast road (or within `margin` metres of it)?
static func covers(p: Vector3, margin := 0.0) -> bool:
	var d := Vector2(p.x, p.z).length() - Island.coast(atan2(p.z, p.x))
	return d > D_IN - margin and d < D_OUT + margin

## [[foot, direction the arm points], ...]
static func lamp_spots() -> Array:
	var out: Array = []
	for i in COAST_LAMPS:
		var a := (i + 0.5) / COAST_LAMPS * TAU
		out.append([_pt(a, D_OUT + 0.55, 0.12), -Vector3(cos(a), 0, sin(a))])
	for s in [-1.0, 1.0]:
		for u in [-42.0, -34.0, -26.0, 0.0, 26.0, 34.0, 42.0]:
			out.append([Vector3(s * 19.7, 0.06, u), Vector3(-s, 0, 0)])
			out.append([Vector3(u, 0.06, s * 19.2), Vector3(0, 0, -s)])
	return out.filter(func(q): return q[0].y > 0.1 or not covers(q[0], 0.8))

func _ready() -> void:
	_glow = ShaderMaterial.new()
	_glow.shader = load("res://scripts/glow.gdshader")
	_road()
	for q in lamp_spots():
		_lamp(q[0], q[1])
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_signal(Vector3(sx * 19.6, 0.06, sz * 6.4), Vector3(-sx, 0, 0), 0)
			if sx > 0.0 and sz < 0.0:
				continue       # the crane stands on that corner
			_signal(Vector3(sx * 7.9, 0.06, sz * 19.1), Vector3(0, 0, -sz), 1)

# ---------------------------------------------------------------- pieces

## Share of the way round from direction `from` (0 there, 1 on the opposite side).
static func _round(p: Vector3, from: float) -> float:
	return absf(angle_difference(atan2(p.z, p.x), deg_to_rad(from))) / PI

## When a piece of the coast road goes down in the build clip.
static func _lay(p: Vector3) -> float:
	return 0.60 * _round(p, START_A)

func _piece(mesh: Mesh, xf: Transform3D, at: float, drop: float, spin: float, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	parent.add_child(mi)
	Town.tag(mi, "A08")
	mi.set_meta("build_at", at)
	mi.set_meta("build_drop", drop)
	mi.set_meta("build_spin", spin)
	return mi

## A curved paving slab from angle a0 to a1, d0..d1 metres outside the coast.
func _slab(a0: float, a1: float, d0: float, d1: float, y0: float, y1: float, col: Color, at_add: float, drop: float) -> void:
	var c := _pt((a0 + a1) * 0.5, (d0 + d1) * 0.5, y1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t := [_pt(a0, d0, y1) - c, _pt(a0, d1, y1) - c, _pt(a1, d1, y1) - c, _pt(a1, d0, y1) - c]
	var dn := Vector3(0, y0 - y1, 0)
	_quad(st, t, Vector3.UP, col)
	for i in 4:
		var p: Vector3 = t[i]
		var q: Vector3 = t[(i + 1) % 4]
		var n := (q - p).cross(Vector3.UP).normalized()
		_quad(st, [p, q, q + dn, p + dn], n if n.dot(p + q) > 0.0 else -n, col.darkened(0.12))
	st.set_material(MeshUtil.material())
	_piece(st.commit(), Transform3D(Basis.IDENTITY, c), _lay(c) + at_add, drop, 0.5)

static func _quad(st: SurfaceTool, q: Array, n: Vector3, col: Color) -> void:
	# clockwise seen from outside, see MeshUtil.add_box
	var cw := ((q[1] - q[0]) as Vector3).cross(q[2] - q[0]).dot(n) < 0.0
	for i in ([0, 1, 2, 0, 2, 3] if cw else [0, 2, 1, 0, 3, 2]):
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(q[i])

func _road() -> void:
	for i in TILES:
		var a0 := float(i) / TILES * TAU
		var a1 := float(i + 1) / TILES * TAU
		var am := (a0 + a1) * 0.5
		_slab(a0, a1, D_IN, D_OUT, -0.02, TOP, C_ASPHALT, 0.0, 7.0)
		var gap := (a1 - a0) * 0.012
		for k in 2:
			var b0 := lerpf(a0, a1, k * 0.5) + gap
			var b1 := lerpf(a0, a1, (k + 1) * 0.5) - gap
			_slab(b0, b1, D_OUT, D_OUT + PATH_W, -0.02, 0.14, C_PATH if (i * 2 + k) % 3 else C_PATH2, 0.012 + k * 0.006, 5.0)
		# the inner kerb opens where the streets come in
		if not (Town.is_road(_pt(a0, D_IN)) or Town.is_road(_pt(a1, D_IN)) or Town.is_road(_pt(am, D_IN))):
			_slab(a0 + gap, a1 - gap, D_IN - 0.3, D_IN, -0.02, 0.16, C_KERB, 0.014, 5.0)
		var q := (a1 - a0) * 0.27
		_slab(am - q, am + q, (D_IN + D_OUT) * 0.5 - 0.14, (D_IN + D_OUT) * 0.5 + 0.14, TOP - 0.02, TOP + 0.012, Town.C_LINE, 0.026, 4.0)

func _stand(foot: Vector3, arm: Vector3, h: float) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = 14.0
	b.transform = Transform3D(Basis(Vector3.UP.cross(-arm), Vector3.UP, -arm), foot)   # the arm points along -z
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = Vector3(0, 0.6, 0)
	for q in [[Vector3(0, 0.15, 0), Vector3(0.8, 0.3, 0.8)], [Vector3(0, h * 0.5, 0), Vector3(0.16, h, 0.16)], [Vector3(0, h, -0.9), Vector3(0.2, 0.2, 1.8)]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = q[1]
		cs.shape = bs
		cs.position = q[0]
		b.add_child(cs)
	b.sleeping = true
	add_child(b)
	bodies.append(b)
	return b

func _parts(b: RigidBody3D, list: Array, at: float) -> void:
	for i in list.size():
		var q: Array = list[i]
		_piece(MeshUtil.box_mesh(q[1], q[2]), Transform3D(q[3] if q.size() > 3 else Basis.IDENTITY, q[0]), at + i * 0.006, 5.0, 0.6, b)

func _lamp(foot: Vector3, arm: Vector3) -> void:
	var coastal := foot.y > 0.1
	var b := _stand(foot, arm, LAMP_H)
	var at := _lay(foot) + 0.02 if coastal else 0.48 + 0.10 * _round(foot, START_A)
	_parts(b, [
		[Vector3(0, 0.2, 0), Vector3(0.5, 0.4, 0.5), C_POLE],
		[Vector3(0, 1.5, 0), Vector3(0.19, 2.3, 0.19), C_POLE],
		[Vector3(0, 4.0, 0), Vector3(0.15, 2.8, 0.15), C_POLE],
		[Vector3(0, LAMP_H, -1.05), Vector3(0.13, 0.13, 2.3), C_POLE],
		[Vector3(0, LAMP_H + 0.02, -2.3), Vector3(0.46, 0.16, 0.95), C_POLE]], at)
	var lens := _piece(_glow_mesh(Vector3(0.56, 0.20, 1.05), C_LAMP), Transform3D(Basis.IDENTITY, Vector3(0, LAMP_H - 0.13, -2.3)), at + 0.03, 5.0, 0.6, b)
	var l := SpotLight3D.new()
	l.rotation.x = -PI / 2
	l.position.y = -0.1
	l.light_color = C_LAMP
	l.spot_range = 15.0
	l.spot_angle = 58.0
	l.spot_angle_attenuation = 1.1
	l.light_specular = 0.3
	l.visible = false
	lens.add_child(l)
	lamps.append({"lens": lens, "light": l, "at": _round(foot, SWITCH_A) * 0.85, "on": false})

func _signal(foot: Vector3, arm: Vector3, axis: int) -> void:
	var b := _stand(foot, arm, 5.6)
	var at := 0.60 + 0.06 * _round(foot, START_A)
	var head := Vector3(0, 5.35, -3.3)
	_parts(b, [
		[Vector3(0, 0.2, 0), Vector3(0.55, 0.4, 0.55), C_POLE],
		[Vector3(0, 1.6, 0), Vector3(0.22, 2.5, 0.22), C_POLE],
		[Vector3(0, 4.25, 0), Vector3(0.18, 2.9, 0.18), C_POLE],
		[Vector3(0, 5.6, -1.6), Vector3(0.15, 0.15, 3.5), C_POLE],
		[head, Vector3(0.42, 1.95, 0.68), Color(0.09, 0.10, 0.12)]], at)
	var set3: Array = []
	for i in 3:
		# both faces of the head carry a lens: it reads from either side
		set3.append(_piece(_glow_mesh(Vector3(0.50, 0.46, 0.46), SIGNAL[i]), Transform3D(Basis.IDENTITY, head + Vector3(0, 0.60 - i * 0.60, 0)), at + 0.034 + i * 0.005, 5.0, 0.6, b))
	signals.append({"lens": set3, "axis": axis})

func _glow_mesh(size: Vector3, col: Color) -> ArrayMesh:
	var m := MeshUtil.cached("glow_%s_%s" % [size, col.to_html()], func(st: SurfaceTool): MeshUtil.add_box(st, Vector3.ZERO, size, col))
	m.surface_set_material(0, _glow)
	return m

# ---------------------------------------------------------------- light

## power 0..1: the lamps come on one after another, each with a short flicker. Returns how many are lit.
func set_power(power: float) -> int:
	var on := 0
	for l in lamps:
		var u := clampf((power - l.at) / 0.15, 0.0, 1.0)
		var lit := 0.0 if u <= 0.0 else (1.0 if u < 0.3 or u > 0.6 else 0.2)
		on += 1 if u > 0.6 else 0
		if u > 0.0 and not l.on:
			lamp_on.emit(l.lens.global_position)
		l.on = u > 0.0
		l.lens.set_instance_shader_parameter("lit", lit)
		l.light.visible = lit > 0.0      # by day the lights cost nothing
		l.light.light_energy = 20.0 * lit
	return on

## Traffic lights: three full cycles per sea loop, so the release clips loop. One street waits for the other.
func set_clock(sec: float) -> void:
	var c := fposmod(sec / Island.WAVE_LOOP * 3.0, 1.0)
	for s in signals:
		var u := fposmod(c + 0.5 * s.axis, 1.0)
		var show := 2 if u < 0.38 else (1 if u < 0.47 else 0)     # green, amber, red
		for i in 3:
			s.lens[i].set_instance_shader_parameter("lit", 1.0 if i == show else 0.0)

# ---------------------------------------------------------------- playing

## One mesh for the road and one per pole (hundreds of draw calls less).
func merge() -> void:
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in get_children():
		if c is MeshInstance3D:
			road.append_from(c.mesh, 0, c.transform)
			c.visible = false
	_merged(road, self)
	for b in bodies:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for c in b.get_children():
			if c is MeshInstance3D and c.mesh.surface_get_material(0) != _glow:
				st.append_from(c.mesh, 0, c.transform)
				c.visible = false
		_merged(st, b)

func _merged(st: SurfaceTool, parent: Node3D) -> void:
	st.set_material(MeshUtil.material())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	parent.add_child(mi)
