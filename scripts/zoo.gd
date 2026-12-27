class_name Zoo
extends Node3D
## The zoo in the farmland north of the city (C38): nine enclosures in three rows with paths between them, a gate, a café, a
## car park, ponds, rocks, climbing frames. Visitors walk from one to the next and stop to look; keepers bring food at fixed
## hours and everybody comes to the fence. When a fence is down the animals get out, and the keepers bring them home.

const AREA := Rect2(2, -450, 152, 96)      # with the car park
const CROSS := [41.0, 79.0, 116.0]          # paths north and south,
const ALONG := [-417.0, -385.0]             # east and west
const DOOR := Vector3(120, 0, -401)         # the gate
const GUESTS := 34
const KEEPERS := 3
const OPEN := 9.0
const CLOSE := 18.0
## name, place, gate towards, water, who lives there, when they are fed
const PENS := [
	["elephants", Rect2(6, -446, 32, 25), Vector3.BACK, Rect2(8, -444, 9, 7), {"elephant": 4}, 10.0],
	["savanna", Rect2(44, -446, 32, 25), Vector3.BACK, Rect2(), {"giraffe": 3, "zebra": 5}, 11.0],
	["lions", Rect2(82, -446, 30, 25), Vector3.BACK, Rect2(), {"lion": 5}, 15.0],
	["hippos", Rect2(6, -413, 32, 24), Vector3.BACK, Rect2(12, -411, 20, 12), {"hippo": 4}, 13.0],
	["penguins", Rect2(44, -413, 32, 24), Vector3.BACK, Rect2(48, -411, 18, 11), {"penguin": 14}, 14.0],
	["monkeys", Rect2(82, -413, 30, 24), Vector3.BACK, Rect2(), {"monkey": 11}, 11.5],
	["pandas", Rect2(6, -381, 32, 23), Vector3.FORWARD, Rect2(), {"panda": 4}, 9.5],
	["petting", Rect2(44, -381, 32, 23), Vector3.FORWARD, Rect2(), {"goat": 9, "rabbit": 9}, 16.0],
	["flamingos", Rect2(82, -381, 30, 23), Vector3.FORWARD, Rect2(86, -374, 20, 12), {"flamingo": 16}, 12.5]]
const SIGNS := {"elephants": "Elephants", "savanna": "Giraffes and zebras", "lions": "Lions", "hippos": "Hippos", "penguins": "Penguins", "monkeys": "Monkeys", "pandas": "Pandas", "petting": "Petting zoo", "flamingos": "Flamingos"}

static var pens: Array[Animals.Pen] = []
static var house: City.Building
static var things: Array = []

var scene: Node3D
var herd: Animals
var crowd: Crowd
var keepers: Array[People.Person] = []
var meals := 0
var _fed := {}                   # pen -> the day it was fed last
var _feeding := -1
var _feed_time := 0.0
var _bucket: MeshInstance3D
var _tick := 0

# ---------------------------------------------------------------- the plan

static func plan() -> void:
	pens = []
	things = []
	for f in Land.fields.duplicate():
		if f[0].intersects(AREA):
			Land.fields.erase(f)
			Outskirts._paint(Vector3(f[0].position.x - 3.0, 0, f[0].position.y - 3.0), Vector3(f[0].end.x + 3.0, 0, f[0].end.y + 3.0), Land.LAWN)
	Land.woods = Land.woods.filter(func(w): return not AREA.grow(3.0).has_point(Vector2(w[0].x, w[0].z)))
	for x: float in CROSS:
		Outskirts._paint(Vector3(x - 3, 0, -420), Vector3(x + 3, 0, -382), Land.GRAVEL)
	for z: float in ALONG:
		Outskirts._paint(Vector3(6, 0, z - 3), Vector3(120, 0, z + 3), Land.GRAVEL)
	Outskirts._paint(Vector3(112, 0, -420), Vector3(126, 0, -382), Land.PLAZA)
	Outskirts._paint(Vector3(120, 0, -404), Vector3(154, 0, -398), Land.PLAZA)
	Outskirts._paint(Vector3(134, 0, -396), Vector3(154, 0, -372), Land.PLAZA)
	for q: Array in PENS:
		var p := Animals.fence(q[1], 5, q[2])
		p.name = q[0]
		p.water = q[3]
		p.up = 6.5
		p.bed = 19.5
		pens.append(p)
		if p.water.has_area():
			Outskirts._paint(Vector3(p.water.position.x, 0, p.water.position.y), Vector3(p.water.end.x, 0, p.water.end.y), Land.POOL)
		var c := Vector3(p.rect.get_center().x, 0, p.rect.get_center().y)
		var sand := c - Vector3(p.rect.size.x, 0, p.rect.size.y) * 0.5 + Vector3(2, 0, 2)
		match q[0]:
			"elephants", "lions", "savanna":
				Outskirts._paint(c - Vector3(9, 0, 6), c + Vector3(9, 0, 8), Land.GRAVEL)
				things.append(["prop", "rocks", c + Vector3(p.rect.size.x * 0.34, 0, -p.rect.size.y * 0.32), 0.4])
				Outskirts.trees.append(c + Vector3(-p.rect.size.x * 0.10, 0, -p.rect.size.y * 0.36))
			"penguins":
				Outskirts._paint(c - Vector3(16, 0, 12), c + Vector3(16, 0, 12), Land.PLAZA)
				Outskirts._paint(Vector3(p.water.position.x, 0, p.water.position.y), Vector3(p.water.end.x, 0, p.water.end.y), Land.POOL)
				things.append(["prop", "ice", c + Vector3(12, 0, -7), 0.0])
				things.append(["prop", "ice", c + Vector3(12.5, 0, -2), 1.9])
			"monkeys":
				for k in 3:
					things.append(["prop", "climb", c + Vector3((k - 1) * 8.0, 0, -2.0 + 3.0 * (k % 2)), 0.3 * k])
			"pandas":
				for k in 9:
					things.append(["prop", "bamboo", sand + Vector3(1.0 + k * 3.2, 0, p.rect.size.y - 5.0 - 1.4 * (k % 3)), k * 1.1])
			"petting":
				things.append(["prop", "coop", c + Vector3(10, 0, 6), PI])
				things.append(["prop", "hayrack", c + Vector3(-8, 0, 5), 0.0])
			"flamingos", "hippos":
				things.append(["prop", "reeds", Vector3(p.water.position.x - 1.2, 0, p.water.get_center().y), 0.6])
				things.append(["prop", "reeds", Vector3(p.water.end.x + 1.2, 0, p.water.get_center().y - 2.0), 2.0])
	house = Outskirts._put(Works.HOUSE, Vector3(135, 0, -412), Vector2i(4, 3), 1, 3.0, 3.4, Vector3.BACK, Color(0.96, 0.90, 0.72), Color(0.24, 0.56, 0.42))
	house.out = Vector3.BACK
	house.door = house.pos + Vector3.BACK * 4.75
	for k in 7:
		Outskirts.slots.append([house.seed - 1, Vector3(146, 0, -394.5 + k * 3.3), Vector3.RIGHT])
	for x: float in [8.0, 46.0, 84.0]:
		Outskirts.lamps.append([Vector3(x, 0, -413.8), -PI * 0.5])
		Outskirts.lamps.append([Vector3(x + 26.0, 0, -388.2), PI * 0.5])
	for q: Array in [[Vector3(118, 0, -392), PI * 0.5], [Vector3(118, 0, -410), PI * 0.5], [Vector3(41, 0, -401), 0.0], [Vector3(79, 0, -401), 0.0]]:
		things.append(["prop", "bench", q[0], q[1]])

static func props(got: Dictionary) -> void:
	got["rocks"] = func(st: SurfaceTool):
		for q: Array in [[Vector3(0, 0.7, 0), Vector3(3.2, 1.5, 2.4), 0.2], [Vector3(1.4, 0.4, 1.0), Vector3(1.8, 0.9, 1.6), 0.9], [Vector3(-1.2, 1.6, -0.2), Vector3(1.6, 1.0, 1.5), 0.6]]:
			MeshUtil.add_box(st, q[0], q[1], Color(0.60, 0.58, 0.55).darkened(q[2] * 0.12), Basis.from_euler(Vector3(0.12, q[2], 0.08)))
	got["ice"] = func(st: SurfaceTool):
		for q: Array in [[Vector3(0, 0.5, 0), Vector3(3.0, 1.1, 2.6), 0.2], [Vector3(-0.6, 1.3, -0.2), Vector3(1.7, 0.9, 1.5), 0.7], [Vector3(0.9, 0.9, 0.7), Vector3(1.1, 0.8, 1.1), 1.2]]:
			MeshUtil.add_box(st, q[0], q[1], Color(0.86, 0.95, 0.99).darkened(q[2] * 0.07), Basis.from_euler(Vector3(0.08, q[2], 0.1)))
	got["bamboo"] = func(st: SurfaceTool):
		for k in 7:
			var a := k * 2.4
			var c := Vector3(cos(a), 0, sin(a)) * 0.13 * k
			var h := 3.0 + 0.4 * sin(k * 2.0)
			MeshUtil.add_box(st, c + Vector3(0, h * 0.5, 0), Vector3(0.10, h, 0.10), Color(0.46, 0.68, 0.30))
			for q in 3:
				MeshUtil.add_box(st, c + Vector3(0, h * (0.62 + q * 0.17), 0), Vector3(0.75, 0.07, 0.16), Color(0.34, 0.62, 0.26), Basis.from_euler(Vector3(0.2, a + q * 2.0, 0.3)))
	got["reeds"] = func(st: SurfaceTool):
		for k in 12:
			var a := k * 2.4
			MeshUtil.add_box(st, Vector3(cos(a) * 0.09 * k, 0.6, sin(a) * 0.09 * k), Vector3(0.06, 1.2 + 0.2 * sin(k), 0.06), Color(0.40, 0.62, 0.28), Basis(Vector3.BACK, 0.12 * sin(a)))
			if k % 3 == 0:
				MeshUtil.add_box(st, Vector3(cos(a) * 0.09 * k, 1.25, sin(a) * 0.09 * k), Vector3(0.11, 0.30, 0.11), Color(0.46, 0.30, 0.18))
	got["climb"] = func(st: SurfaceTool):
		var wood := Color(0.62, 0.44, 0.27)
		for x: float in [-1.5, 1.5]:
			MeshUtil.add_box(st, Vector3(x, 1.5, 0), Vector3(0.18, 3.0, 0.18), wood)
		MeshUtil.add_box(st, Vector3(0, 2.7, 0), Vector3(3.6, 0.14, 0.14), wood)
		MeshUtil.add_box(st, Vector3(0, 1.5, 0.5), Vector3(3.2, 0.12, 1.1), wood.lightened(0.15))
		MeshUtil.add_box(st, Vector3(-2.0, 0.75, 0.5), Vector3(1.9, 0.10, 0.5), wood, Basis(Vector3.BACK, 0.9))
		for z: float in [-0.35, 0.35]:
			MeshUtil.add_box(st, Vector3(0.6, 2.05, z * 0.5), Vector3(0.05, 1.3, 0.05), Color(0.86, 0.80, 0.62))
		Plant.tube(st, Vector3(0.6, 1.25, 0), 0.38, 0.18, Color(0.13, 0.13, 0.14), Basis(Vector3.UP, PI * 0.5), 12)

# ---------------------------------------------------------------- setting it up

func setup() -> void:
	keepers = scene.people.hire(KEEPERS)
	for k in keepers:
		k.node.set_instance_shader_parameter("shirt", Color(0.24, 0.50, 0.30))
		k.node.set_instance_shader_parameter("trousers", Color(0.70, 0.62, 0.44))
		k.node.set_instance_shader_parameter("hair", Color(0.70, 0.62, 0.44))
	for i in pens.size():
		pens[i].helper = keepers[i % KEEPERS]
		herd.settle(pens[i], PENS[i][4])
		_sign(i)
	_visitors()
	_bucket = MeshInstance3D.new()
	_bucket.mesh = MeshUtil.cached("feed", func(st: SurfaceTool):
		Plant.tube(st, Vector3(0, 0.2, 0), 0.24, 0.4, Color(0.62, 0.65, 0.68), Basis(Vector3.BACK, PI * 0.5), 10)
		for k in 5:
			MeshUtil.add_box(st, Vector3(0.10 * sin(k * 2.1), 0.42, 0.10 * cos(k * 2.1)), Vector3(0.16, 0.10, 0.12), Color(0.95, 0.60, 0.20).lerp(Color(0.40, 0.72, 0.30), k * 0.22), Basis(Vector3.UP, k)))
	_bucket.visible = false
	add_child(_bucket)
	_arch()

func _sign(i: int) -> void:
	var p := pens[i]
	var at := p.gate + Traffic.right(p.out) * 4.6 + p.out * 0.5
	_board(at, p.out, Lang.t(SIGNS[p.name]), 1.35, 0.0042, Color(0.20, 0.42, 0.30))

func _board(at: Vector3, face: Vector3, text: String, high: float, px: float, col: Color) -> void:
	var node := Node3D.new()
	node.transform = Transform3D(Basis.looking_at(-face), at)
	add_child(node)
	var wide := text.length() * (0.66 if Lang.zh else 0.36) * px / 0.0068 + 0.4
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("zoo_%s" % text, func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, high, 0), Vector3(wide, 0.09 + px * 90.0, 0.08), col)
		for s: float in [-0.5, 0.5]:
			MeshUtil.add_box(st, Vector3(s * (wide - 0.2), high * 0.5, -0.04), Vector3(0.09, high, 0.07), Color(0.52, 0.36, 0.22)))
	mi.visibility_range_end = 220.0
	node.add_child(mi)
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = px
	l.outline_size = 0
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.visibility_range_end = 90.0
	l.position = Vector3(0, high, 0.045)
	node.add_child(l)

func _arch() -> void:            # over the way in
	var node := Node3D.new()
	node.transform = Transform3D(Basis.looking_at(Vector3.LEFT), DOOR + Vector3(4, 0, 0))
	add_child(node)
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("zoo_arch", func(st: SurfaceTool):
		for x: float in [-3.6, 3.6]:
			MeshUtil.add_box(st, Vector3(x, 2.0, 0), Vector3(0.9, 4.0, 0.9), Color(0.72, 0.56, 0.38))
			MeshUtil.add_box(st, Vector3(x, 4.1, 0), Vector3(1.1, 0.25, 1.1), Color(0.50, 0.36, 0.22))
		MeshUtil.add_box(st, Vector3(0, 4.6, 0), Vector3(8.4, 1.1, 0.35), Color(0.20, 0.50, 0.32))
		MeshUtil.add_box(st, Vector3(0, 5.22, 0), Vector3(8.8, 0.18, 0.55), Color(0.96, 0.80, 0.30))
		for s: float in [-1.0, 1.0]:      # an elephant's head on each side
			var c := Vector3(s * 3.6, 4.75, 0.35)
			var g := Color(0.60, 0.62, 0.67)
			MeshUtil.add_box(st, c, Vector3(0.8, 0.8, 0.5), g)
			MeshUtil.add_box(st, c + Vector3(0, -0.6, 0.25), Vector3(0.24, 0.9, 0.24), g)
			for e: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, c + Vector3(e * 0.6, 0.05, -0.05), Vector3(0.5, 0.75, 0.1), g.darkened(0.1))
				MeshUtil.add_box(st, c + Vector3(e * 0.2, 0.12, 0.26), Vector3(0.09, 0.09, 0.03), Color(0.06, 0.06, 0.07)))
	node.add_child(mi)
	var l := Label3D.new()
	l.text = Lang.t("CITY ZOO")
	l.font_size = 96
	l.pixel_size = 0.0088
	l.outline_size = 0
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.position = Vector3(0, 4.6, 0.19)
	l.visibility_range_end = 200.0
	node.add_child(l)
	var body := StaticBody3D.new()
	for x: float in [-3.6, 3.6]:
		scene._solid(body, Vector3(0.9, 4.0, 0.9), Vector3(x, 2.0, 0))
	node.add_child(body)

# ---------------------------------------------------------------- the visitors

## Where one stands to look at enclosure `i`.
func _view(i: int) -> Array:
	var p := pens[i]
	var u := randf_range(-0.42, 0.42) * p.rect.size.x
	if absf(u) < 2.6:
		u = 2.6 * (1.0 if u > 0.0 else -1.0)
	return [Vector3(p.rect.get_center().x + u, 0, p.gate.z + p.out.z * randf_range(1.0, 1.5)), Vector3(p.rect.get_center().x, 0, p.rect.get_center().y), ["film", "wave", "", "talk", ""]]

func _visitors() -> void:
	crowd = Crowd.new()
	crowd.scene = scene
	crowd.middle = Vector3(62, 0, -400)
	crowd.opens = OPEN
	crowd.closes = CLOSE
	add_child(crowd)
	var grid := []
	for z: float in ALONG:
		var row := []
		for x: float in [8.0, CROSS[0], CROSS[1], CROSS[2]]:
			row.append(crowd.path(Vector3(x, 0, z)))
			if row.size() > 1:
				crowd.link(row[-1], row[-2])
		grid.append(row)
	for k in [1, 2]:
		crowd.link(grid[0][k], grid[1][k])
	var inside := crowd.path(Vector3(CROSS[2], 0, DOOR.z))
	var outside := crowd.path(DOOR + Vector3(9, 0, 0))
	crowd.link(inside, outside)
	crowd.link(inside, grid[0][3])
	crowd.link(inside, grid[1][3])
	crowd.gates = [house.door + Vector3(-3, 0, 3), DOOR + Vector3(20, 0, 0), DOOR + Vector3(16, 0, 6)] as Array[Vector3]
	for i in pens.size():
		crowd.spots.append(_view.bind(i))
		crowd.walls.append(pens[i].rect.grow(0.35))
	crowd.start(GUESTS)

# ---------------------------------------------------------------- the keepers

func _keep(dt: float, near: bool) -> void:
	var h: float = scene.city.hour
	for i in KEEPERS:
		var k := keepers[i]
		if k.state == People.IDLE and near and h > 7.0 and h < 20.0:
			k.pos = Vector3(CROSS[i], 0, -401.0)
			k.goal = k.pos
			k.floor_y = City.height(k.pos.x, k.pos.z)
			k.state = People.DUTY
			k.node.position = k.pos + Vector3(0, k.floor_y, 0)
			k.node.visible = true
			k.node.reset_physics_interpolation()
		elif k.state == People.DUTY and (not near or h < 7.0 or h > 20.0):
			k.state = People.IDLE
			k.node.visible = false
			k.pos = Vector3(0, -80, 0)
	if _feeding < 0:
		for i in PENS.size():
			if h > PENS[i][5] and h < PENS[i][5] + 0.5 and _fed.get(i, -1) != scene.city.day and pens[i].upset <= 0.0 and not pens[i].broken:
				_fed[i] = scene.city.day
				_feeding = i
				crowd.special = i      # everybody wants to see them eat
				_feed_time = 0.0
				break
		if _feeding < 0:
			return
	var p := pens[_feeding]
	var k: People.Person = p.helper
	_feed_time += dt
	var spot := p.gate - p.out * 2.4
	if _feed_time < dt * 1.5:
		k.goal = p.gate + p.out * 1.4
		k.look = Vector3.INF
		k.run = false
	if near and k.state == People.DUTY and k.pos.distance_to(p.gate) > 2.4 and _feed_time < 40.0:
		return
	if _feed_time < 45.0:
		_feed_time = 45.0
		k.look = spot
		k.act = "work"
		_bucket.position = spot + Vector3(0, City.height(spot.x, spot.z), 0)
		_bucket.visible = true
		var n := 0
		for b in p.here:         # they all come running
			if b.state in [Animals.STAND, Animals.WALK, Animals.LIE]:
				b.state = Animals.HOME
				b.way.clear()
				b.goal = spot - p.out * randf_range(0.3, 2.6) + Traffic.right(p.out) * randf_range(-4.5, 4.5)
				n += 1
		meals += 1 if n > 0 else 0
	elif _feed_time > 75.0 or p.upset > 0.0:
		_bucket.visible = false
		k.act = ""
		k.look = Vector3.INF
		k.goal = Vector3(CROSS[_feeding % 3], 0, -401.0)
		_feeding = -1
		crowd.special = -1

func _physics_process(dt: float) -> void:
	_tick += 1
	var near: bool = scene.people.focus.distance_to(Vector3(62, 0, -400)) < 260.0
	if _tick % 20 == 0:
		_keep(dt * 20.0, near)
