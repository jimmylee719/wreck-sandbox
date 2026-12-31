class_name Utilities
extends Node3D
## What else lies under the streets (C28): a common duct under every street with gas, telephone and
## power on their own racks, and the sewer under the north-south streets, deeper down.
## Nobody sees any of it before a hole is dug, so until then it is only numbers. Broken gas pipes burn until the
## gas company shuts the valve.

signal ignited(pos: Vector3)

const SEG := 4.0
const END := 272.0
const DUCT_Y := -2.55            # middle of the duct
const DUCT_Z := -2.9             # from the middle of the street
const DUCT_X := -2.9
const SEWER_Y := -4.5
const SEWER_X := 2.9
const MAX_FIRES := 4
const BURN := 45.0               # seconds until the valve is shut

const CONC := Color(0.70, 0.69, 0.66)
const GAS := Color(0.96, 0.78, 0.14)
const BRICK := Color(0.62, 0.33, 0.24)

class Seg:
	var duct := true
	var south := false           # runs north-south
	var end := false             # next to a chamber
	var pos := Vector3.ZERO
	var body: StaticBody3D
	var whole := true
	var before := -1             # the pieces it is joined to
	var after := -1

var segs: Array[Seg] = []
var fires: Array = []            # [particles, light, age]
var _cells := {}
var _flame: ParticleProcessMaterial
var _flame_mesh: BoxMesh

func _ready() -> void:
	for k in range(-City.R, City.R + 1):
		_line(true, k * City.BLOCK + DUCT_Z)
		_line(true, k * City.BLOCK + DUCT_X, true)
		if k != 0:               # the metro is there
			_line(false, k * City.BLOCK + SEWER_X)
	_flame = ParticleProcessMaterial.new()
	_flame.direction = Vector3.UP
	_flame.spread = 13.0
	_flame.initial_velocity_min = 5.0
	_flame.initial_velocity_max = 9.0
	_flame.gravity = Vector3(0, 2.5, 0)
	_flame.angle_min = -180.0
	_flame.angle_max = 180.0
	_flame.scale_min = 0.6
	_flame.scale_max = 1.5
	var cv := Curve.new()
	cv.max_value = 1.6
	cv.add_point(Vector2(0, 0.5))
	cv.add_point(Vector2(0.35, 1.5))
	cv.add_point(Vector2(1, 0.0))
	var ct := CurveTexture.new()
	ct.curve = cv
	_flame.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 0.75, 1.0))
	g.set_color(1, Color(0.35, 0.08, 0.03))
	g.add_point(0.15, Color(1.0, 0.86, 0.35))
	g.add_point(0.55, Color(1.0, 0.42, 0.08))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	_flame.color_ramp = gt
	_flame_mesh = BoxMesh.new()
	_flame_mesh.size = Vector3.ONE * 0.42
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	_flame_mesh.material = m

## `south`: a duct that runs north-south; it ends in a chamber on each side of every crossing.
func _line(duct: bool, across: float, south := false) -> void:
	var n := int(END * 2.0 / SEG)
	var last := -1
	for i in n:
		var s := Seg.new()
		var u := -END + (i + 0.5) * SEG
		s.duct = duct
		s.south = south or not duct
		s.pos = Vector3(u, DUCT_Y, across) if not s.south else Vector3(across, DUCT_Y if duct else SEWER_Y, u)
		var out := absf(u - roundf(u / City.BLOCK) * City.BLOCK)
		if south and out < 8.0:
			last = -1
			continue
		s.end = south and out < 12.0
		s.before = last
		if last >= 0:
			segs[last].after = segs.size()
		last = segs.size()
		var c := Vector2i(floori(s.pos.x / 16.0), floori(s.pos.z / 16.0))
		if not _cells.has(c):
			_cells[c] = []
		_cells[c].append(segs.size())
		segs.append(s)

func near(c: Vector3, r: float) -> Array[int]:
	var out: Array[int] = []
	for x in range(floori((c.x - r) / 16.0), floori((c.x + r) / 16.0) + 1):
		for z in range(floori((c.z - r) / 16.0), floori((c.z + r) / 16.0) + 1):
			for i: int in _cells.get(Vector2i(x, z), []):
				if maxf(absf(segs[i].pos.x - c.x), absf(segs[i].pos.z - c.z)) < r:
					out.append(i)
	return out

## `open`: with half of the lid taken off.
func reveal(s: Seg, open := false) -> void:
	if s.body or not s.whole:
		return
	s.body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.3, 1.7, SEG) if s.duct else Vector3(1.5, 1.5, SEG)
	cs.shape = bs
	s.body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = _duct_mesh(open) if s.duct else _sewer_mesh()
	s.body.add_child(mi)
	if s.end:                    # the chamber the workers climb down into
		var c := MeshInstance3D.new()
		c.mesh = MeshUtil.cached("utility_chamber", func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3.ZERO, Vector3(2.9, 2.1, 1.7), CONC.darkened(0.1))
			MeshUtil.add_box(st, Vector3(0, 1.6, 0), Vector3(0.9, 1.7, 0.9), CONC)
			MeshUtil.add_box(st, Vector3(0, 2.47, 0), Vector3(0.75, 0.06, 0.75), Color(0.30, 0.31, 0.33)))
		s.body.add_child(c)
		c.position.z = SEG * 0.5 * signf(roundf(s.pos.z / City.BLOCK) * City.BLOCK - s.pos.z)
	add_child(s.body)
	s.body.position = s.pos
	s.body.rotation.y = 0.0 if s.south else PI * 0.5

## Along z: a trough with a lid; the lid stops short at the joints so one can look in.
static func _duct_mesh(open: bool) -> ArrayMesh:
	return MeshUtil.cached("utility_duct_%s" % open, func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, -0.77, 0), Vector3(2.3, 0.16, SEG), CONC)
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 1.07, 0, 0), Vector3(0.16, 1.4, SEG), CONC)
		for k in (1 if open else 2):
			MeshUtil.add_box(st, Vector3(0, 0.77, (k - 0.5) * 2.0), Vector3(2.3, 0.16, 1.94), CONC.darkened(0.08))
		_contents(st, SEG + 0.5))

static func _contents(st: SurfaceTool, long: float) -> void:
	for a: float in [0.0, PI * 0.25]:      # gas
		MeshUtil.add_box(st, Vector3(-0.6, -0.38, 0), Vector3(0.42, 0.42, long), GAS, Basis(Vector3.BACK, a))
	MeshUtil.add_box(st, Vector3(-0.6, -0.38, 0), Vector3(0.62, 0.62, 0.16), GAS.darkened(0.25))
	for r in 2:                  # racks: telephone above, power below
		MeshUtil.add_box(st, Vector3(0.6, -0.22 + r * 0.42, 0), Vector3(0.72, 0.05, long - 0.6), Color(0.55, 0.57, 0.60))
	for k in 5:
		MeshUtil.add_box(st, Vector3(0.34 + k * 0.13, 0.27, 0), Vector3(0.09, 0.09, long + k * 0.08), [Color(0.20, 0.55, 0.85), Color(0.95, 0.52, 0.14), Color(0.30, 0.70, 0.36), Color(0.88, 0.88, 0.86), Color(0.72, 0.30, 0.62)][k])
	for k in 3:
		MeshUtil.add_box(st, Vector3(0.38 + k * 0.22, -0.12, 0), Vector3(0.15, 0.15, long + 0.1 * k), Color(0.14, 0.14, 0.16))
		MeshUtil.add_box(st, Vector3(0.38 + k * 0.22, -0.12, 0), Vector3(0.07, 0.07, long + 0.3 + 0.1 * k), Color(0.80, 0.42, 0.22))
	MeshUtil.add_box(st, Vector3(-0.15, -0.5, 0), Vector3(0.2, 0.2, long), Color(0.35, 0.62, 0.78))      # cooling water

static func _sewer_mesh() -> ArrayMesh:
	return MeshUtil.cached("utility_sewer", func(st: SurfaceTool):
		for k in 10:             # a brick pipe, open at the ends
			var a := (k + 0.5) / 10.0 * TAU
			MeshUtil.add_box(st, Vector3(cos(a), sin(a), 0) * 0.68, Vector3(0.14, 0.47, SEG), BRICK.darkened(0.08 * (k % 2)), Basis(Vector3.BACK, a))
		MeshUtil.add_box(st, Vector3(0, -0.36, 0), Vector3(0.9, 0.3, SEG), Color(0.30, 0.32, 0.20)))

func blast(c: Vector3, r: float, solid: Callable) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	var gone: Array[int] = []
	for i in near(c, r * 1.8 + SEG):
		var s := segs[i]
		if not s.whole:
			continue
		reveal(s)
		var along := Vector3.BACK if s.south else Vector3.RIGHT
		var off := s.pos - c
		off -= along * clampf(off.dot(along), -SEG * 0.5, SEG * 0.5)      # to the nearest point of it
		off.y /= DigTerrain.DEPTH
		var bare: bool = (s.pos - c).length() < r * 1.4 and not solid.call(s.pos + Vector3(0, -1.6, 0)) and not solid.call(s.pos + Vector3(0, 1.4, 0))
		if off.length() < r * 0.8 or bare:
			s.whole = false
			gone.append(i)
	for i in gone:
		var s := segs[i]
		if out.size() < 9:
			for k in 2:
				out.append(_bit(s, k, c, r))
		s.body.queue_free()
		s.body = null
	for i in gone:
		if segs[i].duct:
			for n: int in [segs[i].before, segs[i].after]:
				if n >= 0 and segs[n].whole:
					_burn(segs[n].pos + (segs[i].pos - segs[n].pos).normalized() * SEG * 0.55 + Vector3(0, -0.3, -0.6))
	return out

func lose(i: int) -> void:
	segs[i].whole = false
	if segs[i].body:
		segs[i].body.queue_free()
		segs[i].body = null

## New ducts and sewers within `r` of `c`, and the gas is turned off for as long as it takes.
func mend(c: Vector3, r: float) -> void:
	for i in near(c, r):
		segs[i].whole = true
	for f in fires:
		if Vector2(f[0].position.x - c.x, f[0].position.z - c.z).length() < r:
			f[2] = maxf(f[2], BURN)

func _bit(s: Seg, k: int, c: Vector3, r: float) -> RigidBody3D:
	var p := RigidBody3D.new()
	p.mass = 2.5
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.7, 0.4, SEG * 0.6) if k == 0 else Vector3(1.4, 0.2, 1.6)
	cs.shape = bs
	p.add_child(cs)
	var mi := MeshInstance3D.new()
	if not s.duct:
		mi.mesh = MeshUtil.box_mesh(Vector3(1.4, 0.2, 1.6), BRICK) if k == 1 else MeshUtil.box_mesh(Vector3(0.7, 0.4, SEG * 0.6), BRICK.darkened(0.15))
	elif k == 1:
		mi.mesh = MeshUtil.box_mesh(Vector3(1.4, 0.2, 1.6), CONC)
	else:
		mi.mesh = MeshUtil.cached("utility_gas_bit", func(st: SurfaceTool):
			for a: float in [0.0, PI * 0.25]:
				MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.42, 0.42, SEG * 0.6), GAS, Basis(Vector3.BACK, a)))
	p.add_child(mi)
	add_child(p)
	p.position = s.pos + Vector3(0, 0.4 * k, 0)
	p.rotation.y = 0.0 if s.south else PI * 0.5
	p.linear_velocity = (s.pos - c + Vector3(0, r * 0.6, 0)).normalized() * (4.0 + r * 0.7)
	p.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
	return p

func _burn(at: Vector3) -> void:
	if fires.size() >= MAX_FIRES or fires.any(func(f): return f[0].position.distance_to(at) < 2.5):
		return
	var p := GPUParticles3D.new()
	p.amount = 70
	p.lifetime = 0.75
	p.draw_pass_1 = _flame_mesh
	p.process_material = _flame
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 12, 8))
	add_child(p)
	p.position = at
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.2)
	l.omni_range = 16.0
	add_child(l)
	l.position = at + Vector3(0, 2.0, 0)
	fires.append([p, l, 0.0])
	ignited.emit(at)

func _process(dt: float) -> void:
	for i in range(fires.size() - 1, -1, -1):
		var f: Array = fires[i]
		f[2] += dt
		var k := clampf((BURN - f[2]) / 6.0, 0.0, 1.0)
		f[1].light_energy = (3.6 + sin(f[2] * 23.0) * 0.6 + sin(f[2] * 37.0) * 0.4) * k
		f[0].amount_ratio = maxf(k, 0.05)
		f[0].speed_scale = lerpf(0.6, 1.0, k)
		if k <= 0.0 and f[0].emitting:
			f[0].emitting = false
		if f[2] > BURN + 2.0:
			f[0].queue_free()
			f[1].queue_free()
			fires.remove_at(i)
