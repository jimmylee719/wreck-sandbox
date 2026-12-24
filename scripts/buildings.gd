class_name Buildings
extends Node3D
## All the buildings of the district (C13). An untouched one is a single painted box with a plain collider:
## hundreds of them are drawn in one go and cost no physics. Just before a disaster reaches it, it is swapped
## for a real Structure of hundreds of breakable blocks that looks the same. One that got away unhurt is
## turned back into a box after a while.

signal built(s: Structure)       # a breakable building has just taken the place of a box
signal relit(s: Structure, share: float)      # other windows of a breakable building are lit now

const KEEP := 6                  # the ones round the middle crossing are always real
const REACH := 2.4               # radii of a blast within which buildings are hurt (further out not even a window breaks)
const SPARE := 8                 # unhurt real buildings that may stand around

var real := {}                   # City.Building -> Structure
var lit := {}                    # City.Building -> has electricity
var glow := {}                   # City.Building -> share of its windows with a light on
var life: CityLife
var _doors: MultiMesh
var _turn := 0
var towers: Array[Structure]     # everybody's list of real buildings (shared with the scene)
var _mm: MultiMesh
var _roof: MultiMesh
var _roof_at := {}               # City.Building -> index of its first roof box
var _bodies := {}
var _queue: Array[City.Building] = []
var _since := {}                 # Structure -> when it was built
var _tick := 0

func setup(list: Array[Structure]) -> void:
	towers = list
	var all := City.buildings
	_mm = _multimesh(BoxMesh.new(), all.size(), true)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/building.gdshader")
	get_child(-1).material_override = m
	var n := 0
	for b in all:
		_roof_at[b] = n
		n += b.roof.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshUtil.add_box(st, Vector3.ZERO, Vector3.ONE, Color.WHITE)
	_roof = _multimesh(st.commit(), n, false)
	get_child(-1).material_override = MeshUtil.material()
	_doors = _multimesh(Structure.door_mesh(), all.size(), false)
	get_child(-1).material_override = MeshUtil.material()
	for i in all.size():
		var b := all[i]
		_doors.set_instance_color(i, Color.WHITE)
		lit[b] = true
		glow[b] = life.lights(i)
		_paint(b)
		for k in b.roof.size():
			_roof.set_instance_color(_roof_at[b] + k, b.roof[k][2])
		if i < KEEP:
			promote(b)
		else:
			_show(b, true)

func _multimesh(mesh: Mesh, n: int, custom: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.multimesh = mm
	add_child(mi)
	return mm

func _paint(b: City.Building) -> void:
	var i := b.seed - 1
	_mm.set_instance_color(i, Color(b.wall, share(b)))
	_mm.set_instance_custom_data(i, Color(b.stripe.r, b.stripe.g, b.stripe.b, b.seed * 2 + (1 if b.bay > 3.5 else 0)))

func share(b: City.Building) -> float:
	return glow[b] if lit[b] else 0.0

func _show(b: City.Building, on: bool) -> void:
	var s := b.size()
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -90, 0))
	_mm.set_instance_transform(b.seed - 1, Transform3D(Basis.from_scale(s), b.pos + Vector3(0, s.y * 0.5, 0)) if on else gone)
	_doors.set_instance_transform(b.seed - 1, Transform3D(Basis.looking_at(b.out), b.door) if on and b.out != Vector3.ZERO else gone)
	for k in b.roof.size():
		var r: Array = b.roof[k]
		_roof.set_instance_transform(_roof_at[b] + k, Transform3D(Basis.from_scale(r[1]), b.pos + Vector3(0, s.y, 0) + r[0]) if on else gone)
	if on:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = s
		cs.shape = bs
		cs.position.y = s.y * 0.5
		body.add_child(cs)
		body.position = b.pos
		body.set_meta("building", b)
		add_child(body)
		_bodies[b] = body
	elif _bodies.has(b):
		_bodies[b].queue_free()
		_bodies[b].process_mode = Node.PROCESS_MODE_DISABLED      # out of the way at once, not at the end of the frame
		_bodies.erase(b)

# ---------------------------------------------------------------- swapping

func promote(b: City.Building) -> Structure:
	if real.has(b):
		return real[b]
	_show(b, false)
	var s := Structure.new()
	s.bays_x = b.bays.x
	s.bays_z = b.bays.y
	s.floors = b.floors
	s.bay = b.bay
	s.storey = b.storey
	s.wall_col = b.wall
	s.stripe_col = b.stripe
	s.home_seed = b.seed
	s.door_at = b.door_at
	s.roof = b.roof
	s.position = b.pos
	add_child(s)
	real[b] = s
	_since[s] = Time.get_ticks_msec()
	towers.append(s)
	s.touched.connect(_struck)
	built.emit(s)
	return s

## Debris has hit a building that is only a box so far.
func _struck(body: Node, _force := 0.0) -> void:
	if not body.has_meta("building"):
		return
	var b: City.Building = body.get_meta("building")
	if not real.has(b) and not b in _queue:
		_queue.append(b)

func _demote(b: City.Building) -> void:
	var s: Structure = real[b]
	real.erase(b)
	_since.erase(s)
	towers.erase(s)
	s.queue_free()
	_paint(b)
	_show(b, true)

static func unhurt(s: Structure) -> bool:
	return s.broken_count == 0 and s.windows_broken == 0

## A bomb of size `r` is on its way to `c`: get everything it can hurt ready, a building per frame.
func prepare(c: Vector3, r: float) -> void:
	var near := City.buildings_near(c, r * REACH)
	near.sort_custom(func(a, b): return City.gap(a, c) < City.gap(b, c))
	for b in near:
		if not real.has(b) and not b in _queue:
			_queue.append(b)

## It went off: whatever is still missing now.
func ensure(c: Vector3, r: float) -> void:
	for b in City.buildings_near(c, r * REACH):
		promote(b)
	_queue.clear()

func set_lit(b: City.Building, on: bool) -> void:
	lit[b] = on
	_paint(b)
	if real.has(b):
		relit.emit(real[b], share(b))

## People come home, go to bed, go to work: a few buildings per tick.
func _evening(n: int) -> void:
	for i in n:
		_turn = (_turn + 1) % City.buildings.size()
		var b := City.buildings[_turn]
		var now := life.lights(_turn)
		if absf(now - glow[b]) > 0.004:
			glow[b] = now
			if lit[b]:
				set_lit(b, true)

func _physics_process(_dt: float) -> void:
	_tick += 1
	_evening(5)
	if not _queue.is_empty():
		promote(_queue.pop_front())
		return
	if _tick % 8 != 0:
		return
	# something is coming down: the next-door buildings must be able to break as well (_struck finds the others)
	for b: City.Building in real:
		var s: Structure = real[b]
		if s.groups.is_empty():
			continue
		for o in City.buildings_near(b.pos, b.size().y * 0.22 + 3.0):
			if not real.has(o) and not o in _queue:
				_queue.append(o)
	if _tick % 64 == 0:
		var idle: Array[City.Building] = []
		for b: City.Building in real:
			if b.seed > KEEP and unhurt(real[b]) and Time.get_ticks_msec() - _since[real[b]] > 12000:
				idle.append(b)
		for i in clampi(idle.size() - SPARE, 0, 2):
			_demote(idle[i])
