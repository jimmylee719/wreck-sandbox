class_name Crowd
extends Node3D
## People who spend the day somewhere: the zoo, the aquarium, the outlet village. They come in at a gate, walk along the
## paths from one thing to the next, stop and look, go into a shop and come out with a bag, and go home when it closes
## or when something bangs. Only while the player is near.

class Guest:
	var p: People.Person
	var way: Array[Vector3] = []
	var spot := []               # [place, what they look at, what they may do there, name]
	var time := 0.0
	var there := false
	var home := false
	var fan := false             # came to see the special one: stays to the end
	var bag: MeshInstance3D

var scene: Node3D
var middle := Vector3.ZERO
var reach := 260.0
var opens := 9.0
var closes := 18.0
var gates: Array[Vector3] = []
var spots: Array[Callable] = []  # each gives a new place to stand
var special := -1:               # one of them everybody wants to see just now
	set(v):
		if v >= 0 and v != special:      # the word gets round
			special = v
			for g in folks:
				if g.there: g.time = minf(g.time, randf_range(0.0, 8.0))
				elif g.p.state == People.DUTY and not g.home and randf() < 0.6: _choose(g)      # turns round on the way
		special = v
var walls: Array[Rect2] = []     # nobody ever stands in these
var folks: Array[Guest] = []
var visits := 0                  # so many times somebody has stopped somewhere
var bought := 0
var _star := AStar3D.new()
var _tick := 0

func path(at: Vector3) -> int:
	_star.add_point(_star.get_point_count(), at)
	return _star.get_point_count() - 1

func link(a: int, b: int) -> void:
	_star.connect_points(a, b)

func start(n: int, bags := false) -> void:
	for p in scene.people.hire(n):
		var g := Guest.new()
		g.p = p
		p.node.set_instance_shader_parameter("shirt", Color.from_hsv(randf(), 0.6, 0.9))
		p.node.set_instance_shader_parameter("trousers", Color.from_hsv(randf(), 0.3, 0.45))
		p.node.set_instance_shader_parameter("hair", [Color(0.14, 0.11, 0.10), Color(0.45, 0.28, 0.15), Color(0.85, 0.66, 0.34)].pick_random())
		if randf() < 0.4:
			p.node.scale = Vector3.ONE * randf_range(0.66, 0.85)      # children
		if bags:
			var c := Color.from_hsv(randf(), 0.65, 0.95)
			g.bag = MeshInstance3D.new()
			g.bag.mesh = MeshUtil.cached("bag%d" % (folks.size() % 6), func(st: SurfaceTool):
				MeshUtil.add_box(st, Vector3(0, -0.20, 0), Vector3(0.16, 0.34, 0.30), c)
				MeshUtil.add_box(st, Vector3(0.082, -0.18, 0), Vector3(0.01, 0.12, 0.16), Color.WHITE)
				for z: float in [-0.07, 0.07]:
					MeshUtil.add_box(st, Vector3(0, 0.03, z), Vector3(0.02, 0.14, 0.02), c.darkened(0.3)))
			g.bag.position = Vector3(0.36, 0.72, 0)
			g.bag.visible = false
			p.node.add_child(g.bag)
		folks.append(g)

func open() -> bool:
	return scene.city.hour > opens and scene.city.hour < closes

func here() -> int:
	return folks.filter(func(g): return g.p.state == People.DUTY).size()

## Along the paths, a little to one side of the middle.
func walk(from: Vector3, to: Vector3) -> Array[Vector3]:
	var a := _star.get_closest_position_in_segment(from)
	var b := _star.get_closest_position_in_segment(to)
	var ids := Array(_star.get_id_path(_star.get_closest_point(from), _star.get_closest_point(to)))
	var pts: Array = ids.map(func(i): return _star.get_point_position(i))
	if pts.size() > 1 and a.distance_to(pts[1]) <= pts[0].distance_to(pts[1]) and _between(a, pts[0], pts[1]):      # not back first
		pts.remove_at(0)
	if pts.size() > 1 and _between(b, pts[-1], pts[-2]):
		pts.remove_at(pts.size() - 1)
	pts.push_front(a)
	pts.append(b)
	var off := Vector3(randf_range(-1.1, 1.1), 0, randf_range(-1.1, 1.1))
	var got: Array[Vector3] = []
	for q: Vector3 in pts:
		if got.is_empty() or got[-1].distance_to(q + off) > 1.0:
			got.append(q + off)
	got.append(to)
	return got

static func _between(p: Vector3, a: Vector3, b: Vector3) -> bool:
	return absf(p.distance_to(a) + p.distance_to(b) - a.distance_to(b)) < 0.1

func _vanish(g: Guest) -> void:
	g.p.state = People.IDLE
	g.p.node.visible = false
	g.p.pos = Vector3(0, -80, 0)
	g.p.run = false
	g.p.act = ""
	g.way.clear()
	if g.bag:
		g.bag.visible = false

func _appear(g: Guest, at: Vector3) -> void:
	var p := g.p
	p.pos = Vector3(at.x, 0, at.z)
	p.floor_y = City.height(at.x, at.z)
	p.state = People.DUTY
	p.act = ""
	p.look = Vector3.INF
	p.run = false
	p.goal = p.pos
	p.node.position = p.pos + Vector3(0, p.floor_y, 0)
	p.node.visible = true
	p.node.reset_physics_interpolation()
	g.home = false
	g.there = false

func _go(g: Guest, to: Vector3) -> void:
	g.way = walk(g.p.pos, to)
	g.p.goal = g.way.pop_front()
	g.p.look = Vector3.INF
	g.p.act = ""
	g.p.node.visible = true
	g.there = false
	g.time = 0.0

func _choose(g: Guest) -> void:
	g.fan = special >= 0 and randf() < 0.85
	g.spot = spots[special if g.fan else randi() % spots.size()].call()
	_go(g, g.spot[0])

func _leave(g: Guest) -> void:
	g.home = true
	g.p.run = not open() or scene.people.last_blast > scene.people.clock - 5.0      # somebody holds the gate open for them
	_go(g, gates.pick_random() + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)))

func _mind(g: Guest, dt: float, near: bool) -> void:
	var p := g.p
	g.time -= dt
	if p.state == People.IDLE:
		if near and open() and g.time <= 0.0 and scene.people.last_blast < scene.people.clock - 30.0:
			if scene.people.clock < 6.0 or _fresh:      # one comes to a place that is full already
				g.spot = spots.pick_random().call()
				_appear(g, _star.get_closest_position_in_segment(g.spot[0]))
				_go(g, g.spot[0])
			else:
				_appear(g, gates.pick_random())
				_choose(g)
		return
	if p.state != People.DUTY:   # thrown about, or on the way to hospital
		p.node.visible = true
		g.way.clear()
		g.there = false
		return
	if not near:
		_vanish(g)
		return
	for r in walls:              # pushed aside by somebody
		if r.has_point(Vector2(p.pos.x, p.pos.z)):
			var c := r.get_center()
			var q := Vector2(p.pos.x, p.pos.z) - c
			if absf(q.x) / r.size.x > absf(q.y) / r.size.y:
				p.pos.x = c.x + signf(q.x) * (r.size.x * 0.5 + 0.05)
			else:
				p.pos.z = c.y + signf(q.y) * (r.size.y * 0.5 + 0.05)
	if not g.home and (not open() or scene.people.last_blast > scene.people.clock - 1.0 and scene.people.last_at.distance_to(p.pos) < 120.0):
		_leave(g)
		return
	if g.there:
		if g.time <= 0.0:
			if g.p.act == "in":
				bought += 1
				if g.bag:
					g.bag.visible = true
			if randf() < 0.10:
				_leave(g)
			else:
				_choose(g)
		return
	if Vector2(p.pos.x - p.goal.x, p.pos.z - p.goal.z).length() < 0.8 or g.time < -45.0:
		g.time = 0.0
		if not g.way.is_empty():
			p.goal = g.way.pop_front()
		elif g.home:
			_vanish(g)
			g.time = randf_range(15.0, 50.0)
		else:
			g.there = true
			visits += 1
			p.look = g.spot[1]
			p.act = g.spot[2].pick_random()
			g.time = randf_range(30.0, 55.0) if g.fan and special >= 0 else randf_range(9.0, 24.0)
			if p.act == "in":    # inside the shop
				p.node.visible = false
				g.time = randf_range(6.0, 14.0)

var _fresh := false
var _was_near := false

func _physics_process(dt: float) -> void:
	_tick += 1
	var near: bool = scene.people.focus.distance_to(middle) < reach
	if near and not _was_near:
		_fresh = true
		for g in folks:
			g.time = 0.0
	_was_near = near
	for i in range(_tick % 10, folks.size(), 10):
		_mind(folks[i], dt * 10.0, near)
	if _fresh and _tick % 10 == 9 and near and folks.any(func(g): return g.p.state != People.IDLE):
		_fresh = false
