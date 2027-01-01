class_name Subway
extends Node3D
## One track of the metro, under the north-south street (Metro has two of these, one each way). It works in its own
## coordinates: trains always run towards +z, the platforms are on the +x side. The concrete lining is made of
## pieces, so a blast tears it open. Trains stop at the stations; one whose front reaches missing track derails.

signal derailed(pos: Vector3, speed: float)
signal passing(train: int)       # a train is about to run past below the camera
signal opened(train: Train, k: int)      # doors open at the platform of station k

const FLOOR_Y := -12.8
const DWELL := 13.0
const INNER_W := 5.2
const INNER_H := 4.7
const LINING := 0.35
const RING := 2.5                # length of one lining ring
const END := 290.0               # the line runs under the whole city, from -END to END
const MODULE := 4                # untouched lining is one piece per 4 rings
const TRAINS := 3
const BRAKE := 1.6
const CARS := 4
const CAR_L := 13.0
const GAP := 0.7
const SPEED := 15.0
const PASS := 21.0               # metres before the listener where the sound of a passing train starts
const C_CONC := Color(0.66, 0.66, 0.64)
const C_DARK := Color(0.36, 0.36, 0.37)
const C_RAIL := Color(0.52, 0.42, 0.36)

const LEN := CARS * CAR_L + (CARS - 1) * GAP
const DOORS := [-3.714, 0.0, 3.714]      # from the middle of a carriage

class Train extends Railway.Train:      # next: the station ahead, or the number of stations after the last one
	var head := 0.0              # z of its front
	var speed := SPEED
	var leaves: Array = []       # [node, way it slides]

var rings: Array = []            # ring -> [floor, roof, wall -x, wall +x]: 0 untouched, a body, null gone; [] in a station
var stops: Array = []            # the middle of each station
var station_ok: Callable         # (place): is the track through the station there still good?
var service := true
var on := true                   # has electricity
var trains: Array[Train] = []
var cars: Array[RigidBody3D]:    # of the first train
	get: return trains[0].cars
var head: float:
	get: return trains[0].head
var running: bool:               # nothing has derailed yet
	get: return trains.all(func(t): return t.running)
var focus := Vector3.ZERO        # where the player looks: that is where passing trains are heard
var breached := false            # a hole reached the tunnel
var _alarm := 0.0                # seconds since then; after a while the drivers know and stop
var _modules: Array = []         # Node3D, null once it has been replaced by breakable rings

static func void_box(x: float) -> AABB:
	return AABB(Vector3(x - INNER_W * 0.5 - 0.5, FLOOR_Y - 0.6, -END - 4.0), Vector3(INNER_W + 1.0, INNER_H + 1.1, END * 2.0 + 8.0))

func _ready() -> void:
	for i in int(END * 2.0 / RING):
		rings.append([] if _station_at(_ring_z(i)) >= 0 else [0, 0, 0, 0])
	for m in rings.size() / MODULE:
		_modules.append(null if rings[m * MODULE].is_empty() else _module(m))
	for k in TRAINS:
		var t := Train.new()
		trains.append(t)
		for i in CARS:
			_car(t, i)
		t.index = k
		reset_train(t, fposmod(-62.0 - k * 215.0 + END, END * 2.0) - END)
		while t.next < stops.size() and stops[t.next] + LEN * 0.5 < t.head + 75.0:
			t.next += 1

func _station_at(z: float) -> int:
	for k in stops.size():
		if absf(z - stops[k]) < 30.0:
			return k
	return -1

## Metres along z of the middle of a ring.
static func _ring_z(i: int) -> float:
	return -END + (i + 0.5) * RING

func _module(m: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	var long := RING * MODULE
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("tube_module", func(st: SurfaceTool):
		for k in MODULE:
			for part in 4:
				_draw_part(st, part, _part_box(part).get_center() + Vector3(0, 0, (k + 0.5) * RING - long * 0.5)))
	mi.visible = false           # nobody sees it as long as the ground above is whole
	body.add_child(mi)
	for part in 4:
		var b := _part_box(part)
		_shape(body, Vector3(b.size.x, b.size.y, long), b.get_center())
	body.position = Vector3(0, FLOOR_Y, -END + (m + 0.5) * long)
	add_child(body)
	return body

## Breakable rings instead of the plain tunnel between z0 and z1.
func _open_up(z0: float, z1: float) -> void:
	for m in range(maxi(floori((z0 + END) / (RING * MODULE)), 0), mini(floori((z1 + END) / (RING * MODULE)), _modules.size() - 1) + 1):
		if _modules[m] == null:
			continue
		_modules[m].queue_free()
		_modules[m] = null
		for i in range(m * MODULE, (m + 1) * MODULE):
			for part in 4:
				rings[i][part] = _segment(part, _ring_z(i))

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
	mi.mesh = MeshUtil.cached("tube_%d" % part, func(st: SurfaceTool): _draw_part(st, part, Vector3.ZERO))
	b.add_child(mi)
	add_child(b)
	b.position = Vector3(0, FLOOR_Y, z) + c
	return b

static func _draw_part(st: SurfaceTool, part: int, o: Vector3) -> void:
	var size := _part_box(part).size - Vector3.ONE * 0.03
	MeshUtil.add_box(st, o, size, C_CONC)
	var up := LINING * 0.5
	if part == 0:
		for x: float in [-0.75, 0.75]:
			MeshUtil.add_box(st, o + Vector3(x, up + 0.2, 0), Vector3(0.12, 0.16, RING), C_RAIL)
		for t in 3:
			MeshUtil.add_box(st, o + Vector3(0, up + 0.06, (t - 1) * RING / 3.0), Vector3(2.3, 0.12, 0.3), C_DARK)
		MeshUtil.add_box(st, o + Vector3(2.1, up + 0.35, 0), Vector3(0.9, 0.7, RING), Color(0.56, 0.56, 0.54))
	elif part == 1:
		MeshUtil.add_box(st, o + Vector3(-1.4, -up - 0.06, 0), Vector3(0.25, 0.1, RING * 0.7), Color(1.0, 0.95, 0.8))
	else:
		var s := 1.0 if part == 2 else -1.0      # towards the inside
		MeshUtil.add_box(st, o + Vector3(s * (up + 0.02), 0.2, 0), Vector3(0.06, 0.5, RING), Color(0.80, 0.24, 0.18))
		MeshUtil.add_box(st, o + Vector3(s * (up + 0.07), 1.2, 0), Vector3(0.12, 0.1, RING), Color(0.12, 0.12, 0.14))

func _shape(b: Node3D, size: Vector3, at := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = at
	b.add_child(cs)

func _car(t: Train, i: int) -> void:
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
		for u in 7:       # windows and doors
			var z := (u - 3) * CAR_L / 7.0
			if u in [1, 3, 5]:      # the doorway; the leaves in front of it are nodes of their own
				MeshUtil.add_box(st, Vector3(0, -0.05, z), Vector3(2.88, 2.1, 1.3), Color(0.98, 0.90, 0.66, 0.2))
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
	for w: float in [-1.0, 1.0]:
		var leaf := MeshInstance3D.new()
		leaf.mesh = MeshUtil.cached("metro_leaf_%d" % w, func(st: SurfaceTool):
			for z: float in DOORS:
				for x: float in [-1.46, 1.46]:
					MeshUtil.add_box(st, Vector3(x, -0.05, z + w * 0.33), Vector3(0.05, 2.1, 0.66), Color(0.70, 0.72, 0.74))
					MeshUtil.add_box(st, Vector3(x * 1.01, 0.38, z + w * 0.33), Vector3(0.05, 0.85, 0.44), Color(0.12, 0.17, 0.22)))
		b.add_child(leaf)
		t.leaves.append([leaf, w])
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
	t.cars.append(b)

func _car_y() -> float:
	return FLOOR_Y + 2.1

func reset_train(t: Train, z: float) -> void:
	t.head = z
	t.next = 0
	_place(t)
	for c in t.cars:
		c.reset_physics_interpolation()

func _place(t: Train) -> void:
	for i in t.cars.size():
		Matter.move(t.cars[i], (t.cars[i].get_parent() as Node3D).global_transform * Transform3D(t.cars[i].basis, Vector3(0, _car_y(), t.head - CAR_L * 0.5 - i * (CAR_L + GAP))))

## Clear track: rails in place and no fallen roof lying on them.
func track_ok(z: float) -> bool:
	var i := floori((z + END) / RING)
	if i < 0 or i >= rings.size():
		return true
	return station_ok.call(global_transform * Vector3(0, 0, z)) if rings[i].is_empty() else (rings[i][0] != null and rings[i][1] != null)

## Free track ahead of a train, up to `far` metres: to a hole or to the train in front.
func _free(t: Train, far: float, holes: bool) -> float:
	var d := far
	if holes:
		d = 0.0
		while d < far:
			if not track_ok(t.head + d):
				break
			d += RING
	for o in trains:
		if o != t:
			var gap: float = (o.head - LEN if o.running else o.cars.reduce(func(m, c): return minf(m, c.position.z), INF) - CAR_L * 0.5) - t.head
			if gap > -5.0:
				d = minf(d, maxf(gap, 0.0))
	return d

func _physics_process(dt: float) -> void:
	if breached:
		_alarm += dt
	for k in trains.size():
		var t := trains[k]
		if not t.running:
			continue
		if t.standing:
			_stand(t, dt)
			continue
		var stop := INF
		if t.next < stops.size():
			stop = maxf(stops[t.next] + LEN * 0.5 - t.head, 0.0)
		# word gets round: stop well before the hole (if there is room to)
		var free := _free(t, 95.0, _alarm > 12.0)
		var want := minf(SPEED, sqrt(2.0 * BRAKE * maxf(free - 10.0, 0.0))) if free < 95.0 else SPEED
		want = minf(want, sqrt(2.0 * BRAKE * 0.9 * stop) + 0.12)
		if not on:
			want = 0.0
		t.speed = move_toward(t.speed, want, BRAKE * (1.3 if want > t.speed else 1.7) * dt)
		var before := t.head
		t.head += minf(t.speed * dt, stop)
		var hear := to_local(focus).z - PASS
		if before < hear and t.head >= hear and absf(focus.x) < 60.0 and t.speed > 5.0:
			passing.emit(k)
		if t.head != before:
			_place(t)
		if stop < 0.05:
			t.standing = true
			t.speed = 0.0
			t.time = 0.0
		elif t.head - LEN > END + 8.0:
			if trains.all(func(o): return o == t or o.head - LEN > -END + 12.0):
				reset_train(t, -END - 8.0)
			else:
				t.speed = 0.0
				t.head = END + 8.1 + LEN
		elif t.speed > 0.5 and not track_ok(t.head + 0.5):
			derail(t)

## At the platform: doors open, people get out and in, doors close.
func _stand(t: Train, dt: float) -> void:
	t.time += dt
	var go := t.time > DWELL and (t.boarding == 0 or t.time > DWELL + 12.0) and service and on
	var want := 0.0 if go or t.time < 0.5 or not service else 1.0
	if t.open != want:
		t.open = move_toward(t.open, want, dt / 0.8)
		for l in t.leaves:
			l[0].position.z = l[1] * 0.62 * t.open
		if t.open == 1.0:
			opened.emit(t, t.next)
	if go and t.open <= 0.0 and _free(t, 60.0, _alarm > 12.0) > 45.0:
		t.standing = false
		t.next += 1

## The train comes off the rails with all its speed; the cars stay coupled.
func derail(t: Train) -> void:
	if not t.running:
		return
	t.running = false
	t.standing = false
	for c in t.cars:
		c.freeze = false
		c.linear_velocity = global_basis * Vector3(randf_range(-0.8, 0.8), 0, t.speed)
		c.angular_velocity = Vector3(randf_range(-0.1, 0.3), randf_range(-0.25, 0.25), randf_range(-0.2, 0.2))
	for i in t.cars.size() - 1:
		var j := PinJoint3D.new()
		add_child(j)
		j.position = (t.cars[i].position + t.cars[i + 1].position) * 0.5 + Vector3(0, -0.9, 0)
		j.node_a = j.get_path_to(t.cars[i])
		j.node_b = j.get_path_to(t.cars[i + 1])
	derailed.emit(t.cars[0].global_position, t.speed)

## Is the tunnel open somewhere within `r` metres of `c`?
func open_near(c: Vector3, r: float) -> bool:
	c = to_local(c)
	if not breached or absf(c.x) > r:
		return false
	for i in range(maxi(floori((c.z - r + END) / RING), 0), mini(floori((c.z + r + END) / RING), rings.size() - 1) + 1):
		if null in rings[i]:
			return true
	return false

## A blast at `c`: lining inside the radius shatters, roof just outside it comes down too.
## Returns the pieces of concrete it made (loose bodies).
func blast(c: Vector3, r: float) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	var world := c
	c = to_local(c)
	if absf(c.x) > r * 1.2 + INNER_W:
		return out
	_open_up(c.z - r * 1.2 - RING, c.z + r * 1.2 + RING)
	for i in range(maxi(floori((c.z - r * 1.2 + END) / RING), 0), mini(floori((c.z + r * 1.2 + END) / RING), rings.size() - 1) + 1):
		for part in rings[i].size():
			var b: RigidBody3D = rings[i][part]
			if b == null:
				continue
			var off := b.position - c
			off.y /= DigTerrain.DEPTH
			var d := off.length()
			if d < r * (1.12 if part < 2 else 1.0):
				rings[i][part] = null
				breached = true
				out.append_array(_shatter(b, part, world, r))
	if not out.is_empty():      # now one can look along it
		for m in _modules:
			if m != null and absf(m.position.z - c.z) < 110.0:
				m.get_child(0).visible = true
	c = world
	for t in trains:
		if t.running and t.cars.any(func(k): return k.global_position.distance_to(c) < r + 5.0):
			derail(t)
		if t.running:
			continue
		for k in t.cars:
			var d := k.global_position.distance_to(c)
			if d < r + 7.0:
				k.sleeping = false
				var dir := k.global_position - c
				dir.y = absf(dir.y) * 0.4 + 2.0
				k.apply_impulse(dir.normalized() * k.mass * 6.0 * (1.0 - d / (r + 7.0)), Vector3(0, -0.6, randf_range(-3, 3)))
	return out

func resume(gone: Array) -> void:
	for q: Vector2i in gone:
		_open_up(_ring_z(q.x), _ring_z(q.x))
		if rings[q.x][q.y]:
			rings[q.x][q.y].queue_free()
			rings[q.x][q.y] = null
		breached = true
	for m in _modules:
		if m != null and gone.any(func(q): return absf(m.position.z - _ring_z(q.x)) < 110.0):
			m.get_child(0).visible = true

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
