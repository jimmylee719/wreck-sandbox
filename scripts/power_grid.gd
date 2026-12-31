class_name PowerGrid
extends Node3D
## Power cables under the pavements of the whole district (C08, C13). Electricity comes in from the west and
## branches out like a tree: along the middle street, from there north and south, and from that trunk
## east and west under every cross street. A cut darkens everything behind it: street lamps, traffic
## lights and windows. Every block has a transformer box; a flattened one darkens only that block.

signal cut(pos: Vector3)                 # a live cable was torn
signal went_dark(pos: Vector3, what: String)

const Y := -1.35
const SEG := 2.0
const L := 7.1                   # the cables lie under the middle of the pavements
const END := City.EDGE - L
const C_CABLE := Color(0.93, 0.45, 0.10)

## name: [starts at the end of, from, to]. The four runs round the middle crossing, then the rest.
static func plan_runs() -> Dictionary:
	var d := {
		"feed": ["", Vector2(-END, -L), Vector2(-L, -L)],
		"north": ["feed", Vector2(-L, -L), Vector2(-L, -40)],
		"cross": ["feed", Vector2(-L, -L), Vector2(L, -L)],
		"west": ["feed", Vector2(-L, -L), Vector2(-L, L)],
		"east": ["cross", Vector2(L, -L), Vector2(END, -L)],
		"down": ["cross", Vector2(L, -L), Vector2(L, L)],
		"south": ["west", Vector2(-L, L), Vector2(-L, 40)],
		"corner": ["down", Vector2(L, L), Vector2(L, 23.0)]}
	for side in [-1, 1]:
		var from := "north" if side < 0 else "south"
		var at := Vector2(-L, 40.0 * side)
		for k in range(1, City.R + (0 if side < 0 else 1)):
			var row: int = k * side
			var to := Vector2(-L, row * City.BLOCK - L)
			d["trunk%d" % row] = [from, at, to]
			from = "trunk%d" % row
			at = to
			d["w%d" % row] = [from, to, Vector2(-END, to.y)]
			d["e%d" % row] = [from, to, Vector2(END, to.y)]
	return d

## block: [run, place, yaw]. A block gets its power from the cable under its south pavement.
static func plan_boxes() -> Dictionary:
	var d := {
		"nw": ["north", Vector2(-8.9, -22.5), 0.0],
		"ne": ["east", Vector2(22.5, -8.9), PI * 0.5],
		"sw": ["south", Vector2(-8.9, 22.5), 0.0],
		"se": ["corner", Vector2(8.9, 22.5), 0.0]}
	for bx in range(-City.R, City.R):
		for bz in range(-City.R, City.R):
			var id := box_name(Vector2i(bx, bz))
			if not d.has(id):
				var row := bz + 1
				var run := ("w%d" if bx < 0 else "e%d") % row if row != 0 else ("feed" if bx < 0 else "east")
				d[id] = [run, Vector2(bx * City.BLOCK + (45.5 if bx < 0 else 22.5), row * City.BLOCK - 8.9), PI * 0.5]
	return d

static func box_name(b: Vector2i) -> String:
	if b.x >= -1 and b.x <= 0 and b.y >= -1 and b.y <= 0:
		return ("n" if b.y < 0 else "s") + ("w" if b.x < 0 else "e")
	return "b%d,%d" % [b.x, b.y]

class Seg:
	var node: MeshInstance3D     # only near a blast: nobody sees a buried cable
	var yaw := 0.0
	var long := 1.0
	var parent := -1             # the piece of cable that feeds this one
	var pos := Vector3.ZERO
	var whole := true
	var live := true

class Load:
	var name := ""
	var seg := 0
	var box: RigidBody3D         # its transformer, if it has one
	var pos := Vector3.ZERO
	var apply: Callable          # (on: bool)
	var on := true
	var flicker := 0.0           # seconds of flicker left before it goes out

var runs := {}
var places := {}                 # plan_boxes()
var _first := {}                 # run -> its first piece
var segs: Array[Seg] = []
var loads: Array[Load] = []
var boxes := {}
var sparks: Array = []           # [particles, light, seconds left, next burst]
var _spark_mat: ParticleProcessMaterial      # kept for the whole game, like BlastFx._mats
var _spark_mesh: BoxMesh

func setup(make_body: Callable) -> void:
	runs = plan_runs()
	places = plan_boxes()
	var last := {}
	for run in runs:
		var d: Array = runs[run]
		_first[run] = segs.size()
		var a: Vector2 = d[1]
		var b: Vector2 = d[2]
		var n := roundi(a.distance_to(b) / SEG)
		var parent: int = last.get(d[0], -1)
		for i in n:
			var s := Seg.new()
			var at := a.lerp(b, (i + 0.5) / n)
			s.pos = Vector3(at.x, Y, at.y)
			s.parent = parent
			s.yaw = atan2(b.x - a.x, b.y - a.y)
			s.long = a.distance_to(b) / n / SEG
			parent = segs.size()
			segs.append(s)
		last[run] = parent
	for k in places:
		var d: Array = places[k]
		var b: RigidBody3D = make_body.call()
		b.position = Vector3(d[1].x, 0, d[1].y)
		b.rotation.y = d[2]
		var mi := MeshInstance3D.new()
		mi.mesh = _box_mesh()
		b.add_child(mi)
		boxes[k] = b
	_spark_mat = ParticleProcessMaterial.new()
	_spark_mat.direction = Vector3.UP
	_spark_mat.spread = 65.0
	_spark_mat.initial_velocity_min = 2.0
	_spark_mat.initial_velocity_max = 7.5
	_spark_mat.gravity = Vector3(0, -Matter.G, 0)
	_spark_mat.scale_min = 0.4
	_spark_mat.scale_max = 1.0
	_spark_mat.particle_flag_align_y = true
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.035, 0.28, 0.035)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.86, 0.45)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.75, 0.3)
	m.emission_energy_multiplier = 3.0
	_spark_mesh.material = m

func _draw(s: Seg) -> void:
	if s.node == null and s.whole:
		s.node = MeshInstance3D.new()
		s.node.mesh = _cable_mesh()
		s.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s.node)
		s.node.position = s.pos
		s.node.rotation.y = s.yaw
		s.node.scale.z = s.long

## Draws the cables in a part of town, for somebody who looks under the street.
func reveal(c: Vector3, r: float, half: float) -> void:
	for s in segs:
		if absf(s.pos.x) < half and absf(s.pos.z - c.z) < r:
			_draw(s)

static func _cable_mesh() -> ArrayMesh:
	return MeshUtil.cached("cable", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.17, 0), Vector3(0.74, 0.08, SEG), Color(0.72, 0.70, 0.66))      # cover slab
		for x: float in [-0.22, 0.0, 0.22]:
			for a: float in [0.0, PI * 0.25]:
				MeshUtil.add_box(st, Vector3(x, 0, 0), Vector3(0.15, 0.15, SEG + 0.06), C_CABLE, Basis(Vector3.BACK, a))
			MeshUtil.add_box(st, Vector3(x, 0, 0), Vector3(0.07, 0.07, SEG + 0.22), Color(0.80, 0.42, 0.22)))      # copper core

static func _box_mesh() -> ArrayMesh:
	return MeshUtil.cached("transformer", func(st: SurfaceTool):
		var g := Color(0.30, 0.47, 0.38)
		MeshUtil.add_box(st, Vector3(0, 0.06, 0), Vector3(1.1, 0.12, 1.9), Color(0.62, 0.61, 0.59))
		MeshUtil.add_box(st, Vector3(0, 0.80, 0), Vector3(0.85, 1.36, 1.6), g)
		MeshUtil.add_box(st, Vector3(0, 1.52, 0), Vector3(0.98, 0.10, 1.74), g.darkened(0.25))
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 0.43, 0.80, 0), Vector3(0.03, 1.2, 0.03), g.darkened(0.4))
			for k in 4:
				MeshUtil.add_box(st, Vector3(s * 0.43, 0.42 + k * 0.10, 0.4), Vector3(0.03, 0.04, 0.5), g.darkened(0.4))
			MeshUtil.add_box(st, Vector3(s * 0.43, 1.05, -0.4), Vector3(0.03, 0.34, 0.34), Color(0.96, 0.80, 0.15), Basis(Vector3.RIGHT, PI * 0.25)))

## Something that needs electricity. It hangs on the box of a block, or on the end of a run.
func connect_load(name: String, pos: Vector3, from: String, apply: Callable) -> void:
	var l := Load.new()
	l.name = name
	l.pos = pos
	l.apply = apply
	if boxes.has(from):
		l.box = boxes[from]
		l.seg = _nearest(l.box.position, places[from][0])
	else:
		l.seg = _end_of(from)
	loads.append(l)

func _end_of(run: String) -> int:
	var to: Vector2 = runs[run][2]
	return _nearest(Vector3(to.x, Y, to.y), run)

func _nearest(p: Vector3, run: String) -> int:
	var first: int = _first[run]
	var best := first
	for i in range(first, first + roundi(runs[run][1].distance_to(runs[run][2]) / SEG)):
		if Vector2(segs[i].pos.x - p.x, segs[i].pos.z - p.z).length() < Vector2(segs[best].pos.x - p.x, segs[best].pos.z - p.z).length():
			best = i
	return best

func is_on(name: String) -> bool:
	for l in loads:
		if l.name == name:
			return l.on and l.flicker <= 0.0
	return false

## A new hole at `c`: cable inside it is torn out. Returns the loose bits.
func blast(c: Vector3, r: float, solid: Callable) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	var gone: Array[int] = []
	for i in segs.size():
		var s := segs[i]
		if not s.whole:
			continue
		var off := s.pos - c
		if absf(off.x) > r * 2.4 or absf(off.z) > r * 2.4:
			continue
		_draw(s)
		off.y /= DigTerrain.DEPTH
		var bare: bool = off.length() < r * 1.5 and not solid.call(s.pos + Vector3(0, -0.8, 0)) and not solid.call(s.pos + Vector3(0, 0.4, 0))
		if off.length() < r * 0.85 or bare:
			s.whole = false
			gone.append(i)
	for i in gone:
		var s := segs[i]
		if s.live and s.parent >= 0 and segs[s.parent].whole:      # the end that is still under power
			_draw(segs[s.parent])
			_arc(segs[s.parent].node.to_global(Vector3(0, 0, SEG * 0.55)))
			cut.emit(s.pos)
		if out.size() < 6:
			var p := RigidBody3D.new()
			p.mass = 0.8
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(0.7, 0.24, SEG)
			cs.shape = bs
			p.add_child(cs)
			var mi := MeshInstance3D.new()
			mi.mesh = _cable_mesh()
			p.add_child(mi)
			add_child(p)
			p.global_transform = s.node.global_transform.orthonormalized()
			p.linear_velocity = (s.pos - c + Vector3(0, r * 0.7, 0)).normalized() * (4.0 + r * 0.8)
			p.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
			out.append(p)
		s.node.queue_free()
	refresh()
	return out

## Follows the power from the west through every whole piece of cable.
func refresh() -> void:
	for s in segs:           # a piece always comes after the one that feeds it
		s.live = s.whole and (s.parent < 0 or segs[s.parent].live)
	for l in loads:
		var on := segs[l.seg].live and (l.box == null or (is_instance_valid(l.box) and l.box.freeze))
		if l.on and not on:
			l.on = false
			l.flicker = randf_range(0.35, 0.9)
			went_dark.emit(l.pos, l.name)

func lose(i: int) -> void:
	segs[i].whole = false
	if segs[i].node:
		segs[i].node.queue_free()

## New cable is laid within `r` of `c`, and a new transformer set where one was flattened.
func mend(c: Vector3, r: float) -> void:
	for s in segs:
		if not s.whole and Vector2(s.pos.x - c.x, s.pos.z - c.z).length() < r:
			s.whole = true
			s.node = null
	for k in boxes:
		var at := Vector3(places[k][1].x, 0, places[k][1].y)
		if not is_instance_valid(boxes[k]):      # cleared away with the rubble
			continue
		var b: RigidBody3D = boxes[k]
		if at.distance_to(c) < r and not b.freeze:
			b.freeze = true
			b.global_transform = Transform3D(Basis(Vector3.UP, places[k][2]), at)
			b.reset_physics_interpolation()
	refresh()
	for l in loads:
		if not l.on and segs[l.seg].live and (l.box == null or (is_instance_valid(l.box) and l.box.freeze)):
			l.on = true
			l.flicker = 0.0
			l.apply.call(true)

func _arc(at: Vector3) -> void:
	if sparks.size() >= 5:
		return
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 46
	p.lifetime = 0.8
	p.explosiveness = 0.95
	p.draw_pass_1 = _spark_mesh
	p.process_material = _spark_mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
	add_child(p)
	p.global_position = at
	var l := OmniLight3D.new()
	l.light_color = Color(0.62, 0.80, 1.0)
	l.light_energy = 0.0
	l.omni_range = 13.0
	add_child(l)
	l.global_position = at + Vector3(0, 0.4, 0)
	sparks.append([p, l, 7.0, 0.3])

func _process(dt: float) -> void:
	for l in loads:
		if l.flicker > 0.0:
			l.flicker -= dt
			l.apply.call(l.flicker > 0.0 and randf() < 0.5)
	for i in range(sparks.size() - 1, -1, -1):
		var s: Array = sparks[i]
		s[2] -= dt
		s[3] -= dt
		s[1].light_energy = maxf(s[1].light_energy - dt * 40.0, 0.0)
		if s[2] <= -1.0:
			s[0].queue_free()
			s[1].queue_free()
			sparks.remove_at(i)
		elif s[3] <= 0.0 and s[2] > 0.0:
			s[3] = randf_range(0.25, 1.3)
			s[0].restart()
			s[1].light_energy = 9.0
			spark.emit(s[0].global_position)

signal spark(pos: Vector3)
