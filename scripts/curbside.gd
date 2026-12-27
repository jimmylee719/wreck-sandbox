class_name Curbside
extends Node3D
## What stands along the kerb (C36): hydrants, litter bins, letter boxes, news boxes and cycle racks; the walk / don't
## walk signs; steam that comes out of the manholes. A hydrant that is knocked over sprays until the works crew comes.

const AT := 6.5                  # from the middle of the street
const MANHOLE := Vector2(1.25, 24.0)      # across the street, along it from the crossing (as in soil.gdshader)
const MAX_JETS := 5

static var hydrants: Array[Vector3] = []

var scene: Node
var jets: Array = []             # {item, spray, mist, pool, sound, age}
var _items: Array[Scenery.Item] = []
var _steam: Array[GPUParticles3D] = []
var _man: MultiMesh
var _hand: MultiMesh
var _said: PackedInt32Array = []
var _tick := 0

# ---------------------------------------------------------------- where it stands (before the city is built)

static func plan() -> void:
	hydrants = []
	var taken: Array[Vector3] = []
	for b in City.buildings.slice(0, City.in_town_count):
		if b.out != Vector3.ZERO:
			taken.append(b.door + b.out * 2.5)
	for s in City.stations:
		taken.append(s.at + s.out * 3.0)
	for s in Daily.stops:
		taken.append(s[0] + Traffic.right(s[1]) * (AT - Traffic.LANE))
	var n := 0
	for i in range(-City.R, City.R + 1):
		for k in range(-City.R, City.R):
			for d: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
				var from := Vector3(k, 0, i) * City.BLOCK if d == Vector3.RIGHT else Vector3(i, 0, k) * City.BLOCK
				for s: float in [-1.0, 1.0]:
					n += 1
					var out := Traffic.right(d) * s
					var yaw := atan2(out.x, out.z)
					for w in [["hydrant", [19.0, 24.5, 30.5]], ["bin", [12.9, 49.5]], [["mailbox", "news", "rack", "rack"][n % 4], [38.0, 43.5, 29.0]]]:
						for u: float in w[1]:
							var p: Vector3 = from + d * u + out * AT
							if taken.any(func(q): return q.distance_to(p) < 2.6) or Railway.blocked(p.x, p.z, 0.8) or Metro.blocked(p.x, p.z, 1.2) or City.lamps.any(func(l): return l[0].distance_to(p) < 1.3) or City.street_trees.any(func(t): return t.distance_to(p) < 1.3):
								continue
							Daily._thing(w[0], p, yaw)
							taken.append(p)
							if w[0] == "hydrant":
								hydrants.append(p)
							break

static func props() -> Dictionary:
	var got := {}
	got["hydrant"] = func(st: SurfaceTool):
		var c := Color(0.80, 0.15, 0.11)
		var cap := Color(0.86, 0.87, 0.88)
		MeshUtil.add_box(st, Vector3(0, 0.05, 0), Vector3(0.36, 0.10, 0.36), c.darkened(0.25))
		for k in 3:
			MeshUtil.add_box(st, Vector3(0, 0.38, 0), Vector3(0.20, 0.60, 0.23), c, Basis(Vector3.UP, k * PI / 3.0))
			MeshUtil.add_box(st, Vector3(0, 0.70, 0), Vector3(0.24, 0.06, 0.28), c.darkened(0.15), Basis(Vector3.UP, k * PI / 3.0))
			MeshUtil.add_box(st, Vector3(0, 0.77, 0), Vector3(0.15, 0.10, 0.17), c, Basis(Vector3.UP, k * PI / 3.0))
		MeshUtil.add_box(st, Vector3(0, 0.85, 0), Vector3(0.07, 0.07, 0.07), cap)
		for x: float in [-0.17, 0.17]:
			MeshUtil.add_box(st, Vector3(x, 0.52, 0), Vector3(0.12, 0.13, 0.13), cap)
		MeshUtil.add_box(st, Vector3(0, 0.46, -0.17), Vector3(0.18, 0.18, 0.12), cap)
	got["bin"] = func(st: SurfaceTool):
		var c := Color(0.16, 0.34, 0.24)
		MeshUtil.add_box(st, Vector3(0, 0.45, 0), Vector3(0.40, 0.74, 0.40), Color(0.10, 0.11, 0.12))
		for k in 5:
			for s: float in [-0.23, 0.23]:
				MeshUtil.add_box(st, Vector3((k - 2) * 0.105, 0.46, s), Vector3(0.05, 0.82, 0.03), c)
				MeshUtil.add_box(st, Vector3(s, 0.46, (k - 2) * 0.105), Vector3(0.03, 0.82, 0.05), c)
		for y: float in [0.08, 0.88]:
			MeshUtil.add_box(st, Vector3(0, y, 0), Vector3(0.50, 0.06, 0.50), c)
		MeshUtil.add_box(st, Vector3(0.06, 0.93, 0.03), Vector3(0.18, 0.14, 0.15), Color(0.92, 0.92, 0.88), Basis(Vector3.UP, 0.5))
		MeshUtil.add_box(st, Vector3(-0.10, 0.92, -0.07), Vector3(0.12, 0.13, 0.12), Color(0.85, 0.50, 0.22), Basis(Vector3.UP, 1.0))
	got["mailbox"] = func(st: SurfaceTool):
		var c := Color(0.13, 0.28, 0.56)
		for x: float in [-0.22, 0.22]:
			for z: float in [-0.20, 0.20]:
				MeshUtil.add_box(st, Vector3(x, 0.12, z), Vector3(0.07, 0.24, 0.07), c.darkened(0.2))
		MeshUtil.add_box(st, Vector3(0, 0.68, 0), Vector3(0.56, 0.92, 0.52), c)
		for k in 3:
			MeshUtil.add_box(st, Vector3(0, 1.17 + k * 0.05, 0), Vector3(0.56, 0.06, 0.48 - k * 0.13), c.lightened(0.04 * k))
		MeshUtil.add_box(st, Vector3(0, 1.08, 0.27), Vector3(0.40, 0.10, 0.03), c.darkened(0.4))
		MeshUtil.add_box(st, Vector3(0, 0.70, 0.27), Vector3(0.24, 0.30, 0.02), Color(0.93, 0.93, 0.90))
	got["news"] = func(st: SurfaceTool):
		for k in 3:
			var c: Color = [Color(0.86, 0.22, 0.16), Color(0.95, 0.72, 0.16), Color(0.16, 0.46, 0.66)][k]
			var x := (k - 1) * 0.50
			MeshUtil.add_box(st, Vector3(x, 0.20, 0), Vector3(0.12, 0.40, 0.12), Color(0.2, 0.2, 0.22))
			MeshUtil.add_box(st, Vector3(x, 0.74, 0), Vector3(0.44, 0.68, 0.40), c)
			MeshUtil.add_box(st, Vector3(x, 0.84, 0.205), Vector3(0.34, 0.36, 0.02), Color(0.93, 0.93, 0.90))
			MeshUtil.add_box(st, Vector3(x, 0.93, 0.218), Vector3(0.28, 0.08, 0.01), Color(0.15, 0.15, 0.17))
	got["rack"] = func(st: SurfaceTool):      # with two bicycles locked to it
		for k in 3:
			var x := (k - 1) * 0.72
			for z: float in [-0.32, 0.32]:
				MeshUtil.add_box(st, Vector3(x, 0.40, z * 0.6), Vector3(0.06, 0.80, 0.06), Color(0.66, 0.68, 0.70))
			MeshUtil.add_box(st, Vector3(x, 0.80, 0), Vector3(0.06, 0.06, 0.44), Color(0.66, 0.68, 0.70))
		for k in 2:
			Fleet.bicycle_into(st, [Color(0.90, 0.55, 0.15), Color(0.25, 0.60, 0.58)][k], Transform3D(Basis(Vector3.UP, 0.0).scaled(Vector3.ONE * 0.72), Vector3((k - 0.5) * 0.72, 0, 0.02)))
	return got

# ---------------------------------------------------------------- the running city

func setup() -> void:
	for i: Scenery.Item in scene.scenery.items:
		if i.mesh == "hydrant":
			_items.append(i)
	var n: int = scene.traffic.signals.size()
	_said.resize(n)
	_said.fill(-9)
	_man = _signs(n, Color(0.95, 0.98, 1.0), func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.115, 0), Vector3(0.06, 0.06, 0.02), Color.WHITE)
		MeshUtil.add_box(st, Vector3(0, 0.03, 0), Vector3(0.09, 0.12, 0.02), Color.WHITE)
		MeshUtil.add_box(st, Vector3(-0.045, -0.085, 0), Vector3(0.04, 0.15, 0.02), Color.WHITE, Basis(Vector3.BACK, -0.35))
		MeshUtil.add_box(st, Vector3(0.045, -0.085, 0), Vector3(0.04, 0.15, 0.02), Color.WHITE, Basis(Vector3.BACK, 0.35))
		MeshUtil.add_box(st, Vector3(0.07, 0.02, 0), Vector3(0.09, 0.03, 0.02), Color.WHITE, Basis(Vector3.BACK, -0.6)))
	_hand = _signs(n, Color(1.0, 0.42, 0.08), func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, -0.06, 0), Vector3(0.17, 0.13, 0.02), Color.WHITE)
		for k in 4:
			MeshUtil.add_box(st, Vector3((k - 1.5) * 0.045, 0.065, 0), Vector3(0.034, 0.13, 0.02), Color.WHITE)
		MeshUtil.add_box(st, Vector3(0.105, -0.03, 0), Vector3(0.034, 0.10, 0.02), Color.WHITE, Basis(Vector3.BACK, -0.5)))
	for i in 6:
		var p := GPUParticles3D.new()
		p.amount = 22
		p.lifetime = 4.2
		p.preprocess = 4.0
		p.local_coords = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 9, 10))
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		p.draw_pass_1 = scene.blast_fx.puff_mesh
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = 0.25
		m.direction = Vector3(0.12, 1, 0.05)
		m.spread = 9.0
		m.initial_velocity_min = 0.8
		m.initial_velocity_max = 1.4
		m.gravity = Vector3(0.10, 0.05, 0.04)
		m.scale_min = 0.5
		m.scale_max = 0.9
		var cv := Curve.new()
		cv.max_value = 3.0
		cv.add_point(Vector2(0, 0.35))
		cv.add_point(Vector2(1, 2.3))
		var ct := CurveTexture.new()
		ct.curve = cv
		m.scale_curve = ct
		var g := Gradient.new()
		g.set_color(0, Color(0.95, 0.96, 0.98, 0.0))
		g.set_color(1, Color(0.95, 0.96, 0.98, 0.0))
		g.add_point(0.15, Color(0.95, 0.96, 0.98, 0.34))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		m.color_ramp = gt
		p.process_material = m
		p.position = Vector3(0, -80, 0)
		add_child(p)
		_steam.append(p)

func _signs(n: int, col: Color, build: Callable) -> MultiMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	build.call(st)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	st.set_material(mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Daily.HIDDEN)
	var mi := MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm

## 0 walk, 1 the hand, 2 nothing (blinking, or no electricity)
func sign_at(d: Vector3, at: Vector3) -> int:
	var t: Traffic = scene.traffic
	if t.dark.has(at):
		return 2
	if t.walk(d, at):
		return 0
	if t.light(d, at) == 0 and fposmod(t.clock, 0.8) < 0.4:      # no longer: whoever is on the road hurries
		return 2
	return 1

func _physics_process(dt: float) -> void:
	_tick += 1
	var t: Traffic = scene.traffic
	var look: Vector3 = scene.people.focus
	for i in range(_tick % 8, t.signals.size(), 8):
		var s: Dictionary = t.signals[i]
		if s.at.distance_squared_to(look) > 40000.0 and _said[i] >= 0:
			continue
		var now := sign_at(s.d, s.at) if s.item.standing() else 2
		if absf(s.item.at.x) < t.cut.x and s.item.at.z > t.cut.y and s.item.at.z < t.cut.z:
			now = 2
		if now == _said[i]:
			continue
		_said[i] = now
		var x := Scenery.xform(s.item) * Transform3D(Basis.IDENTITY, Vector3(0, 2.62, 0.31))
		_man.set_instance_transform(i, x if now == 0 else Daily.HIDDEN)
		_hand.set_instance_transform(i, x if now == 1 else Daily.HIDDEN)
	if _tick % 90 == 0:
		_move_steam(look)
	if _tick % 15 == 0:
		for i in _items:
			if i.body != null and not i.standing() and jets.size() < MAX_JETS and not jets.any(func(j): return j.item == i) and scene.terrain.solid_at(i.at + Vector3(0, -1.0, 0)) and not i.body.has_meta("dry") if is_instance_valid(i.body) else false:
				_burst(i)
	for j in jets.duplicate():
		j.age += dt
		var gone: bool = not scene.terrain.solid_at(j.item.at + Vector3(0, -1.0, 0))      # the pipe itself is gone
		if j.age > 80.0 or gone or j.item.standing():
			j.spray.emitting = false
			j.mist.emitting = false
			if is_instance_valid(j.item.body):
				j.item.body.set_meta("dry", true)
			j.sound.queue_free()
			var tw := create_tween()
			tw.tween_property(j.pool, "scale", Vector3(0.01, 1, 0.01), 14.0)
			for q: Node in [j.spray, j.mist, j.pool]:
				tw.tween_callback(q.queue_free)
			jets.erase(j)
			continue
		var size := minf(0.4 + j.age * 0.22, 3.4)
		j.pool.scale = Vector3(size, 1, size)

## The hydrant is off its pipe: a column of water, a puddle, and people who stop to look.
func _burst(i: Scenery.Item) -> void:
	var w: WaterMain = scene.waters[0]
	var spray: GPUParticles3D = w._spray(0.0, 420, 1.9, 4.0, 13.0, 0.6, 1.2, 0.8, 1.6, Color(0.80, 0.92, 1.0, 0.95))
	var drop := SphereMesh.new()
	drop.radius = 0.05
	drop.height = 0.42
	drop.radial_segments = 5
	drop.rings = 2
	drop.material = w._drop_mat
	spray.draw_pass_1 = drop
	spray.process_material.particle_flag_align_y = true
	spray.process_material.emission_sphere_radius = 0.1
	var mist: GPUParticles3D = w._spray(0.0, 40, 1.8, 5.0, 11.0, 0.25, 0.45, 0.8, 2.4, Color(0.90, 0.96, 1.0, 0.5))
	mist.draw_pass_1 = w.mist
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 24
	disc.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.62, 0.72, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	disc.material = mat
	var pool := MeshInstance3D.new()
	pool.mesh = disc
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for q: Node3D in [spray, mist, pool]:
		add_child(q)
		q.position = i.at + Vector3(0, 0.05, 0)
	var sound: Node = scene.sfx.make_loop("water_jet_loop", pool, -6.0)
	jets.append({"item": i, "spray": spray, "mist": mist, "pool": pool, "sound": sound, "age": 0.0})
	var some := 0
	for p: People.Person in scene.people.list:
		if some < 5 and not p.duty and not p.crossing and p.state in [People.WALK, People.RUN] and p.pos.distance_to(i.at) < 22.0 and p.pos.distance_to(i.at) > 3.0:
			some += 1
			p.fear = i.at
			p.state = People.WATCH
			p.time = 0.0

## It rises from the manholes nearest to the player, most of all when it is cool.
func _move_steam(look: Vector3) -> void:
	var some := 2 if scene.city.hour > 10.0 and scene.city.hour < 17.0 else _steam.size()
	var at: Array[Vector3] = []
	var c := City.crossing_at(look)
	for i in range(-2, 3):
		for k in range(-2, 3):
			var q := (c + Vector3(i, 0, k) * City.BLOCK).round()
			if not City.is_crossing(q) or posmod(roundi(q.x / City.BLOCK) * 3 + roundi(q.z / City.BLOCK), 3) != 0:
				continue
			var p := q + Vector3(MANHOLE.x, 0.02, MANHOLE.y)
			if City.is_crossing(q + Vector3.BACK * City.BLOCK) and not scene.traffic.mess.has(Traffic._square(p)):
				at.append(p)
	at.sort_custom(func(a, b): return a.distance_squared_to(look) < b.distance_squared_to(look))
	for i in _steam.size():
		var want: Vector3 = at[i] if i < mini(some, at.size()) else Vector3(0, -80, 0)
		if _steam[i].position != want:
			if at.slice(0, some).has(_steam[i].position):
				continue
			if at.slice(0, some).all(func(q): return _steam.any(func(s): return s.position == q)):
				want = Vector3(0, -80, 0)
			elif want.y > -1.0 and _steam.any(func(s): return s.position == want):
				want = at.slice(0, some).filter(func(q): return not _steam.any(func(s): return s.position == q))[0]
			_steam[i].position = want
			_steam[i].emitting = want.y > -1.0
			_steam[i].restart()
