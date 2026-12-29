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
var plans := {}                  # City.Building.key() -> Works.Plan, shared by all buildings of that shape
var _drawn := {}                 # City.Building -> [close by, far away, its shadow]
const DETAIL := 110.0            # metres: beyond this no window frames and railings are drawn
var hold: City.Building          # the player is looking into this one: it stays real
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
	_draw_plans()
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

## One picture per shape of building, however many there are of it. Worked out side by side on all cores.
func _draw_plans() -> void:
	var by_key := {}
	for b in City.buildings:
		if b.works != Works.RC:
			if not by_key.has(b.key()):
				by_key[b.key()] = []
			by_key[b.key()].append(b)
	var keys := by_key.keys()
	var done := []
	done.resize(keys.size())
	var drawn := []
	drawn.resize(keys.size())
	var plain := []
	plain.resize(keys.size())
	for i in keys.size():        # one after the other: several cores reading the same tables crashed now and then, and it takes less than a second
		var b: City.Building = by_key[keys[i]][0]
		done[i] = Works.plan(b.works, b.local_bays(), b.floors, b.bay, b.storey)
		drawn[i] = Works.bake(done[i])
		plain[i] = Works.bake(done[i], 0.0 if b.works == Works.SITE else 0.1 if b.works in [Works.COASTER, Works.GATE] else 0.35)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/plan.gdshader")
	for i in keys.size():
		plans[keys[i]] = done[i]
		var full := Works.baked_mesh(drawn[i])
		var bare := Works.baked_mesh(plain[i])
		for b: City.Building in by_key[keys[i]]:
			var three: Array[MeshInstance3D] = []
			for q in 3:
				var mi := MeshInstance3D.new()
				mi.mesh = full if q == 0 else bare
				mi.material_override = m
				mi.transform = Transform3D(b.basis(), b.pos)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if q == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				three.append(mi)
				add_child(mi)
			three[0].visibility_range_end = DETAIL
			three[1].visibility_range_begin = DETAIL
			_drawn[b] = three

func _paint(b: City.Building) -> void:
	if b.works != Works.RC:
		for q in 2:
			_drawn[b][q].set_instance_shader_parameter("wall", Vector4(b.wall.r, b.wall.g, b.wall.b, share(b)))
			_drawn[b][q].set_instance_shader_parameter("trim", Vector4(b.stripe.r, b.stripe.g, b.stripe.b, 1.0))
		return
	var i := b.seed - 1
	_mm.set_instance_color(i, Color(b.wall, share(b)))
	_mm.set_instance_custom_data(i, Color(b.stripe.r, b.stripe.g, b.stripe.b, b.seed * 2 + (1 if b.bay > 3.5 else 0)))

func share(b: City.Building) -> float:
	return glow[b] if lit[b] and not site.has(b) else 0.0

func _show(b: City.Building, on: bool) -> void:
	var s := b.size()
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -90, 0))
	if b.works != Works.RC:
		for mi: MeshInstance3D in _drawn[b]:
			mi.visible = on
	_mm.set_instance_transform(b.seed - 1, Transform3D(Basis.from_scale(s), b.pos + Vector3(0, s.y * 0.5, 0)) if on and b.works == Works.RC else gone)
	_doors.set_instance_transform(b.seed - 1, Transform3D(Basis.looking_at(b.out), b.door) if on and b.out != Vector3.ZERO else gone)
	for k in b.roof.size():
		var r: Array = b.roof[k]
		_roof.set_instance_transform(_roof_at[b] + k, Transform3D(Basis.from_scale(r[1]), b.pos + Vector3(0, s.y, 0) + r[0]) if on else gone)
	if on:
		var body := StaticBody3D.new()
		if b.works > Works.PIER or (b.works == Works.PIER and b.local_bays().x == 3):      # one can get in between its parts
			for q: Works.Part in plans[b.key()].parts:
				_shape(body, q.size, Transform3D(b.basis()) * Transform3D(q.turn, q.pos))
		else:
			_shape(body, s, Transform3D(Basis.IDENTITY, Vector3(0, s.y * 0.5, 0)))
		body.position = b.pos
		body.set_meta("building", b)
		add_child(body)
		_bodies[b] = body
	elif _bodies.has(b):
		_bodies[b].queue_free()
		_bodies[b].process_mode = Node.PROCESS_MODE_DISABLED      # out of the way at once, not at the end of the frame
		_bodies.erase(b)

static func _shape(body: Node3D, size: Vector3, at: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = at
	body.add_child(cs)

# ---------------------------------------------------------------- building sites

var site := {}                   # City.Building -> storeys built so far: gone, and being put up again

## The ruin is cleared away: from now on it is a building site.
func clear_away(b: City.Building) -> void:
	if real.has(b):
		var s: Structure = real[b]
		real.erase(b)
		_since.erase(s)
		towers.erase(s)
		s.queue_free()
	_show(b, false)
	site[b] = 0.0
	raise(b, 0.0)

## It is `f` storeys high now.
func raise(b: City.Building, f: float) -> void:
	site[b] = f
	var s := b.size()
	var h := maxf(f * b.storey, 0.02)
	if b.works == Works.RC:
		_mm.set_instance_transform(b.seed - 1, Transform3D(Basis.from_scale(Vector3(s.x, h, s.z)), b.pos + Vector3(0, h * 0.5, 0)))
	else:
		for mi: MeshInstance3D in _drawn[b]:
			mi.visible = f > 0.0
			mi.set_instance_shader_parameter("upto", h)

## Finished, or as good as new behind its scaffolding.
func complete(b: City.Building) -> void:
	site.erase(b)
	if b.works != Works.RC:
		for mi: MeshInstance3D in _drawn[b]:
			mi.set_instance_shader_parameter("upto", 9999.0)
	if real.has(b):
		_demote(b)
	else:
		_paint(b)
		_show(b, true)

# ---------------------------------------------------------------- swapping

var struck := Callable()         # (City.Building): something hits a building that is just being built

func promote(b: City.Building) -> Structure:
	if real.has(b):
		return real[b]
	_show(b, false)
	var s := _structure(b)
	if b.works != Works.RC:
		for mi: MeshInstance3D in _drawn[b]:
			mi.visible = true
		s.cover(_drawn[b])
	_enter(b, s)
	return s

## Its structure without a single piece in it: a building site.
func bare(b: City.Building) -> Structure:
	var s := _structure(b)
	s.bare()
	return s

## And that is what became of it.
func adopt(b: City.Building, s: Structure) -> void:
	site.erase(b)
	if b.works != Works.RC:
		for mi: MeshInstance3D in _drawn[b]:
			mi.set_instance_shader_parameter("upto", 9999.0)
	_enter(b, s)

func _enter(b: City.Building, s: Structure) -> void:
	real[b] = s
	_since[s] = Time.get_ticks_msec()
	towers.append(s)
	s.touched.connect(_struck)
	built.emit(s)

func _structure(b: City.Building) -> Structure:
	var s := Structure.new()
	s.works = b.works
	if b.works != Works.RC:
		s.plan = plans[b.key()]
		s.basis = b.basis()
	s.bays_x = b.local_bays().x
	s.bays_z = b.local_bays().y
	s.floors = b.floors
	s.bay = b.bay
	s.storey = b.storey
	s.wall_col = b.wall
	s.stripe_col = b.stripe
	s.home_seed = b.seed
	s.use = life.use[b.seed - 1]
	s.door_at = b.door_at if b.works == Works.RC else Vector2i(-1, 0)
	s.roof = b.roof
	s.position = b.pos
	add_child(s)
	if b.works != Works.RC and b.out != Vector3.ZERO:
		s.hang_door(Transform3D(Basis.looking_at(b.out), b.door))
	return s

## Debris has hit a building that is only a box so far.
func _struck(body: Node, force := 100.0) -> void:
	if not body.has_meta("building") or force < (12.0 if Structure.crowd < 900 else 40.0):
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
	return s.broken_count == 0 and s.windows_broken == 0 and not s.has_meta("burnt") and not s.has_meta("half")

## A bomb of size `r` is on its way to `c`: get everything it can hurt ready, a building per frame.
func prepare(c: Vector3, r: float) -> void:
	var near := City.buildings_near(c, r * REACH)
	near.sort_custom(func(a, b): return City.gap(a, c) < City.gap(b, c))
	for b in near:
		if not real.has(b) and not b in _queue and not site.has(b):
			_queue.append(b)

## It went off: the houses it reaches that are still only a picture, the nearest first. Whoever asks promotes them one by one,
## as the pressure wave gets there: all at once would stop the picture.
func missing(c: Vector3, r: float) -> Array[City.Building]:
	var got: Array[City.Building] = []
	for b in City.buildings_near(c, r * REACH):
		if not site.has(b):
			if not real.has(b): got.append(b)
		elif struck.is_valid() and City.gap(b, c) < r * 1.6:
			struck.call(b)
		_queue.erase(b)
	got.sort_custom(func(a, b): return City.gap(a, c) < City.gap(b, c))
	return got

## It went off: whatever is still missing now.
func ensure(c: Vector3, r: float) -> void:
	for b in City.buildings_near(c, r * REACH):
		if not site.has(b):
			promote(b)
		elif struck.is_valid() and City.gap(b, c) < r * 1.6:
			struck.call(b)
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
	if not _queue.is_empty() and (Structure.crowd < 1200 or _tick % 6 == 0):
		var q: City.Building = _queue.pop_front()
		if not site.has(q):
			promote(q)
		return
	if _tick % 8 != 0:
		return
	Structure.crowd = 0
	for s in towers:
		Structure.crowd += s.awake
	if Structure.crowd > 900:      # enough is coming down as it is
		return
	# something is coming down: the next-door buildings must be able to break as well (_struck finds the others)
	for b: City.Building in real:
		var s: Structure = real[b]
		if s.groups.is_empty():
			continue
		for o in City.buildings_near(b.pos, b.size().y * 0.22 + 3.0):
			if not real.has(o) and not o in _queue and not site.has(o):
				_queue.append(o)
	if _tick % 64 == 0:
		var idle: Array[City.Building] = []
		for b: City.Building in real:
			if b.seed > KEEP and b != hold and unhurt(real[b]) and Time.get_ticks_msec() - _since[real[b]] > 12000:
				idle.append(b)
		for i in clampi(idle.size() - SPARE, 0, 2):
			_demote(idle[i])
