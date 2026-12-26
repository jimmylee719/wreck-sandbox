class_name Airlift
extends Node3D
## Nobody is left behind in a deep hole (C34). An orange helicopter hovers over it, lets a rescuer down on a cable, and they
## come up together, one after another; then it flies them to the hospital (Response.admit).

enum { OFF, COMING, LOWER, HOOK, RAISE, HOSPITAL, AWAY }
const DEEP := -4.5               # less deep than this the firefighters throw them a rope
const SEATS := 6

var scene: Node3D
var response: Response
var people: People
var state := OFF
var node: Node3D
var hook := 0.0                  # height of the end of the cable
var aboard: Array[People.Person] = []
var lifted := 0
var who: People.Person           # the one it has come for
var _man: People.Person          # hangs on the cable
var _rope: MeshInstance3D
var _v := Vector3.ZERO
var _t := 0.0                    # seconds in this state
var _tick := 0
var _to: Dictionary              # the hospital
var _roofed := {}                # person -> under a roof, no way for a cable

static func mesh() -> ArrayMesh:
	return MeshUtil.cached("airlift", func(st: SurfaceTool):
		var c := Color(0.96, 0.46, 0.12)
		var w := Color(0.96, 0.96, 0.94)
		var g := Color(0.12, 0.17, 0.22)
		MeshUtil.add_box(st, Vector3(0, 0.1, 0.2), Vector3(2.3, 2.1, 5.0), c)
		MeshUtil.add_box(st, Vector3(0, 0.05, 0.2), Vector3(2.36, 0.5, 5.04), w)
		MeshUtil.add_box(st, Vector3(0, 0.25, -2.7), Vector3(2.0, 1.5, 1.2), g)
		MeshUtil.add_box(st, Vector3(0, -0.55, -2.8), Vector3(1.9, 0.7, 1.5), c)
		MeshUtil.add_box(st, Vector3(0, 1.35, 0.4), Vector3(1.3, 0.7, 2.6), w)
		MeshUtil.add_box(st, Vector3(0, 0.55, 5.0), Vector3(0.6, 0.7, 5.2), c)
		MeshUtil.add_box(st, Vector3(0, 1.5, 7.3), Vector3(0.2, 2.3, 1.1), w, Basis(Vector3.RIGHT, -0.3))
		for x: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(x * 1.17, 0.25, 0.6), Vector3(0.06, 1.3, 1.6), g)      # the doors
			MeshUtil.add_box(st, Vector3(x * 1.1, -1.35, 0.0), Vector3(0.14, 0.14, 4.4), Color(0.25, 0.27, 0.30))
			for z: float in [-1.2, 1.2]:
				MeshUtil.add_box(st, Vector3(x * 1.0, -1.05, z), Vector3(0.1, 0.6, 0.1), Color(0.25, 0.27, 0.30))
			for q in [Vector3(0.05, 0.75, 0.25), Vector3(0.05, 0.25, 0.75)]:      # a green cross
				MeshUtil.add_box(st, Vector3(x * 1.2, 0.35, -1.2), q, Color(0.16, 0.56, 0.46))
		MeshUtil.add_box(st, Vector3(1.5, 1.0, 0.4), Vector3(0.9, 0.16, 0.2), Color(0.25, 0.27, 0.30)))      # the winch

func setup() -> void:
	_man = people.hire(1)[0]
	_man.node.set_instance_shader_parameter("shirt", Color(0.98, 0.50, 0.10))
	_man.node.set_instance_shader_parameter("trousers", Color(0.98, 0.50, 0.10))
	_man.node.set_instance_shader_parameter("hair", Color(0.96, 0.96, 0.94))

## Those who wait for it: far down, with the sky above them.
func waiting() -> Array:
	return people.list.filter(func(p): return p.state == People.STUCK and p.floor_y < DEEP and p.time > 3.0 and not _covered(p))

func _covered(p: People.Person) -> bool:
	if _tick % 60 == 0:
		_roofed.clear()
	if not _roofed.has(p):
		var a := Vector3(p.pos.x, p.floor_y + 2.2, p.pos.z)
		_roofed[p] = not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, Vector3(a.x, 90.0, a.z))).is_empty()
	return _roofed[p]

func _go(s: int) -> void:
	state = s
	_t = 0.0

func _physics_process(dt: float) -> void:
	_tick += 1
	_t += dt
	if state == OFF:
		if _tick % 30 == 0 and response.enabled and _t > 5.0:
			var all := waiting().filter(func(p): return scene.war.danger(p.pos) > 70.0)
			if not all.is_empty():
				_take_off(all)
		return
	node.get_node("Rotor").rotate_y(dt * 24.0)
	match state:
		COMING:
			if not _still(who, People.STUCK) or scene.war.danger(who.pos) < 50.0:
				_next()
				return
			var over := _above(who.pos)
			_fly(over, 34.0, dt)
			if Vector2(over.x - node.position.x, over.z - node.position.z).length() < 0.8 and absf(over.y - node.position.y) < 2.0 and _v.length() < 1.5:
				who.claimed = true
				hook = node.position.y - 1.6
				_man.state = People.CARRIED
				people._be_at(_man, Vector3(node.position.x, hook, node.position.z))
				_go(LOWER)
		LOWER:
			_fly(_above(who.pos), 3.0, dt)
			hook = move_toward(hook, who.floor_y + 0.1, dt * clampf((hook - who.floor_y) * 1.2, 2.0, 15.0))
			if not _still(who, People.STUCK):
				who.claimed = false
				_go(RAISE)
			elif hook < who.floor_y + 0.2:
				_go(HOOK)
		HOOK:                    # the belt round them
			_fly(_above(who.pos), 3.0, dt)
			if not _still(who, People.STUCK):
				who.claimed = false
				_go(RAISE)
			elif _t > 1.4:
				who.state = People.CARRIED
				_go(RAISE)
		RAISE:
			_fly(node.position if who.state != People.CARRIED else _above(who.pos), 3.0, dt)
			var top := node.position.y - 1.9
			hook = move_toward(hook, top, dt * clampf((top - hook) * 1.2, 2.0, 11.0))
			if hook > top - 0.1:
				_man.state = People.IDLE
				_man.node.visible = false
				if who.state == People.CARRIED:
					aboard.append(who)
					who.node.visible = false
					who.state = People.IDLE
					lifted += 1
					response.count_rescued(who.pos)
				_next()
		HOSPITAL:
			var b: City.Building = _to.b
			var roof := b.pos + Vector3(0, b.size().y + 5.0, 0)
			_fly(roof if Vector2(roof.x - node.position.x, roof.z - node.position.z).length() < 12.0 else Vector3(roof.x, maxf(roof.y + 12.0, 60.0), roof.z), 34.0, dt)
			if node.position.distance_to(roof) < 1.5 or _t > 40.0:
				for p in aboard:
					response.admit(p, _to)
				aboard.clear()
				_go(AWAY)
		AWAY:
			if _t > 2.5:
				if not waiting().is_empty():
					_next()
					return
				_fly(node.position + Vector3(260, 30, -180), 34.0, dt)
			if node.position.length() > 700.0 and node.position.distance_to(scene.target) > 420.0 or _t > 60.0:
				node.queue_free()
				node = null
				_go(OFF)
				return
	_hang(dt)

func _still(p: People.Person, s: int) -> bool:
	return p != null and p.state == s

func _take_off(all: Array) -> void:
	node = Node3D.new()
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var m := MeshInstance3D.new()
	m.mesh = mesh()
	node.add_child(m)
	var r := MeshInstance3D.new()
	r.name = "Rotor"
	r.mesh = Fleet.rotor()
	r.position.y = 1.9
	r.scale = Vector3.ONE * 1.4
	node.add_child(r)
	add_child(node)
	node.position = all[0].pos + Vector3(230, 85, -150)
	_v = Vector3.ZERO
	scene.sfx.make_loop("heli_loop", node, -8.0)
	if _rope == null:
		_rope = MeshInstance3D.new()
		_rope.mesh = MeshUtil.box_mesh(Vector3(0.09, 1.0, 0.09), Color(0.12, 0.12, 0.13))
		_rope.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_rope)
	response.say(Lang.f("A rescue helicopter is on its way to %s", [Lang.place(all[0].pos)]), "airlift", 12.0)
	_next()

## The nearest one who still waits; with nobody left (or no seat) to the hospital.
func _next() -> void:
	who = null
	var all := waiting().filter(func(p): return scene.war.danger(p.pos) > 50.0)
	if all.is_empty() or aboard.size() >= SEATS:
		if aboard.is_empty():
			_go(AWAY)
			return
		_to = response.hospital(node.position)
		_go(HOSPITAL if not _to.is_empty() else AWAY)
		return
	all.sort_custom(func(a, b): return a.pos.distance_squared_to(node.position) < b.pos.distance_squared_to(node.position))
	who = all[0]
	_go(COMING)

func _above(p: Vector3) -> Vector3:
	var top := 0.0
	for b in City.buildings_near(p, 20.0):
		top = maxf(top, b.pos.y + b.size().y)
	return Vector3(p.x, clampf(top + 10.0, 24.0, 110.0), p.z)

func _fly(goal: Vector3, fast: float, dt: float) -> void:
	var want := (goal - node.position).limit_length(1.0) * minf(goal.distance_to(node.position) * 0.7, fast)
	_v = _v.move_toward(want, 13.0 * dt)
	node.position += _v * dt
	var look := Vector3(_v.x, 0, _v.z)
	if look.length() > 3.0:
		var b := Basis.looking_at(look) * Basis.from_euler(Vector3(-look.length() * 0.012, 0, 0))
		node.basis = node.basis.orthonormalized().slerp(b, 1.0 - exp(-2.0 * dt))
	else:                        # level while it hovers
		var f := -node.basis.z
		f.y = 0.0
		node.basis = node.basis.orthonormalized().slerp(Basis.looking_at(f.normalized()), 1.0 - exp(-2.0 * dt))

## The cable and whoever is on it.
func _hang(dt: float) -> void:
	var out := state in [LOWER, HOOK, RAISE]
	_rope.visible = out
	if not out:
		return
	var sway := Vector3(sin(_tick * 0.021), 0, cos(_tick * 0.017)) * clampf((node.position.y - hook) * 0.012, 0.0, 0.35) * (0.2 if state == HOOK else 1.0)
	var at := Vector3(node.position.x, hook, node.position.z) + sway
	var a := node.position + Vector3(0, 0.6, 0)
	var b := at + Vector3(0, 1.9, 0)
	var y := (a - b).normalized()
	var x := y.cross(Vector3.FORWARD).normalized()
	_rope.global_transform = Transform3D(Basis(x, y * a.distance_to(b), x.cross(y)), (a + b) * 0.5)
	_place(_man, at, Vector3.FORWARD, 0.75)
	if who and who.state == People.CARRIED:
		_place(who, at + Vector3(0, -0.15, -0.42), Vector3.BACK, 0.9)

func _place(p: People.Person, at: Vector3, d: Vector3, arms: float) -> void:
	p.pos = Vector3(at.x, 0, at.z)
	p.floor_y = at.y
	p.dir = d
	p.phase += 0.03
	p.node.visible = true
	p.node.position = at
	people._show(p, 0.12, arms)
	p.node.position = at

## A blast close by: it sways and holds on. Whoever hangs on the cable lets go and is fetched again.
func blast(c: Vector3, r: float) -> void:
	if state == OFF:
		return
	if node.position.distance_to(c) < r * 2.0:
		_v += (node.position - c).normalized() * 9.0
	if who and who.state == People.CARRIED and Vector3(who.pos.x, who.floor_y, who.pos.z).distance_to(c) < r * 1.6:
		who.claimed = false
		people._throw(who, (Vector3(who.pos.x, who.floor_y, who.pos.z) - c).normalized() * 6.0)
