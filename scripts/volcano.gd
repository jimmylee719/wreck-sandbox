class_name Volcano
extends Node3D
## The highest mountain of the island has a fire inside (C18c). It can throw stones, pour lava down its slopes and smoke for
## half a minute; then it goes back to sleep and the streams grow dark.

static var TOP := Vector3(-640, 172, -640)
const STREAMS := 6
const LONG := 46                 # slabs to a stream
const SLAB := 7.0

var scene: Node3D
var awake := 0.0
var thrown := 0
var _age := 0.0
var _ask := Vector3.ZERO
var _smoke: CPUParticles3D
var _spray: CPUParticles3D
var _lamp: OmniLight3D
var _lava: MultiMesh
var _hot: ShaderMaterial
var _heat := 0.0
var _flow := 0.0
var _rocks: Array = []           # [node, velocity, does it go for the town?]
var _next := 0.0

func setup() -> void:
	TOP.y = City.height(TOP.x, TOP.z)
	var m := MeshInstance3D.new()
	m.mesh = MeshUtil.cached("crater", func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = 6
		for k in 22:
			var a := k * TAU / 22.0
			var r := 24.0 + rng.randf_range(-1.5, 1.5)
			var q := Vector3(cos(a) * r, 0, sin(a) * r)
			q.y = City.height(TOP.x + q.x, TOP.z + q.z) - TOP.y + 2.0
			Beast.boulder(st, Transform3D(Basis(Vector3.UP, -a), q), Vector3(9.0, rng.randf_range(11.0, 17.0), 9.5), Color(0.33, 0.27, 0.26).lightened(rng.randf_range(0.0, 0.08)), 400 + k, 7)
		Beast.boulder(st, Transform3D(Basis(), Vector3(0, -2.0, 0)), Vector3(50, 7.0, 50), Color(0.24, 0.20, 0.20), 430, 12)
		Beast.boulder(st, Transform3D(Basis(), Vector3(0, -0.6, 0)), Vector3(38, 6.0, 38), Color(1.0, 0.36, 0.06, 0.0), 431, 12))
	m.material_override = Beast.coat()
	add_child(m)
	m.position = TOP

## Everything that is only needed once it goes off.
func _prepare() -> void:
	var puff := MeshUtil.cached("ash", func(st: SurfaceTool): Beast.boulder(st, Transform3D(), Vector3.ONE, Color(0.30, 0.28, 0.30), 7, 8))
	_smoke = _jet(puff, 90, 11.0, 26.0, 40.0, 12.0, 26.0, 46.0, Vector3(2.0, 1.5, 1.0))
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.62, 0.40))
	g.add_point(0.12, Color(0.62, 0.55, 0.55))
	g.set_color(g.get_point_count() - 1, Color(1.1, 1.1, 1.15))
	_smoke.color_ramp = g
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	_smoke.material_override = mat
	var size := Curve.new()
	size.add_point(Vector2(0, 0.25))
	size.add_point(Vector2(0.5, 1.0))
	size.add_point(Vector2(0.8, 1.1))
	size.add_point(Vector2(1, 0.0))
	_smoke.scale_amount_curve = size
	var drop := MeshUtil.cached("lava_drop", func(st: SurfaceTool): Beast.boulder(st, Transform3D(), Vector3.ONE, Color(1.0, 0.42, 0.06, 0.0), 8, 5))
	_spray = _jet(drop, 130, 4.5, 34.0, 62.0, 24.0, 1.6, 4.6, Vector3(0, -Matter.G * 1.4, 0))
	_spray.material_override = Beast.coat()
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.45, 0.15)
	_lamp.omni_range = 260.0
	_lamp.position = TOP + Vector3(0, 40, 0)
	add_child(_lamp)
	_pour()

func _jet(mesh: Mesh, n: int, life: float, v0: float, v1: float, spread: float, s0: float, s1: float, pull: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = n
	p.lifetime = life
	p.emitting = false
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 9.0
	p.gravity = pull
	p.scale_amount_min = s0
	p.scale_amount_max = s1
	p.angular_velocity_min = -20.0
	p.angular_velocity_max = 20.0
	p.particle_flag_rotate_y = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(p)
	p.position = TOP + Vector3(0, 4, 0)
	return p

## The streams follow the slope, step by step, as water would.
func _pour() -> void:
	_lava = MultiMesh.new()
	_lava.transform_format = MultiMesh.TRANSFORM_3D
	_lava.mesh = MeshUtil.cached("lava_slab", func(st: SurfaceTool): Beast.boulder(st, Transform3D(), Vector3(1, 1, 1.25), Color(1.0, 0.40, 0.05, 0.0), 9, 7))
	_lava.instance_count = STREAMS * LONG
	_hot = Beast.coat().duplicate()
	_hot.shader = load("res://scripts/lava.gdshader")
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _lava
	mi.material_override = _hot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.custom_aabb = AABB(TOP - Vector3(450, 200, 450), Vector3(900, 300, 900))
	add_child(mi)
	for s in STREAMS:
		var a := s * TAU / STREAMS + 0.5
		var d := Vector3(cos(a), 0, sin(a))
		var p := TOP + d * 20.0
		for k in LONG:
			var e := 4.0
			var fall := -Vector3(City.height(p.x + e, p.z) - City.height(p.x - e, p.z), 0, City.height(p.x, p.z + e) - City.height(p.x, p.z - e))
			if fall.length() > 0.2: d = d.lerp(fall.normalized(), 0.35).normalized()
			d = d.rotated(Vector3.UP, 0.22 * sin(k * 0.8 + s * 2.0)).normalized()
			var q := p + d * SLAB
			var h0 := City.height(p.x, p.z)
			var h1 := City.height(q.x, q.z)
			var w := lerpf(11.0, 6.0, k / float(LONG)) * (1.0 + 0.2 * sin(k * 1.7))
			var way := Vector3(q.x - p.x, h1 - h0, q.z - p.z)
			var b := Basis.looking_at(way.normalized())
			_lava.set_instance_transform(k * STREAMS + s, Transform3D(Basis(b.x * w, b.y * 2.2, b.z * SLAB * 1.5), Vector3((p.x + q.x) * 0.5, (h0 + h1) * 0.5 + 0.3, (p.z + q.z) * 0.5)))
			p = q
	_lava.visible_instance_count = 0

func erupt(ask: Vector3, seconds := 18.0) -> void:
	if _smoke == null: _prepare()
	_ask = ask
	awake = maxf(awake, seconds)
	_age = 0.0
	_smoke.emitting = true
	_spray.emitting = true
	scene.sfx.play("explosion", _ear(), 4.0, 0.45, 0.1)
	scene.sfx.play("collapse_rumble", _ear(), 4.0, 0.5, 0.1)
	scene.add_trauma(0.5)
	scene.response.say(Lang.t("The volcano has woken up! Ash and glowing stones fly over the island"), "volcano", 5.0)

## It is far off, but everybody hears it.
func _ear() -> Vector3:
	var c: Vector3 = scene.cam.global_position
	return c + (TOP - c).limit_length(90.0)

## Something big has fallen in.
func gulp() -> void:
	if _smoke == null: _prepare()
	awake = maxf(awake, 2.5)
	_smoke.emitting = true
	_spray.emitting = true
	scene.sfx.play("water_splash", _ear(), 4.0, 0.4, 0.1)

func _throw(town: bool) -> void:
	var m := MeshInstance3D.new()
	m.mesh = MeshUtil.cached("lava_bomb", func(st: SurfaceTool):
		Beast.boulder(st, Transform3D(), Vector3.ONE * 3.0, Color(1.0, 0.42, 0.06, 0.0), 7, 6)
		for k in 4: Beast.boulder(st, Transform3D(Basis(), Vector3(cos(k * 1.6), sin(k * 2.0), sin(k * 1.6)) * 0.8), Vector3.ONE * 1.9, Color(0.22, 0.19, 0.20), 8 + k, 5))
	m.material_override = Beast.coat()
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(m)
	m.position = TOP + Vector3(0, 8, 0)
	var goal: Vector3
	if town:
		var a := randf() * TAU
		goal = scene.arsenal.surface(_ask + Vector3(cos(a), 0, sin(a)) * (35.0 + 45.0 * randf()))
		scene.buildings.prepare(goal, 4.0)
	else:
		var a := randf() * TAU
		goal = TOP + Vector3(cos(a), 0, sin(a)) * randf_range(120.0, 300.0)
		goal.y = City.height(goal.x, goal.z)
	var time := 6.0 if town else 4.5
	_rocks.append([m, (goal - m.position) / time + Vector3(0, Matter.G * 0.5 * time, 0), town, goal])
	thrown += 1

func _physics_process(dt: float) -> void:
	for i in range(_rocks.size() - 1, -1, -1):
		var q: Array = _rocks[i]
		q[1].y -= Matter.G * dt
		q[0].position += q[1] * dt
		q[0].rotation += Vector3(3, 2, 0) * dt
		if q[1].y < 0.0 and q[0].position.y < q[3].y + 0.5:
			if q[2]:
				scene.detonate(q[3], 3.4)
				scene.burn(q[3], 8.0, 3)
			else: scene.fx.puff(q[3], 4.0, 8)
			q[0].queue_free()
			_rocks.remove_at(i)
	if _smoke == null: return
	if awake > 0.0:
		awake -= dt
		_age += dt
		_next -= dt
		_heat = move_toward(_heat, 1.0, dt)
		_flow = minf(_flow + dt * 9.0, LONG)
		_lava.visible_instance_count = int(_flow) * STREAMS
		if _next < 0.0 and awake > 2.0:
			_next = randf_range(0.5, 1.1)
			_throw(randf() < 0.28)
			scene.sfx.play("explosion", _ear(), -4.0, 0.55, 0.6)
			scene.add_trauma(0.05)
		if awake <= 0.0:
			_smoke.emitting = false
			_spray.emitting = false
	elif _heat > 0.0:            # the streams go dark, and in time the grass has them back
		_heat = move_toward(_heat, 0.0, dt / 40.0)
		if _heat <= 0.0:
			_flow = 0.0
			_lava.visible_instance_count = 0
	_hot.set_shader_parameter("heat", _heat)
	_lamp.light_energy = _heat * (6.0 + 1.5 * sin(_age * 9.0)) if awake > 0.0 else _lamp.light_energy * (1.0 - dt)
