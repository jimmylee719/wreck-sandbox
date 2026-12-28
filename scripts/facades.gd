class_name Facades
extends Node3D
## What hangs on houses and stands on them (C36): iron fire escapes in front of the brick ones, air conditioners in the
## windows, wooden water towers on the roofs, and big screens downtown. All of it goes when the house is hit.

class Extra:
	var b: City.Building
	var node: Node3D
	var tank := Vector3.INF      # the water tower, from the middle of the house
	var on := true

var scene: Node
var extras: Array[Extra] = []
var escapes := 0
var tanks := 0
var screens := 0
var toppled := 0
var _tick := 0

func setup() -> void:
	var tall := City.buildings.slice(0, City.in_town_count).filter(func(b): return b.out != Vector3.ZERO and b.size().y > 20.0 and _face(b) > 8.0 and b.works in [Works.RC, Works.STEEL, Works.CORE])
	tall.sort_custom(func(a, b): return Vector2(a.pos.x, a.pos.z).distance_to(City.DOWNTOWN) < Vector2(b.pos.x, b.pos.z).distance_to(City.DOWNTOWN))
	var big := tall.slice(0, 8)
	for b in City.buildings.slice(0, City.in_town_count):
		if b.works >= Works.PIER or b.works in [Works.SITE, Works.DECK, Works.HALL, Works.TIMBER] or b in City.banks:
			continue
		var e := Extra.new()
		e.b = b
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any := false
		if b.works == Works.BRICK and b.out != Vector3.ZERO and b.floors >= 3:
			any = _escape(st, b) or any
		if b.works == Works.RC and b.floors > 3 and b.floors < 11 and b.seed % 5 < 2 and not City.stations.any(func(s): return s.b == b):
			e.tank = _roof(b)
			if e.tank != Vector3.INF:
				tank_into(st, e.tank)
				tanks += 1
				any = true
		if b.works == Works.RC and scene.city.use[b.seed - 1] == CityLife.HOME:
			any = _coolers(st, b) or any
		var screen: bool = b in big and b.out != Vector3.ZERO
		if not any and not screen:
			continue
		var mi := MeshInstance3D.new()
		if any:
			st.set_material(MeshUtil.material())
			mi.mesh = st.commit()
		mi.visibility_range_end = 380.0
		mi.position = b.pos
		add_child(mi)
		e.node = mi
		if screen:
			if big.find(b) < 6: _tower_of_screens(b, mi)
			else: _screen(b, mi)
		extras.append(e)

static func _along(b: City.Building) -> Vector3:
	return Vector3(absf(b.out.z), 0, absf(b.out.x))

static func _face(b: City.Building) -> float:
	return _along(b).dot(b.size())

static func _box(st: SurfaceTool, x: Transform3D, at: Vector3, size: Vector3, col: Color, turn := Basis.IDENTITY) -> void:
	MeshUtil.add_box(st, x * at, size, col, x.basis * turn)

## The wall on the street seen from outside: x to the right, z out of the wall.
static func _wall(b: City.Building, out: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(-out), out * absf(out.dot(b.size())) * 0.5)

func _escape(st: SurfaceTool, b: City.Building) -> bool:
	var x := _wall(b, b.out)
	var door := (b.door - b.pos).dot(x.basis.x)
	var u := (_face(b) * 0.5 - 1.9) * (-1.0 if door > 0.0 else 1.0)
	var at := b.pos + x * Vector3(u, 0, 1.0)
	if City.street_trees.any(func(t): return Vector2(t.x - at.x, t.z - at.z).length() < 2.5) or Railway.blocked(at.x, at.z, 1.5):
		return false
	var iron := Color(0.16, 0.18, 0.20)
	for k in range(1, b.floors):
		var y := k * b.storey + 0.05
		for q in 7:              # a grating
			_box(st, x, Vector3(u, y, 0.10 + q * 0.15), Vector3(2.9, 0.05, 0.07), iron)
		for s: float in [-1.4, 0.0, 1.4]:
			_box(st, x, Vector3(u + s, y + 0.50, 1.04), Vector3(0.05, 1.0, 0.05), iron)
		_box(st, x, Vector3(u, y + 1.0, 1.04), Vector3(2.85, 0.05, 0.05), iron)
		_box(st, x, Vector3(u, y + 0.55, 1.04), Vector3(2.85, 0.04, 0.04), iron)
		for s: float in [-1.42, 1.42]:
			_box(st, x, Vector3(u + s, y + 1.0, 0.55), Vector3(0.05, 0.05, 1.0), iron)
			_box(st, x, Vector3(u + s, y - 0.35, 0.45), Vector3(0.05, 0.05, 1.05), iron, Basis(Vector3.RIGHT, -0.75))
		if k < b.floors - 1:     # the stairs up to the next one, to and fro
			var way := 1.0 if k % 2 == 0 else -1.0
			var l := Vector2(2.0, b.storey).length()
			for z: float in [0.50, 0.90]:
				_box(st, x, Vector3(u, y + b.storey * 0.5, z), Vector3(l, 0.06, 0.05), iron, Basis(Vector3.BACK, atan2(b.storey, 2.0) * way))
			for q in 8:
				var f := (q + 0.5) / 8.0
				_box(st, x, Vector3(u + (f - 0.5) * 2.0 * way, y + f * b.storey, 0.70), Vector3(0.24, 0.04, 0.42), iron)
	for z: float in [-0.18, 0.18]:      # the last ladder hangs over the pavement
		_box(st, x, Vector3(u + 1.1 + z, b.storey - 0.35, 0.96), Vector3(0.05, 1.6, 0.05), iron)
	for q in 5:
		_box(st, x, Vector3(u + 1.1, b.storey - 1.0 + q * 0.32, 0.96), Vector3(0.36, 0.04, 0.04), iron)
	escapes += 1
	return true

func _coolers(st: SurfaceTool, b: City.Building) -> bool:
	var any := false
	for out: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var x := _wall(b, out)
		var n := b.bays.x if absf(out.z) > 0.5 else b.bays.y
		for k in range(1, b.floors):
			for i in n:
				if hash(Vector4i(b.seed, k, i, int(out.x * 2.0 + out.z))) % 9 != 0:
					continue
				var at := Vector3((i + 0.5 - n * 0.5) * b.bay, k * b.storey + b.storey * 0.29, 0.20)
				_box(st, x, at, Vector3(0.72, 0.42, 0.42), Color(0.86, 0.87, 0.86))
				for q in 3:
					_box(st, x, at + Vector3(0, -0.12 + q * 0.12, 0.215), Vector3(0.60, 0.05, 0.02), Color(0.50, 0.53, 0.56))
				any = true
	return any

## A bay of the roof where nothing stands yet.
static func _roof(b: City.Building) -> Vector3:
	for i in b.bays.x:
		for j in b.bays.y:
			var at := Vector3((i + 0.5 - b.bays.x * 0.5) * b.bay, b.size().y, (j + 0.5 - b.bays.y * 0.5) * b.bay)
			if b.roof.all(func(r): return maxf(absf(r[0].x - at.x) - r[1].x * 0.5, absf(r[0].z - at.z) - r[1].z * 0.5) > 1.3):
				return at
	return Vector3.INF

static func tank_into(st: SurfaceTool, at: Vector3) -> void:
	var wood := Color(0.56, 0.38, 0.24)
	var iron := Color(0.24, 0.25, 0.27)
	for x: float in [-0.75, 0.75]:
		for z: float in [-0.75, 0.75]:
			MeshUtil.add_box(st, at + Vector3(x, 0.9, z), Vector3(0.12, 1.8, 0.12), iron)
	for s: float in [-0.75, 0.75]:
		MeshUtil.add_box(st, at + Vector3(0, 0.95, s), Vector3(0.06, 2.1, 0.06), iron, Basis(Vector3.BACK, 0.75))
		MeshUtil.add_box(st, at + Vector3(s, 0.95, 0), Vector3(0.06, 2.1, 0.06), iron, Basis(Vector3.RIGHT, 0.75))
	MeshUtil.add_box(st, at + Vector3(0, 1.84, 0), Vector3(2.0, 0.12, 2.0), iron)
	for k in 4:
		var c := wood if k % 2 == 0 else wood.darkened(0.10)
		MeshUtil.add_box(st, at + Vector3(0, 2.95, 0), Vector3(2.05, 2.1, 0.85), c, Basis(Vector3.UP, k * PI * 0.25))
		for y: float in [2.25, 2.95, 3.65]:
			MeshUtil.add_box(st, at + Vector3(0, y, 0), Vector3(2.09, 0.07, 0.88), iron, Basis(Vector3.UP, k * PI * 0.25))
		for r in 3:
			MeshUtil.add_box(st, at + Vector3(0, 4.12 + r * 0.26, 0), Vector3(2.1 - r * 0.62, 0.27, 0.87 - r * 0.26), Color(0.36, 0.28, 0.22), Basis(Vector3.UP, k * PI * 0.25))

const ADS := ["Moo Moo Milk", "Skylark: skip the jam", "Banana Air: peel and go", "Sleepy Sloth Pillows", "Dino Donuts: roar for more", "Tonight: the big water fight", "Volcano Curry", "Socks for octopuses"]
var boards := 0

## Like the great square in New York: one screen over the other, right up the house, and round the corner as well.
func _tower_of_screens(b: City.Building, node: Node3D) -> void:
	for out: Vector3 in [b.out, b.out.rotated(Vector3.UP, PI * 0.5).round(), b.out.rotated(Vector3.UP, -PI * 0.5).round()]:
		var wall := absf(out.dot(b.size())) * 0.5
		var free := true         # only where one can see it from the street
		for k in 3:
			var q: Vector3 = b.pos + out * (wall + 1.5 + k * 4.5)
			if City.building_at(q.x, q.z, 0.4) or Railway.blocked(q.x, q.z, 1.0) and k == 0: free = false
		if out != b.out and not free:
			continue
		var x := _wall(b, out)
		var side := Vector3(absf(out.z), 0, absf(out.x)).dot(b.size())
		var w := side - 0.7
		var y := b.storey * (3.0 if out == b.out else 4.0)
		var top := b.size().y - 1.2
		var first := true
		while y < top - 3.0:
			var h := minf(w * ([0.62, 1.15, 0.45][boards % 3] as float), top - y)
			if top - y - h < 3.0: h = top - y
			_board(node, x, Vector3(0, y + h * 0.5, 0.30), Vector2(w, h - 0.5), first and h > 5.0)
			first = false
			y += h
	node.visibility_range_end = 0.0
	screens += 1

func _board(node: Node3D, x: Transform3D, at: Vector3, size: Vector2, says: bool) -> void:
	var back := MeshInstance3D.new()
	back.transform = x * Transform3D(Basis(), at)
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x + 0.4, size.y + 0.4, 0.55)
	back.mesh = bm
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.10, 0.11, 0.13)
	back.material_override = dark
	back.visibility_range_end = 900.0
	node.add_child(back)
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/billboard.gdshader")
	m.set_shader_parameter("kind", float(boards))
	m.set_shader_parameter("size", size)
	mi.material_override = m
	mi.position.z = 0.29
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 900.0
	back.add_child(mi)
	if says:
		var l := Label3D.new()
		l.text = Lang.t(ADS[boards % ADS.size()])
		l.font_size = 96
		l.outline_size = 26
		l.pixel_size = minf(size.x * 0.88 / (l.text.length() * (100.0 if Lang.zh else 52.0)), size.y * 0.30 / 96.0)      # as large as the board allows
		l.modulate = Color(1.0, 0.98, 0.90)
		l.outline_modulate = Color(0.10, 0.08, 0.20)
		l.double_sided = false
		l.position = Vector3(0, -size.y * 0.5 + 0.35 + l.pixel_size * 60.0, 0.36)
		l.visibility_range_end = 420.0
		back.add_child(l)
	boards += 1

func _screen(b: City.Building, node: Node3D) -> void:
	var x := _wall(b, b.out)
	var w := minf(_face(b) - 1.2, 11.0)
	var h := w * 0.6
	var y := b.storey * 3.0 + h * 0.5
	var back := MeshInstance3D.new()
	back.transform = x * Transform3D(Basis(), Vector3(0, y, 0.24))
	back.mesh = MeshUtil.cached("screen_%.1f" % w, func(st: SurfaceTool): MeshUtil.add_box(st, Vector3.ZERO, Vector3(w + 0.5, h + 0.5, 0.42), Color(0.10, 0.11, 0.13)))
	back.visibility_range_end = 700.0
	node.add_child(back)
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/billboard.gdshader")
	m.set_shader_parameter("kind", float(screens))
	mi.material_override = m
	mi.position = Vector3(0, 0, 0.23)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 700.0
	back.add_child(mi)
	node.visibility_range_end = 0.0
	screens += 1

func _physics_process(_dt: float) -> void:
	_tick += 1
	if _tick % 10 != 0:
		return
	var h: Buildings = scene.buildings
	for e in extras:
		var on: bool = not h.site.has(e.b) and (not h.real.has(e.b) or is_instance_valid(h.real[e.b]) and Buildings.unhurt(h.real[e.b]))
		if on == e.on:
			continue
		e.on = on
		e.node.visible = on
		if not on and e.tank != Vector3.INF and h.real.has(e.b):
			_topple(e)

## The water tower comes down with the house.
func _topple(e: Extra) -> void:
	var b: RigidBody3D = scene._body(5.0, false)
	scene._solid(b, Vector3(1.9, 2.6, 1.9), Vector3(0, 3.1, 0))
	scene._solid(b, Vector3(1.6, 1.8, 1.6), Vector3(0, 0.95, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("water_tower", func(st: SurfaceTool): tank_into(st, Vector3.ZERO))
	b.add_child(mi)
	b.position = e.b.pos + e.tank + Vector3(0, 0.06, 0)
	toppled += 1
