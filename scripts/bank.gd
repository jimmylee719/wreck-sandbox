class_name Bank
extends Node3D
## The two banks (C36): a stone front with columns, cash machines with a queue, a guard at the door, an armoured van that
## comes for the takings, and a vault nothing can break. Blow one up and the street is full of money.
## Also what shops do over the day: awnings, shutters that come down at night, and the rubbish that is put out for the lorry.

const HOURS := {"Bakery": [6, 20], "Cafe": [6, 22], "Supermarket": [6, 24], "Deli": [0, 24], "Pharmacy": [8, 22], "Barber": [9, 19], "Arcade": [10, 24],
	"Bank": [9, 17], "Pizza": [10, 24], "Burgers": [7, 24], "Noodles": [10, 23], "Bubble tea": [10, 23], "City hall": [8, 17], "Post office": [8, 18], "Library": [9, 21], "Primary school": [7, 17]}
const PUT_OUT := 20.0            # o'clock: rubbish bags come out
const TAKEN := 8.0               # and by then they are gone

var scene: Node
var guards: Array[People.Person] = []
var vaults := {}                 # building -> the vault that came out of it
var visits := 0                  # of the armoured van
var bursts := 0
var collected := 0               # heaps of bags the lorry has taken
var piles: Array = []            # [place, there?]
var _bags: MultiMesh
var _shut: Array = []            # [shutter, light, building, hours]
var _out := false
var _tick := 0

static func open(what: String, h: float) -> bool:
	var q: Array = HOURS.get(what, [9, 21])
	return h >= q[0] and h < q[1]

# ---------------------------------------------------------------- the building (before the city is built)

## Two buildings in busy streets become banks.
static func choose() -> void:
	City.banks = []
	for near: Vector2 in [Vector2(60, -50), Vector2(-110, 110)]:
		var best: City.Building
		var score := INF
		for i in range(City.MIDDLE.size() + City.LANDMARKS.size(), City.buildings.size()):
			var b := City.buildings[i]
			var d := Vector2(b.pos.x, b.pos.z).distance_to(near)
			if d > score or City.edits.has(b.lot) or b.out == Vector3.ZERO or b.works not in [Works.RC, Works.STEEL, Works.PRECAST] or b in City.banks or City.stations.any(func(s): return s.b == b) or _face(b) < 8.5:
				continue
			if City.street_trees.any(func(t): return absf((t - b.door).dot(_along(b))) < 5.0 and (t - b.door).dot(b.out) > 0.0 and (t - b.door).dot(b.out) < 1.9):
				continue
			best = b
			score = d
		if best == null:
			continue
		best.works = Works.RC
		best.floors = 4
		best.turn = 0
		best.roof = []
		best.wall = Color(0.88, 0.84, 0.74)
		best.stripe = Color(0.74, 0.69, 0.58)
		City.banks.append(best)

static func _along(b: City.Building) -> Vector3:
	return Vector3(absf(b.out.z), 0, absf(b.out.x))

static func _face(b: City.Building) -> float:
	return _along(b).dot(b.size())

## Columns, one in front of every pillar of the house, and the places at the cash machines.
static func plan() -> void:
	for b in City.banks:
		var u := _along(b)
		var wall := b.pos + b.out * absf(b.out.dot(b.size())) * 0.5
		wall.y = 0.0
		var n := roundi((_face(b) - 0.5) / b.bay)
		for k in n + 1:
			var at := wall + u * (k - n * 0.5) * b.bay + b.out * 0.36
			if absf((at - b.door).dot(u)) > 0.95:
				Daily._thing("bankcol", at, atan2(b.out.x, b.out.z))
		var side := 1.0 if (wall - b.door).dot(u) >= 0.0 else -1.0
		for k in 2:
			Daily._spot(b.door + u * side * (2.2 + k * 0.95) + b.out * 1.15, -b.out, "atm%d" % k, [Vector2(0, 24)])
		for k in 3:
			Daily._spot(b.door + u * side * (2.7 + k * 0.2) + b.out * (2.0 + k * 0.62), -b.out, "queue%d" % k, [Vector2(7, 22)])

static func props(got: Dictionary) -> void:
	got["bankcol"] = func(st: SurfaceTool):
		var c := Color(0.93, 0.90, 0.82)
		MeshUtil.add_box(st, Vector3(0, 0.16, 0), Vector3(0.74, 0.32, 0.62), c.darkened(0.12))
		for k in 3:
			MeshUtil.add_box(st, Vector3(0, 2.92, 0), Vector3(0.44, 5.3, 0.25), c, Basis(Vector3.UP, k * PI / 3.0))
		for y: float in [0.42, 5.42]:
			for k in 3:
				MeshUtil.add_box(st, Vector3(0, y, 0), Vector3(0.52, 0.14, 0.30), c.darkened(0.06), Basis(Vector3.UP, k * PI / 3.0))
		MeshUtil.add_box(st, Vector3(0, 5.62, 0), Vector3(0.70, 0.28, 0.60), c.darkened(0.04))

# ---------------------------------------------------------------- the running city

func setup() -> void:
	guards = scene.people.hire(City.banks.size())
	for i in City.banks.size():
		_front(City.banks[i])
		var p := guards[i]
		p.node.set_instance_shader_parameter("shirt", Color(0.16, 0.20, 0.32))
		p.node.set_instance_shader_parameter("trousers", Color(0.10, 0.11, 0.16))
		p.node.set_instance_shader_parameter("hair", Color(0.10, 0.12, 0.20))
	for n: int in scene.daily.kinds:
		if City.buildings[n].works < Works.PIER:
			_shutter(City.buildings[n], scene.daily.kinds[n])
	for b in City.buildings.slice(0, City.in_town_count):
		if b.out == Vector3.ZERO or b.works >= Works.PIER or b.works == Works.SITE or b.seed % 2 == 0:
			continue
		var k := Cycles.kerb(b.seed - 1, 5.0)
		if k.is_empty():
			continue
		var at: Vector3 = City.doorstep(b) + b.out * 0.95 + _along(b) * 1.9
		if Daily.stops.any(func(s): return s[0].distance_to(at) < 7.0) or Curbside.hydrants.any(func(h): return h.distance_to(at) < 1.4) or City.lamps.any(func(l): return l[0].distance_to(at) < 0.9) or City.street_trees.any(func(t): return t.distance_to(at) < 0.9) or Railway.blocked(at.x, at.z, 0.6) or Metro.blocked(at.x, at.z, 0.8):
			continue
		piles.append([at, false])
	_bags = MultiMesh.new()
	_bags.transform_format = MultiMesh.TRANSFORM_3D
	_bags.mesh = MeshUtil.cached("bags", func(st: SurfaceTool):
		for q in [[Vector3(-0.42, 0.24, 0), 0.50, 0.3], [Vector3(0.10, 0.27, 0.08), 0.56, 1.1], [Vector3(0.56, 0.21, -0.04), 0.44, 0.7], [Vector3(-0.12, 0.62, 0.02), 0.44, 2.0]]:
			var c := Color(0.13, 0.14, 0.17) if q[2] != 0.7 else Color(0.22, 0.42, 0.66)
			for k in 2:
				MeshUtil.add_box(st, q[0], Vector3(q[1], q[1] * 0.86, q[1] * 0.8), c, Basis.from_euler(Vector3(0.15 * k, q[2] + k * PI * 0.25, 0.1)))
			MeshUtil.add_box(st, q[0] + Vector3(0, q[1] * 0.5, 0), Vector3(0.12, 0.14, 0.12), c.lightened(0.1), Basis(Vector3.UP, q[2])))
	_bags.instance_count = piles.size()
	for i in piles.size():
		_bags.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), piles[i][0]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _bags
	mi.custom_aabb = AABB(Vector3(-300, -2, -300), Vector3(600, 6, 600))
	add_child(mi)
	_hours(true)

## Gable, steps' edge and cash machines. They go when the wall behind them does.
func _front(b: City.Building) -> void:
	var u := _along(b)
	var wall := b.pos + b.out * absf(b.out.dot(b.size())) * 0.5
	wall.y = 0.0
	var node := Node3D.new()
	node.transform = Transform3D(Basis.looking_at(-b.out), wall)
	add_child(node)
	var wide := _face(b)
	var door := (b.door - wall).dot(node.basis.x)
	var side := (1.0 if (wall - b.door).dot(u) >= 0.0 else -1.0) * signf(node.basis.x.dot(u))
	var mi := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(0.91, 0.88, 0.79)
	MeshUtil.add_box(st, Vector3(0, 6.02, 0.36), Vector3(wide + 0.3, 0.50, 0.72), c)
	MeshUtil.add_box(st, Vector3(0, 6.34, 0.42), Vector3(wide + 0.6, 0.16, 0.92), c.darkened(0.08))
	var g := minf(wide * 0.36, 5.2)
	for k in 7:                  # the gable, in steps like everything here
		var w := g * (1.0 - k / 7.0)
		MeshUtil.add_box(st, Vector3(0, 6.55 + k * 0.26, 0.34), Vector3(w * 2.0, 0.27, 0.62), c.darkened(0.03 * (k % 2)))
	for k in 3:
		MeshUtil.add_box(st, Vector3(0, 6.98, 0.66), Vector3(0.70, 0.40, 0.06), Color(0.95, 0.74, 0.20), Basis(Vector3.BACK, k * PI / 3.0))      # a gold coin
	for k in 2:
		var x := door + side * (2.2 + k * 0.95)
		MeshUtil.add_box(st, Vector3(x, 1.15, 0.24), Vector3(0.74, 1.70, 0.36), Color(0.20, 0.36, 0.56))
		MeshUtil.add_box(st, Vector3(x, 1.50, 0.43), Vector3(0.44, 0.34, 0.03), Color(0.55, 0.90, 1.0, 0.0))
		MeshUtil.add_box(st, Vector3(x, 1.14, 0.47), Vector3(0.50, 0.06, 0.14), Color(0.72, 0.74, 0.76))
		MeshUtil.add_box(st, Vector3(x, 0.92, 0.43), Vector3(0.36, 0.06, 0.03), Color(0.46, 0.74, 0.48))
		MeshUtil.add_box(st, Vector3(x, 1.86, 0.44), Vector3(0.60, 0.16, 0.03), Color(0.95, 0.76, 0.24, 0.0))
	st.set_material(MeshUtil.material())
	mi.mesh = st.commit()
	node.add_child(mi)
	var l := Label3D.new()
	l.text = Lang.t("Bank")
	l.font_size = 96
	l.pixel_size = 0.0062
	l.outline_size = 0
	l.modulate = Color(0.30, 0.24, 0.12)
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.visibility_range_end = 160.0
	l.position = Vector3(0, 6.03, 0.735)
	node.add_child(l)
	scene.daily._signs.append([node, b])

## Awning, roller shutter and the light over the window of a shop.
func _shutter(b: City.Building, what: String) -> void:
	var node := Node3D.new()
	node.transform = Transform3D(Basis.looking_at(-b.out), b.door + b.out * (0.16 if b.works not in [Works.BRICK, Works.TIMBER] else 0.2))
	add_child(node)
	var col := Color(0.8, 0.3, 0.2)
	for s in Daily.SHOPS:
		if s[0] == what:
			col = s[1]
	if scene.city.use[b.seed - 1] == CityLife.SHOP and what != "Bank":
		var a := MeshInstance3D.new()
		a.mesh = MeshUtil.cached("awning_" + what, func(st: SurfaceTool):
			for k in 8:
				var c := col if k % 2 == 0 else Color(0.96, 0.95, 0.90)
				MeshUtil.add_box(st, Vector3((k - 3.5) * 0.36, 2.20, 0.58), Vector3(0.36, 0.04, 1.10), c, Basis(Vector3.RIGHT, 0.30))
				MeshUtil.add_box(st, Vector3((k - 3.5) * 0.36, 1.97, 1.10), Vector3(0.36, 0.17, 0.03), c))
		a.visibility_range_end = 260.0
		node.add_child(a)
	var s := MeshInstance3D.new()
	s.mesh = MeshUtil.cached("shutter", func(st: SurfaceTool):
		for k in 11:
			MeshUtil.add_box(st, Vector3(0, 0.12 + k * 0.20, 0.06), Vector3(1.50, 0.17, 0.06), Color(0.60, 0.62, 0.65))
		MeshUtil.add_box(st, Vector3(0, 1.12, 0.045), Vector3(1.50, 2.2, 0.05), Color(0.42, 0.44, 0.47)))
	s.visibility_range_end = 200.0
	node.add_child(s)
	var l := MeshInstance3D.new()
	l.mesh = MeshUtil.cached("sign_glow", func(st: SurfaceTool): MeshUtil.add_box(st, Vector3(0, 3.06, 0.20), Vector3(2.1, 0.07, 0.10), Color.WHITE))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col.lightened(0.45) * 1.7
	l.material_override = m
	l.visibility_range_end = 420.0
	node.add_child(l)
	scene.daily._signs.append([node, b])
	_shut.append([s, l, b, what])

func _hours(now := false) -> void:
	var h: float = scene.city.hour
	var dark: bool = scene.city.night() > 0.3
	for s in _shut:
		var on := open(s[3], h)
		if s[0].visible == on or now:
			s[0].visible = not on
		s[1].visible = on and dark

func _physics_process(_dt: float) -> void:
	_tick += 1
	if _tick % 60 == 7:
		_hours()
		_rubbish()
		for i in guards.size():
			_guard(guards[i], City.banks[i])
	if _tick % 20 == 3:
		_queue()

## The first in the queue goes to the machine that is free.
func _queue() -> void:
	for b in City.banks:
		if b.door.distance_to(scene.people.focus) > 130.0:
			continue
		var at := {}
		for s in scene.daily._near:
			if (s.act.begins_with("atm") or s.act.begins_with("queue")) and s.at.distance_to(b.door) < 8.0:
				at[s.act] = s
		for want in [["atm0", "queue0"], ["atm1", "queue0"], ["queue0", "queue1"], ["queue1", "queue2"]]:
			var to: Daily.Spot = at.get(want[0])
			var from: Daily.Spot = at.get(want[1])
			if to and from and to.who == null and from.who and from.who.state == People.PLAY:
				var p := from.who
				from.who = null
				scene.daily.take(p, to, false)

func _guard(p: People.Person, b: City.Building) -> void:
	var there: bool = open("Bank", scene.city.hour) and b.door.distance_to(scene.people.focus) < 190.0 and scene.people._stands(b.seed - 1)
	if p.state == People.IDLE and there:
		p.pos = b.door + b.out * 0.9 + _along(b) * 1.0
		p.floor_y = 0.0
		p.goal = p.pos
		p.look = p.pos + b.out * 10.0
		p.act = ""
		p.state = People.DUTY
		p.node.visible = true
		p.node.position = p.pos
		p.node.reset_physics_interpolation()
	elif p.state == People.DUTY and not there:
		p.state = People.IDLE
		p.node.visible = false
		p.pos = Vector3(0, -80, 0)

# ---------------------------------------------------------------- the rubbish

func _rubbish() -> void:
	var h: float = scene.city.hour
	var out := h >= PUT_OUT or h < TAKEN
	if out != _out:
		_out = out
		for i in piles.size():
			_pile(i, out and not scene.terrain.dug_at(piles[i][0]))
	if not out:
		return
	for c in scene.traffic.cars:
		if c.kind == "garbage" and not c.waiting:
			for i in piles.size():
				if piles[i][1] and piles[i][0].distance_to(c.pos) < 6.5:
					_pile(i, false)
					collected += 1

func _pile(i: int, there: bool) -> void:
	piles[i][1] = there
	_bags.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.3).scaled(Vector3.ONE if there else Vector3.ZERO), piles[i][0]))

# ---------------------------------------------------------------- when it is blown up

func blast(at: Vector3, r: float) -> void:
	for i in piles.size():
		if piles[i][1] and piles[i][0].distance_to(at) < r * 2.0:
			_pile(i, false)
	for b in City.banks:
		if City.gap(b, at) > r * 0.9 or vaults.has(b) and is_instance_valid(vaults[b]):
			continue
		bursts += 1
		scene.events.burst(b.pos + Vector3(0, 3.0, 0) + b.out * (absf(b.out.dot(b.size())) * 0.5 + 1.0), b.out, 260)
		var v: RigidBody3D = scene._body(60.0, false)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.7, 1.8, 1.6)
		cs.shape = box
		v.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = MeshUtil.cached("vault", func(st: SurfaceTool):
			var steel := Color(0.50, 0.54, 0.58)
			MeshUtil.add_box(st, Vector3.ZERO, Vector3(1.7, 1.8, 1.6), steel)
			for x: float in [-0.8, 0.8]:
				for y: float in [-0.85, 0.85]:
					MeshUtil.add_box(st, Vector3(x, y, 0), Vector3(0.18, 0.18, 1.68), steel.darkened(0.3))
			for k in 4:
				MeshUtil.add_box(st, Vector3(0, 0, -0.84), Vector3(1.30, 0.55, 0.10), steel.lightened(0.18), Basis(Vector3.BACK, k * PI * 0.25))
			for k in 3:
				MeshUtil.add_box(st, Vector3(0, 0, -0.96), Vector3(0.74, 0.07, 0.07), Color(0.95, 0.74, 0.20), Basis(Vector3.BACK, k * PI / 3.0))
			MeshUtil.add_box(st, Vector3(0, 0, -0.98), Vector3(0.18, 0.18, 0.12), Color(0.95, 0.74, 0.20)))
		v.add_child(mi)
		v.position = b.pos + Vector3(0, 1.1, 0)
		v.linear_velocity = Vector3(0, 2.0, 0)
		vaults[b] = v
