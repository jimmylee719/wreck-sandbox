class_name People
extends Node3D
## People on the pavements round the place the player looks at (the rest of the district is too far away to
## see them; they turn up as the camera moves on). They walk, wait for their green and use the zebra crossings.
## When something blows up they run for it; close ones are bowled over by the blast (or by falling
## debris), then get up again and run. Nobody bleeds and nobody dies.

signal scream(pos: Vector3)

const PAVE := 7.3                # middle of the pavement, from the middle of the street
const NEAR := 105.0              # they live this close to where the player looks
const GONE := 105.0              # from the blast: far enough to be out of the story
const TOTAL := 130

enum { WALK, WAIT, REACT, RUN, FLY, RISE, STUCK, AWAY }

class Person:
	var node: MeshInstance3D
	var body: RigidBody3D        # only while it is thrown about
	var state := 0
	var pos := Vector3.ZERO
	var goal := Vector3.ZERO     # without the personal offset
	var corner := Vector3.ZERO   # the street corner they come from
	var off := Vector3.ZERO
	var dir := Vector3.FORWARD
	var speed := 1.4
	var phase := 0.0
	var time := 0.0
	var floor_y := 0.0
	var fear := Vector3.ZERO     # what they run from
	var crossing := false        # on the road
	var up := Basis.IDENTITY     # orientation when they start to get up
	func on_ground() -> bool:
		return state != 4 and state != 7

var traffic: Traffic
var terrain: DigTerrain
var focus := Vector3.ZERO        # where the player looks
var list: Array[Person] = []
var last_blast := -99.0
var clock := 0.0
var _tick := 0
var _mesh: ArrayMesh
var _ray := PhysicsRayQueryParameters3D.new()

func setup() -> void:
	_mesh = _build()
	for i in TOTAL:
		var p := Person.new()
		p.node = MeshInstance3D.new()
		p.node.mesh = _mesh
		p.node.scale = Vector3.ONE * randf_range(1.02, 1.2)
		add_child(p.node)
		p.node.set_instance_shader_parameter("shirt", Color.from_hsv(randf(), randf_range(0.25, 0.85), randf_range(0.55, 0.95)))
		p.node.set_instance_shader_parameter("trousers", Color.from_hsv(randf_range(0.55, 0.7), randf_range(0.1, 0.5), randf_range(0.18, 0.6)))
		p.node.set_instance_shader_parameter("skin", Color(0.95, 0.76, 0.62).lerp(Color(0.38, 0.24, 0.17), randf()))
		p.node.set_instance_shader_parameter("hair", [Color(0.12, 0.09, 0.08), Color(0.35, 0.2, 0.1), Color(0.75, 0.58, 0.3), Color(0.6, 0.6, 0.6)].pick_random())
		p.off = Vector3(randf_range(-0.55, 0.45), 0, randf_range(-0.55, 0.45))
		p.speed = randf_range(1.15, 1.75)
		p.phase = randf() * TAU
		list.append(p)
		_arrive(p, 0.0)

static func _build() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var part := func(limb: float, joint: float, id: int, c: Vector3, s: Vector3):
		st.set_uv(Vector2(limb, joint))
		st.set_uv2(Vector2(id, 0))
		MeshUtil.add_box(st, c, s, Color.WHITE)
	for x: float in [-1.0, 1.0]:
		part.call(x, 0.78, 2, Vector3(x * 0.11, 0.44, 0), Vector3(0.17, 0.72, 0.19))
		part.call(x, 0.78, 4, Vector3(x * 0.11, 0.05, -0.04), Vector3(0.18, 0.10, 0.30))
		part.call(x * 2.0, 1.32, 1, Vector3(x * 0.30, 1.17, 0), Vector3(0.13, 0.34, 0.16))
		part.call(x * 2.0, 1.32, 0, Vector3(x * 0.30, 0.86, 0), Vector3(0.11, 0.30, 0.13))
	part.call(0.0, 0.0, 1, Vector3(0, 1.08, 0), Vector3(0.44, 0.60, 0.25))
	part.call(0.0, 0.0, 0, Vector3(0, 1.53, 0), Vector3(0.27, 0.28, 0.27))
	part.call(0.0, 0.0, 3, Vector3(0, 1.67, 0.03), Vector3(0.30, 0.12, 0.30))
	part.call(0.0, 0.0, 3, Vector3(0, 1.57, 0.13), Vector3(0.30, 0.22, 0.09))
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/person.gdshader")
	st.set_material(m)
	return st.commit()

## The street corner in the quadrant of a crossing that `p` is in.
static func corner_of(p: Vector3) -> Vector3:
	var at := City.crossing_at(p)
	return at + Vector3(PAVE if p.x > at.x else -PAVE, 0, PAVE if p.z > at.z else -PAVE)

## The next street corner along the pavement in direction `d`, or the same one if the town ends there.
static func _along(corner: Vector3, d: Vector3) -> Vector3:
	var next := corner + d * (City.BLOCK - PAVE * 2.0)
	return next if City.is_crossing(City.crossing_at(corner) + d * City.BLOCK) else corner

## The two ways along the pavement (away from the crossing) from a street corner.
static func _arms(corner: Vector3) -> Array:
	var at := City.crossing_at(corner)
	return [Vector3(signf(corner.x - at.x), 0, 0), Vector3(0, 0, signf(corner.z - at.z))]

## Comes into the picture on some pavement, at least `out` metres from where the player looks.
func _arrive(p: Person, out: float) -> bool:
	var a := randf() * TAU
	var q := focus + Vector3(cos(a), 0, sin(a)) * sqrt(randf_range(out * out, NEAR * NEAR))
	if maxf(absf(q.x), absf(q.z)) > City.EDGE + PAVE:      # grass and sea: that part of the crowd stays away
		return false
	p.corner = corner_of(q)
	var arm: Vector3 = _arms(p.corner).pick_random()
	p.goal = _along(p.corner, arm)
	if p.goal == p.corner:
		return false
	p.pos = p.corner.lerp(p.goal, randf()) + p.off
	if p.pos.distance_to(focus) < out:
		return false
	if randf() < 0.5:
		var c := p.corner
		p.corner = p.goal
		p.goal = c
	p.floor_y = 0.0
	p.crossing = false
	p.state = WALK
	p.node.visible = true
	p.dir = (p.goal - p.pos).normalized()
	_show(p, 0.0, 0.0)
	p.node.reset_physics_interpolation()
	return true

func _next(p: Person) -> void:
	p.crossing = false
	p.corner = p.goal
	var arms := _arms(p.corner)
	var way := randi() % 4
	if way < 2:                  # along the block
		p.goal = _along(p.corner, arms[way])
	if way >= 2 or p.goal == p.corner:      # across the street
		p.goal = p.corner - arms[way % 2] * PAVE * 2.0
		p.state = WAIT

# ---------------------------------------------------------------- every tick

var _was := Vector3.ZERO         # where the player looked a moment ago

func _physics_process(dt: float) -> void:
	clock += dt
	_tick += 1
	_was = _was.lerp(focus, 0.02)
	for i in list.size():
		var p := list[i]
		p.time += dt
		var think := (_tick + i) % 4 == 0
		if think and p.state != AWAY and p.state != FLY and p.pos.distance_squared_to(focus) > 140.0 * 140.0:
			_leave(p)            # the player has moved on
			p.time = 0.0
		match p.state:
			WALK:
				var to := p.goal + p.off - p.pos
				to.y = 0.0
				if to.length() < 0.35:
					_next(p)
					_show(p, 0.0, 0.0)
					continue
				p.dir = to.normalized()
				var v := p.speed * (1.35 if p.crossing else 1.0)
				if think:
					var g := _ground(p, p.pos + p.dir * 0.6)
					if g == 2:
						continue
					if g == 1:
						if p.crossing or not _onto_pavement(p):
							_turn_back(p)
						_show(p, 0.0, 0.0)
						continue
				_step(p, v, dt, 0.55, 0.0)
			WAIT:
				p.dir = (p.goal - p.corner).normalized()
				if think and traffic.walk(p.dir, City.crossing_at(p.pos)):
					p.state = WALK
					p.crossing = true
				_show(p, 0.0, 0.0)
			REACT:      # freeze for a moment, look at it
				var see := p.fear - p.pos
				see.y = 0.0
				if see.length() > 0.5:
					p.dir = see.normalized()
				_show(p, 0.0, 0.0)
				if p.time > p.speed * 0.3:
					p.state = RUN
					p.time = 0.0
			RUN:
				if (_tick + i) % 6 == 0:
					var away := p.pos - p.fear
					away.y = 0.0
					if not _steer(p, away.normalized()):
						continue
				_step(p, 3.4 + p.speed * 1.4, dt, 1.0, 1.0 if i % 3 == 0 else 0.0)
				if p.pos.distance_to(p.fear) > GONE:
					_leave(p)
				elif p.time > 9.0 + p.speed * 4.0:
					_calm(p)
			FLY:
				_fly(p)
			RISE:
				var k := clampf(p.time / 0.7, 0.0, 1.0)
				var upright := Basis(Vector3.UP, atan2(-p.dir.x, -p.dir.z))
				var b := p.up.slerp(upright, k * k * (3.0 - 2.0 * k))
				p.node.global_transform = Transform3D(b.scaled(Vector3.ONE * p.node.scale.x), p.pos + Vector3(0, p.floor_y + 0.85 * (1.0 - k), 0) - b.y * 0.85 * (1.0 - k))
				if k >= 1.0:
					p.time = 0.0
					p.state = RUN if p.floor_y > -1.2 else STUCK
			STUCK:      # at the bottom of a hole: wave for help
				p.phase += dt * 7.0
				_show(p, 0.0, 1.0)
				if think and _ground(p, p.pos) == 1 and p.state == STUCK:
					_throw(p, Vector3.ZERO)
			AWAY:
				if p.time > 0.0 and think and (clock - last_blast > 22.0 or focus.distance_to(p.fear) > 170.0):
					_arrive(p, 0.0 if focus.distance_to(_was) > 60.0 else 75.0)

func _step(p: Person, v: float, dt: float, swing: float, arms: float) -> void:
	p.pos += p.dir * v * dt
	p.phase += v * dt * 3.6
	_show(p, swing, arms)

func _show(p: Person, swing: float, arms: float) -> void:
	var y := lerpf(p.node.position.y, p.floor_y, 0.3)
	var s := p.node.scale.x
	var want := atan2(-p.dir.x, -p.dir.z)
	p.node.position = Vector3(p.pos.x, y, p.pos.z)
	p.node.rotation = Vector3(0, lerp_angle(p.node.rotation.y, want, 0.25), 0)
	p.node.scale = Vector3.ONE * s
	p.node.set_instance_shader_parameter("pose", Vector4(p.phase, swing, arms, 0.0))

## Looks at the ground at `at`: 0 fine, 1 no way through, 2 knocked over by something moving.
func _ground(p: Person, at: Vector3) -> int:
	if _inside(at):
		return 1
	_ray.from = Vector3(at.x, p.floor_y + 2.1, at.z)
	_ray.to = Vector3(at.x, p.floor_y - 1.4, at.z)
	var h := get_world_3d().direct_space_state.intersect_ray(_ray)
	if h.is_empty():
		if not terrain.solid_at(p.pos + Vector3(0, p.floor_y - 1.0, 0)):      # nothing underfoot any more
			_throw(p, Vector3.ZERO)
			return 2
		return 1
	var b := h.collider as RigidBody3D
	if b and not b.freeze and not b.has_meta("person") and b.linear_velocity.length() > 2.5 and b.mass > 0.6:
		_throw(p, b.linear_velocity * 0.7 + Vector3.UP * 2.0)
		return 2
	if h.position.y > p.floor_y + 0.65 or h.position.y < p.floor_y - 1.0:
		return 1
	p.floor_y = h.position.y
	return 0

func _inside(at: Vector3) -> bool:
	return City.building_at(at.x, at.z, 0.45) != null

## Picks the free direction closest to `want`. Returns false when the person was knocked over.
func _steer(p: Person, want: Vector3) -> bool:
	for a: float in [0.0, 0.45, -0.45, 1.0, -1.0, 1.7, -1.7, 2.5]:
		var d := want.rotated(Vector3.UP, a if p.phase > PI else -a)
		if _inside(p.pos + d * 2.5):
			continue
		var g := _ground(p, p.pos + d * 0.9)
		if g == 2:
			return false
		if g == 0:
			p.dir = d
			return true
	return true

func _turn_back(p: Person) -> void:
	var c := p.corner
	p.corner = p.goal
	p.goal = c

## Off the pavement (after running): walk round what is in the way. True if that was the case.
func _onto_pavement(p: Person) -> bool:
	if City.ground_kind(p.pos) != 2:
		return false
	return _steer(p, p.dir) and _nudge(p)

func _nudge(p: Person) -> bool:
	p.pos += p.dir * 0.25
	return true

func _calm(p: Person) -> void:
	p.state = WALK
	p.crossing = false
	p.goal = corner_of(p.pos)
	p.corner = _along(p.goal, _arms(p.goal).pick_random())

func _leave(p: Person) -> void:
	p.state = AWAY
	p.time = -randf_range(0.0, 15.0)
	p.node.visible = false
	p.pos = Vector3(0, -80, 0)

# ---------------------------------------------------------------- bombs

func blast(at: Vector3, r: float) -> void:
	last_blast = clock
	for p in list:
		if p.state == AWAY:
			continue
		var off := p.pos + Vector3(0, p.floor_y, 0) - at
		var d := off.length()
		p.fear = Vector3(at.x, 0, at.z)
		if d < r * 2.0:
			var f := pow(1.0 - d / (r * 2.0), 0.7)
			var out := Vector3(off.x, 0, off.z).normalized()
			_throw(p, (out * 0.9 + Vector3.UP * 0.8) * f * (9.0 + r * 1.2))
			if randf() < 0.25:
				scream.emit(p.pos)
		elif d < 95.0 and p.state in [WALK, WAIT, REACT, RUN]:
			if p.state != RUN:
				p.state = REACT
			p.time = 0.0
			p.crossing = false
			if randf() < 0.1:
				scream.emit(p.pos)

func _throw(p: Person, vel: Vector3) -> void:
	if p.body == null:
		p.body = RigidBody3D.new()
		p.body.mass = 0.8
		p.body.angular_damp = 1.2
		p.body.set_meta("person", true)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.5, 1.7, 0.36)
		cs.shape = bs
		p.body.add_child(cs)
		add_child(p.body)
		p.body.global_transform = Transform3D(Basis(Vector3.UP, p.node.rotation.y), Vector3(p.pos.x, p.floor_y + 0.95, p.pos.z))
		p.body.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-3, 3), randf_range(-5, 5)) * minf(vel.length() / 6.0, 1.0)
	p.body.linear_velocity += vel
	p.body.sleeping = false
	p.state = FLY
	p.time = 0.0
	p.crossing = false

func _fly(p: Person) -> void:
	var t := p.body.global_transform
	p.pos = Vector3(t.origin.x, 0, t.origin.z)
	p.phase += 0.22
	var b := t.basis.orthonormalized()
	p.node.global_transform = Transform3D(b.scaled(Vector3.ONE * p.node.scale.x), t.origin - b.y * 0.85)
	p.node.set_instance_shader_parameter("pose", Vector4(p.phase, 0.9, 0.6, 0.0))      # arms and legs flail
	if t.origin.y < -24.0:
		p.body.queue_free()
		p.body = null
		_leave(p)
	elif p.time > 1.0 and (p.body.sleeping or p.body.linear_velocity.length() < 0.35 or p.time > 9.0):
		p.floor_y = t.origin.y - 0.3
		_ray.from = t.origin + Vector3(0, 0.3, 0)
		_ray.to = t.origin - Vector3(0, 1.6, 0)
		_ray.exclude = [p.body.get_rid()]
		var h := get_world_3d().direct_space_state.intersect_ray(_ray)
		_ray.exclude = []
		if h:
			p.floor_y = h.position.y
		p.body.queue_free()
		p.body = null
		p.up = b
		var away := p.pos - p.fear
		away.y = 0.0
		p.dir = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
		p.state = RISE
		p.time = 0.0
