class_name WaterMain
extends Node3D
## The water main under one east-west street (along x; the node sits on the middle of that street). Where a hole cuts it, both open ends spray
## water, and the hole (or the subway tunnel, once that is open) slowly fills up.

signal burst(pos: Vector3)

const Y := -2.3
const Z := 2.4
const R := 0.55
const SEG := 2.0
const END := 272.0
const MAX_JETS := 6
const C_PIPE := Color(0.13, 0.42, 0.78)

var segs: Array = []             # 0 untouched (not even drawn), StaticBody3D, or null when gone
var jets: Array = []             # [drops, x, direction, mist, age]
var pools: Array = []            # {mesh, top, rate, floor, low: falls down to there, v: how fast}
var mist: Mesh                   # soft round sprite, set by the scene
var splashes := 0
var _splash_live := 0
var _splash_mat: ParticleProcessMaterial      # kept for the whole game, like BlastFx._mats
var _splash_drop: SphereMesh
var _tunnel_pool := false
var _water: ShaderMaterial
var _drop_mat: StandardMaterial3D

func _ready() -> void:
	_water = ShaderMaterial.new()
	_water.shader = load("res://scripts/pool.gdshader")
	_drop_mat = StandardMaterial3D.new()
	_drop_mat.albedo_color = Color(0.88, 0.95, 1.0, 0.75)
	_drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_mat.vertex_color_use_as_albedo = true
	_drop_mat.roughness = 0.2
	_drop_mat.emission_enabled = true
	_drop_mat.emission = Color(0.55, 0.68, 0.78)
	_drop_mat.emission_energy_multiplier = 0.35
	_splash_mat = ParticleProcessMaterial.new()
	_splash_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_splash_mat.emission_ring_axis = Vector3.UP
	_splash_mat.emission_ring_radius = 0.7
	_splash_mat.emission_ring_inner_radius = 0.2
	_splash_mat.emission_ring_height = 0.1
	_splash_mat.direction = Vector3.UP
	_splash_mat.spread = 28.0
	_splash_mat.initial_velocity_min = 2.0
	_splash_mat.initial_velocity_max = 5.5
	_splash_mat.gravity = Vector3(0, -Matter.G, 0)
	_splash_mat.scale_min = 0.5
	_splash_mat.scale_max = 1.4
	_splash_drop = SphereMesh.new()
	_splash_drop.radius = 0.09
	_splash_drop.height = 0.22
	_splash_drop.radial_segments = 5
	_splash_drop.rings = 2
	_splash_drop.material = _drop_mat
	for i in int(END * 2.0 / SEG):
		segs.append(0)

static func _x(i: int) -> float:
	return -END + (i + 0.5) * SEG

func _build(i: int) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = R
	cy.height = SEG
	cs.shape = cy
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = _pipe_mesh(i % 3 == 0)
	b.add_child(mi)
	add_child(b)
	b.position = Vector3(_x(i), Y, Z)
	b.rotation.z = PI * 0.5
	segs[i] = b

## Draws the middle of it, for somebody who looks under the street.
func reveal(half: float) -> void:
	for i in segs.size():
		if segs[i] is int and absf(_x(i)) < half:
			_build(i)

static func _pipe_mesh(flange: bool) -> ArrayMesh:
	return MeshUtil.cached("pipe_%s" % flange, func(st: SurfaceTool):
		_tube(st, -SEG * 0.5, SEG * 0.5, R, C_PIPE)
		_tube(st, -SEG * 0.5, SEG * 0.5, R * 0.8, Color(0.06, 0.12, 0.2))
		if flange:
			_tube(st, -0.12, 0.12, R + 0.14, C_PIPE.darkened(0.25)))

static func _tube(st: SurfaceTool, y0: float, y1: float, r: float, col: Color) -> void:
	for i in 14:
		var a0 := i / 14.0 * TAU
		var a1 := (i + 1) / 14.0 * TAU
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		st.set_color(col)
		for v in [[d0, y0], [d1, y1], [d1, y0], [d0, y0], [d0, y1], [d1, y1]]:
			st.set_normal(v[0])
			st.add_vertex(v[0] * r + Vector3(0, v[1], 0))

## A new hole at `c`. Returns loose bits of pipe. `tunnel_open`: the water can run into the subway. `slid`: no blast, the sides came in.
func blast(c: Vector3, r: float, tunnel_open: bool, solid: Callable, slid := false) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	var hit := false
	c -= global_position
	var floor_y := c.y - 0.5         # the real bottom of the hole
	while floor_y > DigTerrain.Y0 and not solid.call(global_position + Vector3(c.x, floor_y - 0.5, c.z)):
		floor_y -= 0.5
	for p in pools:
		var m: MeshInstance3D = p.mesh
		var half: Vector2 = m.mesh.size * 0.5
		if p.top == -INF or absf(m.position.x - c.x) > half.x + r * 0.7 or absf(m.position.z - c.z) > half.y + r * 0.7:
			continue
		if half.y > 30.0:            # the tunnel: runs out through a hole in its floor
			if floor_y < Subway.FLOOR_Y - 1.0:
				p.top = -INF
			continue
		if not slid and m.position.y > c.y - r and m.position.y < c.y + r * 2.0:      # the blast throws some of it up
			splash(m.global_position, clampf(r * 0.4, 1.2, 4.0))
		if floor_y < DigTerrain.LAVA:      # it boils away
			p.top = -INF
			continue
		if floor_y > p.floor - 0.4:
			continue
		var deep: float = maxf(m.position.y - p.floor, 0.0)
		p.floor = floor_y            # the same water, further down
		p.low = floor_y + clampf(deep * 0.7, 0.2, r * 0.6)
		p.top = maxf(minf(floor_y + r * 0.62, -1.4), p.low)
	if absf(c.z - Z) > r * 2.4:
		return out
	for i in range(maxi(floori((c.x - r * 2.4 + END) / SEG), 0), mini(ceili((c.x + r * 2.4 + END) / SEG), segs.size())):
		if segs[i] == null:
			continue
		if segs[i] is int:
			_build(i)
		var s: StaticBody3D = segs[i]
		var off := s.position - c
		off.y /= DigTerrain.DEPTH
		# gone inside the blast, and where nothing but air is left around it
		var bare: bool = off.length() < r * 1.4 and not solid.call(s.global_position + Vector3(0, -1.2, 0)) and not solid.call(s.global_position + Vector3(0, 1.0, 0))
		if off.length() > r * 0.9 and not bare:
			continue
		hit = true
		segs[i] = null
		var p := RigidBody3D.new()
		p.mass = 3.0
		var cs := CollisionShape3D.new()
		var cy := CapsuleShape3D.new()
		cy.radius = R
		cy.height = SEG
		cs.shape = cy
		p.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = _pipe_mesh(i % 3 == 0)
		p.add_child(mi)
		add_child(p)
		p.global_transform = s.global_transform
		var dir := (s.position - c + Vector3(0, r * 0.5, 0)).normalized()
		p.linear_velocity = dir * (5.0 + r * 0.7)
		p.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
		out.append(p)
		s.queue_free()
	if hit:
		_refresh_jets()
		burst.emit(global_position + Vector3(c.x, Y, Z))
	if hit or (tunnel_open and not jets.is_empty()):
		if tunnel_open:
			if not _tunnel_pool:
				_tunnel_pool = true
				for p in pools:      # the holes drain into the tunnel
					p.top = -INF
				_pool(Vector3(0, 0, 0), Vector2(16.4, 120), Subway.FLOOR_Y + 0.05, Subway.FLOOR_Y + 1.5, 0.05)
			if absf(c.x) < r + 3.0:
				_pool(c, Vector2(r, r) * 2.3, Subway.FLOOR_Y + 0.05, Subway.FLOOR_Y + 1.5, 0.05)
		elif hit and floor_y > DigTerrain.LAVA:
			_pool(c, Vector2(r, r) * 2.4, floor_y + 0.1, minf(floor_y + r * 0.62, -1.4), 0.16)
	return out

## [torn pieces, the water that stood in the holes, has it run into the tunnel]
func resume(d: Array) -> void:
	for i in d[0]:
		if segs[i] is Node:
			segs[i].queue_free()
		segs[i] = null
	for q: Array in d[1]:
		_pool(q[0], q[1], q[0].y, q[2], q[3])
		var p: Dictionary = pools.back()
		p.mesh.position = q[0]
		p.mesh.mesh.size = q[1]
		p.top = q[2]
		p.floor = q[4]
		p.low = q[5]
	_tunnel_pool = d[2]
	_refresh_jets()

## New pipe within `r` of `c`; the water that stood in the hole is pumped out.
func mend(c: Vector3, r: float) -> bool:
	c -= global_position
	var any := false
	if absf(c.z - Z) < r:
		for i in segs.size():
			if segs[i] == null and absf(_x(i) - c.x) < r:
				segs[i] = 0
				any = true
	if any:
		_refresh_jets()
	for i in range(pools.size() - 1, -1, -1):
		var m: MeshInstance3D = pools[i].mesh
		if absf(m.position.x - c.x) < r and absf(m.position.z - c.z) < r + 4.0:
			any = true
			m.queue_free()
			pools.remove_at(i)
	if pools.is_empty():
		_tunnel_pool = false
	return any

func _pool(c: Vector3, size: Vector2, y: float, top: float, rate: float) -> void:
	for p in pools:              # a hole beside one that has water in it already: the same water spreads
		var m: MeshInstance3D = p.mesh
		var half: Vector2 = m.mesh.size * 0.5
		if p.top == -INF or half.y > 30.0 or size.y > 60.0 or absf(m.position.x - c.x) > half.x + size.x * 0.3 or absf(m.position.z - c.z) > half.y + size.y * 0.3:
			continue
		var box := Rect2(Vector2(m.position.x, m.position.z) - half, half * 2.0).merge(Rect2(Vector2(c.x, c.z) - size * 0.5, size))
		m.mesh.size = box.size
		m.position.x = box.get_center().x
		m.position.z = box.get_center().y
		p.top = maxf(p.top, top) if y > p.floor + 1.0 else p.top
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	pm.material = _water
	mi.mesh = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = Vector3(c.x, y + pools.size() * 0.004 + fposmod(position.z, 7.0) * 0.001, c.z)
	pools.append({"mesh": mi, "top": top, "rate": rate, "floor": y - 0.1, "low": INF, "v": 0.0})

## A body that dives through a water surface this tick splashes and is slowed down. Returns true if so.
func dip(b: RigidBody3D, dt: float) -> bool:
	var v := b.linear_velocity
	if v.y > -2.5:
		return false
	var p := b.global_position - Vector3(0, 0.45, 0)      # its lower side meets the water first
	for w in pools:
		var s: Vector3 = w.mesh.global_position
		if p.y > s.y or p.y - v.y * dt <= s.y:
			continue
		var half: Vector2 = w.mesh.mesh.size * 0.5
		if absf(p.x - s.x) < half.x and absf(p.z - s.z) < half.y:
			b.linear_velocity = v * 0.55
			splash(Vector3(p.x, s.y, p.z), clampf(-v.y / 9.0 * pow(b.mass, 0.25), 0.4, 2.2))
			return true
	return false

func splash(at: Vector3, power: float) -> void:
	splashes += 1
	if _splash_live >= 10:
		return
	_splash_live += 1
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = int(24 + 34 * power)
	p.lifetime = 1.1
	p.draw_pass_1 = _splash_drop
	p.process_material = _splash_mat
	p.speed_scale = 1.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 14, 16))
	p.scale = Vector3.ONE * power
	add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(func(): _splash_live -= 1)
	p.finished.connect(p.queue_free)

func _process(dt: float) -> void:
	for j in jets:      # full pressure when it bursts, then the main runs low
		j[4] += dt
		var full := lerpf(1.0, 0.3, smoothstep(2.0, 7.0, j[4]))
		for k in [0, 3]:
			j[k].amount_ratio = full
			j[k].process_material.initial_velocity_max = lerpf(9.0, 15.5, full)
			j[k].process_material.initial_velocity_min = lerpf(7.5, 12.0, full)
	for i in range(pools.size() - 1, -1, -1):
		var p: Dictionary = pools[i]
		var y: float = p.mesh.position.y
		if p.top == -INF:
			p.mesh.position.y = y - dt * 1.5
			if y < maxf(p.floor - 0.3, DigTerrain.Y0):      # gone
				if p.mesh.mesh.size.y > 60.0:
					_tunnel_pool = false
				p.mesh.queue_free()
				pools.remove_at(i)
		elif p.low < y:              # it falls to the new bottom of the hole
			p.v += 9.8 * dt
			p.mesh.position.y = maxf(y - p.v * dt, p.low)
			if p.mesh.position.y <= p.low:
				splash(p.mesh.global_position, clampf(p.v * 0.25, 0.6, 3.0))
				p.v = 0.0
				p.low = INF
		else:
			p.mesh.position.y = minf(y + p.rate * dt, maxf(p.top, y))

## Every end of pipe that looks into a gap sprays (the widest-apart ones when there are many).
func _refresh_jets() -> void:
	var ends := []
	for i in segs.size() - 1:
		if (segs[i] == null) != (segs[i + 1] == null):
			var x := -END + (i + 1) * SEG
			ends.append([x, 1.0 if segs[i] != null else -1.0])
	for j in range(jets.size() - 1, -1, -1):
		if not ends.any(func(e): return e[0] == jets[j][1] and e[1] == jets[j][2]):
			jets[j][0].emitting = false
			jets[j][3].emitting = false
			for d: Node in [jets[j][0], jets[j][3]]:
				get_tree().create_timer(3.0).timeout.connect(d.queue_free)
			jets.remove_at(j)
	for e in ends:
		if jets.size() >= MAX_JETS:
			break
		if not jets.any(func(j): return j[1] == e[0] and j[2] == e[1]):
			var n := _jet(e[0], e[1])
			jets.append([n[0], e[0], e[1], n[1], 0.0])

func _jet(x: float, dir: float) -> Array:
	var p := _spray(dir, 800, 2.0, 2.6, 15.5, 0.7, 1.4, 0.8, 1.7, Color(0.80, 0.92, 1.0, 0.95))
	var m := SphereMesh.new()
	m.radius = 0.055
	m.height = 0.5
	m.radial_segments = 5
	m.rings = 2
	m.material = _drop_mat
	p.draw_pass_1 = m
	p.process_material.particle_flag_align_y = true
	add_child(p)
	p.position = Vector3(x + dir * 0.2, Y, Z)
	var q := _spray(dir, 70, 2.0, 3.5, 14.0, 0.3, 0.5, 0.8, 2.4, Color(0.90, 0.96, 1.0, 0.55))     # white water and mist
	q.draw_pass_1 = mist
	add_child(q)      # not under p: nested emitters end up spraying from the origin
	q.position = p.position
	return [p, q]

func _spray(dir: float, amount: int, life: float, spread: float, speed: float, s0: float, s1: float, grow0: float, grow1: float, col: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.visibility_aabb = AABB(Vector3(-20, -15, -20), Vector3(40, 35, 40))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = R * 0.6
	pm.direction = Vector3(dir * 0.17, 1.0, 0.0)
	pm.spread = spread
	pm.initial_velocity_min = speed * 0.72
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -Matter.G, 0)
	pm.scale_min = s0
	pm.scale_max = s1
	var cv := Curve.new()
	cv.max_value = 4.0
	cv.add_point(Vector2(0, grow0))
	cv.add_point(Vector2(1, grow1))
	var ct := CurveTexture.new()
	ct.curve = cv
	pm.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.6, Color(1, 1, 1, col.a * 0.7))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	return p
