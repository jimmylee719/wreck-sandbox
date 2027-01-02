class_name Outlet
extends Node3D
## An open-air outlet village beside the road to the farms (C48): two rows of two-storey shops round a square with a
## fountain, a food court with tables outside, a clock tower, strings of lights, and a little train for the children that
## goes round and round. People come out of the shops with bags. All names are made up.

const AREA := Rect2(-98, -396, 96, 82)
const LEFT_X := -74.0
const RIGHT_X := -14.0
const ROWS := [-385.0, -366.5, -343.5, -325.0]
const WAY_IN := -355.0           # between the shops, from the car park
const FOUNTAIN := Vector3(-44, 0, -354)
const NAMES := [["BOUNCY SHOES", Color(0.90, 0.30, 0.26)], ["TOY ROCKET", Color(0.98, 0.70, 0.18)], ["LITTLE CLOUD", Color(0.46, 0.72, 0.92)], ["HILL AND TRAIL", Color(0.24, 0.52, 0.34)],
	["SUNNY HATS", Color(0.96, 0.56, 0.22)], ["BAG BARN", Color(0.62, 0.34, 0.62)], ["PAN AND SPOON", Color(0.22, 0.44, 0.66)], ["GUMDROP CANDY", Color(0.94, 0.44, 0.62)]]
const LOOP := [Vector2(-57, -365), Vector2(-31, -365), Vector2(-31, -327), Vector2(-57, -327)]
const CARS := 4
const GAP := 2.35

static var shops: Array[City.Building] = []
static var food: City.Building
static var tower: City.Building
static var things: Array = []
static var poles: Array[Vector3] = []

var scene: Node3D
var crowd: Crowd
var train: Array[Node3D] = []
var wreck: Array[RigidBody3D] = []
var run := 0.0                   # metres round the loop
var speed := 0.0
var rounds := 0
var _line := PackedVector2Array()
var _long := 0.0
var _strings: Array = []         # [node, pole, shop]
var _jets: CPUParticles3D
var _basin: Scenery.Item
var _hands: Array[Node3D] = []
var _tick := 0
var _back := 0.0
var _lights: Array[OmniLight3D] = []

# ---------------------------------------------------------------- the plan

static func plan() -> void:
	shops = []
	things = []
	poles = []
	for f in Land.fields.duplicate():
		if f[0].intersects(AREA.grow(2.0)):
			Land.fields.erase(f)
			Outskirts._paint(Vector3(f[0].position.x - 3.0, 0, f[0].position.y - 3.0), Vector3(f[0].end.x + 3.0, 0, f[0].end.y + 3.0), Land.LAWN)
	Land.woods = Land.woods.filter(func(w): return not AREA.grow(3.0).has_point(Vector2(w[0].x, w[0].z)))
	Outskirts._paint(Vector3(-82, 0, -396), Vector3(-6, 0, -314), Land.PLAZA)
	Outskirts._paint(Vector3(-98, 0, -392), Vector3(-82, 0, -318), Land.YARD)
	var walls := [Color(0.95, 0.90, 0.80), Color(0.86, 0.66, 0.52), Color(0.90, 0.93, 0.93), Color(0.96, 0.84, 0.62)]
	for i in 8:
		var left := i < 4
		var out := Vector3.RIGHT if left else Vector3.LEFT
		var b := Outskirts._put(Works.BRICK if i % 2 == 0 else Works.STEEL, Vector3(LEFT_X if left else RIGHT_X, 0, ROWS[i % 4]), Vector2i(5, 3), 2, 3.5, 3.6, out, walls[(i * 3) % 4], NAMES[i][1])
		b.out = out
		b.door = b.pos + out * 5.45
		shops.append(b)
	food = Outskirts._put(Works.STEEL, Vector3(-44, 0, -382), Vector2i(6, 3), 1, 3.6, 4.4, Vector3.BACK, Color(0.97, 0.94, 0.86), Color(0.86, 0.32, 0.22))
	food.out = Vector3.BACK
	food.door = food.pos + Vector3(0, 0, 5.6)
	shops.append(food)
	tower = Outskirts._put(Works.BRICK, Vector3(-44, 0, -337), Vector2i(2, 2), 5, 3.0, 3.2, Vector3.BACK, Color(0.88, 0.62, 0.46), Color(0.24, 0.42, 0.52))
	for i in 20:
		Outskirts.slots.append([shops[i % 9].seed - 1, Vector3(-94, 0, -388.0 + i * 3.1), Vector3.LEFT])
	things.append(["prop", "fountain", FOUNTAIN, 0.0])
	for z: float in [-388.0, -376.0, -344.0, -332.0, -320.0]:
		for x: float in [-65.4, -22.6]:
			things.append(["prop", "planter", Vector3(x, 0, z), PI * 0.5])
	for q: Array in [[Vector3(-49.5, 0, -354), PI * 0.5], [Vector3(-38.5, 0, -354), PI * 0.5], [Vector3(-44, 0, -331.5), 0.0]]:
		things.append(["prop", "bench", q[0], q[1]])
	for i in 7:
		things.append(["prop", "parasol", Vector3(-54.0 + i * 3.4, 0, -372.4 + 1.6 * (i % 2)), i * 0.8])
	for z: float in [-389.0, -374.0, -341.0, -326.0]:
		for x: float in [-60.4, -27.6]:
			poles.append(Vector3(x, 0, z))
			things.append(["prop", "lightpole", Vector3(x, 0, z), 0.0])
	for z: float in [-386.0, -366.0, -345.0, -325.0]:
		Outskirts.trees.append(Vector3(-5.0, 0, z))
	for q: Vector2 in [Vector2(-52, -322), Vector2(-36, -322), Vector2(-90, -314.5), Vector2(-90, -395)]:
		Outskirts.trees.append(Vector3(q.x, 0, q.y))
	for z in range(-388, -318, 22):
		Outskirts.lamps.append([Vector3(-84.5, 0, z), PI])

static func props(got: Dictionary) -> void:
	got["fountain"] = func(st: SurfaceTool):
		var c := Color(0.84, 0.82, 0.77)
		for i in 16:
			var a := i * TAU / 16.0
			MeshUtil.add_box(st, Vector3(cos(a) * 3.3, 0.3, sin(a) * 3.3), Vector3(0.36, 0.6, 1.36), c.darkened(0.04 * (i % 2)), Basis(Vector3.UP, -a))
			MeshUtil.add_box(st, Vector3(cos(a) * 1.6, 0.36, sin(a) * 1.6), Vector3(3.2, 0.06, 0.70), Color(0.30, 0.72, 0.90), Basis(Vector3.UP, -a))
		MeshUtil.add_box(st, Vector3(0, 0.8, 0), Vector3(0.8, 1.5, 0.8), c)
		MeshUtil.add_box(st, Vector3(0, 1.6, 0), Vector3(2.0, 0.2, 2.0), c)
		MeshUtil.add_box(st, Vector3(0, 2.0, 0), Vector3(0.5, 0.8, 0.5), c)
		MeshUtil.add_box(st, Vector3(0, 2.45, 0), Vector3(1.1, 0.16, 1.1), c)
	got["planter"] = func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.28, 0), Vector3(3.0, 0.56, 0.9), Color(0.62, 0.44, 0.30))
		MeshUtil.add_box(st, Vector3(0, 0.66, 0), Vector3(2.8, 0.34, 0.74), Color(0.34, 0.62, 0.30))
		for k in 9:
			MeshUtil.add_box(st, Vector3(-1.2 + k * 0.3, 0.90, 0.2 * sin(k * 2.3)), Vector3(0.18, 0.18, 0.18), [Color(0.96, 0.36, 0.42), Color(1.0, 0.84, 0.30), Color(0.96, 0.96, 0.98)][k % 3], Basis(Vector3.UP, k))
	got["parasol"] = func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.74, 0), Vector3(1.1, 0.07, 1.1), Color(0.95, 0.94, 0.90))
		MeshUtil.add_box(st, Vector3(0, 1.3, 0), Vector3(0.07, 2.6, 0.07), Color(0.86, 0.86, 0.84))
		for k in 4:
			var t := Basis(Vector3.UP, k * PI * 0.5)
			MeshUtil.add_box(st, t * Vector3(0, 2.46, 0.62), Vector3(1.7, 0.06, 1.35), Color(0.90, 0.30, 0.24) if k % 2 == 0 else Color(0.98, 0.95, 0.88), t * Basis(Vector3.RIGHT, 0.32))
			MeshUtil.add_box(st, t * Vector3(0, 0.45, 0.95), Vector3(0.46, 0.06, 0.46), Color(0.24, 0.50, 0.62))
			MeshUtil.add_box(st, t * Vector3(0, 0.22, 0.95), Vector3(0.10, 0.44, 0.10), Color(0.40, 0.42, 0.45))
		MeshUtil.add_box(st, Vector3(0.2, 0.86, 0.1), Vector3(0.14, 0.18, 0.14), Color(0.94, 0.42, 0.30))
		MeshUtil.add_box(st, Vector3(-0.25, 0.81, -0.1), Vector3(0.34, 0.07, 0.26), Color(0.98, 0.80, 0.36))
	got["lightpole"] = func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.25, 0), Vector3(0.5, 0.5, 0.5), Color(0.55, 0.42, 0.32))
		MeshUtil.add_box(st, Vector3(0, 2.8, 0), Vector3(0.14, 5.2, 0.14), Color(0.20, 0.24, 0.28))
		MeshUtil.add_box(st, Vector3(0, 5.45, 0), Vector3(0.32, 0.2, 0.32), Color(0.96, 0.78, 0.30))

# ---------------------------------------------------------------- setting it up

static func _label(text: String, high: float, at: Vector3, col := Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = high
	l.outline_size = 0
	l.modulate = col
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.visibility_range_end = 190.0
	l.position = at
	return l

func _mesh(on: Node3D, build: Callable) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	build.call(st)
	st.set_material(MeshUtil.material())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	on.add_child(mi)
	return mi

func setup() -> void:
	for i in shops.size():
		_front(i)
	_clock()
	for q in poles:              # strings of lights from the shops to the poles
		var left: bool = q.x < FOUNTAIN.x
		var b := shops.filter(func(s): return s != food and (s.pos.x < FOUNTAIN.x) == left)
		b.sort_custom(func(a, c): return absf(a.pos.z - q.z) < absf(c.pos.z - q.z))
		var a := Vector3(b[0].pos.x + (5.6 if left else -5.6), 6.2, q.z)
		var item: Scenery.Item
		for it in scene.scenery.near(q, 0.6):
			if it.kind == "prop": item = it
		var node := Node3D.new()
		add_child(node)
		_mesh(node, func(st: SurfaceTool):
			var z := q + Vector3(0, 5.4, 0)
			var was := a
			for k in range(1, 13):
				var p := a.lerp(z, k / 12.0) - Vector3(0, sin(k / 12.0 * PI) * 0.8, 0)
				var d := p - was
				MeshUtil.add_box(st, (p + was) * 0.5, Vector3(d.length(), 0.03, 0.03), Color(0.16, 0.16, 0.18), Basis(Vector3.BACK, atan2(d.y, d.x)))
				if k < 12:
					MeshUtil.add_box(st, p - Vector3(0, 0.13, 0), Vector3(0.15, 0.19, 0.15), Color(1.0, 0.86, 0.52, 0.0))
				was = p)
		_strings.append([node, item, b[0]])
	_jets = CPUParticles3D.new()
	_jets.amount = 110
	_jets.lifetime = 1.1
	_jets.position = FOUNTAIN + Vector3(0, 2.6, 0)
	_jets.direction = Vector3.UP
	_jets.spread = 24.0
	_jets.gravity = Vector3(0, -9.8, 0)
	_jets.initial_velocity_min = 3.4
	_jets.initial_velocity_max = 4.4
	_jets.scale_amount_min = 0.5
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.13
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.78, 0.94, 1.0)
	bm.material = wm
	_jets.mesh = bm
	_jets.visibility_range_end = 170.0
	add_child(_jets)
	for it in scene.scenery.near(FOUNTAIN, 0.6):
		if it.kind == "prop": _basin = it
	for i in LOOP.size():        # the way of the train, with round corners
		var a: Vector2 = LOOP[(i + 3) % 4]
		var b: Vector2 = LOOP[i]
		var c: Vector2 = LOOP[(i + 1) % 4]
		for k in 9:
			_line.append((b + (a - b).normalized() * 5.0).bezier_interpolate(b + (a - b).normalized() * 2.2, b + (c - b).normalized() * 2.2, b + (c - b).normalized() * 5.0, k / 8.0))
	for i in _line.size():
		_long += _line[i].distance_to(_line[(i + 1) % _line.size()])
	_new_train()
	_visitors()
	for q: Vector2 in [Vector2(-62, -382), Vector2(-26, -382), Vector2(-60, -346), Vector2(-28, -346), Vector2(-44, -358), Vector2(-44, -324)]:
		_lights.append(Aquarium.glow(self, Vector3(q.x, 6.0, q.y), 21.0, Color(1.0, 0.82, 0.54)))

func _front(i: int) -> void:
	var b := shops[i]
	var node := Node3D.new()
	node.transform = Transform3D(Basis.looking_at(-b.out), Vector3(b.pos.x, 0, b.pos.z) + b.out * (absf(b.out.dot(b.size())) * 0.5 + 0.22))
	add_child(node)
	var is_food := b == food
	var col: Color = Color(0.86, 0.32, 0.22) if is_food else NAMES[i][1]
	var wide := 21.6 if is_food else 17.5
	var y := 3.45 if not is_food else 3.7
	_mesh(node, func(st: SurfaceTool):
		var n := int(wide / 3.5)
		for k in n:              # shop windows with something in them, and awnings
			var x := (k - (n - 1) * 0.5) * wide / n
			if k != n / 2:
				MeshUtil.add_box(st, Vector3(x, 1.35, 0.02), Vector3(2.7, 2.1, 0.06), Color(0.62, 0.86, 0.96, 0.0))
				for s: float in [-1.4, 1.4]:
					MeshUtil.add_box(st, Vector3(x + s, 1.4, 0.05), Vector3(0.12, 2.4, 0.12), Color(0.96, 0.95, 0.92))
				MeshUtil.add_box(st, Vector3(x, 0.2, 0.05), Vector3(2.9, 0.3, 0.14), col.darkened(0.3))
				for q in 3:
					MeshUtil.add_box(st, Vector3(x + (q - 1) * 0.8, 0.62 + 0.12 * ((q + k) % 2), 0.08), Vector3(0.42, 0.46 + 0.24 * ((q + k) % 2), 0.05), Color.from_hsv(fposmod(q * 0.27 + k * 0.17 + i * 0.11, 1.0), 0.6, 0.95))
			else:
				MeshUtil.add_box(st, Vector3(x, 1.25, 0.02), Vector3(1.9, 2.5, 0.06), Color(0.30, 0.42, 0.50))
				MeshUtil.add_box(st, Vector3(x, 1.25, 0.06), Vector3(0.07, 2.4, 0.05), Color(0.94, 0.94, 0.92))
			for q in 6:
				MeshUtil.add_box(st, Vector3(x + (q - 2.5) * 0.52, 2.78, 0.62), Vector3(0.52, 0.05, 1.25), col if q % 2 == 0 else Color(0.98, 0.96, 0.92), Basis(Vector3.RIGHT, 0.30))
				MeshUtil.add_box(st, Vector3(x + (q - 2.5) * 0.52, 2.50, 1.22), Vector3(0.52, 0.18, 0.04), col if q % 2 == 0 else Color(0.98, 0.96, 0.92))
		MeshUtil.add_box(st, Vector3(0, y, 0.16), Vector3(minf(wide - 1.0, 10.5), 0.86, 0.24), col)
		MeshUtil.add_box(st, Vector3(0, y + 0.50, 0.22), Vector3(minf(wide - 0.8, 10.8), 0.10, 0.36), Color(0.98, 0.96, 0.92))
		if not is_food:
			MeshUtil.add_box(st, Vector3(0, 7.30, 0.10), Vector3(wide + 0.3, 0.34, 0.60), Color(0.98, 0.96, 0.92))      # the cornice
			for k in 11:
				MeshUtil.add_box(st, Vector3((k - 5) * 1.6, 7.04, 0.18), Vector3(0.22, 0.22, 0.42), Color(0.90, 0.87, 0.80))
			for s: float in [-1.0, 1.0]:      # banners
				MeshUtil.add_box(st, Vector3(s * 7.4, 5.4, 0.5), Vector3(0.05, 2.2, 0.8), col)
				MeshUtil.add_box(st, Vector3(s * 7.4, 6.55, 0.46), Vector3(0.07, 0.07, 0.95), Color(0.24, 0.26, 0.30)))
	node.add_child(_label(Lang.t("FOOD COURT" if is_food else NAMES[i][0]), 0.0062, Vector3(0, y, 0.29)))
	scene.daily._signs.append([node, b])

func _clock() -> void:
	var node := Node3D.new()
	node.position = tower.pos
	add_child(node)
	var top: float = tower.size().y
	_mesh(node, func(st: SurfaceTool):
		for k in 6:
			var w := 7.4 - k * 1.25
			MeshUtil.add_box(st, Vector3(0, top + 0.35 + k * 0.62, 0), Vector3(w, 0.64, w), Color(0.22, 0.44, 0.52).lightened(0.04 * (k % 2)))
		MeshUtil.add_box(st, Vector3(0, top + 4.6, 0), Vector3(0.12, 1.5, 0.12), Color(0.96, 0.78, 0.30))
		for f in 4:
			var t := Basis(Vector3.UP, f * PI * 0.5)
			for k in 3:
				MeshUtil.add_box(st, t * Vector3(0, top - 2.2, 3.32), Vector3(2.7, 1.12, 0.14), Color(0.99, 0.98, 0.93, 0.0), t * Basis(Vector3.BACK, k * PI / 3.0))
			for k in 12:
				var a := k * TAU / 12.0
				MeshUtil.add_box(st, t * Vector3(sin(a) * 1.08, top - 2.2 + cos(a) * 1.08, 3.41), Vector3(0.09, 0.24, 0.04), Color(0.16, 0.18, 0.22), t * Basis(Vector3.BACK, -a)))
	for f in 4:
		var face := Node3D.new()
		face.basis = Basis(Vector3.UP, f * PI * 0.5)
		face.position = face.basis * Vector3(0, 0, 3.44) + Vector3(0, top - 2.2, 0)
		node.add_child(face)
		for h: Array in [[0.62, 0.13], [0.98, 0.08]]:
			var hand := Node3D.new()
			face.add_child(hand)
			_mesh(hand, func(st: SurfaceTool): MeshUtil.add_box(st, Vector3(0, h[0] * 0.42, 0), Vector3(h[1], h[0], 0.04), Color(0.12, 0.13, 0.16)))
			_hands.append(hand)
	var name_ := _label(Lang.t("ISLAND OUTLET"), 0.0066, Vector3(0, 5.1, 3.45), Color(0.98, 0.96, 0.90))
	node.add_child(name_)
	_mesh(node, func(st: SurfaceTool): MeshUtil.add_box(st, Vector3(0, 5.1, 3.34), Vector3(6.0, 0.95, 0.16), Color(0.22, 0.44, 0.52)))
	scene.daily._signs.append([node, tower])
	var arch := Node3D.new()     # over the way in from the car park
	arch.transform = Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(-80.6, 0, WAY_IN))
	add_child(arch)
	_mesh(arch, func(st: SurfaceTool):
		for x: float in [-2.45, 2.45]:
			MeshUtil.add_box(st, Vector3(x, 2.3, 0), Vector3(0.5, 4.6, 0.5), Color(0.96, 0.92, 0.84))
		MeshUtil.add_box(st, Vector3(0, 4.9, 0), Vector3(6.6, 1.1, 0.36), Color(0.22, 0.44, 0.52))
		MeshUtil.add_box(st, Vector3(0, 5.55, 0), Vector3(6.9, 0.16, 0.56), Color(0.98, 0.80, 0.32)))
	arch.add_child(_label(Lang.t("ISLAND OUTLET"), 0.0066, Vector3(0, 4.9, 0.2)))
	scene.daily._signs.append([arch, shops[1]])

func _visitors() -> void:
	crowd = Crowd.new()
	crowd.scene = scene
	crowd.middle = Vector3(-46, 0, -355)
	crowd.opens = 11.0
	crowd.closes = 21.5
	add_child(crowd)
	var n := {}
	for q: Array in [["gate", -84, WAY_IN], ["w1", -63, -388], ["w2", -63, -369], ["w3", -63, WAY_IN], ["w4", -63, -343], ["w5", -63, -320], ["e1", -25, -388], ["e2", -25, -369], ["e3", -25, WAY_IN], ["e4", -25, -343], ["e5", -25, -320], ["m2", -44, -369], ["m1", -44, -361], ["m4", -44, -345]]:
		n[q[0]] = crowd.path(Vector3(q[1], 0, q[2]))
	for q in ["gate w3", "w1 w2", "w2 w3", "w3 w4", "w4 w5", "e1 e2", "e2 e3", "e3 e4", "e4 e5", "w2 m2", "m2 e2", "m2 m1", "w3 m1", "m1 e3", "w4 m4", "m4 e4", "w5 e5"]:
		crowd.link(n[q.get_slice(" ", 0)], n[q.get_slice(" ", 1)])
	crowd.gates = [Vector3(-85, 0, -360), Vector3(-85, 0, -350)] as Array[Vector3]
	for i in shops.size():
		crowd.spots.append(_shop_spot.bind(i))
	crowd.spots.append(func():
		var a := randf() * TAU
		return [FOUNTAIN + Vector3(cos(a), 0, sin(a)) * randf_range(4.3, 5.0), FOUNTAIN, ["film", "talk", "wave", ""]])
	crowd.spots.append(func():
		var x := -54.0 + randi() % 7 * 3.4
		return [Vector3(x + randf_range(-0.5, 0.5), 0, -369.4), Vector3(x, 0, -372), ["talk", "talk", ""]])
	crowd.start(46, true)

func _shop_spot(i: int) -> Array:
	var b := shops[i]
	if randf() < 0.55 and scene.city.hour < 21.0 and not scene.buildings.site.has(b):
		return [Vector3(b.door.x, 0, b.door.z) + b.out * 0.9 + Traffic.right(b.out) * randf_range(-0.5, 0.5), b.pos, ["in"]]
	var u := randf_range(2.2, 7.6) * (1.0 if randf() < 0.5 else -1.0)
	var at := Vector3(b.door.x, 0, b.door.z) + Traffic.right(b.out) * u
	return [at + b.out * randf_range(1.5, 2.1), at, ["", "talk", "film", ""]]

# ---------------------------------------------------------------- the little train

static func _car_mesh(k: int) -> ArrayMesh:
	return MeshUtil.cached("kid_train%d" % k, func(st: SurfaceTool):
		var col: Color = [Color(0.86, 0.22, 0.20), Color(0.98, 0.76, 0.22), Color(0.26, 0.60, 0.42), Color(0.24, 0.48, 0.80)][k]
		for s: float in [-1.0, 1.0]:
			for z: float in [-0.6, 0.6]:
				Plant.tube(st, Vector3(s * 0.52, 0.22, z), 0.22, 0.12, Color(0.16, 0.16, 0.18), Basis.IDENTITY, 10)
		if k == 0:
			MeshUtil.add_box(st, Vector3(0, 0.38, 0), Vector3(1.0, 0.22, 2.0), Color(0.18, 0.20, 0.24))
			MeshUtil.add_box(st, Vector3(0, 0.80, -0.42), Vector3(0.72, 0.66, 1.1), col)
			MeshUtil.add_box(st, Vector3(0, 0.80, -0.99), Vector3(0.56, 0.52, 0.08), Color(0.98, 0.84, 0.36))
			MeshUtil.add_box(st, Vector3(0, 1.32, -0.70), Vector3(0.24, 0.46, 0.24), Color(0.18, 0.20, 0.24))
			MeshUtil.add_box(st, Vector3(0, 1.56, -0.70), Vector3(0.36, 0.10, 0.36), Color(0.98, 0.84, 0.36))
			for x: float in [-0.42, 0.42]:
				for z: float in [0.22, 0.88]:
					MeshUtil.add_box(st, Vector3(x, 1.12, z), Vector3(0.07, 1.3, 0.07), col.darkened(0.2))
			MeshUtil.add_box(st, Vector3(0, 1.80, 0.55), Vector3(1.1, 0.10, 1.0), col)
			Plant.driver(st, Vector3(0, 0.62, 0.55))
		else:
			MeshUtil.add_box(st, Vector3(0, 0.44, 0), Vector3(1.0, 0.18, 2.0), col.darkened(0.25))
			for x: float in [-0.48, 0.48]:
				MeshUtil.add_box(st, Vector3(x, 0.70, 0), Vector3(0.07, 0.42, 2.0), col)
			for z: float in [-0.97, 0.0, 0.97]:
				MeshUtil.add_box(st, Vector3(0, 0.76, z), Vector3(1.0, 0.54, 0.07), col)
			for q in 4:          # children
				if (q + k) % 4 == 3:
					continue
				var c := Vector3((q % 2 - 0.5) * 0.46, 0.80, (q / 2 - 0.5) * 0.98 + 0.12)
				MeshUtil.add_box(st, c, Vector3(0.28, 0.42, 0.20), Color.from_hsv(fposmod(q * 0.31 + k * 0.17, 1.0), 0.65, 0.95))
				MeshUtil.add_box(st, c + Vector3(0, 0.35, 0), Vector3(0.24, 0.26, 0.24), Color(0.96, 0.78, 0.62).lerp(Color(0.44, 0.28, 0.20), fposmod(q * 0.37 + k * 0.2, 1.0)))
				MeshUtil.add_box(st, c + Vector3(0, 0.49, 0.03), Vector3(0.27, 0.10, 0.27), [Color(0.16, 0.12, 0.10), Color(0.50, 0.30, 0.16), Color(0.90, 0.72, 0.36)][(q + k) % 3]))

func _new_train() -> void:
	train = []
	for k in CARS:
		var n := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _car_mesh(k)
		mi.visibility_range_end = 260.0
		n.add_child(mi)
		add_child(n)
		train.append(n)
	_place()
	for n in train: n.reset_physics_interpolation()

func _at(s: float) -> Transform3D:
	s = fposmod(s, _long)
	for i in _line.size():
		var a := _line[i]
		var b := _line[(i + 1) % _line.size()]
		var l := a.distance_to(b)
		if s <= l and l > 0.001:
			var p := a.lerp(b, s / l)
			var d := (b - a) / l
			return Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), Vector3(p.x, 0, p.y))
		s -= l
	return Transform3D.IDENTITY

func _place() -> void:
	for k in train.size():       # each stands on two points of the line, so that it bends round the corners
		var a := _at(run - k * GAP + 0.6).origin
		var b := _at(run - k * GAP - 0.6).origin
		var m := (a + b) * 0.5
		m.y = City.height(m.x, m.z)
		train[k].transform = Transform3D(Basis.looking_at((a - b).normalized()), m)

func _ride(dt: float) -> void:
	if train.is_empty():
		_back -= dt
		if _back <= 0.0 and scene.people.last_blast < scene.people.clock - 40.0:
			for q in LOOP + [Vector2(-44, -365), Vector2(-44, -327), Vector2(-57, -346), Vector2(-31, -346)]:
				if not scene.terrain.solid_at(Vector3(q.x, -0.8, q.y)):
					return
			for w in wreck:
				if is_instance_valid(w): w.queue_free()
			wreck = []
			_new_train()
		return
	var want := 2.0 if crowd.open() else 0.0
	var head := _at(run + 2.4)
	for p in scene.people.list:
		if absf(p.pos.x - head.origin.x) + absf(p.pos.z - head.origin.z) < 6.0 and p.node.visible:
			var rel: Vector3 = p.pos - train[0].position
			var ahead := rel.dot(-train[0].basis.z)
			var off := rel.dot(train[0].basis.x)
			if ahead > 0.0 and ahead < 3.6 and absf(off) < 1.2:
				want = 0.0
				var over: float = p.dir.dot(train[0].basis.x)      # makes room: hurries across if that is where he is going, or else steps back
				p.pos += train[0].basis.x * (0.03 if (over if absf(over) > 0.3 else off) >= 0.0 else -0.03)
	speed = move_toward(speed, want, dt * (5.0 if want < speed else 0.8))
	var was := run
	run += speed * dt
	if floorf(run / _long) > floorf(was / _long):
		rounds += 1
	_place()

func blast(c: Vector3, r: float) -> void:
	if train.is_empty() or not train.any(func(n): return n.position.distance_to(c) < r * 1.7 + 1.5):
		return
	for n in train:              # the whole train comes apart, and the children roll out of it
		var b: RigidBody3D = scene._body(1.8, false)
		scene._solid(b, Vector3(1.1, 0.9, 2.0), Vector3(0, 0.55, 0))
		b.transform = n.transform.translated(Vector3(0, 0.1, 0))
		b.reset_physics_interpolation()
		remove_child(n)
		b.add_child(n)
		n.transform = Transform3D.IDENTITY
		var d := (b.position - c) * Vector3(1, 0, 1)
		var f := clampf(1.5 - d.length() / (r * 1.8), 0.15, 1.2)
		Matter.make(b, "car")
		Matter.push(b, d.normalized() + Vector3.UP * 1.2, f * (4.0 + r * 0.6), 2.0 * f)
		wreck.append(b)
	train = []
	_back = 60.0

func _physics_process(dt: float) -> void:
	_tick += 1
	var near: bool = scene.people.focus.distance_to(crowd.middle) < 280.0
	if near or _tick % 20 == 0:
		_ride(dt if near else dt * 20.0)
	if _tick % 30 != 0:
		return
	var h: float = scene.city.hour
	for i in _hands.size():
		_hands[i].rotation.z = -fposmod(h, 12.0) / 12.0 * TAU if i % 2 == 0 else -fposmod(h, 1.0) * TAU
	for l in _lights:
		l.visible = near and (h < 6.4 or h > 18.2)
	var whole := _basin == null or _basin.standing()
	_jets.emitting = whole and h > 8.0 and h < 23.0
	for s: Array in _strings:
		s[0].visible = (s[1] == null or s[1].standing()) and not scene.buildings.site.has(s[2]) and not (scene.buildings.real.has(s[2]) and is_instance_valid(scene.buildings.real[s[2]]) and scene.buildings.real[s[2]].broken_count > 12)
