class_name BlastFx
extends Node3D
## Dirt fountain, dust clouds and flying rubble of a ground blast.

const MAX_CHUNKS := 170
const C_ASPHALT := Color(0.20, 0.21, 0.24)
const C_BASE := Color(0.55, 0.52, 0.48)

var chunks: Array[RigidBody3D] = []
var _mats := {}
var _smoke: StandardMaterial3D
var puff_mesh: QuadMesh
var _clod: ArrayMesh
var _clod_mat: StandardMaterial3D

func _ready() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.75))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.5))
	g.add_point(0.7, Color(1, 1, 1, 0.12))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	_smoke = StandardMaterial3D.new()
	_smoke.albedo_texture = gt
	_smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke.vertex_color_use_as_albedo = true
	_smoke.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_smoke.billboard_keep_scale = true
	_smoke.proximity_fade_enabled = true
	_smoke.proximity_fade_distance = 0.6
	puff_mesh = QuadMesh.new()
	puff_mesh.size = Vector2(2, 2)
	puff_mesh.material = _smoke
	_clod_mat = StandardMaterial3D.new()
	_clod_mat.vertex_color_use_as_albedo = true
	_clod_mat.vertex_color_is_srgb = true
	_clod_mat.roughness = 1.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prism(st, [Vector2(0.16, 0.02), Vector2(0.05, 0.15), Vector2(-0.12, 0.1), Vector2(-0.15, -0.07), Vector2(0.03, -0.16)], 0.1, 0.0, Color.WHITE, 1.0, 0.6)
	_prism(st, [Vector2(0.16, 0.02), Vector2(0.05, 0.15), Vector2(-0.12, 0.1), Vector2(-0.15, -0.07), Vector2(0.03, -0.16)], 0.0, -0.1, Color.WHITE, 0.6)
	st.set_material(_clod_mat)
	_clod = st.commit()

## Dust does not shine: at night it is only as bright as the street around it.
func set_night(n: float) -> void:
	_smoke.albedo_color = Color.WHITE.lerp(Color(0.17, 0.19, 0.27), n)

func _burst(pos: Vector3, mesh: Mesh, amount: int, life: float, pm: ParticleProcessMaterial, explosive := 0.95) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = explosive
	p.randomness = 0.4
	p.draw_pass_1 = mesh
	p.process_material = pm
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-60, -25, -60), Vector3(120, 110, 120))
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)

static func _fade(col: Color, a: float, late: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(col, 0.0))
	g.set_color(1, Color(late, 0.0))
	g.add_point(0.06, Color(col, a))
	g.add_point(0.5, Color(col.lerp(late, 0.6), a * 0.6))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

static func _grow(from: float, to: float) -> CurveTexture:
	var c := Curve.new()
	c.max_value = maxf(from, to)
	c.add_point(Vector2(0, from))
	c.add_point(Vector2(0.25, lerpf(from, to, 0.6)))
	c.add_point(Vector2(1, to))
	var t := CurveTexture.new()
	t.curve = c
	return t

func prepare(r: float) -> void:
	if not _mats.has(r):
		_mats[r] = _blast_materials(r)

## `deep`: metres below the street. Down there no dust rolls along the road: it all comes up through the mouth of the hole.
func ground_blast(pos: Vector3, r: float, deep := 0.0) -> void:
	# The settings are built once per size and kept: freeing them also broke other particles that
	# share the same shader (the water mist collapsed into a white ball).
	prepare(r)
	var m: Array = _mats[r]
	_burst(pos, _clod, int(200 + r * 45), 4.0, m[0])
	_burst(pos, puff_mesh, 90, 4.6, m[1], 0.8)
	if deep < r * 0.5:
		_burst(pos + Vector3.UP * 0.6, puff_mesh, 130, 4.2, m[2], 0.95)
	else:
		get_tree().create_timer(minf(deep / 45.0, 0.8), false, true).timeout.connect(func():
			_burst(pos + Vector3.UP * deep * 0.8, puff_mesh, 70, 4.6, m[1], 0.7))

static func _blast_materials(r: float) -> Array:
	# clods of earth thrown high
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = r * 0.4
	pm.direction = Vector3.UP
	pm.spread = 34.0
	pm.initial_velocity_min = 5.0 + r
	pm.initial_velocity_max = 13.0 + r * 2.1
	pm.gravity = Vector3(0, -Matter.G, 0)
	pm.angle_max = 360.0
	pm.angular_velocity_min = -500.0
	pm.angular_velocity_max = 500.0
	pm.scale_min = 0.5
	pm.scale_max = 1.2 + r * 0.12
	pm.particle_flag_rotate_y = false
	var g := Gradient.new()
	g.set_color(0, Color(0.36, 0.24, 0.16))
	g.set_color(1, Color(0.24, 0.25, 0.28))
	g.add_point(0.5, Color(0.58, 0.38, 0.24))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	# a brown column shooting up
	var up := ParticleProcessMaterial.new()
	up.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	up.emission_sphere_radius = r * 0.45
	up.direction = Vector3.UP
	up.spread = 16.0
	up.initial_velocity_min = r * 0.6
	up.initial_velocity_max = 5.0 + r * 3.0
	up.damping_min = 3.0
	up.damping_max = 6.0
	up.gravity = Vector3(0, -1.2, 0)
	up.angle_max = 360.0
	up.scale_curve = _grow(r * 0.12, r * 0.42)
	up.color_ramp = _fade(Color(0.42, 0.32, 0.24), 0.8, Color(0.66, 0.60, 0.53))
	# dust rolling out along the street
	var ring := ParticleProcessMaterial.new()
	ring.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ring.emission_ring_axis = Vector3.UP
	ring.emission_ring_radius = r * 1.1
	ring.emission_ring_inner_radius = r * 0.7
	ring.emission_ring_height = 0.5
	ring.direction = Vector3.UP
	ring.spread = 30.0
	ring.initial_velocity_min = 0.3
	ring.initial_velocity_max = 1.6
	ring.radial_velocity_min = r * 0.9
	ring.radial_velocity_max = r * 1.5
	var slow := Curve.new()
	slow.add_point(Vector2(0, 1))
	slow.add_point(Vector2(0.35, 0.25))
	slow.add_point(Vector2(1, 0.05))
	var st := CurveTexture.new()
	st.curve = slow
	ring.radial_velocity_curve = st
	ring.gravity = Vector3(0, 0.3, 0)
	ring.angle_max = 360.0
	ring.scale_curve = _grow(r * 0.1, r * 0.34)
	ring.color_ramp = _fade(Color(0.72, 0.66, 0.58), 0.5, Color(0.80, 0.76, 0.70))
	return [pm, up, ring]

## Slabs of road tilted up around the hole, and lumps of road and earth flying out of it.
## `kind`: Callable(Vector3) -> int   0 road, 1 pavement, 2 lawn
## `edge`: Callable(angle) -> metres to the edge of the hole that way
func rubble(c: Vector3, r: float, kind: Callable, solid: Callable, edge := Callable()) -> void:
	# broken plates left hanging around the edge
	var n := int(TAU * r / 1.7)
	for i in n:
		var a := (i + randf_range(-0.25, 0.25)) / n * TAU
		var rad: float = (edge.call(a) if edge.is_valid() else r) + r * randf_range(-0.02, 0.2)
		var p := Vector3(c.x + cos(a) * rad, 0, c.z + sin(a) * rad)
		var k: int = kind.call(p)
		if k == 2 or randf() < 0.12 or not solid.call(p + Vector3(0, -1, 0)):
			continue
		var s := Vector3(randf_range(1.5, 2.9), 0.36, randf_range(1.4, 2.6)) * clampf(r / 6.0, 0.6, 1.25)
		s.y = 0.36
		var b := _chunk(s, k, true)
		b.position = p + Vector3(0, 0.75 + r * 0.05, 0)
		var out := Vector3(cos(a), 0, sin(a))
		b.basis = Basis(out.cross(Vector3.UP).normalized(), randf_range(0.15, 0.6)) * Basis(Vector3.UP, randf() * TAU)
		b.linear_velocity = out * randf_range(0.5, 2.0) + Vector3.UP * randf_range(0.5, 3.0)
	for i in int(8 + r * 3.2):
		var a := randf() * TAU
		var rad := r * sqrt(randf()) * 0.75
		var p := Vector3(c.x + cos(a) * rad, 0.8 + randf() * 1.5, c.z + sin(a) * rad)
		var k: int = kind.call(p)
		var paved := k < 2 and randf() < 0.6
		var s := Vector3(randf_range(0.7, 1.9), 0.36, randf_range(0.7, 1.7)) if paved else Vector3.ONE * randf_range(0.5, 1.2) * Vector3(1.2, 0.8, 1.0)
		var b := _chunk(s, k, paved)
		b.position = p
		b.basis = Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, 0))
		var f := 1.0 - rad / r * 0.5
		b.linear_velocity = Vector3(cos(a), 0, sin(a)) * randf_range(2.0, 6.0 + r * 0.8) + Vector3.UP * randf_range(5.0, 9.0 + r * 1.5) * f
		b.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	while chunks.size() > MAX_CHUNKS:
		var old: RigidBody3D = chunks.pop_front()
		if is_instance_valid(old):
			old.queue_free()

## Rubble right under a bomb is ground to dust: a hole does not fill up with it.
func grind(c: Vector3, r: float) -> void:
	for b in chunks.duplicate():
		if is_instance_valid(b) and b.global_position.distance_to(c) < r * 0.95 and randf() < 0.85:
			chunks.erase(b)
			b.queue_free()

## Deep down there is only rock to throw about.
func stones(c: Vector3, r: float, deep: float) -> void:
	for i in int(10 + r * 2.5):
		var a := randf() * TAU
		var rad := r * sqrt(randf()) * 0.6
		var b := _chunk(Vector3(randf_range(0.7, 1.9), randf_range(0.6, 1.5), randf_range(0.7, 1.7)), 3 if deep > 11.0 else 2, false, deep)
		b.position = c + Vector3(cos(a) * rad, 0.8 + randf() * 1.5, sin(a) * rad)
		b.basis = Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, 0))
		b.linear_velocity = Vector3(cos(a), 0, sin(a)) * randf_range(1.0, 3.0 + r * 0.35) + Vector3.UP * randf_range(6.0, 11.0 + r * 1.3)
		b.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	while chunks.size() > MAX_CHUNKS:
		var old: RigidBody3D = chunks.pop_front()
		if is_instance_valid(old):
			old.queue_free()

func _chunk(s: Vector3, k: int, paved: bool, deep := 0.0) -> RigidBody3D:
	# a few sizes only, so the meshes are shared
	s = Vector3(snappedf(s.x, 0.3), snappedf(s.y, 0.12), snappedf(s.z, 0.3)).max(Vector3.ONE * 0.3)
	var b := RigidBody3D.new()
	b.angular_damp = 0.6
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	b.add_child(cs)
	Matter.make(b, "asphalt" if paved else ("stone" if k == 3 else "earth"))
	var mi := MeshInstance3D.new()
	var v := randi() % 3
	mi.mesh = _slab(s, k, v) if paved else (_rock(s, v, clampi(int((deep - 11.0) / 10.0), 0, 3)) if k == 3 else _lump(s, v))
	b.add_child(mi)
	add_child(b)
	chunks.append(b)
	return b

## A jagged plate of road (or pavement) with its gravel bed stuck to the bottom.
static func _slab(s: Vector3, k: int, v: int) -> ArrayMesh:
	return MeshUtil.cached("slabbit_%s_%d_%d" % [s, k, v], func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = v + 5
		var ring := []
		var n := 7
		for i in n:
			var a := (i + rng.randf_range(-0.3, 0.3)) / n * TAU
			var d := Vector2(cos(a), sin(a))
			var q := 1.0 / maxf(absf(d.x), absf(d.y)) * rng.randf_range(0.82, 1.0)
			ring.append(Vector2(d.x * s.x, d.y * s.z) * 0.5 * q)
		var top := C_ASPHALT if k == 0 else Color(0.70, 0.69, 0.67)
		_prism(st, ring, s.y * 0.5, -s.y * 0.05, top, 1.0)
		_prism(st, ring, -s.y * 0.05, -s.y * 0.5, C_BASE, 0.9))

static func _lump(s: Vector3, v: int) -> ArrayMesh:
	return MeshUtil.cached("lump_%s_%d" % [s, v], func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = v + 31
		var ring := []
		for i in 6:
			var a := (i + rng.randf_range(-0.3, 0.3)) / 6.0 * TAU
			ring.append(Vector2(cos(a) * s.x, sin(a) * s.z) * 0.5 * rng.randf_range(0.8, 1.05))
		var col: Color = [Color(0.36, 0.24, 0.16), Color(0.54, 0.35, 0.22), Color(0.60, 0.59, 0.58)][v]
		_prism(st, ring, s.y * 0.5, 0.0, col, 1.0, 0.6)
		_prism(st, ring, 0.0, -s.y * 0.5, col.darkened(0.12), 0.65))

## A split block of the layer it comes from (see soil.gdshader).
static func _rock(s: Vector3, v: int, layer: int) -> ArrayMesh:
	return MeshUtil.cached("rock_%s_%d_%d" % [s, v, layer], func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = v + 71
		var ring := []
		for i in 5:
			var a := (i + rng.randf_range(-0.35, 0.35)) / 5.0 * TAU
			ring.append(Vector2(cos(a) * s.x, sin(a) * s.z) * 0.55 * rng.randf_range(0.75, 1.05))
		var col: Color = [Color(0.56, 0.56, 0.58), Color(0.50, 0.42, 0.37), Color(0.36, 0.40, 0.47), Color(0.26, 0.25, 0.28)][layer]
		_prism(st, ring, s.y * 0.5, -s.y * 0.1, col, 1.0, 0.8)
		_prism(st, ring, -s.y * 0.1, -s.y * 0.5, col.darkened(0.15), 0.8))

## y0 top, y1 bottom; `low` scales the outline at the bottom, `high` at the top.
static func _prism(st: SurfaceTool, ring: Array, y0: float, y1: float, col: Color, low: float, high := 1.0) -> void:
	var n := ring.size()
	for i in n:
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % n]
		var ta := Vector3(a.x * high, y0, a.y * high)
		var tb := Vector3(b.x * high, y0, b.y * high)
		var ba := Vector3(a.x * low, y1, a.y * low)
		var bb := Vector3(b.x * low, y1, b.y * low)
		_face(st, [Vector3(0, y0, 0), ta, tb], Vector3.UP, col)
		_face(st, [Vector3(0, y1, 0), ba, bb], Vector3.DOWN, col.darkened(0.1))
		var out := Vector3(a.x + b.x, 0, a.y + b.y)
		_face(st, [ta, ba, bb], out, col.darkened(0.08))
		_face(st, [ta, bb, tb], out, col.darkened(0.08))

static func _face(st: SurfaceTool, t: Array, out: Vector3, col: Color) -> void:
	var nrm: Vector3 = (t[1] - t[0]).cross(t[2] - t[0]).normalized()
	if nrm.dot(out) > 0.0:         # clockwise seen from outside
		t = [t[0], t[2], t[1]]
	else:
		nrm = -nrm
	for v in t:
		st.set_color(col)
		st.set_normal(nrm)
		st.add_vertex(v)
