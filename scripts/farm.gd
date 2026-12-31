class_name Farm
extends Node3D
## The farms in the north (C37). Every farmyard has a flock in a fenced meadow, hens in the yard, a farmer, a tractor and a
## combine, and two fields: ploughed, sown, green, ripe, cut, and round again. The herd goes out in the morning and home to
## the barn at night; the machines work by daylight. What was done to a field stays on the ground.

enum { RIPE, STUBBLE, BARE, YOUNG }
const WIDE := 3.6                # metres a machine does in one go
const GROW := 1400.0             # seconds from seed to harvest
const HERDS := [["cow", 9], ["sheep", 14], ["pig", 9], ["horse", 7], ["cow", 8], ["sheep", 13]]

class Yard:
	var n := 0
	var at := Vector3.ZERO
	var out := Vector3.ZERO
	var side := Vector3.ZERO     # to the right when one looks out
	var barn := Vector3.ZERO     # its door
	var pen: Animals.Pen
	var fields: Array[Field] = []
	var farmer: People.Person
	var chore := 0.0
	var tractor: Machine
	var combine: Machine

class Field:
	var rect: Rect2
	var stage := RIPE
	var grown := 1.0             # 0..1
	var row := 0                 # so many are done
	var way: Array[Vector3] = [] # from the yard to its corner
	var mi: MultiMeshInstance3D
	var rows: Array = []         # row -> [[metres along, number of the plant]...]
	var cut: Array[int] = []
	var crop := 0                # Land.WHEAT or CABBAGE
	func count() -> int:
		return int(rect.size.x / WIDE)

class Machine:
	var held := 0                # ticks somebody has stood in its way
	var around := 0              # ticks it goes slowly round him
	var base := 0                # points of its way that were left before it had to
	var node: FarmMachine
	var yard: Yard
	var field: Field
	var pos := Vector3.ZERO
	var dir := Vector3.FORWARD
	var home := Vector3.ZERO
	var v := 0.0
	var way: Array[Vector3] = []
	var state := 0               # 0 parked, 1 on the way there, 2 at work, 3 on the way back
	var row := 0
	var down := false            # turning into the next row
	var low := 0.0
	var wait := 0.0
	var since := 0.0             # metres since the last bale
	var body: RigidBody3D        # once something has thrown it over

static var pens: Array = []      # yard -> Pen, only the plan
static var plots: Array = []     # yard -> [[Rect2, way there]...]
static var things: Array = []    # as Daily.things

var scene: Node3D
var herd: Animals
var yards: Array[Yard] = []
var bales: Array[RigidBody3D] = []
var ploughed := 0                # rows, all told
var sown := 0
var harvested := 0
var _tick := 0
var _painted := false
var _crowed := -1
var _hum: AudioStreamPlayer3D

# ---------------------------------------------------------------- the plan

static func _turn(y: Array) -> Array:
	var out: Vector3 = y[1]
	return [Vector3(y[0].x, 0, y[0].y), out, Basis(Vector3.UP, {Vector3.FORWARD: 0, Vector3.BACK: 2, Vector3.LEFT: 1, Vector3.RIGHT: 3}[out] * PI * 0.5) * Vector3.RIGHT]

## Nothing in the way between two places? 1: a road to cross, 2: no.
static func _between(a: Vector3, b: Vector3, room := 1.6) -> int:
	var n := maxi(ceili(a.distance_to(b) / 1.5), 1)
	var road := 0
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		if City.building_at(p.x, p.z, room) or Land.near_river(p.x, p.z) < 5.0 or Outskirts.trees.any(func(t): return Vector2(t.x - p.x, t.z - p.z).length() < room):
			return 2
		if not _fenced(p).is_empty():
			return 2
		if Land.near_road(p.x, p.z) < Land.ROAD:
			road = 1
	return road

static func _fenced(p: Vector3) -> Array:
	return pens.filter(func(q): return q != null and q.rect.grow(1.8).has_point(Vector2(p.x, p.z)))

## The way from `a` to `b` round the buildings of the yard at `m`; empty if there is none. Sets no foot on a road if it can.
static func _way(m: Vector3, a: Vector3, b: Vector3, roads := 0) -> Array[Vector3]:
	var got: Array[Vector3] = []
	if _between(a, b) <= roads:
		got.assign([b])
		return got
	var c := []
	for r: float in [17.0, 25.0]:
		for d: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
			c.append(m + Vector3(d.x, 0, d.y) * r)
	var best := INF
	var first := c.map(func(q): return _between(a, q) <= roads)
	var last := c.map(func(q): return _between(q, b) <= roads)
	for i in c.size():
		if not first[i]:
			continue
		if last[i] and a.distance_to(c[i]) + c[i].distance_to(b) < best:
			best = a.distance_to(c[i]) + c[i].distance_to(b)
			got.assign([c[i], b])
		for k in c.size():
			if k != i and last[k]:
				var l: float = a.distance_to(c[i]) + c[i].distance_to(c[k]) + c[k].distance_to(b)
				if l < best and _between(c[i], c[k]) <= roads:
					best = l
					got.assign([c[i], c[k], b])
	return got

static func plan() -> void:
	pens = []
	plots = []
	things = []
	var taken := []
	for i in Outskirts.YARDS.size():      # first a meadow for each
		var t := _turn(Outskirts.YARDS[i])
		var m: Vector3 = t[0]
		var door: Vector3 = m - t[2] * 8.0 + t[1] * 7.4
		var near := Land.fields.filter(func(f): return f not in taken and f[0].size.x * f[0].size.y < 3000.0)
		near.sort_custom(func(a, b): return a[0].get_center().distance_to(Vector2(m.x, m.z)) < b[0].get_center().distance_to(Vector2(m.x, m.z)))
		var pen: Animals.Pen = null
		for f: Array in near.slice(0, 9):
			var r: Rect2 = f[0].grow(-2.0)
			var to := Vector2(m.x, m.z) - r.get_center()
			var sides := [Vector3(signf(to.x), 0, 0), Vector3(0, 0, signf(to.y))]
			if absf(to.y) / r.size.y > absf(to.x) / r.size.x:
				sides.reverse()
			for d: Vector3 in sides:
				var gate := Vector3(r.get_center().x + d.x * r.size.x * 0.5, 0, r.get_center().y + d.z * r.size.y * 0.5)
				var way := _way(m, gate + d * 3.0, door + t[1] * 3.0)
				if way.is_empty():
					continue
				pen = Animals.fence(r, 4, d)
				pen.way = way
				pen.way.append(door)
				taken.append(f)
				f[1] = Land.LAWN
				Outskirts._paint(Vector3(f[0].position.x - 3.0, 0, f[0].position.y - 3.0), Vector3(f[0].end.x + 3.0, 0, f[0].end.y + 3.0), Land.LAWN)
				var corner := Vector3(r.get_center().x - d.x * (r.size.x * 0.5 - 4.0), 0, r.get_center().y - d.z * (r.size.y * 0.5 - 4.0))
				things.append(["prop", "trough", corner, 0.0 if d.x == 0.0 else PI * 0.5])
				things.append(["prop", "hayrack", corner + Traffic.right(d) * 6.0, 0.0 if d.x == 0.0 else PI * 0.5])
				if HERDS[i][0] == "pig":
					Outskirts._paint(corner - Vector3(6, 0, 6), corner + Vector3(8, 0, 8), Land.PLOUGHED)
				break
			if pen:
				break
		pens.append(pen)
		var at: Vector3 = m + t[2] * 2.0 - t[1] * 9.0
		things.append(["prop", "coop", at, atan2(-t[1].x, -t[1].z)])
	for i in Outskirts.YARDS.size():      # then two fields to plough
		var t := _turn(Outskirts.YARDS[i])
		var m: Vector3 = t[0]
		var from: Vector3 = m + t[1] * 11.0 - t[2] * 2.0
		var mine := []
		var near := Land.fields.filter(func(f): return f not in taken and f[1] != Land.RICE and f[0].size.x > 30.0)
		near.sort_custom(func(a, b): return a[0].get_center().distance_to(Vector2(m.x, m.z)) < b[0].get_center().distance_to(Vector2(m.x, m.z)))
		for roads in 2:
			for f: Array in near.slice(0, 10):
				if f in taken or mine.size() >= 2:
					continue
				var r: Rect2 = f[0]
				var z := r.position.y - 3.0 if m.z < r.get_center().y else r.end.y + 3.0
				var way := _way(m, from, Vector3(r.position.x + WIDE * 0.5, 0, z), roads)
				if not way.is_empty():
					taken.append(f)
					mine.append([r, way, f[1]])
		plots.append(mine)
	Land.woods = Land.woods.filter(func(w):      # no trees among the corn
		var q := Vector2(w[0].x, w[0].z)
		return not plots.any(func(m): return m.any(func(f): return f[0].grow(3.5).has_point(q))) and not pens.any(func(p): return p != null and p.rect.grow(1.5).has_point(q)))

static func props(got: Dictionary) -> void:
	var wood := Color(0.56, 0.38, 0.23)
	got["trough"] = func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.28, 0), Vector3(2.6, 0.44, 0.8), Color(0.60, 0.62, 0.64))
		MeshUtil.add_box(st, Vector3(0, 0.49, 0), Vector3(2.4, 0.04, 0.6), Color(0.32, 0.66, 0.84))
	got["hayrack"] = func(st: SurfaceTool):
		for x: float in [-1.1, 1.1]:
			MeshUtil.add_box(st, Vector3(x, 0.55, 0), Vector3(0.10, 1.1, 0.9), wood)
		MeshUtil.add_box(st, Vector3(0, 0.75, 0), Vector3(2.1, 0.5, 0.7), Color(0.90, 0.76, 0.36))
		MeshUtil.add_box(st, Vector3(0.2, 1.05, 0.05), Vector3(1.5, 0.22, 0.5), Color(0.94, 0.82, 0.44))
		for k in 6:
			MeshUtil.add_box(st, Vector3(-0.9 + k * 0.36, 0.72, 0.38), Vector3(0.05, 0.62, 0.05), wood)
	got["coop"] = func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 1.05, 0), Vector3(2.4, 1.2, 1.7), Color(0.78, 0.30, 0.22))
		for x: float in [-1.0, 1.0]:
			for z: float in [-0.7, 0.7]:
				MeshUtil.add_box(st, Vector3(x, 0.22, z), Vector3(0.12, 0.45, 0.12), wood)
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(0, 1.86, s * 0.50), Vector3(2.7, 0.09, 1.25), Color(0.36, 0.38, 0.42), Basis(Vector3.RIGHT, s * 0.52))
		MeshUtil.add_box(st, Vector3(-0.5, 0.92, -0.86), Vector3(0.5, 0.62, 0.04), Color(0.12, 0.10, 0.10))
		MeshUtil.add_box(st, Vector3(-0.5, 0.32, -1.3), Vector3(0.42, 0.05, 1.15), wood, Basis(Vector3.RIGHT, -0.5))
		MeshUtil.add_box(st, Vector3(0.55, 1.2, -0.86), Vector3(0.6, 0.4, 0.04), Color(0.95, 0.92, 0.84))
	got["scarecrow"] = func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.95, 0), Vector3(0.09, 1.9, 0.09), wood)
		MeshUtil.add_box(st, Vector3(0, 1.35, 0), Vector3(1.6, 0.16, 0.16), Color(0.30, 0.42, 0.66))
		MeshUtil.add_box(st, Vector3(0, 1.20, 0), Vector3(0.46, 0.62, 0.22), Color(0.30, 0.42, 0.66))
		MeshUtil.add_box(st, Vector3(0, 1.72, 0), Vector3(0.32, 0.32, 0.30), Color(0.92, 0.80, 0.56))
		MeshUtil.add_box(st, Vector3(0, 1.90, 0), Vector3(0.64, 0.05, 0.62), Color(0.80, 0.62, 0.28))
		MeshUtil.add_box(st, Vector3(0, 2.0, 0), Vector3(0.34, 0.18, 0.32), Color(0.80, 0.62, 0.28))

# ---------------------------------------------------------------- setting it up

func setup() -> void:
	for i in Outskirts.YARDS.size():
		var t := _turn(Outskirts.YARDS[i])
		var y := Yard.new()
		y.n = i
		y.at = t[0]
		y.out = t[1]
		y.side = t[2]
		y.barn = y.at - y.side * 8.0 + y.out * 7.4
		yards.append(y)
		y.farmer = scene.people.hire(1)[0]
		y.farmer.node.set_instance_shader_parameter("shirt", [Color(0.80, 0.24, 0.20), Color(0.24, 0.42, 0.70), Color(0.92, 0.72, 0.26)][i % 3])
		y.farmer.node.set_instance_shader_parameter("trousers", Color(0.22, 0.32, 0.52))
		y.farmer.node.set_instance_shader_parameter("hair", Color(0.90, 0.76, 0.42))
		if pens[i]:
			y.pen = pens[i]
			y.pen.name = "farm%d" % i
			y.pen.helper = y.farmer
			var who := {HERDS[i][0]: HERDS[i][1]}
			if HERDS[i][0] == "sheep":
				who["sheepdog"] = 1
			herd.settle(y.pen, who)
		var hens := Animals.Pen.new()      # they go where they like in the yard
		hens.name = "hens%d" % i
		var c := y.at + y.out * 9.0 + y.side * 8.0
		hens.rect = Rect2(c.x - 7.0, c.z - 7.0, 14.0, 14.0).intersection(Rect2(y.at.x - 20.0, y.at.z - 20.0, 40.0, 40.0))
		hens.up = 5.4
		herd.settle(hens, {"hen": 9})
		for p: Array in plots[i]:
			var f := Field.new()
			f.rect = p[0]
			f.way.assign(p[1])
			f.crop = p[2] if p[2] in [Land.WHEAT, Land.CABBAGE] else Land.WHEAT
			f.stage = [RIPE, BARE, YOUNG, STUBBLE][(i + y.fields.size() * 2) % 4]
			f.grown = {RIPE: 1.0, YOUNG: 0.45}.get(f.stage, 0.0)
			y.fields.append(f)
			_paint(f, 0, f.count())
		y.tractor = _machine(y, "tractor", y.at + y.out * 9.5 - y.side * 14.0)
		y.combine = _machine(y, "combine", y.at + y.out * 9.0 - y.side * 4.0)
	_show_ground()
	if scene.sfx.has("tractor_loop"):
		_hum = AudioStreamPlayer3D.new()
		_hum.bus = &"World"
		_hum.stream = scene.sfx.clip("tractor_loop")
		if _hum.stream is AudioStreamOggVorbis:
			_hum.stream.loop = true
		_hum.unit_size = 14.0
		_hum.volume_db = -10.0
		_hum.max_distance = 160.0
		add_child(_hum)

func _machine(y: Yard, what: String, at: Vector3) -> Machine:
	var m := Machine.new()
	m.yard = y
	m.node = FarmMachine.build(what, FarmMachine.GREEN if y.n % 2 == 0 else (FarmMachine.RED if what == "combine" else Color(0.18, 0.38, 0.68)))
	m.home = at
	m.pos = at
	m.dir = y.out
	add_child(m.node)
	for c in m.node.find_children("*", "MeshInstance3D", true, false):
		c.visibility_range_end = 420.0
	m.node.work("plough", 0.0, 0.0)
	_place(m)
	m.node.reset_physics_interpolation()
	return m

func _place(m: Machine) -> void:
	m.pos.y = City.height(m.pos.x, m.pos.z)
	m.node.transform = Transform3D(Basis.looking_at(m.dir), m.pos)

# ---------------------------------------------------------------- the ground and what grows

const LOOK := {RIPE: -1, STUBBLE: 12, BARE: 3, YOUNG: 11}

func _paint(f: Field, from: int, to: int) -> void:      # rows
	var a := roundi((f.rect.position.x + from * WIDE + Land.HALF) * 0.5)
	var b := roundi((f.rect.position.x + to * WIDE + Land.HALF) * 0.5) if to < f.count() else roundi((f.rect.end.x + Land.HALF) * 0.5)
	var z := roundi((f.rect.position.y + Land.HALF) * 0.5)
	var what: int = LOOK[f.stage] if f.stage != RIPE else f.crop
	Land.cover_map.fill_rect(Rect2i(a, z, b - a, roundi(f.rect.size.y * 0.5)), Color8(what, 0, 0))
	_painted = true

func _show_ground() -> void:
	if _painted:
		_painted = false
		scene.terrain.repaint()

static func plant_mesh(crop: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color.WHITE
	if crop == Land.CABBAGE:
		MeshUtil.add_box(st, Vector3(0, 0.20, 0), Vector3(0.44, 0.34, 0.44), w, Basis(Vector3.UP, 0.4))
		MeshUtil.add_box(st, Vector3(0, 0.12, 0), Vector3(0.74, 0.10, 0.74), w.darkened(0.2), Basis(Vector3.UP, 0.9))
	else:
		for k in 3:
			var a := k * 2.1
			MeshUtil.add_box(st, Vector3(cos(a) * 0.2, 0.42, sin(a) * 0.3), Vector3(0.13, 0.84, 0.13), w.darkened(0.12), Basis(Vector3.RIGHT, 0.08 * (k - 1)))
			MeshUtil.add_box(st, Vector3(cos(a) * 0.2, 0.92, sin(a) * 0.3), Vector3(0.20, 0.30, 0.20), w, Basis(Vector3.RIGHT, 0.08 * (k - 1)))
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/crop.gdshader")
	if crop == Land.CABBAGE:
		m.set_shader_parameter("ripe", Color(0.46, 0.76, 0.40))
	st.set_material(m)
	return st.commit()

## The plants themselves are only there when somebody is near enough to see them.
func _grow_plants(f: Field) -> void:
	var step := 0.9 if f.crop == Land.WHEAT else 1.6
	var n := f.count()
	var across := maxi(int(WIDE / step), 1)
	var along := int((f.rect.size.y - 1.0) / (1.25 if f.crop == Land.WHEAT else 1.6))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plant_mesh(f.crop)
	mm.instance_count = n * across * along
	f.rows = []
	f.cut = []
	var i := 0
	for r in n:
		var row := []
		for k in along:
			for a in across:
				var p := Vector3(f.rect.position.x + r * WIDE + (a + 0.5) * WIDE / across + randf_range(-0.12, 0.12), 0, f.rect.position.y + 0.5 + (k + 0.5) * (f.rect.size.y - 1.0) / along)
				p.y = City.height(p.x, p.z)
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * randf_range(0.85, 1.12)), p))
				row.append([p.z - f.rect.position.y, i])
				i += 1
		f.rows.append(row)
		f.cut.append(0)
	f.mi = MultiMeshInstance3D.new()
	f.mi.multimesh = mm
	f.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(f.mi)
	(mm.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("grow", f.grown)
	for r in n:                  # what has been cut already, or not sown yet
		if r < f.row if f.stage == RIPE else r >= f.row and f.stage == BARE:
			for q: Array in f.rows[r]:
				mm.set_instance_transform(q[1], Animals.NOWHERE)

func _mow(f: Field, row: int, z: float, down: bool) -> void:
	if f.mi == null or row >= f.rows.size():
		return
	var r: Array = f.rows[row]
	while f.cut[row] < r.size():
		var q: Array = r[f.cut[row] if down else r.size() - 1 - f.cut[row]]
		if (q[0] > z) if down else (q[0] < z):
			break
		f.mi.multimesh.set_instance_transform(q[1], Animals.NOWHERE)
		f.cut[row] += 1

func _tend_fields(dt: float) -> void:
	var eye: Vector3 = scene.people.focus
	for y in yards:
		for f in y.fields:
			if f.stage == YOUNG:
				f.grown = minf(f.grown + dt * scene.city.speed / GROW, 1.0)
				if f.grown >= 1.0:
					f.stage = RIPE
					f.row = 0
					_paint(f, 0, f.count())
			var c := f.rect.get_center()
			var d := Vector2(eye.x, eye.z).distance_to(c)
			if f.mi == null and d < 190.0 and f.stage in [RIPE, YOUNG]:
				_grow_plants(f)
				break
			elif f.mi and (d > 230.0 or f.stage in [STUBBLE, BARE]):
				f.mi.queue_free()
				f.mi = null
			elif f.mi:
				(f.mi.multimesh.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("grow", f.grown)

# ---------------------------------------------------------------- the machines

func _daylight() -> bool:
	return scene.city.hour > 6.3 and scene.city.hour < 18.4

const TASK := {RIPE: "cut", STUBBLE: "plough", BARE: "drill"}

func _run(m: Machine, dt: float, far: bool) -> void:
	if m.body:
		return
	var combine := m.node.reel != null
	match m.state:
		0:
			m.wait -= dt
			if m.wait > 0.0 or not _daylight() or (m.yard.combine if not combine else m.yard.tractor).state != 0:
				return
			m.wait = 6.0
			for f in m.yard.fields:
				if (f.stage == RIPE) if combine else f.stage in [STUBBLE, BARE]:
					m.field = f
					m.way = f.way.duplicate()
					m.way.push_front(m.home + m.yard.out * 3.0)
					m.state = 1
					m.row = f.row
					if m.row > 0:
						m.way.append(_row_end(m, m.row))
					return
		1, 3:
			if m.way.is_empty():
				if m.state == 1:
					m.state = 2
					m.down = _south(m)
					m.way = _row(m)
				else:
					m.state = 0
					m.wait = randf_range(15.0, 40.0)
					m.field = null
					m.v = 0.0
				return
			_drive(m, 4.2, dt)
		2:
			var f := m.field
			var inside: bool = f.rect.has_point(Vector2(m.pos.x, m.pos.z) + Vector2(m.dir.x, m.dir.z) * (4.0 if combine else -2.6))
			m.low = move_toward(m.low, 1.0 if inside else 0.0, dt * 1.5)
			_drive(m, 2.7 if inside else 2.0, dt)
			if combine and inside:
				_mow(f, m.row, m.pos.z + m.dir.z * 3.9 - f.rect.position.y, m.dir.z > 0.0)
				m.since += m.v * dt
				if m.since > 24.0 and f.crop == Land.WHEAT and bales.size() < 40 and not far:
					m.since = 0.0
					_bale(m.pos - m.dir * 4.6)
			if m.way.is_empty():
				m.row += 1
				f.row = m.row
				_done(m, f)
	m.node.work("" if combine else ("plough" if m.field == null or m.field.stage == STUBBLE else "drill"), m.low, dt)

## The row just finished changes colour; after the last one the field is ready for the next job.
func _done(m: Machine, f: Field) -> void:
	var was := f.stage
	match was:
		RIPE: harvested += 1
		STUBBLE: ploughed += 1
		BARE: sown += 1
	f.stage = {RIPE: STUBBLE, STUBBLE: BARE, BARE: YOUNG}[was]
	_paint(f, m.row - 1, m.row)
	if m.row >= f.count():
		f.row = 0
		m.low = 0.0
		if f.stage == YOUNG:
			f.grown = 0.0
		if was == STUBBLE:       # the bales have been fetched meanwhile
			for b in bales.duplicate():
				if not is_instance_valid(b) or f.rect.grow(4.0).has_point(Vector2(b.position.x, b.position.z)):
					bales.erase(b)
					if is_instance_valid(b):
						b.queue_free()
		_send_home(m)
	else:
		f.stage = was
		if not _daylight():
			_send_home(m)
		else:
			m.way = _row(m)

func _send_home(m: Machine) -> void:
	m.state = 3
	m.low = 0.0
	var back := m.field.way.duplicate()
	back.reverse()
	m.way = []
	var z: float = back[0].z
	if absf(m.pos.z - z) > 8.0:      # round the edge of the field first
		m.way.append(Vector3(m.field.rect.position.x - 3.0, 0, m.pos.z))
		m.way.append(Vector3(m.field.rect.position.x - 3.0, 0, z))
	m.way.append_array(back)
	m.way.append(m.home + m.yard.out * 3.0)
	m.way.append(m.home)

func _south(m: Machine) -> bool:      # is it at the northern edge, about to drive south?
	return m.pos.z < m.field.rect.get_center().y

func _row_end(m: Machine, row: int) -> Vector3:
	var r := m.field.rect
	return Vector3(r.position.x + (row + 0.5) * WIDE, 0, m.field.way[-1].z)

## Over to the next row in a loop, then along it.
func _row(m: Machine) -> Array[Vector3]:
	var r := m.field.rect
	var south := _south(m)
	var x := r.position.x + (m.row + 0.5) * WIDE
	var got: Array[Vector3] = []
	var edge := r.position.y - 5.5 if south else r.end.y + 5.5
	var s := 1.0 if south else -1.0
	if absf(m.pos.x - x) > 0.5:
		got.append(Vector3(m.pos.x, 0, edge - s * 2.5))
		got.append(Vector3(x, 0, edge - s * 2.5))
	got.append(Vector3(x, 0, edge + s * 4.5))
	got.append(Vector3(x, 0, r.end.y + 5.5 if south else r.position.y - 5.5))
	return got

func _drive(m: Machine, v: float, dt: float) -> void:
	var to := m.way[0] - m.pos
	to.y = 0.0
	if to.length() < 0.9 or to.length() < 2.6 and to.dot(m.dir) < 0.0:
		m.way.pop_front()
		return
	var want := to.normalized()
	var turn := m.dir.signed_angle_to(want, Vector3.UP)
	m.around = maxi(m.around - 1, 0)
	if m.around == 0 and m.way.size() <= m.base: m.base = 0
	var blocked := _blocked(m)
	m.v = move_toward(m.v, 0.0 if blocked else v * (0.4 if absf(turn) > 0.35 or m.around > 0 else 1.0), dt * (9.0 if blocked else 2.5))
	var most := dt * (0.5 + m.v * 0.35) if m.v > 0.05 else 0.0
	m.dir = m.dir.rotated(Vector3.UP, clampf(turn, -most, most)).normalized()
	m.pos += m.dir * m.v * dt
	m.node.roll(m.v * dt)

## Cars on the road, people and animals in front: it waits.
func _blocked(m: Machine) -> bool:
	if m.pos.distance_squared_to(scene.people.focus) > 48400.0:
		return false
	var long := 5.4 if m.node.reel else 3.4
	if m.state != 2 and Land.near_road(m.pos.x + m.dir.x * 5.0, m.pos.z + m.dir.z * 5.0) < 6.0 and Land.near_road(m.pos.x, m.pos.z) > 4.5:
		for c in scene.country.cars:
			if c.state != Country.PARKED and c.pos.distance_squared_to(m.pos) < 900.0 and c.v > 0.5:
				return true
	for b in herd.all if _tick % 2 == 0 else []:
		var rel := b.pos - m.pos
		if absf(rel.x) + absf(rel.z) < 12.0 and b.state != Animals.INSIDE and rel.dot(m.dir) > 0.0 and rel.dot(m.dir) < long + 1.6 and absf(rel.dot(Traffic.right(m.dir))) < 2.4:
			b.fear = m.pos
			b.goal = b.pos + Traffic.right(m.dir) * signf(rel.dot(Traffic.right(m.dir)) + 0.01) * 5.0
			return true
	for p in scene.people.list:
		var rel: Vector3 = p.pos - m.pos
		if absf(rel.x) + absf(rel.z) < 12.0 and rel.dot(m.dir) > 0.0 and rel.dot(m.dir) < long + (0.3 if m.around > 0 else 2.0) and absf(rel.dot(Traffic.right(m.dir))) < (1.5 if m.around > 0 else 2.3) and p.on_ground():
			var r := Traffic.right(m.dir)
			var side := signf(rel.dot(r) + 0.01)
			p.pos += r * side * 0.04      # he steps aside
			m.held += 1
			if m.held > 240 and not m.way.is_empty():      # he waits for his bus there: slowly round him, on the side with more room
				m.held = 0
				if m.way.size() <= m.base or m.base == 0: m.base = m.way.size()
				while m.way.size() > m.base: m.way.pop_front()
				for s: float in [-side, side]:
					var q: Vector3 = p.pos + r * s * 3.8
					if City.building_at(q.x, q.z, 1.8) == null and not scene.people.list.any(func(o): return o != p and o.on_ground() and o.pos.distance_to(q) < 2.6):
						m.way.push_front(q + m.dir * 1.5)
						m.way.push_front(p.pos + r * s * 3.8 - m.dir * 1.5)
						m.around = 420
						break
			return true
	return false

func _bale(at: Vector3) -> void:
	var b: RigidBody3D = scene._body(2.2, true)
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = 0.68
	c.height = 1.2
	cs.shape = c
	cs.rotation.z = PI * 0.5
	b.add_child(cs)
	Matter.make(b, "hay")
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("hay_bale", func(st: SurfaceTool):
		Plant.tube(st, Vector3.ZERO, 0.68, 1.2, Color(0.90, 0.75, 0.36), Basis.IDENTITY, 12)
		for x: float in [-0.3, 0.3]:
			Plant.tube(st, Vector3(x, 0, 0), 0.695, 0.05, Color(0.70, 0.55, 0.26), Basis.IDENTITY, 12))
	mi.visibility_range_end = 380.0
	b.add_child(mi)
	b.position = Vector3(at.x, City.height(at.x, at.z) + 0.67, at.z)
	b.rotation.y = randf_range(-0.2, 0.2)
	b.reset_physics_interpolation()
	bales.append(b)

# ---------------------------------------------------------------- the farmer

func _farmer(y: Yard, dt: float) -> void:
	var p := y.farmer
	var h: float = scene.city.hour
	var about: bool = h > 5.6 and h < 20.0 and (h < 12.0 or h > 13.0) and y.at.distance_to(scene.people.focus) < 240.0
	if p.state == People.IDLE:
		if about:
			p.pos = y.at + y.side * 12.0 + y.out * 6.2
			p.floor_y = City.height(p.pos.x, p.pos.z)
			p.goal = p.pos
			p.state = People.DUTY
			p.node.position = p.pos
			p.node.visible = true
			p.node.reset_physics_interpolation()
			y.chore = 0.0
		return
	if p.state != People.DUTY or y.pen and y.pen.broken:
		return
	y.chore -= dt
	if not about:
		p.goal = y.at + y.side * 12.0 + y.out * 6.2
		p.run = false
		if p.pos.distance_to(p.goal) < 1.0 or y.chore < -60.0:
			p.state = People.IDLE
			p.node.visible = false
			p.pos = Vector3(0, -80, 0)
	elif y.chore < 0.0:
		y.chore = randf_range(12.0, 26.0)
		p.run = false
		var jobs := [[y.at + y.side * 5.0 + y.out * 9.0, y.at + y.side * 9.0 + y.out * 9.0, "wave"], [y.barn + y.out * 2.0, y.barn, "work"], [y.at + y.side * 2.0 + y.out * 12.0, y.at + y.out * 60.0, ""]]
		var j: Array = jobs.pick_random()      # feeds the hens, sweeps the barn, looks at the sky
		p.goal = j[0]
		p.look = j[1]
		p.act = j[2]

# ---------------------------------------------------------------- every tick

func _physics_process(dt: float) -> void:
	_tick += 1
	var eye: Vector3 = scene.people.focus
	var loud: Machine
	for i in yards.size():
		var y := yards[i]
		var far := y.at.distance_squared_to(eye) > 300.0 * 300.0
		for m: Machine in [y.tractor, y.combine]:
			if far:
				if (_tick + i) % 6 == 0:
					_run(m, dt * 6.0, true)
					_place_if(m)
			else:
				_run(m, dt, false)
				_place_if(m)
			if m.state != 0 and m.body == null and (loud == null or m.pos.distance_squared_to(eye) < loud.pos.distance_squared_to(eye)):
				loud = m
		if (_tick + i * 5) % 30 == 0:
			_farmer(y, dt * 30.0)
	if _tick % 30 == 0:
		_tend_fields(dt * 30.0)
		if scene.city.hour > 5.4 and scene.city.hour < 7.0 and _crowed != scene.city.day:      # the cock crows once, at every farm that can be heard
			_crowed = scene.city.day
			for y in yards:
				if y.at.distance_to(eye) < 220.0:
					scene.sfx.play("rooster", y.at + Vector3(0, 6, 0), -4.0, 1.0, 0.0, 0.08)
		_show_ground()
	if _hum:
		if loud and loud.pos.distance_to(eye) < 150.0:
			_hum.position = loud.pos + Vector3(0, 1.5, 0)
			if not _hum.playing:
				_hum.play()
		elif _hum.playing:
			_hum.stop()

func _place_if(m: Machine) -> void:
	if m.body == null and m.state != 0:
		_place(m)

## Thrown over it lies there; the next morning the farmer has a new one.
func blast(c: Vector3, r: float) -> void:
	for y in yards:
		for m: Machine in [y.tractor, y.combine]:
			var d := m.pos.distance_to(c)
			if m.body or d > r * 1.7 + 2.0:
				continue
			var b := _loosen(m)
			var out := (m.pos - c) * Vector3(1, 0, 1)
			Matter.push(b, out.normalized() + Vector3.UP * 1.1, (4.0 + r * 0.7) * clampf(1.4 - d / (r * 1.8), 0.3, 1.2), 2.0)
			var lost := m
			get_tree().create_timer(150.0, false, true).timeout.connect(func(): _replace(lost))

## The player borrows it. Another one stands in the yard some time later.
func lend(m: Machine) -> RigidBody3D:
	var b := _loosen(m)
	m.node = null
	var gone := RigidBody3D.new()      # stands for it until then
	gone.freeze = true
	add_child(gone)
	m.body = gone
	get_tree().create_timer(90.0, false, true).timeout.connect(func():
		m.body = null
		gone.queue_free()
		var n := _machine(m.yard, "combine" if m == m.yard.combine else "tractor", m.home)
		if m == m.yard.combine: m.yard.combine = n
		else: m.yard.tractor = n)
	return b

## It is a body of its own from now on.
func _loosen(m: Machine) -> RigidBody3D:
	var b: RigidBody3D = scene._body(1.0, false)
	var big := m.node.reel != null
	scene._solid(b, Vector3(2.5, 2.4, 5.0) if big else Vector3(2.2, 1.6, 3.6), Vector3(0, 1.55 if big else 1.15, 0))
	Matter.make(b, "lorry", Matter.LOAD.combine if big else Matter.LOAD.tractor)
	b.transform = m.node.transform.translated(Vector3(0, 0.1, 0))
	b.reset_physics_interpolation()
	remove_child(m.node)
	b.add_child(m.node)
	m.node.transform = Transform3D.IDENTITY
	m.node.name = "Plant"
	m.body = b
	if m.field and m.state == 2:
		m.field.row = m.row
	return b

func _replace(m: Machine) -> void:
	if m.body == null:
		return
	if is_instance_valid(m.body):
		if m.pos.distance_to(scene.people.focus) < 60.0:      # not while somebody is looking at it
			get_tree().create_timer(30.0, false, true).timeout.connect(func(): _replace(m))
			return
		if is_instance_valid(m.node):
			m.node.queue_free()
		m.body.queue_free()
	m.body = null
	var n := _machine(m.yard, "combine" if m == m.yard.combine else "tractor", m.home)
	if m == m.yard.combine:
		m.yard.combine = n
	else:
		m.yard.tractor = n
