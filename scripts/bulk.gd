class_name Bulk
extends RefCounted
## The whole body of a giant is hard (C11): every limb, the head, the tail, a wing. Whatever wall, column or floor one of
## them runs into comes off the house and flies the way the limb was going; the house itself finds out whether it can still
## stand (structure.gd). So nothing goes through a house without leaving a hole.

const EVERY := 3                 # ticks between two looks at the same limb
const TIGHT := 0.8               # of the box round a limb: its corners are air
const MOST := 26                 # blocks knocked off in one tick, or the picture stops
const FLING := 15.0              # metres per second at most

var of: Beast
var held := 0.0                  # 1: it is ploughing through a house; 0: nothing in its way
var knocked := 0
var _limbs: Array = []           # [what is drawn, its box, where the box is on it, where that was last time]
var _tick := 0
var _rail := 0.0

func _init(b: Beast) -> void:
	of = b

func _gather() -> void:
	for m: MeshInstance3D in of.find_children("*", "MeshInstance3D", true, false):
		if m.material_override != Beast.coat() or m.mesh == null or of._stars and of._stars.is_ancestor_of(m): continue
		var q := m.mesh.get_aabb()
		var s := [q.size.x, q.size.y, q.size.z]
		s.sort()
		if s[2] < 3.0 or s[1] < 1.2: continue      # a tuft, a claw
		var box := BoxShape3D.new()
		box.size = (q.size * TIGHT).max(Vector3.ONE * 0.4)
		_limbs.append([m, box, q.get_center(), Vector3.INF])

static func _place(l: Array) -> Transform3D:
	var x: Transform3D = (l[0] as Node3D).global_transform
	var at := x * (l[2] as Vector3)
	return Transform3D(x.basis.orthonormalized(), at)

func _in(l: Array, x: Transform3D, k := 1.0) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = l[1]
	q.transform = x.scaled_local(Vector3.ONE * k) if k != 1.0 else x
	q.exclude = of.bodies.map(func(b): return b.get_rid())
	return of.get_world_3d().direct_space_state.intersect_shape(q, 96).map(func(h): return h.collider)

func push(dt: float) -> void:
	if of.state in [Beast.ASLEEP, Beast.WAKING, Beast.GONE] or not of.visible:
		return
	if _limbs.is_empty(): _gather()
	_tick += 1
	_rail -= dt
	held = move_toward(held, 0.0, dt * 1.5)
	var scene := of.scene
	var mid := of.middle()
	if City.buildings_near(mid, 60.0).is_empty() and scene.railway == null: return
	var left := MOST if Structure.crowd < 1200 else MOST / 2
	var built := false
	for i in range(_tick % EVERY, _limbs.size(), EVERY):
		var l: Array = _limbs[i]
		if not is_instance_valid(l[0]) or not l[0].is_visible_in_tree(): continue
		var x := _place(l)
		var was: Vector3 = l[3]
		l[3] = x.origin
		if was == Vector3.INF or was.distance_to(x.origin) > 12.0: continue      # it has only just got there
		var v := (x.origin - was) / (dt * EVERY)
		if x.origin.y + (l[1] as BoxShape3D).size.length() * 0.5 < City.height(x.origin.x, x.origin.z): continue      # deep down
		if (_tick / EVERY + i) % 5 == 0:      # the house it will reach in a moment must be more than a picture by then
			scene.buildings.prepare(x.origin + v * 1.2, 3.0)
		for o: Node in _in(l, x):
			if not is_instance_valid(o): continue
			if o is Piece:
				if left > 0 and _knock(o, v): left -= 1
			elif o.has_meta("building"):
				if built: continue
				built = true
				var b: City.Building = o.get_meta("building")
				if not scene.buildings.site.has(b): scene.buildings.promote(b)
				elif scene.buildings.struck.is_valid(): scene.buildings.struck.call(b)
			elif o.has_meta("rail"):
				if _rail < 0.0:
					_rail = 0.4
					scene.railway.blast(x.origin, maxf((l[1] as BoxShape3D).size.length() * 0.35, 3.0), scene.terrain.solid_at)
			elif o is RigidBody3D and o.freeze and not o.has_meta("beast"):
				if o.has_meta("driven"): scene.forces.loosen(o, _way(v) * 0.7)
				elif o.has_meta("tree"): scene._uproot(o, v.normalized() if v.length() > 0.5 else Vector3.UP)
				elif o in scene.props:
					o.freeze = false
					o.linear_velocity = _way(v)
					scene.forces.watch(o)
	if left < MOST / 2 and Engine.get_physics_frames() % 9 == 0:
		scene.sfx.play("concrete_break", mid, 1.0, 0.8, 0.12)
		scene.add_trauma(0.08 * of.near())

## It goes the way the limb went, and a little upwards.
static func _way(v: Vector3) -> Vector3:
	return (v * 0.9 + Vector3(0, 1.5, 0)).limit_length(FLING)

func _knock(p: Piece, v: Vector3) -> bool:
	var at := p.global_position
	var s := p.structure
	var deep := at.y - City.height(at.x, at.z)
	if not is_instance_valid(s) or deep < -0.5: return false
	if p.released:
		if not p.freeze or deep < 4.0: return false      # loose things are pushed by the limb itself; rubble it walks over
		s._wake(p)
		p.linear_velocity = _way(v) * 0.6
		return true
	if p.glass: s.shatter_window(p, 1.2)
	s.hit(at, 1.0e7, 0.0, p)
	s._pending_impulse[p] = _way(v) * p.mass
	held = 1.0
	knocked += 1
	return true

## What is in the middle of a limb though it still belongs to a house: for the tests.
func through() -> Array:
	var got := []
	for l in _limbs:
		if not is_instance_valid(l[0]) or not l[0].is_visible_in_tree(): continue
		for o in _in(l, _place(l), 0.7):
			if o is Piece and not o.released and o.global_position.y > City.height(o.global_position.x, o.global_position.z) + 0.5 or o.has_meta("building"):
				if not o in got: got.append(o)
	return got
