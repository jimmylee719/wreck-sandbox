class_name Subway
extends Node3D
## A subway line under the north-south street (along z). The concrete lining is made of pieces, so a
## blast tears it open; the train keeps running until its front reaches missing track, then it derails.

signal derailed(pos: Vector3, speed: float)
signal passing            # the train is about to run under the crossing

const FLOOR_Y := -9.0
const INNER_W := 5.2
const INNER_H := 4.7
const LINING := 0.35
const RING := 2.5                # length of one lining ring
const END := 40.0                # breakable rings run from -END to END
const FAR := 150.0               # plain tunnel from there on (never seen from above)
const CARS := 4
const CAR_L := 13.0
const GAP := 0.7
const SPEED := 15.0
const PASS_Z := -21.0            # 3.2 s before the middle of the train is under the crossing
const C_CONC := Color(0.66, 0.66, 0.64)
const C_DARK := Color(0.36, 0.36, 0.37)
const C_RAIL := Color(0.52, 0.42, 0.36)

var rings: Array = []            # ring -> [floor, roof, wall -x, wall +x] (null when gone)
var cars: Array[RigidBody3D] = []
var head := 0.0                  # z of the train's front
var running := true
var breached := false            # a hole reached the tunnel

static func void_box() -> AABB:
	return AABB(Vector3(-INNER_W * 0.5 - 0.5, FLOOR_Y - 0.6, -200), Vector3(INNER_W + 1.0, INNER_H + 1.1, 400))

func _ready() -> void:
	var n := int(END * 2.0 / RING)
	for i in n:
		var z := -END + (i + 0.5) * RING
		var ring := []
		for part in 4:
			ring.append(_segment(part, z))
		rings.append(ring)
	for s: float in [-1.0, 1.0]:
		_plain_tube(s * (END + FAR) * 0.5, FAR - END)
	for i in CARS:
		_car(i)
	reset_train(-62.0)

static func _part_box(part: int) -> AABB:      # around the ring's centre line at floor level
	var w := INNER_W * 0.5
	match part:
		0: return AABB(Vector3(-w - LINING, -LINING, -RING * 0.5), Vector3(INNER_W + LINING * 2.0, LINING, RING))
		1: return AABB(Vector3(-w - LINING, INNER_H, -RING * 0.5), Vector3(INNER_W + LINING * 2.0, LINING, RING))
		2: return AABB(Vector3(-w - LINING, 0, -RING * 0.5), Vector3(LINING, INNER_H, RING))
	return AABB(Vector3(w, 0, -RING * 0.5), Vector3(LINING, INNER_H, RING))

func _segment(part: int, z: float) -> RigidBody3D:
	var box := _part_box(part)
	var c := box.get_center()
	var size := box.size - Vector3.ONE * 0.03
	var b := RigidBody3D.new()
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.mass = 12.0
	_shape(b, size)
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("tube_%d" % part, func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3.ZERO, size, C_CONC)
		var up := LINING * 0.5
		if part == 0:
			for x: float in [-0.75, 0.75]:
				MeshUtil.add_box(st, Vector3(x, up + 0.2, 0), Vector3(0.12, 0.16, RING), C_RAIL)
			for t in 3:
				MeshUtil.add_box(st, Vector3(0, up + 0.06, (t - 1) * RING / 3.0), Vector3(2.3, 0.12, 0.3), C_DARK)
			MeshUtil.add_box(st, Vector3(2.1, up + 0.35, 0), Vector3(0.9, 0.7, RING), Color(0.56, 0.56, 0.54))
		elif part == 1:
			MeshUtil.add_box(st, Vector3(-1.4, -up - 0.06, 0), Vector3(0.25, 0.1, RING * 0.7), Color(1.0, 0.95, 0.8))
		else:
			var s := 1.0 if part == 2 else -1.0      # towards the inside
			MeshUtil.add_box(st, Vector3(s * (up + 0.02), 0.2, 0), Vector3(0.06, 0.5, RING), Color(0.80, 0.24, 0.18))
			MeshUtil.add_box(st, Vector3(s * (up + 0.07), 1.2, 0), Vector3(0.12, 0.1, RING), Color(0.12, 0.12, 0.14)))
	b.add_child(mi)
	add_child(b)
	b.position = Vector3(0, FLOOR_Y, z) + c
	return b

func _shape(b: Node3D, size: Vector3, at := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = at
	b.add_child(cs)

func _plain_tube(z: float, length: float) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(0, FLOOR_Y, z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in 4:
		var b := _part_box(part)
		var c := b.get_center()
		var s := Vector3(b.size.x, b.size.y, length)
		MeshUtil.add_box(st, c, s, C_CONC.darkened(0.35))
		_shape(body, s, c)
	st.set_material(MeshUtil.material())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	body.add_child(mi)
	add_child(body)

func _car(i: int) -> void:
	var b := RigidBody3D.new()
	b.mass = 60.0
	b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	b.freeze = true
	b.angular_damp = 0.4
	b.contact_monitor = true
	b.max_contacts_reported = 4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.3
	b.physics_material_override = pm
	_shape(b, Vector3(2.8, 2.9, CAR_L), Vector3(0, 0.05, 0))
	var cab := i == 0 or i == CARS - 1
	var sgn := 1.0 if i == 0 else -1.0
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("metro_%d" % (i if cab else 1), func(st: SurfaceTool):
		var silver := Color(0.84, 0.86, 0.88)
		var red := Color(0.84, 0.16, 0.13)
		var glass := Color(0.12, 0.17, 0.22)
		MeshUtil.add_box(st, Vector3(0, 0.05, 0), Vector3(2.8, 2.5, CAR_L), silver)
		MeshUtil.add_box(st, Vector3(0, 1.4, 0), Vector3(2.4, 0.3, CAR_L - 0.4), silver.darkened(0.12))
		for u in 3:
			MeshUtil.add_box(st, Vector3(0, 1.62, (u - 1) * 3.9), Vector3(1.5, 0.22, 2.2), silver.darkened(0.3))
		MeshUtil.add_box(st, Vector3(0, -0.78, 0), Vector3(2.86, 0.34, CAR_L - 0.02), red)
		MeshUtil.add_box(st, Vector3(0, 1.12, 0), Vector3(2.86, 0.16, CAR_L - 0.02), red)
		for u in 8:       # windows and doors
			var z := -CAR_L * 0.5 + (u + 0.5) * CAR_L / 8.0
			if u in [1, 4, 6]:
				MeshUtil.add_box(st, Vector3(0, -0.05, z), Vector3(2.88, 2.1, 1.25), silver.darkened(0.18))
				MeshUtil.add_box(st, Vector3(0, 0.38, z), Vector3(2.9, 0.85, 0.9), glass)
			else:
				MeshUtil.add_box(st, Vector3(0, 0.38, z), Vector3(2.88, 0.9, 1.3), glass)
		for z: float in [-4.2, 4.2]:
			MeshUtil.add_box(st, Vector3(0, -1.35, z), Vector3(2.0, 0.5, 2.6), Color(0.13, 0.13, 0.15))
			for w: float in [-0.8, 0.8]:
				for x: float in [-0.78, 0.78]:
					MeshUtil.add_box(st, Vector3(x, -1.5, z + w), Vector3(0.16, 0.62, 0.62), Color(0.3, 0.3, 0.32))
		if cab:
			var f := sgn * CAR_L * 0.5
			MeshUtil.add_box(st, Vector3(0, 0.45, f), Vector3(2.3, 1.1, 0.08), glass)
			MeshUtil.add_box(st, Vector3(0, -0.5, f), Vector3(2.8, 0.55, 0.1), red)
			for x: float in [-0.95, 0.95]:
				MeshUtil.add_box(st, Vector3(x, -0.48, f + sgn * 0.06), Vector3(0.34, 0.22, 0.06), Color(1.0, 0.95, 0.75, 0.0)))
	b.add_child(mi)
	if i == 0:
		var l := SpotLight3D.new()
		l.position = Vector3(0, -0.2, CAR_L * 0.5 + 0.2)
		l.rotation.y = PI
		l.light_color = Color(1.0, 0.92, 0.7)
		l.light_energy = 6.0
		l.spot_range = 22.0
		l.spot_angle = 32.0
		b.add_child(l)
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	add_child(b)
	cars.append(b)

func _car_y() -> float:
	return FLOOR_Y + 2.1

func reset_train(z: float) -> void:
	head = z
	for i in cars.size():
		cars[i].position = Vector3(0, _car_y(), head - CAR_L * 0.5 - i * (CAR_L + GAP))
		cars[i].reset_physics_interpolation()

## Clear track: rails in place and no fallen roof lying on them.
func track_ok(z: float) -> bool:
	var i := floori((z + END) / RING)
	return i < 0 or i >= rings.size() or (rings[i][0] != null and rings[i][1] != null)

func _physics_process(dt: float) -> void:
	if not running:
		return
	head += SPEED * dt
	if head >= PASS_Z and head - SPEED * dt < PASS_Z:
		passing.emit()
	for i in cars.size():
		cars[i].position = Vector3(0, _car_y(), head - CAR_L * 0.5 - i * (CAR_L + GAP))
	if head - CARS * (CAR_L + GAP) > END + 8.0:
		reset_train(-END - 8.0)
	elif not track_ok(head + 0.5):
		derail(Vector3.ZERO)

## The train comes off the rails with all its speed; the cars stay coupled.
func derail(push: Vector3) -> void:
	if not running:
		return
	running = false
	for i in cars.size():
		var c := cars[i]
		c.freeze = false
		c.linear_velocity = Vector3(randf_range(-0.8, 0.8), 0, SPEED) + push
		c.angular_velocity = Vector3(randf_range(-0.1, 0.3), randf_range(-0.25, 0.25), randf_range(-0.2, 0.2))
	for i in cars.size() - 1:
		var j := PinJoint3D.new()
		add_child(j)
		j.position = (cars[i].position + cars[i + 1].position) * 0.5 + Vector3(0, -0.9, 0)
		j.node_a = j.get_path_to(cars[i])
		j.node_b = j.get_path_to(cars[i + 1])
	derailed.emit(cars[0].global_position, SPEED)

## A blast at `c`: lining inside the radius shatters, roof just outside it comes down too.
## Returns the pieces of concrete it made (loose bodies).
func blast(c: Vector3, r: float) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	for i in rings.size():
		for part in 4:
			var b: RigidBody3D = rings[i][part]
			if b == null:
				continue
			var off := b.global_position - c
			off.y /= DigTerrain.DEPTH
			var d := off.length()
			if d < r * (1.12 if part < 2 else 1.0):
				rings[i][part] = null
				breached = true
				out.append_array(_shatter(b, part, c, r))
	if running:
		for t in cars:
			if absf(t.position.z) < END and t.global_position.distance_to(c) < r + 5.0:
				derail(Vector3.ZERO)
				break
	for t in cars:
		var d := t.global_position.distance_to(c)
		if not running and d < r + 7.0:
			t.sleeping = false
			var dir := (t.global_position - c)
			dir.y = absf(dir.y) * 0.4 + 2.0
			t.apply_impulse(dir.normalized() * t.mass * 6.0 * (1.0 - d / (r + 7.0)), Vector3(0, -0.6, randf_range(-3, 3)))
	return out

func _shatter(b: RigidBody3D, part: int, c: Vector3, r: float) -> Array[RigidBody3D]:
	var size := _part_box(part).size
	var out: Array[RigidBody3D] = []
	var cut := Vector3i(3, 1, 2) if part < 2 else Vector3i(1, 3, 2)
	var s := Vector3(size.x / cut.x, size.y / cut.y, size.z / cut.z) - Vector3.ONE * 0.06
	for x in cut.x:
		for y in cut.y:
			for z in cut.z:
				var at := Vector3((x + 0.5) / cut.x - 0.5, (y + 0.5) / cut.y - 0.5, (z + 0.5) / cut.z - 0.5) * size
				var p := RigidBody3D.new()
				p.mass = 3.0
				_shape(p, s)
				var mi := MeshInstance3D.new()
				mi.mesh = MeshUtil.cached("tube_bit_%s" % s, func(st: SurfaceTool):
					MeshUtil.add_box(st, Vector3.ZERO, s, C_CONC)
					for k in 3:      # bent steel bars stick out of the broken edges
						var a := k * 0.31 - 0.3
						MeshUtil.add_box(st, Vector3(a * s.x, a * s.y * 0.5, 0), Vector3(0.05, 0.05, s.z + 0.7), Color(0.42, 0.26, 0.18), Basis(Vector3.UP, a * 0.7)))
				p.add_child(mi)
				add_child(p)
				p.position = b.position + at
				var dir := p.global_position - c
				var f := clampf(1.3 - dir.length() / r, 0.15, 1.0)
				p.linear_velocity = (dir.normalized() + Vector3(0, 0.35, 0)) * f * (4.0 + r * 0.6)
				p.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3)) * f
				out.append(p)
	b.queue_free()
	return out
