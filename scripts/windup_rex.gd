class_name WindupRex
extends Titan
## The Wind-up Rex: a tin toy, far too big, that comes in a parcel. The key on its back turns while it goes; it spits sparks.
## When the spring has run down a bunch of balloons takes it back to the shop.

const MINT := Color(0.38, 0.78, 0.62)
const CREAM := Color(0.98, 0.93, 0.80)
const BRASS := Color(0.95, 0.74, 0.24)
const RED := Color(0.90, 0.28, 0.26)
var _key: Node3D
var _tick := 0.0
var _walls: Array = []

func _init() -> void:
	super()
	name_key = "Wind-up Rex"
	arrives = "parcel"
	leaves = "balloons"
	omen = "A parcel as big as a house is falling from the sky. Nobody has ordered anything"
	came = "Out of the parcel at %s comes a giant wind-up toy!"
	cry = "elephant"
	breath = "steam"
	tone = 0.55
	most = 2200.0
	health = most
	skin = MINT
	glow = Color(1.0, 0.72, 0.25, 0.0)
	hip = 14.0
	bone = [8.0, 8.4]
	hips = [Vector3(-5.0, -0.5, 0.5), Vector3(5.0, -0.5, 0.5)]
	feet = [Vector3(-5.8, 0, -0.5), Vector3(5.8, 0, -0.5)]
	step = 0.34                  # it patters
	pace = 9.0
	lift = 2.6
	slack = 3.2
	nimble = 0.8
	waddle = 0.17
	tread = 4.4

static func _rivets(st: SurfaceTool, a: Vector3, b: Vector3, n: int) -> void:
	for k in n: boulder(st, Transform3D(Basis(), a.lerp(b, k / float(n - 1))), Vector3.ONE * 0.62, BRASS, 3, 6)

func build() -> void:
	chest = piece(root, Vector3.ZERO, mesh_of("body", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -5.5, 1.0), 5.0, 5.0, MINT], [Vector3(0, -2, 0.8), 7.6, 7.4, MINT], [Vector3(0, 4.5, 0), 7.9, 7.6, MINT], [Vector3(0, 10.5, -1.5), 6.2, 5.8, MINT], [Vector3(0, 14.5, -2.6), 4.2, 4.0, MINT]], 14, CREAM, Vector3.FORWARD)
		for y: float in [-1.8, 4.4, 10.3]:      # seams
			var w := 7.75 if y < 5.0 else 6.35
			loft(st, [[Vector3(0, y - 0.25, 0.8 - (y + 2.0) * 0.19), w, w * 0.97, MINT.darkened(0.25)], [Vector3(0, y + 0.25, 0.8 - (y + 2.0) * 0.19), w, w * 0.97, MINT.darkened(0.25)]], 14)
			for k in 12: boulder(st, Transform3D(Basis(), Vector3(cos(k * 0.5236) * (w + 0.1), y + 0.8, 0.8 - (y + 2.0) * 0.19 + sin(k * 0.5236) * (w * 0.97 + 0.1))), Vector3.ONE * 0.6, BRASS, 3, 6)
		loft(st, [[Vector3(0, 3.0, -7.3), 2.9, 2.9, RED], [Vector3(0, 3.0, -8.1), 2.7, 2.7, RED]], 14)      # a badge with a star
		for k in 5: spike(st, Vector3(0, 3.0, -8.0) + Vector3(sin(k * 1.257), cos(k * 1.257), 0) * 0.3, Vector3(0, 3.0, -8.2) + Vector3(sin(k * 1.257), cos(k * 1.257), 0) * 2.3, 1.5, BRASS, 4)
		loft(st, [[Vector3(0, 7.0, 6.0), 1.1, 1.1, BRASS.darkened(0.2)], [Vector3(0, 7.0, 9.5), 1.1, 1.1, BRASS.darkened(0.2)]], 10)), [[Vector3(14, 19, 14), Vector3(0, 4, 0)]], 8.0)
	for k in 6:                  # plates of tin along its back
		var m := limb(mesh_of("plate%d" % k, func(st: SurfaceTool):
			var h := 4.4 - absf(k - 2.5) * 0.7
			for s: float in [-1.0, 1.0]: BlastFx._face(st, [Vector3(s * 0.2, 0, -h * 0.55), Vector3(s * 0.2, 0, h * 0.55), Vector3(s * 0.2, h, 0.6)], Vector3(s, 0, 0), [RED, BRASS][k % 2])
			loft(st, [[Vector3(0, 0, -h * 0.55), 0.3, 0.3, CREAM], [Vector3(0, 0, h * 0.55), 0.3, 0.3, CREAM]], 5)), chest)
		var y := 13.5 - k * 3.1
		m.position = Vector3(3.0 if k % 2 else -3.0, y, lerpf(2.2, 7.6, clampf(k / 3.0, 0.0, 1.0)))
		m.rotation = Vector3(1.25, 0, 0)
		_spikes.append(m)
	_key = pivot(chest, Vector3(0, 7.0, 9.5))
	limb(mesh_of("key", func(st: SurfaceTool):
		loft(st, [[Vector3(0, 0, -0.5), 0.8, 0.8, BRASS], [Vector3(0, 0, 3.0), 0.8, 0.8, BRASS]], 10)
		for s: float in [-1.0, 1.0]:
			for k in 14:
				var a := k * TAU / 14.0
				var b := (k + 1) * TAU / 14.0
				loft(st, [[Vector3(s * 3.9 + cos(a) * 2.9, sin(a) * 2.9, 3.6), 0.75, 0.75, BRASS.lightened(0.05)], [Vector3(s * 3.9 + cos(b) * 2.9, sin(b) * 2.9, 3.6), 0.75, 0.75, BRASS]], 6)), _key)
	head = piece(chest, Vector3(0, 17.5, -5.0), mesh_of("head", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -0.5, 4.8), 4.0, 3.8, MINT], [Vector3(0, 0.6, 2.5), 5.6, 4.9, MINT], [Vector3(0, 0.9, -2.0), 5.6, 4.6, MINT], [Vector3(0, 0.2, -6.5), 4.8, 3.3, MINT], [Vector3(0, 0.0, -9.5), 4.0, 2.5, MINT.lightened(0.05)]], 12)
		for s: float in [-1.0, 1.0]:
			eye(st, Vector3(s * 4.1, 3.9, -2.8), Vector3(s * 0.35, 0.1, -1), 2.1, RED)
			boulder(st, Transform3D(Basis(), Vector3(s * 1.6, 1.3, -9.7)), Vector3.ONE * 1.0, MINT.darkened(0.45), 5, 6)
			for k in 6: spike(st, Vector3(s * (4.2 - k * 0.16), -2.1, -3.4 - k * 1.1), Vector3(s * (4.2 - k * 0.16), -3.9, -3.4 - k * 1.1), 1.3, Color.WHITE, 4)
			_rivets(st, Vector3(s * 5.6, -0.6, 2.0), Vector3(s * 4.9, -0.8, -6.0), 6)
		for k in 4: spike(st, Vector3((k - 1.5) * 1.9, -2.1, -9.4), Vector3((k - 1.5) * 1.9, -3.8, -9.4), 1.3, Color.WHITE, 4)
		boulder(st, Transform3D(Basis(), Vector3(0, 5.8, 1.5)), Vector3(3.6, 1.6, 3.6), RED, 8, 10)
		loft(st, [[Vector3(0, 6.2, 1.5), 0.3, 0.3, BRASS], [Vector3(0, 9.2, 1.5), 0.3, 0.3, BRASS]], 6)
		boulder(st, Transform3D(Basis(), Vector3(0, 9.9, 1.5)), Vector3.ONE * 1.9, RED, 9, 9)), [[Vector3(11, 9, 15), Vector3(0, 0.5, -2.5)]], 6.0)
	_jaw = limb(mesh_of("jaw", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -0.4, 1.0), 4.4, 1.3, CREAM], [Vector3(0, -0.8, -4.0), 4.5, 1.4, CREAM], [Vector3(0, -0.6, -8.6), 3.6, 1.2, CREAM]], 12)
		loft(st, [[Vector3(0, 0.7, 0), 3.0, 0.3, RED], [Vector3(0, 0.6, -6.5), 2.6, 0.3, RED]], 8)
		for s: float in [-1.0, 1.0]:
			for k in 5: spike(st, Vector3(s * 3.8, 0.3, -3.0 - k * 1.2), Vector3(s * 3.8, 1.8, -3.0 - k * 1.2), 1.1, Color.WHITE, 4)), head)
	_jaw.position = Vector3(0, -2.9, 0)
	for s: float in [-1.0, 1.0]:
		arm(chest, Vector3(s * 6.4, 9.0, -3.0), mesh_of("upper", func(st: SurfaceTool):
			boulder(st, Transform3D(), Vector3.ONE * 3.4, BRASS, 6, 9)
			loft(st, [[Vector3(0, 0, 0), 1.3, 1.3, MINT], [Vector3(0, -4.4, 0), 1.1, 1.1, MINT]], 8)),
			mesh_of("fore", func(st: SurfaceTool):
				boulder(st, Transform3D(), Vector3.ONE * 2.3, BRASS, 7, 8)
				loft(st, [[Vector3(0, 0, 0), 1.0, 1.0, MINT], [Vector3(0, -4.0, 0), 1.4, 1.4, MINT]], 8)
				for k in 2: spike(st, Vector3((k - 0.5) * 1.4, -3.8, 0), Vector3((k - 0.5) * 2.2, -6.0, -0.6), 1.2, CREAM, 5)),
			Vector3(s * 7.4, 5.5, -9.0), 4.6, 4.8)
		leg(mesh_of("thigh", func(st: SurfaceTool):
			loft(st, [[Vector3(s * 1.0, 0.3, 0), 4.4, 4.6, MINT], [Vector3(0, -4.0, 0), 3.9, 4.2, MINT], [Vector3(0, -8.0, 0), 2.4, 2.5, MINT]], 11)
			boulder(st, Transform3D(), Vector3.ONE * 5.2, BRASS, 6, 10)),
			mesh_of("shin", func(st: SurfaceTool):
				boulder(st, Transform3D(), Vector3.ONE * 4.2, BRASS, 7, 9)
				loft(st, [[Vector3(0, 0, 0), 2.1, 2.1, MINT], [Vector3(0, -6.4, 0), 2.5, 2.5, MINT]], 10)
				loft(st, [[Vector3(0, -6.0, -1.5), 4.0, 5.2, RED], [Vector3(0, -8.3, -1.8), 4.6, 6.2, RED]], 12)
				for k in 3: boulder(st, Transform3D(Basis(), Vector3((k - 1) * 2.7, -7.5, -7.4)), Vector3(2.2, 1.9, 2.6), CREAM, 8 + k, 7)))
	tail(chest, Vector3(0, -2.2, 6.6), 7, 3.6, 7.4, 1.5, func(st: SurfaceTool, i: int, w: float):
		loft(st, [[Vector3(0, 0, -1.7), w * 0.5, w * 0.5, MINT], [Vector3(0, 0, 1.5), w * 0.44, w * 0.44, MINT]], 11, CREAM)
		loft(st, [[Vector3(0, 0, 1.3), w * 0.38, w * 0.38, BRASS.darkened(0.15)], [Vector3(0, 0, 2.3), w * 0.38, w * 0.38, BRASS.darkened(0.15)]], 9)
		if i == 6: boulder(st, Transform3D(Basis(), Vector3(0, 0, 2.6)), Vector3.ONE * 2.4, RED, 9, 9))

## Everything it does, it does in little jerks.
func _jerk(v: float) -> float:
	return roundf(v * 7.0) / 7.0

func move(dt: float) -> void:
	var run := 1.0
	if state == DIZZY: run = maxf(1.0 - age / 4.0, 0.0)
	elif state == LEAVING: run = 0.0
	_key.rotation.z += dt * (1.6 + speed * 0.45) * run
	_tick -= dt * run
	if _tick < 0.0 and state == HUNT:
		_tick = 0.26
		scene.sfx.play("ui_click", at, -2.0, 0.5, 0.2)
	chest.rotation = Vector3(-0.06, gait() * 0.10, -_tilt.y * 0.3)
	head.rotation = Vector3(0.04 * sin(_jerk(age) * 6.0) * run - (0.35 * (1.0 - run) if state == DIZZY else 0.0), clampf(-_jerk(_look) * 0.8, -0.8, 0.8), 0.0)
	_jaw.rotation.x = -maxf(_gape * 0.5, 0.16 + 0.16 * sin(age * 9.0) * run if state == HUNT else 0.1) * 0.8

func mouth() -> Vector3:
	return head.global_transform * Vector3(0, -2.6, -9.5)

func crown() -> Vector3:
	return head.global_position + Vector3(0, 12.0, 0)

# the parcel: it falls, lands, and its sides fall open

func _wrap() -> void:
	const P := Color(0.95, 0.36, 0.42)
	_prop = Node3D.new()
	_prop.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	scene.buildings.prepare(home, 12.0)
	add_child(_prop)
	for k in 4:
		var n := limb(MeshUtil.cached("parcel_side", func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3.ZERO, Vector3(28, 40, 0.8), P)
			for i in 12: MeshUtil.add_box(st, Vector3((i % 4) * 7.0 - 10.5, (i / 4) * 12.0 - 12.0, -0.45), Vector3(2.2, 2.2, 0.2), CREAM, Basis(Vector3.BACK, 0.785))
			MeshUtil.add_box(st, Vector3(0, 0, -0.5), Vector3(4.4, 40, 0.4), BRASS)), _prop)
		n.transform = Transform3D(Basis(Vector3.UP, k * PI * 0.5), Basis(Vector3.UP, k * PI * 0.5) * Vector3(0, 20, -14))
		_walls.append(n)
	_walls.append(limb(MeshUtil.cached("parcel_lid", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0, 0), Vector3(29.5, 1.6, 29.5), P.darkened(0.08))
		for b in [0.0, PI * 0.5]: MeshUtil.add_box(st, Vector3(0, 0.3, 0), Vector3(4.4, 1.8, 30), BRASS, Basis(Vector3.UP, b))
		for s: float in [-1.0, 1.0]:
			for k in 10:
				var a := k * TAU / 10.0
				var q := (k + 1) * TAU / 10.0
				loft(st, [[Vector3(s * (4.2 + cos(a) * 3.6), 4.0 + sin(a) * 2.6, 0), 0.5, 1.9, BRASS], [Vector3(s * (4.2 + cos(q) * 3.6), 4.0 + sin(q) * 2.6, 0), 0.5, 1.9, BRASS]], 6)), _prop))
	_walls[4].position = Vector3(0, 40.6, 0)

func _unpack(dt: float) -> void:
	const FALL := 3.2
	var low := City.height(home.x, home.z)
	var crouch := 1.0 - smoothstep(FALL + 1.2, FALL + 2.6, age)
	_y = low + hip * (1.0 - 0.25 * crouch)
	_tilt = Vector2(0, 0.05 * sin(age * 20.0) * (1.0 - crouch) * (1.0 - smoothstep(FALL + 2.6, FALL + 4.0, age)))
	if age < FALL:               # with a wobble, and ever faster
		var k := 1.0 - age / FALL
		_prop.global_transform = Transform3D(Basis.from_euler(Vector3(0.10 * sin(age * 3.0), yaw, 0.12 * sin(age * 2.3)) * k), Vector3(home.x, low + 210.0 * (1.0 - pow(age / FALL, 2)), home.z))
		_y = _prop.global_position.y + hip * 0.75
		if age - dt <= 0.0: scene.sfx.play("heavy_whoosh", home, 4.0, 0.6, 0.1)
	elif _done == 0:
		_done = 1
		scene.trample(home, 15.0)
		scene.sfx.play("collapse_rumble", home, 4.0, 1.0, 0.1)
		scene.add_trauma(0.6 * near())
		for i in 10: scene.fx.puff(home + Vector3(cos(i * 0.63) * 16.0, 1.0, sin(i * 0.63) * 16.0), 2.4, 8, true)
	elif _done == 1 and age > FALL + 0.9:
		_done = 2
		_tell(home)
		scene.toys._pop(home + Vector3(0, 30, 0))
		scene.sfx.play("boing", home, 4.0, 0.6, 0.05)
		for k in 5:
			var b: RigidBody3D = scene._body(1.0, false)
			scene._solid(b, Vector3(28, 40, 0.8) if k < 4 else Vector3(29, 1.6, 29), Vector3.ZERO)
			Matter.make(b, "wood", 2.5)
			b.global_transform = _walls[k].global_transform.orthonormalized()
			_walls[k].reparent(b)
			var out := b.global_position - home
			out.y = 0.0
			b.linear_velocity = out.normalized() * 13.0 + Vector3(0, 7.0 if k < 4 else 24.0, 0)
			b.angular_velocity = Vector3.UP.cross(out.normalized()) * 1.2 if k < 4 else Vector3(0.9, 0.5, 1.1)
			b.reset_physics_interpolation()
			scene._loose.append(b)
		_prop.queue_free()
		_prop = null
	_pose(dt)
	_under(0.0)
	if age > FALL + 4.0:
		_done = 0
		_arrived()

func _tie_on() -> void:
	_prop = pivot(chest, Vector3(0, 15.0, 0))
	limb(mesh_of("balloons", func(st: SurfaceTool):
		for k in 15:
			var a := k * 2.4
			var p := Vector3(cos(a) * 3.1 * sqrt(k), 24.0 - 0.9 * k + 5.0 * sin(k), sin(a) * 3.1 * sqrt(k))
			var c: Color = Toys.PAPER[k % 6]
			boulder(st, Transform3D(Basis(), p), Vector3(8.0, 9.6, 8.0), c, 3, 11)
			spike(st, p + Vector3(0, -5.3, 0), p + Vector3(0, -4.2, 0), 1.4, c, 5)
			loft(st, [[Vector3.ZERO, 0.12, 0.12, Color.WHITE], [p - Vector3(0, 5.0, 0), 0.12, 0.12, Color.WHITE]], 4)), _prop)
	_prop.scale = Vector3.ONE * 0.05
	_prop.create_tween().tween_property(_prop, "scale", Vector3.ONE, 1.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	scene.sfx.play("balloon_pop", at, 0.0, 0.5, 0.05)
