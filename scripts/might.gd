class_name Might
extends Node3D
## The blows of those who are stronger than a man (C53): a punch, a car that is thrown, a landing from high up, a ray.
## Everything goes by momentum (tonnes times metres per second), so whoever fights here, hero, alien or giant, only says
## how hard: a light thing flies, a heavy one hardly moves, a wall breaks. Nobody is hurt for good: people get up again.

const TOP := 120.0               # metres per second: nothing is thrown faster
const LIFT := 0.22               # a blow goes a little upwards, or everything would only scrape along the road

var scene: Node3D
var blows := 0

func setup(s: Node3D) -> void:
	scene = s

## Hits whatever is within `r` of `at`, towards `dir`, with `push` tonnes times metres per second for each. `own`: whose blow
## it is, not to be hit. Returns what was hit: the bodies, "people", "wall", "beast".
func strike(at: Vector3, dir: Vector3, push: float, r := 1.6, own: Array = []) -> Array:
	blows += 1
	own = Array(own, TYPE_NIL, &"", null)      # anybody may be asked for in it
	var got := []
	dir = dir.normalized()
	scene.buildings.ensure(at, r * 0.5)
	for o: Node in _in(at, r, own):
		if o is Piece:
			if not "wall" in got: got.append("wall")
			if o.released:
				o.structure._wake(o)
				_shove(o, dir, push, at)
			else:
				o.structure.hit(at, push * 40.0, r, o, dir)
		elif o is RigidBody3D and not o.has_meta("beast"):
			if o.freeze and o.has_meta("driven"):
				if scene.forces.loosen(o, _gets(o, dir, push)):
					got.append(o)
			elif o.freeze:
				if push / o.mass > 1.5 and (o.has_meta("tree") or o in scene.props):      # a lamp post, a tree
					if o.has_meta("tree"): scene._uproot(o, dir)
					else:
						o.freeze = false
						_shove(o, dir, push, at)
					got.append(o)
			else:
				_shove(o, dir, push, at)
				got.append(o)
	for p: People.Person in scene.people.list:
		if p.state in [People.AWAY, People.ABOARD, People.IDLE, People.CARRIED] or p in own: continue
		if (p.pos + Vector3(0, p.floor_y + 0.9, 0)).distance_to(at) < r + 0.4:
			p.fear = at
			scene.people._throw(p, (dir + Vector3(0, 0.45, 0)).normalized() * clampf(push / 0.6, 3.0, 13.0))
			if not "people" in got: got.append("people")
	for t in scene.war.threats:
		if not is_instance_valid(t) or t in own: continue
		if t is Swarm:
			t.hit(at + dir * r * 0.5, r, 6.0)
		elif t is Beast and t.gap(at) < r + 1.0:
			t.hit(at, r + 1.0, push * 3.0)
			got.append("beast")
	if not got.is_empty():
		var loud := clampf(linear_to_db(clampf(push / 40.0, 0.05, 1.0)), -24.0, 2.0)
		scene.sfx.play("ball_hit_concrete", at, loud, clampf(1.3 - push * 0.008, 0.6, 1.3), 0.1, 0.05)
		scene.fx.chips(at, dir, 8, 7.0)
	return got

## Throws it. It is looked at along its whole way until it hits something: nothing goes through a wall unseen.
func hurl(b: RigidBody3D, v: Vector3, spin := Vector3.ZERO) -> void:
	v = v.limit_length(TOP)
	if b.freeze and b.has_meta("driven"):
		scene.forces.loosen(b, Vector3.ZERO)
	b.freeze = false
	b.sleeping = false
	b.set_meta("hurled", true)
	Matter.look_ahead(b)
	b.linear_velocity = v
	b.angular_velocity = spin
	scene.forces.watch(b)
	var p := b.global_position      # the house it is going to hit must be more than a picture by then
	for i in 40:
		var to := p + v * 0.08
		v.y -= Matter.G * 0.08
		var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, to, 0xffffffff, [b.get_rid()]))
		if h:
			scene.buildings.ensure(h.position, 1.5)
			break
		p = to

## Somebody of `mass` tonnes comes down at `at` with `speed`: the ground gives way, and what is around jumps.
func slam(at: Vector3, mass: float, speed: float, own: Array = []) -> float:
	blows += 1
	own = Array(own, TYPE_NIL, &"", null)
	var push := mass * speed
	var r := clampf(pow(push, 0.33) * 0.55, 0.0, 5.0)
	var far := 3.0 + r * 3.0
	if r > 1.0 and Land.shore(at.x, at.z) < -1.0:
		scene.terrain.carve(at + Vector3(0, r * 0.35, 0), r, true)
		scene.response.dent(at, r)
	scene.fx.puff(at + Vector3(0, 0.3, 0), clampf(r, 0.6, 3.5), 14)
	scene.sfx.play("collapse_rumble", at, clampf(-14.0 + r * 4.0, -14.0, 2.0), 1.2 - r * 0.08, 0.1)
	scene.add_trauma(clampf(push / 300.0, 0.03, 0.35) * clampf(60.0 / maxf(at.distance_to(scene.cam.global_position), 1.0), 0.1, 1.0))
	for o: Node in _in(at, far, own):
		if not o is RigidBody3D or o is Piece or o.has_meta("beast"): continue
		var off: Vector3 = o.global_position - at
		var f := clampf(1.0 - off.length() / far, 0.0, 1.0)
		var dv := (off * Vector3(1, 0, 1)).normalized() * 0.6 + Vector3.UP
		var much := minf(push * f * 0.5 / o.mass, 9.0)
		if o.freeze:
			if o.has_meta("driven") and much > 2.0: scene.forces.loosen(o, dv * much)
		else:
			o.sleeping = false
			o.linear_velocity += dv * much
	for p: People.Person in scene.people.list:
		if p.state in [People.AWAY, People.ABOARD, People.IDLE, People.CARRIED, People.FLY] or p in own: continue
		var off := p.pos + Vector3(0, p.floor_y, 0) - at
		if off.length() < far:
			p.fear = at
			scene.people._throw(p, ((off * Vector3(1, 0, 1)).normalized() + Vector3.UP * 0.8) * clampf((1.0 - off.length() / far) * push * 0.35, 1.5, 9.0))
	for t in scene.war.threats:
		if is_instance_valid(t) and not t in own: t.hit(at, far * 0.6, minf(push, 90.0))
	return r

## A ray from `from` along `dir` that lasts `dt` seconds: heats, pushes and burns through. Returns where it ends.
func ray(from: Vector3, dir: Vector3, power: float, dt: float, own: Array = [], far := 220.0, hot := true) -> Vector3:
	dir = dir.normalized()
	own = Array(own, TYPE_NIL, &"", null)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * far)
	q.exclude = own.filter(func(o): return o is CollisionObject3D).map(func(o): return o.get_rid())
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	if h.is_empty(): return from + dir * far
	var o: Node = h.collider
	if o is Piece:
		o.structure.hit(h.position, power * dt * 60.0, 0.7, o, dir)
	elif o.has_meta("building"):
		scene.buildings._struck(o, power)
	elif o is RigidBody3D and not o.has_meta("beast"):
		if o.freeze and o.has_meta("driven"):
			if power * dt / o.mass > 0.2: scene.forces.loosen(o, dir)
		elif not o.freeze: _shove(o, dir, power * dt, h.position)
	for t in scene.war.threats:
		if is_instance_valid(t) and not t in own: t.hit(h.position, 1.2, 4.0 if t is Swarm else power * dt)
	if hot and randf() < power * dt * 0.06: scene.burn(h.position, 1.5, 1)
	return h.position

# ----------------------------------------------------------------

func _in(at: Vector3, r: float, own: Array) -> Array:
	var ball := SphereShape3D.new()
	ball.radius = r
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = at
	q.exclude = own.filter(func(o): return o is CollisionObject3D).map(func(o): return o.get_rid())
	var got := []
	for h in get_world_3d().direct_space_state.intersect_shape(q, 48):
		if not h.collider in got: got.append(h.collider)
	return got

## What a blow does to the speed of a thing: the heavier, the less.
static func _gets(b: RigidBody3D, dir: Vector3, push: float) -> Vector3:
	return ((dir + Vector3(0, LIFT, 0)).normalized() * push / b.mass).limit_length(TOP)

## Off its middle it is set spinning as well.
func _shove(b: RigidBody3D, dir: Vector3, push: float, at: Vector3) -> void:
	b.sleeping = false
	var dv := _gets(b, dir, push)
	b.set_meta("hurled", true)
	b.apply_impulse(dv * b.mass, (at - b.global_position).limit_length(Matter.of(b).thin * 0.35))
	if dv.length() > Matter.QUICK: Matter.look_ahead(b)
	scene.forces.watch(b)
