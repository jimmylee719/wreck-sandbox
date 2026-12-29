class_name Aquarium
extends Node3D
## The aquarium by the sea (C47), on land filled up beside the road to the airport: a glass hall, a tank as big as a house
## with a whale shark, sharks, rays, turtles and shoals of fish, a pool where the dolphins jump at fixed hours, sea lions,
## a promenade. When the glass breaks, the water rushes out and everybody in it leaps into the sea; once it is quiet the
## panes are put back, the water rises and they jump home again. Nobody is hurt.

const AREA := Land.AQUA
const HALL := Vector3(98, 0, 341)
const TANK := AABB(Vector3(83, 0.5, 361), Vector3(30, 5.8, 10))      # the water in it
const POOL := Vector3(148, 0, 378)
const RIM := 12.5
const POOL_TOP := 1.55
const HOOP := 4.7
const LIONS := Rect2(76, 380, 34, 26)
const SHOWS := [10.5, 13.5, 16.0]           # o'clock
const LASTS := 0.9
const G := Matter.G
enum { SWIM, AIR, SEA, DRY }
## how many, length, speed, dives between (share of the depth)
const FISH := {"whaleshark": [1, 7.4, 1.3, 0.45, 0.6], "shark": [3, 2.7, 1.7, 0.2, 0.8], "ray": [4, 1.7, 1.0, 0.12, 0.6], "turtle": [3, 1.3, 0.8, 0.4, 0.9],
	"silver": [46, 0.5, 1.9, 0.5, 0.9], "tang": [16, 0.45, 1.2, 0.12, 0.5], "clown": [14, 0.36, 0.9, 0.08, 0.35], "dolphin": [4, 2.6, 3.4, 0.6, 0.8]}

class Fish:
	var kind := ""
	var n := 0
	var pos := Vector3.ZERO
	var dir := Vector3.FORWARD
	var goal := Vector3.ZERO
	var state := SWIM
	var vel := Vector3.ZERO
	var v := 1.0
	var time := 0.0
	var side := Vector3.ZERO     # its place in the shoal
	var home: Basin
	var trick := false           # on the way through the hoop
	var back := false            # in the air on the way home

class Basin:                     # water behind glass
	var name := ""
	var middle := Vector3.ZERO
	var panes: Array = []        # [MeshInstance3D, size]
	var water: MeshInstance3D
	var top := 0.0
	var level := 1.0
	var solid: StaticBody3D
	var broken := false
	var quiet := 0.0
	var done := 0                # panes put back
	var fish: Array[Fish] = []

static var hall: City.Building
static var lions: Animals.Pen
static var things: Array = []

var scene: Node3D
var crowd: Crowd
var tank: Basin
var pool: Basin
var trainers: Array[People.Person] = []
var jumps := 0
var through := 0                 # so many of them through the hoop
var floods := 0
var refilled := 0
var showing := false
var _mm := {}
var _gush: Array[CPUParticles3D] = []
var _gush_next := 0
var _turn := 0                   # whose jump it is
var _wait := 0.0
var _hoop: MeshInstance3D
var _tick := 0
var _stands: Array[RigidBody3D] = []
var _lights: Array[OmniLight3D] = []

# ---------------------------------------------------------------- the plan

static func plan() -> void:
	things = []
	var a := AREA
	City.palms = City.palms.filter(func(p): return not a.grow(5.0).has_point(Vector2(p.x, p.z)))
	Outskirts._paint(Vector3(a.position.x - 6.0, 0, 352.0), Vector3(a.end.x + 6.0, 0, a.end.y + 6.0), Land.YARD)
	Outskirts._paint(Vector3(a.position.x + 2.0, 0, a.position.y), Vector3(a.end.x + 4.0, 0, a.end.y - 3.0), Land.PLAZA)
	Outskirts._paint(Vector3(120, 0, 328), Vector3(144, 0, 346), Land.LAWN)
	Outskirts._paint(Vector3(184, 0, 332), Vector3(204, 0, 384), Land.YARD)
	hall = Outskirts._put(Works.TERMINAL, HALL, Vector2i(6, 3), 2, 7.0, 4.6, Vector3.BACK, Color(0.94, 0.97, 0.98), Color(0.12, 0.52, 0.72))
	hall.out = Vector3.BACK
	hall.door = HALL + Vector3(0, 0, 11.1)
	for k in 15:
		var z := 334.0 + k * 3.2
		if absf(z - 352.0) > 5.0:
			Outskirts.slots.append([hall.seed - 1, Vector3(188, 0, z), Vector3.RIGHT])
	lions = Animals.fence(LIONS, 5, Vector3.FORWARD)
	lions.name = "sealions"
	lions.water = Rect2(LIONS.position + Vector2(5, 8), Vector2(24, 14))
	lions.up = 6.5
	lions.bed = 20.0
	Outskirts._paint(Vector3(lions.water.position.x, 0, lions.water.position.y), Vector3(lions.water.end.x, 0, lions.water.end.y), Land.POOL)
	things.append(["prop", "rocks", Vector3(104, 0, 385), 0.7])
	things.append(["prop", "rocks", Vector3(81, 0, 402), 2.0])
	var s := Outskirts.SEG
	for i in 29:                 # railings along the sea
		if 76.0 + (i + 0.5) * s < 190.0:
			Outskirts.fences.append([Vector3(76.0 + (i + 0.5) * s, 0, 417.0), 0.0, 5])
	for i in 15:
		Outskirts.fences.append([Vector3(75.0, 0, 358.0 + (i + 0.5) * s), PI * 0.5, 5])
	for i in 7:
		Outskirts.fences.append([Vector3(189.5, 0, 389.0 + (i + 0.5) * s), PI * 0.5, 5])
	for x: float in [122.0, 132.0, 142.0]:
		City.palms.append(Vector3(x, 0, 334))
	for x: float in [84.0, 100.0, 116.0, 132.0, 164.0, 180.0]:
		City.palms.append(Vector3(x, 0, 414.4))
	for z: float in [364.0, 376.0, 388.0]:
		City.palms.append(Vector3(181, 0, z))
	things.append(["prop", "whale", Vector3(158, 0, 339), 0.35])
	things.append(["prop", "icecream", Vector3(174, 0, 344), PI])
	for q: Array in [[Vector3(92, 0, 415), 0.0], [Vector3(108, 0, 415), 0.0], [Vector3(172, 0, 415), 0.0], [Vector3(124, 0, 370), PI * 0.5]]:
		things.append(["prop", "bench", q[0], q[1]])
	for x: float in [96.0, 124.0, 156.0, 184.0]:
		Outskirts.lamps.append([Vector3(x, 0, 409.0), PI * 0.5])
	for x: float in [122.0, 170.0]:
		Outskirts.lamps.append([Vector3(x, 0, 349.0), -PI * 0.5])

static func props(got: Dictionary) -> void:
	got["whale"] = func(st: SurfaceTool):      # a blue whale on a stand, and the spout
		var c := Color(0.22, 0.46, 0.72)
		MeshUtil.add_box(st, Vector3(0, 0.35, 0), Vector3(7.0, 0.7, 4.4), Color(0.80, 0.80, 0.78))
		MeshUtil.add_box(st, Vector3(0, 0.75, 0), Vector3(6.4, 0.1, 3.8), Color(0.36, 0.72, 0.90))
		for q: Array in [[-2.5, 2.3, 2.1, 2.2], [-0.6, 2.6, 2.4, 2.4], [1.4, 2.2, 1.9, 1.9], [3.0, 1.6, 1.3, 1.3], [4.3, 1.3, 0.8, 0.8]]:
			var h: float = q[2]
			MeshUtil.add_box(st, Vector3(q[0], 2.2 + (q[0] + 2.5) * 0.12, 0), Vector3(2.2, h, q[3]), c)
			MeshUtil.add_box(st, Vector3(q[0], 2.2 + (q[0] + 2.5) * 0.12 - h * 0.36, 0), Vector3(2.22, h * 0.34, q[3] + 0.02), Color(0.86, 0.92, 0.95))
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(5.3, 3.3, s * 0.95), Vector3(1.0, 0.18, 1.8), c.darkened(0.1), Basis(Vector3.UP, s * 0.5))
			MeshUtil.add_box(st, Vector3(-1.0, 1.6, s * 1.9), Vector3(1.0, 0.16, 1.7), c.darkened(0.1), Basis(Vector3.RIGHT, s * 0.4))
			MeshUtil.add_box(st, Vector3(-2.9, 2.4, s * 1.12), Vector3(0.2, 0.2, 0.05), Color(0.06, 0.06, 0.08))
		for k in 6:
			var a := k * TAU / 6.0
			MeshUtil.add_box(st, Vector3(-1.6 + cos(a) * 0.35, 4.2, sin(a) * 0.35), Vector3(0.12, 1.5, 0.12), Color(0.80, 0.94, 1.0), Basis.from_euler(Vector3(sin(a) * 0.4, 0, -cos(a) * 0.4)))
	got["icecream"] = func(st: SurfaceTool):      # a stand in the shape of a cone
		MeshUtil.add_box(st, Vector3(0, 0.5, 0), Vector3(2.2, 1.0, 1.4), Color(0.98, 0.82, 0.86))
		MeshUtil.add_box(st, Vector3(0, 1.03, 0), Vector3(2.4, 0.08, 1.6), Color.WHITE)
		for x: float in [-1.05, 1.05]:
			MeshUtil.add_box(st, Vector3(x, 1.7, 0.55), Vector3(0.08, 1.4, 0.08), Color.WHITE)
		for k in 8:
			MeshUtil.add_box(st, Vector3((k - 3.5) * 0.32, 2.45, 0), Vector3(0.32, 0.08, 1.9), Color(0.96, 0.42, 0.50) if k % 2 == 0 else Color.WHITE)
		for q: Array in [[2.75, 0.30], [3.05, 0.46], [3.35, 0.62]]:
			MeshUtil.add_box(st, Vector3(0, q[0], 0), Vector3(q[1], 0.32, q[1]), Color(0.86, 0.62, 0.32))
		MeshUtil.add_box(st, Vector3(0, 3.72, 0), Vector3(0.80, 0.46, 0.80), Color(1.0, 0.96, 0.88))
		MeshUtil.add_box(st, Vector3(0, 4.05, 0), Vector3(0.52, 0.34, 0.52), Color(1.0, 0.80, 0.86))
		MeshUtil.add_box(st, Vector3(0, 4.28, 0), Vector3(0.18, 0.18, 0.18), Color(0.86, 0.12, 0.16))

# ---------------------------------------------------------------- what swims

static func fish_mesh(kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b := func(flap: int, c: Vector3, s: Vector3, col: Color, t := Basis.IDENTITY) -> void:
		st.set_uv(Vector2(flap, 0))
		MeshUtil.add_box(st, c, s, col, t)
	var ink := Color(0.05, 0.05, 0.07)
	match kind:
		"whaleshark", "shark", "dolphin":
			var l: float = FISH[kind][1]
			var c: Color = {"whaleshark": Color(0.27, 0.40, 0.52), "shark": Color(0.48, 0.54, 0.60), "dolphin": Color(0.40, 0.55, 0.70)}[kind]
			var pale := Color(0.93, 0.95, 0.96)
			var fat: float = {"whaleshark": 0.24, "shark": 0.20, "dolphin": 0.22}[kind] * l
			for q: Array in [[-0.42, 0.62], [-0.27, 0.92], [-0.10, 1.0], [0.07, 0.86], [0.22, 0.60], [0.35, 0.36]]:
				var w: float = fat * q[1]
				b.call(0, Vector3(0, 0, q[0] * l), Vector3(w * (1.15 if kind == "whaleshark" else 0.9), w * 0.92, l * 0.175), c)
				b.call(0, Vector3(0, -w * 0.33, q[0] * l), Vector3(w * (1.17 if kind == "whaleshark" else 0.92), w * 0.32, l * 0.17), pale)
				if kind == "whaleshark":
					for k in 6:
						b.call(0, Vector3(((k % 3) - 1) * w * 0.34, w * 0.465, q[0] * l + (k / 3 - 0.5) * l * 0.08), Vector3(0.13, 0.02, 0.13), pale)
			for s: float in [-1.0, 1.0]:
				b.call(0, Vector3(s * fat * 0.72, -fat * 0.15, -0.16 * l), Vector3(fat * 0.95, 0.03 * l, 0.11 * l), c.darkened(0.12), Basis.from_euler(Vector3(0, -s * 0.5, -s * 0.3)))
				b.call(0, Vector3(s * fat * (0.36 if kind == "whaleshark" else 0.31), fat * 0.05, -0.42 * l), Vector3(0.04 * l, 0.035 * l, 0.035 * l), ink)
			b.call(0, Vector3(0, fat * 0.62, -0.02 * l), Vector3(0.02 * l, fat * 0.62, 0.09 * l), c.darkened(0.1), Basis(Vector3.RIGHT, 0.5))
			if kind == "dolphin":
				b.call(0, Vector3(0, -0.02 * l, -0.54 * l), Vector3(fat * 0.32, fat * 0.24, 0.12 * l), c.lightened(0.1))
				for s: float in [-1.0, 1.0]:
					b.call(0, Vector3(s * 0.07 * l, 0, 0.47 * l), Vector3(0.15 * l, 0.02 * l, 0.09 * l), c.darkened(0.12), Basis(Vector3.UP, s * 0.5))
			else:
				b.call(0, Vector3(0, 0.07 * l, 0.47 * l), Vector3(0.02 * l, 0.20 * l, 0.07 * l), c.darkened(0.1), Basis(Vector3.RIGHT, 0.6))
				b.call(0, Vector3(0, -0.05 * l, 0.46 * l), Vector3(0.02 * l, 0.12 * l, 0.06 * l), c.darkened(0.1), Basis(Vector3.RIGHT, -0.6))
				if kind == "shark":
					b.call(0, Vector3(0, -0.075 * l, -0.47 * l), Vector3(fat * 0.4, 0.02, 0.03), ink)
		"ray":
			var c := Color(0.32, 0.40, 0.55)
			b.call(0, Vector3.ZERO, Vector3(0.5, 0.18, 1.0), c)
			for s: float in [-1.0, 1.0]:
				b.call(1, Vector3(s * 0.42, 0, -0.02), Vector3(0.4, 0.10, 0.85), c)
				b.call(1, Vector3(s * 0.78, 0, 0.05), Vector3(0.36, 0.07, 0.55), c.darkened(0.08))
				b.call(1, Vector3(s * 1.05, 0, 0.12), Vector3(0.22, 0.05, 0.28), c.darkened(0.14))
				b.call(0, Vector3(s * 0.2, 0.11, -0.38), Vector3(0.08, 0.08, 0.10), ink)
			b.call(0, Vector3(0, -0.10, 0), Vector3(0.46, 0.03, 0.9), Color(0.93, 0.94, 0.95))
			b.call(0, Vector3(0, 0.02, 0.95), Vector3(0.05, 0.05, 1.0), c.darkened(0.2))
		"turtle":
			var g := Color(0.42, 0.62, 0.36)
			b.call(0, Vector3(0, 0.05, 0), Vector3(0.78, 0.26, 0.95), Color(0.36, 0.42, 0.22))
			b.call(0, Vector3(0, 0.18, 0), Vector3(0.52, 0.12, 0.66), Color(0.46, 0.54, 0.28))
			b.call(0, Vector3(0, -0.10, 0), Vector3(0.66, 0.08, 0.80), Color(0.93, 0.88, 0.66))
			b.call(0, Vector3(0, 0.04, -0.62), Vector3(0.24, 0.22, 0.32), g)
			for s: float in [-1.0, 1.0]:
				b.call(0, Vector3(s * 0.12, 0.08, -0.70), Vector3(0.03, 0.06, 0.06), ink)
				b.call(1, Vector3(s * 0.62, 0, -0.28), Vector3(0.62, 0.06, 0.24), g, Basis(Vector3.UP, s * 0.5))
				b.call(1, Vector3(s * 0.40, 0, 0.46), Vector3(0.30, 0.06, 0.20), g, Basis(Vector3.UP, -s * 0.5))
		_:
			var c: Color = {"silver": Color(0.78, 0.86, 0.92), "tang": Color(0.16, 0.36, 0.90), "clown": Color(0.98, 0.48, 0.12)}[kind]
			var l: float = FISH[kind][1]
			var h := l * (0.34 if kind == "silver" else 0.62)
			b.call(0, Vector3(0, 0, -0.08 * l), Vector3(0.18 * l, h, 0.62 * l), c)
			b.call(0, Vector3(0, 0, -0.44 * l), Vector3(0.14 * l, h * 0.6, 0.16 * l), c)
			b.call(0, Vector3(0, 0, 0.38 * l), Vector3(0.05 * l, h * 0.8, 0.22 * l), Color(0.98, 0.86, 0.20) if kind == "tang" else c.darkened(0.1))
			if kind == "clown":
				for z: float in [-0.26, 0.08]:
					b.call(0, Vector3(0, 0, z * l), Vector3(0.19 * l, h * 1.02, 0.09 * l), Color.WHITE)
			for s: float in [-1.0, 1.0]:
				b.call(0, Vector3(s * 0.08 * l, h * 0.1, -0.42 * l), Vector3(0.03 * l, 0.09 * l, 0.09 * l), ink)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/swim.gdshader")
	m.set_shader_parameter("len", FISH[kind][1])
	st.set_material(m)
	return st.commit()

# ---------------------------------------------------------------- setting it up

static func _clear(c: Color, rough := 0.05) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = rough
	m.metallic_specular = 0.6
	return m

func _pane(b: Basin, at: Vector3, yaw: float, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	mi.mesh = m
	mi.position = at
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	b.panes.append([mi, size])

func _part(at: Vector3, build: Callable) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	build.call(st)
	st.set_material(MeshUtil.material())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = at
	add_child(mi)
	return mi

func setup() -> void:
	var glass := _clear(Color(0.80, 0.95, 1.0, 0.07))
	_build_tank(glass)
	_build_pool(glass)
	for kind: String in FISH:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = fish_mesh(kind)
		mm.instance_count = FISH[kind][0]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(0, -10, 300), Vector3(260, 40, 220))
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		_mm[kind] = mm
		var b := pool if kind == "dolphin" else tank
		for i in int(FISH[kind][0]):
			var f := Fish.new()
			f.kind = kind
			f.n = i
			f.home = b
			f.side = Vector3(randf_range(-1.6, 1.6), randf_range(-0.7, 0.7), randf_range(-1.3, 1.3)) if kind == "silver" else Vector3.ZERO
			f.pos = _somewhere(f)
			f.goal = _somewhere(f)
			f.time = randf() * 5.0
			f.v = FISH[kind][2]
			f.dir = (f.goal - f.pos).normalized()
			b.fish.append(f)
	for i in 5:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.85
		p.lifetime = 1.5
		p.amount = 90
		p.direction = Vector3.UP
		p.spread = 60.0
		p.gravity = Vector3(0, -Matter.G, 0)
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 8.0
		p.scale_amount_min = 0.4
		p.scale_amount_max = 1.3
		var m := BoxMesh.new()
		m.size = Vector3.ONE * 0.3
		m.material = _clear(Color(0.72, 0.92, 1.0, 0.8))
		p.mesh = m
		add_child(p)
		_gush.append(p)
	scene.herd.settle(lions, {"sealion": 7})
	trainers = scene.people.hire(2)
	for t in trainers:
		t.node.set_instance_shader_parameter("shirt", Color(0.10, 0.44, 0.78))
		t.node.set_instance_shader_parameter("trousers", Color(0.08, 0.14, 0.26))
	lions.helper = trainers[0]
	_name_it()
	_visitors()
	for q: Array in [[TANK.get_center() + Vector3(-8, 1, 0), 14.0], [TANK.get_center() + Vector3(8, 1, 0), 14.0], [POOL + Vector3(0, 4, 0), 24.0], [Vector3(150, 6, 350), 26.0], [Vector3(100, 6, 410), 26.0]]:
		_lights.append(glow(self, q[0], q[1], Color(0.45, 0.80, 1.0) if _lights.size() < 3 else Color(1.0, 0.84, 0.58)))

## A lamp that burns after dark.
static func glow(on: Node3D, at: Vector3, far: float, col: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.omni_range = far
	l.light_color = col
	l.light_energy = 3.0
	l.light_specular = 0.2
	l.visible = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 170.0
	l.distance_fade_length = 40.0
	on.add_child(l)
	return l

func _build_tank(glass: Material) -> void:
	tank = Basin.new()
	tank.name = "tank"
	tank.middle = TANK.get_center()
	tank.top = TANK.end.y
	var c := tank.middle
	var hx := TANK.size.x * 0.5 + 0.15
	var hz := TANK.size.z * 0.5 + 0.15
	for i in 6:
		for s: float in [-1.0, 1.0]:
			for k in 2:
				_pane(tank, Vector3(c.x + (i - 2.5) * 5.0, 2.05 + k * 3.1, c.z + s * hz), 0.0, Vector3(4.9, 3.05, 0.16), glass)
	for i in 2:
		for s: float in [-1.0, 1.0]:
			for k in 2:
				_pane(tank, Vector3(c.x + s * hx, 2.05 + k * 3.1, c.z + (i - 0.5) * 5.0), PI * 0.5, Vector3(4.9, 3.05, 0.16), glass)
	_part(Vector3(c.x, 0, c.z), func(st: SurfaceTool):
		var white := Color(0.93, 0.96, 0.97)
		MeshUtil.add_box(st, Vector3(0, 0.25, 0), Vector3(TANK.size.x + 1.4, 0.5, TANK.size.z + 1.4), Color(0.20, 0.42, 0.56))
		MeshUtil.add_box(st, Vector3(0, 0.56, 0), Vector3(TANK.size.x, 0.14, TANK.size.z), Color(0.94, 0.86, 0.64))
		for i in 7:
			for s: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3((i - 3) * 5.0, 3.6, s * hz), Vector3(0.26, 6.3, 0.34), white)
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(0, 6.80, s * hz), Vector3(TANK.size.x + 0.7, 0.22, 0.44), white)
			MeshUtil.add_box(st, Vector3(s * hx, 6.80, 0), Vector3(0.44, 0.22, TANK.size.z + 0.7), white)
		var rng := RandomNumberGenerator.new()
		rng.seed = 12
		for i in 34:             # corals, rocks and weed
			var q := Vector3(rng.randf_range(-14, 14), 0.6, rng.randf_range(-4.2, 4.2))
			match i % 4:
				0: MeshUtil.add_box(st, q + Vector3(0, 0.3, 0), Vector3(rng.randf_range(0.8, 2.0), rng.randf_range(0.6, 1.5), rng.randf_range(0.8, 1.6)), Color(0.50, 0.52, 0.56), Basis(Vector3.UP, rng.randf() * 3.0))
				1, 3:
					var col: Color = [Color(0.96, 0.42, 0.52), Color(0.98, 0.66, 0.22), Color(0.72, 0.42, 0.86), Color(0.96, 0.84, 0.34)][rng.randi() % 4]
					for k in 5:
						var h := rng.randf_range(0.5, 1.3)
						MeshUtil.add_box(st, q + Vector3(rng.randf_range(-0.4, 0.4), h * 0.5, rng.randf_range(-0.4, 0.4)), Vector3(0.17, h, 0.17), col, Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4))))
				2:
					for k in 4:
						var h := rng.randf_range(1.4, 3.4)
						MeshUtil.add_box(st, q + Vector3(k * 0.22 - 0.3, h * 0.5, rng.randf_range(-0.2, 0.2)), Vector3(0.12, h, 0.05), Color(0.24, 0.62, 0.36), Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12)))
		var w := Vector3(8.5, 0.6, 0.5)      # a sunken ship, and its treasure
		for k in 5:
			MeshUtil.add_box(st, w + Vector3(-2.0 + k, 0.55, 0), Vector3(0.96, 0.9 + 0.2 * absf(k - 2), 1.7 - 0.25 * absf(k - 2)), Color(0.46, 0.32, 0.20).darkened(0.06 * (k % 2)), Basis(Vector3.RIGHT, 0.22))
		MeshUtil.add_box(st, w + Vector3(0.2, 2.0, 0.3), Vector3(0.16, 2.6, 0.16), Color(0.42, 0.29, 0.18), Basis.from_euler(Vector3(0.22, 0, 0.3)))
		MeshUtil.add_box(st, w + Vector3(-4.6, 0.3, 1.2), Vector3(0.8, 0.5, 0.5), Color(0.50, 0.33, 0.18))
		MeshUtil.add_box(st, w + Vector3(-4.6, 0.58, 1.2), Vector3(0.66, 0.12, 0.38), Color(1.0, 0.82, 0.24)))
	tank.water = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(TANK.size.x - 0.02, 1.0, TANK.size.z - 0.02)
	bm.material = _clear(Color(0.04, 0.42, 0.74, 0.30))
	tank.water.mesh = bm
	tank.water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tank.water)
	tank.solid = StaticBody3D.new()
	scene._solid(tank.solid, TANK.size + Vector3(1.4, 1.2, 1.4), tank.middle)
	add_child(tank.solid)
	_fill(tank)
	var up := CPUParticles3D.new()      # air for the fish
	up.amount = 60
	up.lifetime = 4.2
	up.position = Vector3(TANK.position.x + 6.0, 0.7, tank.middle.z)
	up.direction = Vector3.UP
	up.spread = 6.0
	up.gravity = Vector3.ZERO
	up.initial_velocity_min = 1.1
	up.initial_velocity_max = 1.3
	up.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	up.emission_box_extents = Vector3(0.4, 0, 0.4)
	var bub := BoxMesh.new()
	bub.size = Vector3.ONE * 0.09
	bub.material = _clear(Color(0.9, 1.0, 1.0, 0.7))
	up.mesh = bub
	up.visibility_range_end = 120.0
	add_child(up)
	tank.water.set_meta("bubbles", up)

func _build_pool(glass: Material) -> void:
	pool = Basin.new()
	pool.name = "pool"
	pool.middle = POOL + Vector3(0, 0.8, 0)
	pool.top = POOL_TOP
	const N := 24
	var w := 2.0 * (RIM + 0.1) * tan(PI / N)
	for i in N:
		var a := (i + 0.5) * TAU / N
		_pane(pool, POOL + Vector3(sin(a) * (RIM + 0.1), 1.0, -cos(a) * (RIM + 0.1)), -a, Vector3(w - 0.03, 1.9, 0.14), glass)
	_part(POOL, func(st: SurfaceTool):
		for i in N:
			var a := (i + 0.5) * TAU / N
			var t := Basis(Vector3.UP, -a)
			var o := Vector3(sin(a), 0, -cos(a))
			MeshUtil.add_box(st, o * (RIM + 0.15) + Vector3(0, 0.12, 0), Vector3(w + 0.1, 0.24, 0.5), Color(0.92, 0.95, 0.96), t)
			MeshUtil.add_box(st, o * RIM * 0.5 + Vector3(0, 0.05, 0), Vector3(w * 0.52, 0.06, RIM), Color(0.10, 0.48, 0.78), t)
			MeshUtil.add_box(st, o * RIM * 0.75 + Vector3(0, 0.055, 0), Vector3(w, 0.06, RIM * 0.5), Color(0.12, 0.54, 0.84), t)
		MeshUtil.add_box(st, Vector3(0, 0.25, RIM + 3.6), Vector3(11.0, 0.5, 5.0), Color(0.86, 0.72, 0.50))      # the stage
		MeshUtil.add_box(st, Vector3(0, 2.4, RIM + 6.0), Vector3(11.0, 4.4, 0.25), Color(0.14, 0.50, 0.76))
		MeshUtil.add_box(st, Vector3(0, 4.7, RIM + 6.0), Vector3(11.6, 0.3, 0.5), Color(0.98, 0.82, 0.28))
		for k in 5:              # waves painted on it
			MeshUtil.add_box(st, Vector3((k - 2) * 2.1, 1.3 + 0.5 * (k % 2), RIM + 5.83), Vector3(1.7, 0.9, 0.08), Color(0.56, 0.86, 0.96), Basis(Vector3.BACK, 0.5))
		for s: float in [-1.0, 1.0]:      # posts for the hoop, outside the glass, and the wire it hangs on
			MeshUtil.add_box(st, Vector3(0, 3.6, s * (RIM + 0.7)), Vector3(0.2, 7.2, 0.2), Color(0.92, 0.94, 0.95))
		MeshUtil.add_box(st, Vector3(0, 7.15, 0), Vector3(0.07, 0.07, RIM * 2.0 + 1.4), Color(0.30, 0.32, 0.36))
		MeshUtil.add_box(st, Vector3(0, 6.6, 0), Vector3(0.05, 1.1, 0.05), Color(0.30, 0.32, 0.36)))
	_hoop = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.05
	tm.outer_radius = 1.32
	tm.rings = 16
	tm.ring_segments = 6
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.98, 0.34, 0.24)
	tm.material = hm
	_hoop.mesh = tm
	_hoop.rotation.z = PI * 0.5
	_hoop.position = POOL + Vector3(0, HOOP, 0)
	add_child(_hoop)
	pool.water = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = RIM - 0.05
	cm.bottom_radius = RIM - 0.05
	cm.height = 1.0
	cm.radial_segments = N
	cm.material = _clear(Color(0.20, 0.68, 0.92, 0.50))
	pool.water.mesh = cm
	pool.water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool.water)
	pool.solid = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = RIM + 0.4
	cy.height = 2.0
	cs.shape = cy
	cs.position = POOL + Vector3(0, 1.0, 0)
	pool.solid.add_child(cs)
	scene._solid(pool.solid, Vector3(11.0, 0.5, 5.0), POOL + Vector3(0, 0.25, RIM + 3.6))
	add_child(pool.solid)
	_fill(pool)
	for i in 6:                  # the stands: steps low enough to walk up
		var a := deg_to_rad((i - 2.5) * 25.0)
		var b: RigidBody3D = scene._body(9.0, true)
		b.transform = Transform3D(Basis(Vector3.UP, -a), POOL)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 5:
			var r := 17.0 + k * 0.95
			var wide := 2.0 * r * tan(deg_to_rad(12.5)) - 0.12
			var h := 0.42 * (k + 1)
			MeshUtil.add_box(st, Vector3(0, h * 0.5, -r), Vector3(wide, h, 0.95), Color(0.90, 0.92, 0.94))
			MeshUtil.add_box(st, Vector3(0, h + 0.03, -r - 0.2), Vector3(wide - 0.3, 0.07, 0.42), [Color(0.12, 0.52, 0.78), Color(0.98, 0.76, 0.26)][(i + k) % 2])
			scene._solid(b, Vector3(wide, h, 0.95), Vector3(0, h * 0.5, -r))
		MeshUtil.add_box(st, Vector3(0, 2.6, -21.4), Vector3(9.4, 1.0, 0.10), Color(0.12, 0.44, 0.66))
		st.set_material(MeshUtil.material())
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		b.add_child(mi)
		b.reset_physics_interpolation()
		_stands.append(b)

func _name_it() -> void:
	var node := Node3D.new()
	node.transform = Transform3D(Basis.IDENTITY, HALL + Vector3(0, 0, 10.5))
	add_child(node)
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("aqua_sign", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 5.6, 0.55), Vector3(19.0, 1.9, 0.3), Color(0.08, 0.40, 0.62))
		for k in 10:             # a wave along the top
			MeshUtil.add_box(st, Vector3((k - 4.5) * 1.9, 6.65 + 0.12 * (k % 2), 0.55), Vector3(1.5, 0.5, 0.36), Color(0.62, 0.90, 0.97), Basis(Vector3.BACK, 0.35)))
	node.add_child(mi)
	var l := Label3D.new()
	l.text = Lang.t("OCEAN WORLD")
	l.font_size = 128
	l.pixel_size = 0.0098
	l.outline_size = 0
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.visibility_range_end = 260.0
	l.position = Vector3(0, 5.55, 0.72)
	node.add_child(l)
	scene.daily._signs.append([node, hall])

func _visitors() -> void:
	crowd = Crowd.new()
	crowd.scene = scene
	crowd.middle = Vector3(130, 0, 372)
	crowd.opens = 9.0
	crowd.closes = 18.5
	add_child(crowd)
	var n := {}
	for q: Array in [["in", 183, 352], ["a", 172, 352.5], ["b", 126, 354], ["c", 98, 356.2], ["d", 79, 356.2], ["e", 79, 375.6], ["f", 122, 375.6], ["g", 122, 411.5], ["h", 79, 411.5], ["i", 172, 411.5], ["j", 173, 377]]:
		n[q[0]] = crowd.path(Vector3(q[1], 0, q[2]))
	for q in ["in a", "a b", "b c", "c d", "d e", "e f", "b f", "f g", "g h", "g i", "i j", "j a"]:
		crowd.link(n[q.get_slice(" ", 0)], n[q.get_slice(" ", 1)])
	var last := -1
	for i in 9:                  # round the pool, in front of the stands
		var a := deg_to_rad((i - 4) * 20.0)
		var k := crowd.path(POOL + Vector3(sin(a), 0, -cos(a)) * 14.6)
		if last >= 0:
			crowd.link(k, last)
		else:
			crowd.link(k, n.f)
		last = k
	crowd.link(last, n.j)
	crowd.gates = [Vector3(181, 0, 348), Vector3(181, 0, 356)] as Array[Vector3]
	crowd.walls = [LIONS.grow(0.35), Rect2(TANK.position.x - 0.9, TANK.position.z - 0.9, TANK.size.x + 1.8, TANK.size.z + 1.8)] as Array[Rect2]
	var c := TANK.get_center()
	crowd.spots = [
		func(): return [_seat(), POOL, ["wave", "film", "", ""]],
		func(): return [Vector3(randf_range(85, 111), 0, 359.2), c, ["film", "wave", "", "talk"]],
		func(): return [Vector3(randf_range(85, 111), 0, 372.8), c, ["film", "wave", "", "talk"]],
		func(): return [Vector3(randf_range(80, 90) if randf() < 0.5 else randf_range(97, 107), 0, 378.6), Vector3(93, 0, 393), ["film", "wave", ""]],
		func(): return [Vector3(randf_range(86, 184), 0, 415.4), Vector3(130, 0, 520), ["", "film", "talk"]],
		func(): return [Vector3(98 + randf_range(-1, 1), 0, 353.2), HALL, ["in"]],
		func(): return [Vector3(158 + randf_range(-3, 3), 0, 342.6), Vector3(158, 0, 339), ["film", "talk"]]] as Array[Callable]
	crowd.start(44)

## A place on the stands. Each row is a step higher.
func _seat() -> Vector3:
	var i := randi() % 6
	var a := deg_to_rad((i - 2.5) * 25.0 + randf_range(-9.0, 9.0))
	var k := randi() % 5
	return POOL + Vector3(sin(a), 0, -cos(a)) * (17.0 + k * 0.95)

# ---------------------------------------------------------------- water and glass

func _fill(b: Basin) -> void:
	var bed := 0.55 if b == tank else 0.1
	var h := maxf((b.top - bed) * b.level, 0.01)
	b.water.visible = b.level > 0.02
	b.water.scale.y = h
	b.water.position = Vector3(b.middle.x, bed + h * 0.5, b.middle.z)
	if b.water.has_meta("bubbles"):
		b.water.get_meta("bubbles").emitting = b.level > 0.95

func gush(at: Vector3, power: float) -> void:
	var p := _gush[_gush_next]
	_gush_next = (_gush_next + 1) % _gush.size()
	p.position = at
	p.initial_velocity_min = 2.5 * power
	p.initial_velocity_max = 7.0 * power
	p.amount = int(clampf(70.0 * power, 24.0, 260.0))
	p.restart()
	if scene.people.focus.distance_to(at) < 200.0:
		scene.sfx.play("water_splash", at, -8.0 + power * 4.0, clampf(1.3 - power * 0.25, 0.6, 1.3), 0.1, 0.12)

func _burst(b: Basin, c: Vector3) -> void:
	b.broken = true
	b.quiet = 0.0
	b.done = 0
	floods += 1
	for cs in b.solid.get_children():
		cs.set_deferred("disabled", true)
	var n := 0
	for q: Array in b.panes:
		var mi: MeshInstance3D = q[0]
		mi.visible = false
		if n > 30:
			continue
		n += 1
		var body := RigidBody3D.new()
		body.mass = 1.2
		scene._solid(body, q[1], Vector3.ZERO)
		var m := MeshInstance3D.new()
		m.mesh = mi.mesh
		body.add_child(m)
		add_child(body)
		body.global_transform = mi.global_transform
		var out := (mi.position - b.middle) * Vector3(1, 0, 1)
		body.linear_velocity = out.normalized() * randf_range(4, 8) + (mi.position - c).normalized() * 5.0 + Vector3(0, randf_range(1, 5), 0)
		body.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
		get_tree().create_timer(16.0, false, true).timeout.connect(func():
			if is_instance_valid(body): body.queue_free())
	for k in 4:
		var a := k * TAU / 4.0
		gush(b.middle + Vector3(cos(a) * (13.0 if b == tank else 11.0), 1.5, sin(a) * (4.5 if b == tank else 11.0)), 2.6)
	for f in b.fish:
		if f.state != SEA:
			_leap(f, _sea(f), randf_range(1.7, 2.8))

## A place in the sea in front of the promenade.
func _sea(f: Fish) -> Vector3:
	return Vector3(randf_range(34.0, 118.0), City.SEA_Y - 0.4 - float(FISH[f.kind][1]) * 0.10, randf_range(430.0, 468.0))

func _leap(f: Fish, to: Vector3, t: float) -> void:
	f.state = AIR
	f.trick = false
	f.time = t
	f.goal = to
	f.vel = (to - f.pos) / t + Vector3(0, G * t * 0.5, 0)

func blast(c: Vector3, r: float) -> void:
	for b: Basin in [tank, pool]:
		var q := Vector3(clampf(c.x, TANK.position.x, TANK.end.x), clampf(c.y, 0, TANK.end.y), clampf(c.z, TANK.position.z, TANK.end.z)) if b == tank else POOL + ((c - POOL) * Vector3(1, 0, 1)).limit_length(RIM)
		var d := q.distance_to(c)
		b.quiet = 0.0 if d < 60.0 else b.quiet
		if not b.broken and d < r * 1.5 + 1.0:
			_burst(b, c)
		elif b.broken and b.done > 0 and d < r * 1.5 + 1.0:      # half mended, and again
			b.done = 0
			b.level = 0.0
			for p in b.panes: p[0].visible = false

func _mend(b: Basin, dt: float) -> void:
	b.quiet += dt
	b.level = maxf(b.level - dt * 0.7, 0.0) if b.done == 0 else b.level
	if b.quiet < 40.0:
		_fill(b)
		return
	if b.done == 0:
		for k in 5:
			var a := k * TAU / 5.0
			if not scene.terrain.solid_at(b.middle * Vector3(1, 0, 1) + Vector3(cos(a) * 11.0, -0.8, sin(a) * (4.0 if b == tank else 11.0))):
				b.quiet = 25.0   # the hole has to be filled first
				return
	if b.done < b.panes.size():
		b.panes[b.done][0].visible = true
		b.done += 1
		b.quiet = 39.6
		return
	b.level = minf(b.level + dt / 14.0, 1.0)
	_fill(b)
	if b.level >= 1.0:
		b.broken = false
		refilled += 1
		for cs in b.solid.get_children():
			cs.set_deferred("disabled", false)
		for f in b.fish:
			f.time = randf_range(0.5, 7.0)      # one after the other

# ---------------------------------------------------------------- every tick

func _somewhere(f: Fish) -> Vector3:
	var k: Array = FISH[f.kind]
	if f.home == pool:
		var a := randf() * TAU
		return POOL + Vector3(cos(a) * randf_range(5.0, 9.8), POOL_TOP - 0.42 - randf() * 0.3, sin(a) * randf_range(5.0, 9.8))
	var m: float = k[1] * 0.55 + 0.3
	return Vector3(randf_range(TANK.position.x + m, TANK.end.x - m), 0.7 + (TANK.size.y - 0.8) * randf_range(k[3], k[4]), randf_range(TANK.position.z + minf(m, 3.2), TANK.end.z - minf(m, 3.2)))

func _swim(f: Fish, dt: float) -> void:
	var k: Array = FISH[f.kind]
	match f.state:
		AIR:
			f.time -= dt
			f.vel.y -= G * dt
			f.pos += f.vel * dt
			f.dir = f.vel.normalized()
			if f.trick and absf(f.pos.x - POOL.x) < absf(f.vel.x) * dt * 0.6 and absf(f.pos.y - HOOP) < 0.8 and absf(f.pos.z - POOL.z) < 0.7:
				through += 1
			if f.time <= 0.0:
				if f.home.broken or not f.back and not f.trick:
					f.state = SEA
					f.goal = _sea(f)
					if f.n < 4: scene._sea_splash(f.pos, clampf(k[1] * 0.4, 0.3, 1.6))
				else:
					f.state = SWIM
					f.goal = _somewhere(f)
					if k[1] > 1.0: gush(Vector3(f.pos.x, f.home.top, f.pos.z), clampf(k[1] * 0.35, 0.4, 1.4))
				f.pos.y = minf(f.pos.y, f.goal.y)
				f.back = false
				f.trick = false
			return
		SEA:
			if not f.home.broken:
				f.time -= dt
				if f.time <= 0.0:
					f.back = true
					_leap(f, _somewhere(f), randf_range(2.2, 2.9))
					f.back = true
					return
	var to := f.goal - f.pos
	if f.kind == "silver" and f.n > 0 and f.state == SWIM:      # all after the first
		var lead := f.home.fish.filter(func(o): return o.kind == "silver")[0] as Fish if f.n % 8 == _tick % 8 else null
		if lead:
			f.goal = lead.pos - lead.dir * (1.0 + f.n * 0.05) + f.side
			f.goal.y = clampf(f.goal.y, 0.9, TANK.end.y - 0.3)
			f.goal.z = clampf(f.goal.z, TANK.position.z + 0.4, TANK.end.z - 0.4)
			f.goal.x = clampf(f.goal.x, TANK.position.x + 0.4, TANK.end.x - 0.4)
	elif to.length() < 0.8 + k[1] * 0.4:
		f.goal = _somewhere(f) if f.state == SWIM else _sea(f)
	var want := to.normalized()
	want.y *= 0.5
	if want.length() > 0.01:
		f.dir = f.dir.slerp(want.normalized(), minf(dt * ((1.1 if k[1] > 2.0 else 2.6) * maxf(f.v * f.v / (k[2] * k[2]), 1.0)), 1.0)) if f.dir.dot(want) > -0.97 else f.dir.rotated(Vector3.UP, dt * 1.5)
		f.dir = f.dir.normalized()
	var q := f.pos + f.dir * f.v * dt
	if f.state == SWIM:          # the glass is there
		if f.home == tank:
			var m: float = minf(k[1] * 0.45, 3.0)
			q = q.clamp(TANK.position + Vector3(m, 0.3, m), TANK.end - Vector3(m, 0.25 + k[1] * 0.06, m))
		else:
			var o := (q - POOL) * Vector3(1, 0, 1)
			q = POOL + o.limit_length(RIM - 1.5) + Vector3(0, minf(q.y, POOL_TOP - 0.3), 0)
	f.pos = q

func _show(dt: float) -> void:
	var h: float = scene.city.hour
	showing = SHOWS.any(func(s): return h > s and h < s + LASTS) and not pool.broken
	var soon: bool = SHOWS.any(func(s): return h > s - 1.0 and h < s + LASTS * 0.8) and not pool.broken
	crowd.special = 0 if soon else -1
	_hoop.visible = not pool.broken
	if not showing:
		return
	_wait -= dt
	if _wait > 0.0:
		return
	var f := pool.fish[_turn % 4]
	if f.state != SWIM:
		return
	var from := POOL + Vector3(-6.4, POOL_TOP - 0.4, 0)
	f.goal = from
	f.v = 6.5
	if f.pos.distance_to(from) < 2.2:      # up and through
		var rise := HOOP - f.pos.y
		var up := sqrt(2.0 * G * rise)
		f.vel = Vector3((POOL.x - f.pos.x) / (up / G), up, (POOL.z - f.pos.z) / (up / G))
		f.time = 2.0 * up / G
		f.goal = f.pos + Vector3(f.vel.x, 0, f.vel.z) * f.time
		f.state = AIR
		f.trick = true
		f.v = FISH.dolphin[2]
		jumps += 1
		_turn += 1
		_wait = 1.6
		gush(Vector3(f.pos.x, POOL_TOP, f.pos.z), 0.6)

func _trainers(near: bool) -> void:
	var h: float = scene.city.hour
	for i in 2:
		var p := trainers[i]
		var at := POOL + Vector3(-2.5 + i * 5.0, 0, RIM + 2.6)
		if p.state == People.IDLE and near and h > 8.0 and h < 19.5:
			p.pos = at
			p.goal = at
			p.floor_y = 0.5
			p.state = People.DUTY
			p.node.position = at + Vector3(0, 0.5, 0)
			p.node.visible = true
			p.node.reset_physics_interpolation()
		elif p.state == People.DUTY:
			if not near or h < 8.0 or h > 19.5:
				p.state = People.IDLE
				p.node.visible = false
				p.pos = Vector3(0, -80, 0)
			elif i == 1 or not lions.broken:
				p.goal = at
				p.look = POOL
				p.run = false
				p.act = "wave" if showing else ""

func _physics_process(dt: float) -> void:
	_tick += 1
	var near: bool = scene.people.focus.distance_to(Vector3(130, 0, 380)) < 260.0
	for b: Basin in [tank, pool]:
		if b.broken:
			_mend(b, dt)
	if not near and _tick % 30 != 0:
		return
	if _tick % 30 == 0:
		_trainers(near)
		for i in _lights.size():
			_lights[i].visible = near and (scene.city.hour < 6.4 or scene.city.hour > 18.2) and not (i < 2 and tank.broken or i == 2 and pool.broken)
	_show(dt)
	for b: Basin in [tank, pool]:
		for f in b.fish:
			_swim(f, dt)
			var k: Array = FISH[f.kind]
			var up := Vector3.UP if absf(f.dir.y) < 0.98 else Vector3.RIGHT
			_mm[f.kind].set_instance_transform(f.n, Transform3D(Basis.looking_at(f.dir, up), f.pos))
			_mm[f.kind].set_instance_custom_data(f.n, Color(f.n * 1.7, clampf(f.v / (k[2] * 2.0), 0.2, 1.0) if f.state != AIR else 1.0, 1.0 if f.kind == "dolphin" else 0.0, 0))
