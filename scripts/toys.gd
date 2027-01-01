class_name Toys
extends Node3D
## Things that fall from the sky and hurt nobody's house (D02): a bomb full of confetti, and a rubber duck as big as a van.
## The duck is made of rubber like everything else that is made of rubber: it bounces, rolls, floats, and dents what it lands on.

const DUCKS := 8
const R := 2.3
const PAPER := [Color(0.98, 0.28, 0.36), Color(1.0, 0.78, 0.18), Color(0.24, 0.80, 0.52), Color(0.26, 0.58, 0.98), Color(0.72, 0.42, 0.95), Color(1.0, 0.52, 0.18)]

var scene: Node3D
var ducks: Array = []            # [body, hits, seconds since the last one]
var parties := 0
var _balls: Array = []           # [node, where to]

static func duck_mesh() -> ArrayMesh:
	return MeshUtil.cached("rubber_duck", func(st: SurfaceTool):
		var y := Color(1.0, 0.82, 0.14)
		Beast.boulder(st, Transform3D(Basis(), Vector3(0, -0.35, 0.25)), Vector3(3.7, 3.0, 4.6), y, 5, 12)
		Beast.boulder(st, Transform3D(Basis(), Vector3(0, 1.75, -1.05)), Vector3(2.3, 2.2, 2.3), y.lightened(0.06), 9, 12)
		MeshUtil.add_box(st, Vector3(0, 0.55, 2.45), Vector3(1.1, 0.9, 0.8), y.darkened(0.05), Basis(Vector3.RIGHT, 0.6))
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 1.78, -0.10, 0.5), Vector3(0.35, 1.1, 2.0), y.darkened(0.08), Basis(Vector3.BACK, s * 0.18))
			MeshUtil.add_box(st, Vector3(s * 0.62, 2.15, -2.02), Vector3(0.34, 0.44, 0.14), Color(0.08, 0.08, 0.10))
			MeshUtil.add_box(st, Vector3(s * 0.56, 2.25, -2.11), Vector3(0.12, 0.14, 0.04), Color.WHITE)
		MeshUtil.add_box(st, Vector3(0, 1.62, -2.35), Vector3(1.15, 0.24, 0.85), Color(1.0, 0.46, 0.10))
		MeshUtil.add_box(st, Vector3(0, 1.38, -2.25), Vector3(0.95, 0.18, 0.65), Color(0.92, 0.36, 0.08)))

static func ball_mesh() -> ArrayMesh:
	return MeshUtil.cached("confetti_ball", func(st: SurfaceTool):
		for k in 6: Arsenal.lathe(st, [[-1.0 + k / 3.0, sqrt(maxf(1.0 - pow(1.0 - k / 3.0, 2), 0.0)) * 0.95 + 0.02, PAPER[k]], [-0.6667 + k / 3.0, sqrt(maxf(1.0 - pow(0.6667 - k / 3.0, 2), 0.0)) * 0.95 + 0.02, PAPER[k]]])
		Beast.spike(st, Vector3(0, 0, -0.95), Vector3(0, 0, -1.45), 0.18, Color(0.95, 0.95, 0.95), 5))

func confetti(at: Vector3) -> void:
	var n := MeshInstance3D.new()
	n.mesh = ball_mesh()
	n.material_override = MeshUtil.material()
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(n)
	n.position = at + Vector3(0, 60, 0)
	scene.sfx.play("heavy_whoosh", at, -6.0, 1.4, 0.05)
	_balls.append([n, at + Vector3(0, 13, 0), 0.0])

func _pop(at: Vector3) -> void:
	parties += 1
	scene.sfx.play("firework", at, 0.0, 1.35, 0.05)
	scene.sfx.play("sparkle", at, -2.0, 1.1, 0.05)
	for k in 2:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 0.97
		p.amount = 260
		p.lifetime = 7.0
		var m := BoxMesh.new()
		m.size = Vector3(0.34, 0.03, 0.22) if k else Vector3(0.10, 0.03, 0.9)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		m.material = mat
		p.mesh = m
		p.direction = Vector3.UP
		p.spread = 180.0
		p.initial_velocity_min = 9.0
		p.initial_velocity_max = 26.0
		p.damping_min = 8.0
		p.damping_max = 13.0
		p.gravity = Vector3(0, -2.6, 0)
		p.angular_velocity_min = -320.0
		p.angular_velocity_max = 320.0
		p.particle_flag_rotate_y = true
		var g := Gradient.new()
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		g.offsets = PackedFloat32Array(range(PAPER.size()).map(func(i): return float(i) / PAPER.size()))
		g.colors = PackedColorArray(PAPER)
		p.color_initial_ramp = g
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		p.position = at
		p.emitting = true
		p.finished.connect(p.queue_free)
	scene.pranks.party(Vector3(at.x, City.height(at.x, at.z), at.z), 24.0)

func duck(at: Vector3) -> void:
	_soft(at, duck_mesh(), [[Vector3(0, -0.35, 0.25), 1.75], [Vector3(0, 1.75, -1.05), 1.1]], 3.0, Vector3(0, -0.9, 0.1))

## As soft as the duck, and it wobbles for longer.
func pudding(at: Vector3) -> void:
	_soft(at, Trifles.pudding_mesh(), [[Vector3(0, -0.15, 0), 1.85], [Vector3(1.3, -0.5, 0), 1.5], [Vector3(-1.3, -0.5, 0), 1.5], [Vector3(0, -0.5, 1.3), 1.5], [Vector3(0, -0.5, -1.3), 1.5]], 4.0, Vector3(0, -1.2, 0))
	ducks[-1][0].get_node("Look").set_meta("jelly", true)

func _soft(at: Vector3, mesh: Mesh, balls: Array, mass: float, low: Vector3) -> void:
	scene.buildings.prepare(at, 4.0)
	while ducks.size() >= DUCKS: _away(ducks.pop_front()[0])
	var b: RigidBody3D = scene._body(1.0, false)
	for q in balls:
		var c := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = q[1]
		c.shape = s
		c.position = q[0]
		b.add_child(c)
	var look := MeshInstance3D.new()
	look.name = "Look"
	look.mesh = mesh
	look.material_override = MeshUtil.material()
	b.add_child(look)
	Matter.make(b, "rubber", mass)
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM      # it always wants to sit up again
	b.center_of_mass = low
	b.angular_damp = 1.6          # soft and flat below: it does not roll far
	b.continuous_cd = true
	b.contact_monitor = true
	b.max_contacts_reported = 3
	b.global_position = at + Vector3(0, 48, 0)
	b.rotation.y = randf() * TAU
	b.reset_physics_interpolation()
	b.set_meta("duck", true)
	scene.sfx.play("heavy_whoosh", at, -2.0, 0.9, 0.05)
	ducks.append([b, 0, 9.0, 0.0])

func _away(b) -> void:
	if not is_instance_valid(b): return
	scene.fx.puff(b.global_position, 2.0, 10)
	scene.sfx.play("balloon_pop", b.global_position, -4.0, 0.6, 0.05)
	scene.props.erase(b)
	b.queue_free()

func _physics_process(dt: float) -> void:
	for i in range(_balls.size() - 1, -1, -1):
		var q: Array = _balls[i]
		q[2] += Matter.G * 2.0 * dt
		q[0].position.y -= q[2] * dt
		q[0].rotation += Vector3(3.0, 5.0, 0) * dt
		if q[0].position.y <= q[1].y:
			_pop(q[1])
			q[0].queue_free()
			_balls.remove_at(i)
	for i in range(ducks.size() - 1, -1, -1):
		var d: Array = ducks[i]
		if not is_instance_valid(d[0]) or d[0].is_queued_for_deletion():      # the works have taken it away
			ducks.remove_at(i)
			continue
		var b: RigidBody3D = d[0]
		d[2] += dt
		d[3] = maxf(d[3] * (1.0 - 4.0 * dt), b.linear_velocity.length())      # how fast it was a moment ago
		if d[2] > 0.35 and b.get_contact_count() > 0 and d[3] > 5.0:
			var hard: float = d[3]
			d[1] += 1
			d[2] = 0.0
			d[3] = b.linear_velocity.length()
			scene.sfx.play("raspberry" if d[1] == 1 else "boing", b.global_position, clampf(hard - 22.0, -14.0, 2.0), 1.7 if d[1] == 1 else 0.8, 0.05)
			if hard > 14.0:
				scene.trample(b.global_position - Vector3(0, 1.8, 0), 2.6)
				scene.add_trauma(0.25)
				scene.fx.puff(b.global_position - Vector3(0, 2, 0), 2.2, 12)
		var look := b.get_node("Look") as Node3D      # rubber: it squashes and wobbles
		var jelly := look.has_meta("jelly")
		var w := (0.26 if jelly else 0.16) * exp(-d[2] * (1.1 if jelly else 3.0)) * cos(d[2] * (13.0 if jelly else 21.0)) if d[1] > 0 else 0.0
		look.scale = Vector3(1.0 + w * 0.6, 1.0 - w, 1.0 + w * 0.6)
