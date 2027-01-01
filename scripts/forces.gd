class_name Forces
extends Node3D
## What happens to loose things after they were thrown (C49): the harder they land the more it hurts them and what is
## below, and in the water the light ones swim, the hollow ones fill up and go down, the heavy ones sink like a stone.

signal landed(body: RigidBody3D, speed: float, momentum: float)

const MANY := 220
const HARD := 3.0                # metres per second lost in one tick: a landing
const FAST := 40.0               # metres per second: whoever is that fast from one tick to the next was squeezed out between two others
const LIMIT := 160.0
const DENT := 110.0              # tonnes times metres per second: from here on the ground gives way

class Track:
	var b: RigidBody3D
	var s: Matter.Stuff
	var was := Vector3.ZERO
	var old := [Vector3.ZERO, Vector3.ZERO]      # how fast it was one and two ticks before
	var bumped := -9             # the tick in which somebody last ran into it
	var fresh := 4               # ticks since it is looked after: before that it may have been pushed already
	var still := 0
	var grace := 2
	var hit := Vector3.ZERO      # how fast it came, while it is coming down
	var met: Array = []          # what it touched in that moment: a tick later it may have bounced off
	var block := false           # a piece of a building: structure.gd looks after its landings

var scene: Node3D
var on: Array[Track] = []        # everything that moves, is thrown about or swims
var _known := {}                 # instance ids of those
var _tick := 0
var landings := 0
var dents := 0
var afloat := 0
var sunk := 0
var _dents_now := 0.0

func setup(s: Node3D) -> void:
	scene = s

## From now on it is looked after.
func watch(b: RigidBody3D, block := false) -> void:
	if _known.has(b.get_instance_id()) or b.freeze or b.has_meta("person") or (b.has_meta("driven") and not b.has_meta("adrift")):
		return
	if on.size() >= MANY:
		return
	var t := Track.new()
	t.b = b
	t.s = Matter.of(b)
	t.block = block
	t.was = b.linear_velocity
	t.old = [t.was, t.was]
	if not block:
		b.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	if not block and b.mass > 0.05 and b.has_meta("kind") and not b.is_connected("body_entered", _touched.bind(b)):
		b.contact_monitor = true
		b.max_contacts_reported = maxi(b.max_contacts_reported, 4)
		b.body_entered.connect(_touched.bind(b), CONNECT_DEFERRED)
	if not block and b.mass > 0.8 and not b.contact_monitor:      # what does it hit?
		b.contact_monitor = true
		b.max_contacts_reported = 4
	_known[b.get_instance_id()] = true
	on.append(t)

## Height of the water at a place, or -INF.
func water_at(p: Vector3) -> float:
	if p.y < City.SEA_Y + 3.0 and Land.shore(p.x, p.z) > 2.0:
		return City.SEA_Y
	if Land.near_river(p.x, p.z) < -0.3:
		var y := Land.river_at(p.x, p.z).z
		if p.y < y + 1.0:        # not on a bridge
			return y
	for w: WaterMain in scene.waters:
		for q in w.pools:
			var at: Vector3 = q.mesh.global_position
			var half: Vector2 = q.mesh.mesh.size * 0.5
			if absf(p.x - at.x) < half.x and absf(p.z - at.z) < half.y and p.y > at.y - 9.0:
				return at.y
	return -INF

## Wedged in something much heavier: the two let go of each other for a moment, or it is shot out again and again.
func _free(b: RigidBody3D) -> void:
	var big: Array = b.get_colliding_bodies() if b.contact_monitor else []
	if scene.park.wheel_loose and is_instance_valid(scene.park.wheel) and b != scene.park.wheel and b.global_position.distance_to(scene.park.wheel.global_position) < 34.0:
		big.append(scene.park.wheel)
	for o in big:
		if not o is RigidBody3D or o.mass < b.mass * 4.0:
			continue
		b.add_collision_exception_with(o)
		var mine := b.get_instance_id()
		var its: int = o.get_instance_id()
		get_tree().create_timer(2.5, false, true).timeout.connect(func():
			if is_instance_id_valid(mine) and is_instance_id_valid(its):
				(instance_from_id(mine) as RigidBody3D).remove_collision_exception_with(instance_from_id(its)))

var _next := 0
var woken := 0
## Whatever fell asleep on a floor or a roof that is not there any more wakes up and falls.
func _rouse() -> void:
	var l: Array = [scene.props, scene.blast_fx.chunks, scene._loose, scene._things, scene.railway.loose, scene.park.loose][_next % 6]
	for k in range(_next / 6 % 8, l.size(), 8):      # each of them about every five seconds
		var b: Variant = l[k]
		if is_instance_valid(b) and b is RigidBody3D and b.sleeping and not b.freeze and b.is_inside_tree() and not b.test_move(b.global_transform, Vector3(0, -0.08, 0)):
			b.sleeping = false
			woken += 1
	_next += 1

func _look_round() -> void:
	var fx: BlastFx = scene.blast_fx
	for l: Array in [scene.props, fx.chunks, scene._loose, scene._things, scene.railway.loose, scene.park.loose]:
		for b in l:
			if is_instance_valid(b) and b is RigidBody3D and not b.freeze and not b.sleeping:
				watch(b)

func _physics_process(dt: float) -> void:
	_tick += 1
	_dents_now = maxf(_dents_now - dt, 0.0)
	if _tick % 3 == 0:
		_look_round()
	if _tick % 6 == 0:
		_rouse()
	_riders(dt)
	afloat = 0
	for i in range(on.size() - 1, -1, -1):
		var t := on[i]
		if not is_instance_valid(t.b):
			on.remove_at(i)
			continue
		if t.b.freeze or t.b.sleeping:
			t.still += 1
			if t.still > 20:
				_known.erase(t.b.get_instance_id())
				on.remove_at(i)
			continue
		t.still = 0
		var v := t.b.linear_velocity
		t.fresh -= 1
		if not t.block and t.b.contact_monitor and t.b.mass > 0.15 and (t.b.has_meta("ours") or (_tick + i) % 2 == 0 or t.fresh > 0 or v.distance_squared_to(t.was) > 0.06):      # a sudden push: who was that? Looking only every other time, a bicycle shoved a car along in between
			var touching := t.b.get_colliding_bodies()
			_handed_on(t, v, touching)
			v = t.b.linear_velocity
			for o in touching:
				if o is RigidBody3D and o.freeze and o.has_meta("driven"):
					if t.fresh > 0:      # it lay there asleep, and is as fast now as whoever pushes it
						var d: Vector3 = driver(o).get("v", Vector3.ZERO)
						if d.dot(v) > v.length_squared() * 0.7: t.was = Vector3.ZERO
					_meet(t, o)
					v = t.b.linear_velocity
					break
		var speed := v.length()
		if speed > LIMIT or speed > FAST and speed - t.was.length() > 22.0 and not t.b.has_meta("hurled"):      # like a pip
			v = v.limit_length(14.0)
			speed = 14.0
			t.b.linear_velocity = v
			_free(t.b)
		if speed < 5.0 and t.b.has_meta("hurled"):
			t.b.remove_meta("hurled")
		elif speed > 14.0 and not t.block and t.b.has_meta("hurled"):
			_through(t, v, speed)
		if not t.block:
			Matter.sail(t.b, speed, t.s.behind)
		if t.b.global_position.y < City.SEA_Y + 3.0 or (_tick + i) % 4 == 0 or t.s.wet > 0.0:
			_water(t, v, dt)
		if t.grace > 0:
			t.grace -= 1
			if t.grace == 0 and t.hit != Vector3.ZERO:      # a landing takes a few ticks: what is lost by now was lost in it
				_land(t, t.hit, maxf(t.hit.length() - v.length(), HARD))
				t.hit = Vector3.ZERO
				t.grace = 3
		elif not t.block:
			var lost := t.was.length() - v.length()
			if lost > HARD or (t.was - v).length() > HARD * 2.0 and lost > 1.0:
				t.hit = t.was
				t.grace = 4
				t.met = t.b.get_colliding_bodies() if t.b.contact_monitor else []
		t.old = [t.was, t.old[0]]
		t.was = t.b.linear_velocity
	if _tick % 600 == 0:         # whoever was taken away without a word
		_known.clear()
		for t in on: _known[t.b.get_instance_id()] = true

## Thrown so hard that the wall gives way: the wall breaks before it bounces off, and what that took is missing from its speed.
func _through(t: Track, v: Vector3, speed: float) -> void:
	var at := t.b.global_position
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + v / speed * (t.s.long * 0.5 + speed * 0.034), 0xffffffff, [t.b.get_rid()]))
	if not h or not h.collider is Piece or h.collider.released:
		return
	var p: Piece = h.collider
	if p.structure.hit(h.position, t.b.mass * speed * 9.0, maxf(t.s.thin * 0.6, 0.8), p, v):
		t.b.linear_velocity = v * t.b.mass / (t.b.mass + p.mass * 0.6)
		t.was = t.b.linear_velocity
		scene.fx.puff(h.position, 1.6, 10)
		scene.sfx.play("debris_fall", h.position, -2.0, 0.9, 0.2, 0.08)

# ---------------------------------------------------------------- two vehicles meet

## Something light lies between the two and hands the push on: then it is suddenly much faster than that thing can have made it.
func _handed_on(t: Track, v: Vector3, touching: Array) -> void:
	var flat := Vector3(v.x - t.was.x, 0, v.z - t.was.z)
	if flat.length() < 0.3 or Vector2(v.x, v.z).length() < Vector2(t.was.x, t.was.z).length():
		return
	var most := 0.3
	var any := false
	for o in touching:
		if o is RigidBody3D:
			if o.freeze:
				return           # they touch each other: _meet
			any = true
			most += 1.6 * o.mass * (o.linear_velocity - t.was).length() / t.b.mass
	if not any or flat.length() < most:
		return
	var from: RigidBody3D
	var near := 9.0
	var all: Array = scene.traffic.cars.map(func(c): return c.body)
	all.append_array(scene.response.squad.units.map(func(u): return u.body))
	for r in scene.cycles.rides: if r.out: all.append(r.body)
	for o in all:
		if o and o.freeze and o.has_meta("driven"):
			var d: Vector3 = t.b.global_position - o.global_position
			if d.length() < near and d.dot(flat) > 0.0 and absf(d.y) < 3.0 and (driver(o).get("v", Vector3.ZERO) as Vector3).dot(d.normalized()) > 0.8:
				near = d.length()
				from = o
	if from:
		_meet(t, from)

## A cyclist about to run into something at least as heavy: worked out before the two touch. Afterwards it is too late, for the solver kicks
## the car away within one tick and often does not even tell.
func _riders(dt: float) -> void:
	var heavy: Array = scene.traffic.wrecks + scene.traffic.loose.map(func(q): return q.body)
	if heavy.is_empty(): return
	for r: Cycles.Ride in scene.cycles.rides:
		if not r.out or r.v < 0.05 or not r.body.freeze: continue
		var at := r.body.global_position
		for b in heavy:
			if not is_instance_valid(b) or b.freeze or b.mass < r.body.mass * 0.7 or b.global_position.distance_squared_to(at) > 90.0: continue
			var s := Matter.of(b)
			var d: Vector3 = -b.global_basis.z * Vector3(1, 0, 1)
			if absf(b.global_position.y - at.y) > 2.0 or d.length() < 0.3: continue
			var to := at + r.dir * (r.v * dt * 2.0 + 0.04)
			var me := Vector2(0.27, 0.87)
			var it := Vector2(s.thin * 0.5, s.long * 0.5)
			if not Traffic._boxes(to, r.dir, me, b.global_position, d.normalized(), it) or (b.global_position - at).dot(r.dir) < 0.0: continue
			watch(b)
			var t: Track = null
			for x in on:
				if x.b == b: t = x
			if t == null: break
			t.was = b.linear_velocity
			_meet(t, r.body)
			b.sleeping = false
			t.was = b.linear_velocity
			t.old = [t.was, t.was]
			t.fresh = 0
			if r.out and r.body.freeze: r.v = 0.0
			break

## Somebody who drives along a lane has just touched this vehicle. Within that one tick the solver kicks it away, faster than
## the other comes after it, and then nobody touches it any more: so it is dealt with here, from how fast it was before.
func _touched(o: Node, b: RigidBody3D) -> void:
	if not is_instance_valid(b) or not is_instance_valid(o) or b.freeze or b.has_meta("driven") or not o is RigidBody3D:
		return
	if not o.freeze:             # a fallen bicycle, pushed against it by the next one
		if not _known.has(b.get_instance_id()) and o.mass < b.mass * 0.3:
			watch(b)
			if on.size() and on[-1].b == b:
				on[-1].was = Vector3.ZERO
				_handed_on(on[-1], b.linear_velocity, [o])
				on[-1].was = b.linear_velocity
				on[-1].old = [b.linear_velocity, b.linear_velocity]
				on[-1].fresh = 0
		return
	if not o.has_meta("driven"): return
	var t: Track = null
	if _known.has(b.get_instance_id()):
		for x in on:
			if x.b == b: t = x
	if t == null:                # it lay there asleep
		watch(b)
		if on.is_empty() or on[-1].b != b: return
		t = on[-1]
		t.was = Vector3.ZERO
	elif _tick - t.bumped < 4: return
	else: t.was = t.old[1]
	_meet(t, o)
	t.was = b.linear_velocity
	t.old = [t.was, t.was]
	t.fresh = 0

## Whoever drives along a lane is moved by hand, and to the solver that weighs more than a mountain: a bicycle would push a
## road roller down the street. So what happens between the two is worked out here, from what they weigh and how fast they are.
func _meet(t: Track, o: RigidBody3D) -> void:
	var b := t.b
	var who := driver(o)
	if who.is_empty():
		return
	var n := o.global_position - b.global_position
	n.y = 0.0
	if absf(n.dot(b.global_basis.z)) < absf(n.dot(b.global_basis.x)) * 0.6 and n.length() > 0.1:      # beside each other
		n = b.global_basis.x * signf(n.dot(b.global_basis.x))
	n = n.normalized()
	var closing := (t.was - who.v as Vector3).dot(n)
	if closing >= 0.4 or b.linear_velocity.length() > t.was.length():      # its own brakes still count
		b.linear_velocity = t.was    # as if the wall had not been there
	if closing < 0.4:
		if who.has("town") and b.mass > 0.3 and (who.v as Vector3).dot(-n) > 1.0:      # it has something at its bumper: nobody drives on like that
			who.town.hit_on = b
			who.stop.call()
		b.linear_velocity -= n * maxf(b.linear_velocity.dot(n) - (who.v as Vector3).dot(n), 0.0)
		return
	t.bumped = _tick
	var share := b.mass / (b.mass + o.mass)
	var gets := closing * share * 1.15
	b.linear_velocity -= n * closing * (1.0 - share) * 1.15
	t.was = b.linear_velocity
	bumps += 1
	scene.sfx.play("ball_hit_concrete", (b.global_position + o.global_position) * 0.5, clampf(-20.0 + closing * 2.5, -20.0, 0.0), 1.25, 0.15, 0.1)
	if gets > 1.6:
		loosen(o, n * gets)
	elif who.has("stop"):
		who.stop.call()

var bumps := 0

## Who drives this body: {v, free: lets go of it, stop: brakes}
func driver(o: RigidBody3D) -> Dictionary:
	if o.has_meta("unit"):
		var u: Squad.Unit = o.get_meta("unit")
		return {"v": u.dir * u.v, "free": func(): scene.response.squad.wreck(u, Vector3.ZERO, false), "stop": func(): u.v = 0.0}
	for i in scene.traffic.cars.size():
		var c: Traffic.Car = scene.traffic.cars[i]
		if c.body == o:
			return {"v": c.dir * c.v, "town": c, "free": func(): scene.traffic._wreck(scene.traffic.cars.find(c), Vector3.ZERO), "stop": func():
				c.v = 0.0
				c.shocked = maxf(c.shocked, 1.2)
				scene.traffic.honk.emit(c.pos)}
	for r: Cycles.Ride in scene.cycles.rides:
		if r.body == o and r.out:
			return {"v": r.dir * r.v, "free": func(): scene.cycles._wreck(r, Vector3.ZERO), "stop": func(): r.v = 0.0}
	for c in scene.country.cars:
		if c.body == o:
			return {"v": c.dir * c.v, "free": func(): scene.country._wreck(c), "stop": func(): c.shocked = 1.2}
	for l in scene.skyway.larks:
		if l.body == o:
			return {"v": l.v, "free": func(): scene.skyway.hit(l, Vector3.ZERO)}
	for r in scene.highway.riders:
		if r.body == o:
			return {"v": r.dir * r.v, "free": func(): scene.highway._wreck(r)}
	return {}

## It is knocked out of its lane.
func loosen(o: RigidBody3D, dv: Vector3) -> bool:
	var who := driver(o)
	if who.is_empty():
		return false
	var v: Vector3 = who.v
	who.free.call()
	o.linear_velocity = v + dv + Vector3(0, minf(dv.length() * 0.12, 1.5), 0)
	o.angular_velocity = Vector3(0, randf_range(-0.25, 0.25) * dv.length(), 0)
	watch(o)
	return true

# ---------------------------------------------------------------- landing

func _land(t: Track, v: Vector3, dv: float) -> void:
	landings += 1
	var b := t.b
	var row := t.s.row()
	var blow := b.mass * dv
	landed.emit(b, dv, blow)
	var at := b.global_position
	if row.sound != "":
		var loud := clampf(linear_to_db(clampf(blow / 40.0, 0.04, 1.0)), -26.0, 0.0)
		var pitch := clampf(1.35 - pow(b.mass, 0.33) * 0.28, 0.55, 1.4)      # heavy things sound deep
		scene.sfx.play("ball_hit_concrete" if row.sound == "metal" else row.sound, at, loud, pitch, 0.08, 0.12)
	if blow > 5.0:
		scene.fx.puff(at - Vector3(0, t.s.thin * 0.4, 0), clampf(sqrt(blow) * 0.28, 0.5, 3.0), 6)
	if row.crush > 0.0 and dv > 7.0:
		_buckle(b, v, (dv - 7.0) * 0.03 * row.crush)
	if blow > 4.0 and b.contact_monitor:
		var met := t.met
		for o in b.get_colliding_bodies():
			if not o in met: met.append(o)
		for hit in met:
			if not is_instance_valid(hit): continue
			if hit is Piece:
				hit.structure.hit(at, blow * 7.0, 0.0, hit)
			elif hit.has_meta("building"):
				scene.buildings._struck(hit, blow)
			elif hit.has_meta("rail"):
				scene.railway.hit(hit, blow)
	if blow > DENT and v.y < -9.0 and _dents_now <= 0.0 and at.y < City.height(at.x, at.z) + t.s.long and Land.shore(at.x, at.z) < -1.0:
		dents += 1
		_dents_now = 0.4
		var r := clampf(pow(blow, 0.33) * 0.42, 1.2, 3.4)
		var hole := Vector3(at.x, City.height(at.x, at.z) + 0.5, at.z)
		scene.terrain.carve(hole, r, true)
		scene.response.dent(hole, r)
		scene.add_trauma(clampf(blow / 400.0, 0.05, 0.3) * clampf(120.0 / maxf(at.distance_to(scene.cam.global_position), 1.0), 0.1, 1.0))

## The side it came down on is pressed in.
func _buckle(b: RigidBody3D, v: Vector3, much: float) -> void:
	var dir := (b.global_basis.inverse() * v).abs()
	var axis := dir.max_axis_index()
	var left: Vector3 = b.get_meta("buckled", Vector3.ONE)
	var now := left
	now[axis] = maxf(now[axis] * (1.0 - clampf(much, 0.0, 0.5)), 0.45)
	if now.is_equal_approx(left):
		return
	b.set_meta("buckled", now)
	var by := now / left
	for c in b.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			var s: BoxShape3D = c.shape.duplicate()
			s.size *= by
			c.shape = s
			c.position *= by
		elif c is MeshInstance3D:
			c.scale *= by
			c.position *= by

# ---------------------------------------------------------------- water

func _water(t: Track, v: Vector3, dt: float) -> void:
	var b := t.b
	var p := b.global_transform * t.s.middle
	var level := water_at(p)
	var up := b.global_basis.inverse() * Vector3.UP      # how tall it is the way it lies now
	var tall := maxf(absf(up.x) * t.s.long * 0.5 + absf(up.y) * t.s.thin + absf(up.z) * t.s.long * 0.5, 0.2)
	var deep := clampf((level - p.y + tall * 0.5) / tall, 0.0, 1.0) if level > -INF else 0.0
	if deep <= 0.0:
		if t.s.wet > 0.0 and level == -INF:
			t.s.wet = maxf(t.s.wet - dt, 0.0)
		return
	if t.s.wet <= 0.0 and v.y < -2.5 and level == City.SEA_Y and not t.block:
		scene._sea_splash(Vector3(p.x, level, p.z), clampf(-v.y / 9.0 * pow(b.mass, 0.25), 0.5, 3.0))
		t.grace = 10
		t.hit = Vector3.ZERO
	if t.s.wet == 0.0 and not t.block:
		b.angular_damp = maxf(b.angular_damp, 1.2)
	t.s.wet += dt
	var row := t.s.row()
	var full := t.s.density
	if row.soak > 0.0:           # the water runs in
		full = lerpf(minf(t.s.density * 1.8, 0.8), maxf(row.solid, t.s.density), clampf(t.s.wet / row.soak - 0.3, 0.0, 1.0))
	var lift := Matter.WATER / maxf(full, 0.05) * deep      # in weights of its own
	var wave := sin(_tick * 0.021 + p.x * 0.3 + p.z * 0.2) * 0.12
	var g := Matter.G
	b.sleeping = false
	# the pull of the water grows with the speed and is stronger on what is light for its size
	var thick := clampf(0.55 / maxf(t.s.behind, 0.05), 0.5, 6.0) * deep
	v.y += g * minf(lift + wave * deep, 4.0) * dt
	v *= 1.0 / (1.0 + thick * dt * (1.0 + v.length() * 0.18))
	b.linear_velocity = v
	if lift >= 0.9 or full < 1.0:
		afloat += 1
		if t.s.wet > 90.0 and v.length() < 0.4:      # it has drifted away for good
			t.s.wet = 0.001
	elif t.s.wet > 1.0 and not b.has_meta("sunk"):
		b.set_meta("sunk", true)
		sunk += 1
