extends SceneTree
## What the player saw that could not be true (C50): a bicycle that pushed a road roller, two fire engines in one another, cars
## that slid sideways to the kerb, water that vanished and came back, a road that broke long after the bomb.
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_real.gd -- --part=1
var fails := 0
var c: Node
var h: Hero
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok: fails += 1

func fresh(at: Vector3, hour := 12.0) -> void:
	if current_scene: current_scene.free()
	c = load("res://crossing.tscn").instantiate()
	c.city.hour = hour
	root.add_child(c)
	current_scene = c
	c.target = at
	for i in 8: await physics_frame
	c.city.speed = 0.0
	h = c.hero
	h.puppet = true

func secs(s: float) -> void:
	for i in int(s * 60.0): await physics_frame

func _initialize() -> void:
	create_timer(440.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(8)
	var part := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = int(a.substr(7))
	if part in [0, 1]: await weights()
	if part in [0, 2]: await kerbs()
	if part in [0, 3]: await holes()
	if part in [0, 4]: await engines()
	if part in [0, 5]: await parks()
	if part in [0, 6]: await wheel()
	if part in [0, 7]: await slab()
	if part in [0, 8]: await riders()
	if part in [0, 9]: await towed()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func sit_in(kind: String, at: Vector3, yaw: float) -> RigidBody3D:
	if h.car: h.get_out(true)
	var b := h.build(kind)
	b.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, 0.4, 0))
	b.reset_physics_interpolation()
	h.get_in(b, kind)
	return b

func weights() -> void:
	await fresh(Vector3(34, 0, 0))
	c.response.enabled = false
	h.enter()
	await secs(0.5)
	# a roller stands across the lane and the cycle lane
	var b := sit_in("roller", Vector3(36, 0, 3.6), 0.0)
	check("a road roller weighs what one weighs", b.mass > 10.0, "%.1f t, bicycle %.2f t, bus %.0f t" % [b.mass, c.cycles.rides[0].body.mass, Matter.LOAD.bus])
	await secs(1.5)
	var from := b.global_position
	var far := 0.0
	var near := 0
	for i in 60 * 80:
		if near > 60 * 8: break
		await physics_frame
		far = maxf(far, Vector2(b.global_position.x - from.x, b.global_position.z - from.z).length())
		for r in c.cycles.rides:
			if r.out and r.pos.distance_to(b.global_position) < 9.0: near += 1
		for k in c.traffic.cars:
			if not k.waiting and k.pos.distance_to(b.global_position) < 14.0: near += 1
	check("nobody pushes it away", far < 0.25 and near > 60, "%.2f m; somebody waited or passed close by for %.0f s" % [far, near / 60.0])
	# straight at it, without any brakes
	var lies: RigidBody3D
	for what in [["bicycle", 6.0], ["car", 9.0]]:
		from = b.global_position
		var o: RigidBody3D
		if what[0] == "bicycle":
			var r: Cycles.Ride = c.cycles.rides[0]
			r.out = true
			o = r.body
			r.dir = Vector3.RIGHT; r.v = what[1]; r.side = 0.0; r.body.visible = true
			for i in 60:
				if not o.freeze: break
				r.pos = from + Vector3(-5.0 + i * what[1] / 60.0, 0, 0)
				r.path = []
				r.gap = INF
				c.cycles.set_physics_process(false)
				c.cycles._move(r, 1.0)
				await physics_frame
			c.cycles.set_physics_process(true)
		else:
			var k: Traffic.Car = c.traffic.cars.filter(func(q): return q.kind in ["sedan", "hatch", "suv", "taxi"])[0]
			o = k.body
			if lies:             # the bicycle lies exactly between them
				lies.global_position = from + Vector3(-1.9, 0.35, 0.3)
				lies.linear_velocity = Vector3.ZERO
				await secs(0.3)
				from = b.global_position
			k.waiting = false; k.dir = Vector3.RIGHT; k.v = what[1]; k.pull = 0.0
			c.traffic.set_physics_process(false)
			for i in 60:
				if not o.freeze: break
				k.pos = from + Vector3(-8.0 + i * what[1] / 60.0, 0, 0)
				c.traffic._move(k)
				await physics_frame
			c.traffic.set_physics_process(true)
		var trace := []
		for i in 90:
			await physics_frame
			if i < 6 or i % 10 == 0 or b.linear_velocity.length() > 1.5: trace.append("%d: %s %.2f by %s" % [i, (b.global_position - from).snappedf(0.01), b.linear_velocity.length(), b.get_colliding_bodies().map(func(q): return "%s %.1ft fr%s v%.1f" % [c.forces.driver(q).get("v", "-") if q is RigidBody3D else q.name, q.mass if q is RigidBody3D else 0.0, q.freeze if q is RigidBody3D else true, q.linear_velocity.length() if q is RigidBody3D else 0.0])])
		var moved := Vector2(b.global_position.x - from.x, b.global_position.z - from.z).length()
		check("a %s runs into it" % what[0], not o.freeze and moved < 1.0, "%s, the roller moved %.2f m" % ["knocked out of its lane" if not o.freeze else "drove on", moved])
		if what[0] == "bicycle": lies = o
		if moved > 0.5: print("  ", "\n  ".join(trace))
	# and the other way round
	b = sit_in("semi", Vector3(-40, 0, 2.7), -PI * 0.5)
	var hit := 0
	h.stick = Vector2(0, 1)
	var was: int = c.forces.bumps
	var slow: Traffic.Car = c.traffic.cars.filter(func(q): return q.kind in ["sedan", "hatch", "suv", "taxi"] and q.body.freeze)[1]
	slow.waiting = false; slow.dir = Vector3.RIGHT; slow.pull = 0.0      # a car creeps along in front of it, whatever the traffic is like
	var way := []
	for i in 60 * 14:
		if slow.body.freeze and i < 60 * 8 and c.forces.bumps == was:
			slow.pos = Vector3(-14.0 + i / 60.0 * 2.0, 0, 2.7); slow.v = 2.0
			c.traffic._move(slow)
			c.traffic.set_physics_process(false)      # nobody else drives it off meanwhile
		else:
			c.traffic.set_physics_process(true)
		await physics_frame
		if i % 20 == 0 and i < 800: way.append("%.1f lorry %s v %.1f yaw %.2f touches %s | car %s in %s fr %s | bumps %d" % [i / 60.0, b.global_position.snappedf(0.1), b.linear_velocity.length(), b.global_rotation.y, b.get_colliding_bodies().map(func(q): return "%s %.1ft fr%s %s" % [q.get_meta("kind", q.name), q.mass, q.freeze, q.global_position.snappedf(0.1)] if q is RigidBody3D else str(q.name)), slow.body.global_position.snappedf(0.1), slow in c.traffic.cars, slow.body.freeze, c.forces.bumps - was])
	if c.forces.bumps == was or b.global_position.x < -10.0: print("  ", "\n  ".join(way))
	check("a big lorry clears its way", c.forces.bumps > was and b.global_position.x > -10.0, "%d bumps, came %.0f m" % [c.forces.bumps - was, b.global_position.x + 40.0])

func kerbs() -> void:
	await fresh(Vector3(34, 0, 0))
	c.response.enabled = false
	var last := {}
	var worst := 0.0
	var who := ""
	var parked := {}
	var bikes := 0.0
	for i in 60 * 150:
		await physics_frame
		for k in c.traffic.cars:
			if k.waiting: 
				last.erase(k)
				continue
			var at := Traffic.seat(k)
			if k.parked and k.pull > 1.5: parked[k] = true
			if last.has(k) and last[k][1] == k.dir:
				var d: Vector3 = at - last[k][0]
				var side: float = absf(d.dot(Traffic.right(k.dir)))
				var odd := side - absf(d.dot(k.dir)) * 0.6
				if d.length() < 1.0 and odd > worst:
					worst = odd
					who = "%s %s pull %.2f v %.2f" % [k.kind, at.round(), k.pull, k.v]
			last[k] = [at, k.dir]
	check("some stopped at the kerb", parked.size() >= 3, "%d" % parked.size())
	check("no car ever slides sideways", worst * 60.0 < 0.1, "%.2f m/s: %s" % [worst * 60.0, who])
	check("taxis still find people", c.traffic.fares + c.traffic.dropped > 0, "%d in, %d out" % [c.traffic.fares, c.traffic.dropped])

func holes() -> void:
	await fresh(Vector3(68, 0, 30))
	c.response.enabled = false
	var w: WaterMain = c.waters[City.R]
	var jump := 0.0
	var gone := 0
	var late := 0
	var cuts := [0]
	c.terrain.carved.connect(func(_a, _b): cuts[0] += 1)
	var levels := []
	for n in 4:
		c.detonate(Vector3(46 + n * 1.5, -n * 3.0, 2.4), 7.0)
		var y := {}
		var store := 0
		for i in 60 * 14:
			await physics_frame
			for p in w.pools:
				var id: int = p.mesh.get_instance_id()
				if y.has(id): jump = maxf(jump, p.mesh.position.y - y[id])
				y[id] = p.mesh.position.y
			if i > 40 and not y.is_empty() and w.pools.is_empty(): gone += 1
			if i == 60 * 2: store = hash(c.terrain.store.keys().map(func(k): return hash(c.terrain.store[k])))
			if i == 60 * 14 - 1 and store != hash(c.terrain.store.keys().map(func(k): return hash(c.terrain.store[k]))): late += 1
		levels.append(w.pools.map(func(p): return "%.1f" % p.mesh.position.y))
	check("there is one sheet of water in one hole", w.pools.size() == 1, str(levels))
	check("water never leaps up", jump < 0.02, "%.3f m in a tick" % jump)
	check("and never vanishes to come back", gone == 0, "%d ticks without" % gone)
	check("the ground breaks with the blast, not later", late == 0, "%d of 4 times" % late)

func engines() -> void:
	await fresh(Vector3(34, 0, 20))
	for p in [Vector3(50, 0, 20), Vector3(20, 0, -40), Vector3(-34, 0, 34)]:
		c.detonate(p, 6.0)
		await secs(2.0)
	var worst := 0.0
	var who := ""
	var still := {}
	var most := 0
	var stuck := 0.0
	var was := {}
	for i in 60 * 200:
		if worst > 0.0: break
		await physics_frame
		var all: Array = c.response.squad.units
		most = maxi(most, all.size())
		for u in all: stuck = maxf(stuck, u.stuck)
		if i % 5: continue
		for u in all:
			for o in all:
				if u.id < o.id and u.pos.distance_to(o.pos) < 12.0 and Traffic._boxes(u.pos, u.dir, Vector2(0.95, u.half - 0.1), o.pos, o.dir, Vector2(0.95, o.half - 0.1)):
					worst += 1.0 / 12.0
					who = ""
					for q in [u, o]: who += "%s %d %s %s was %s back %.1f over %.1f trail %d %s; " % [q.kind, q.state, q.pos.snappedf(0.01), q.dir.snappedf(0.01), was.get(q), q.back, q.over, q.trail.size(), q.why]
		for u in all: was[u] = [u.pos.snappedf(0.01), u.dir.snappedf(0.01)]
	check("many came", most >= 5 or worst > 0.0, "%d at once" % most)
	check("no two of them ever stand in one another", worst == 0.0, "%.1f s: %s" % [worst, who])
	var arrived: int = c.response.squad.units.filter(func(u): return u.state == Squad.STAND).size()
	print("  standing %d, driving %d" % [arrived, c.response.squad.units.size() - arrived])

## Nobody walks through the slow exercise in the park.
func parks() -> void:
	var m := (Vector3(City.PARKS[2].x, 0, City.PARKS[2].y) + Vector3(0.5, 0, 0.5)) * City.BLOCK
	var g: Array = []
	for t in [[6.6, "taichi"], [20.0, "dance"]]:
		await fresh(m, t[0])
		var best := INF
		for q in Daily.groups:
			if q[2][0] == t[1] and q[0].distance_to(m) < best:
				best = q[0].distance_to(m)
				g = q
		c.target = g[0]
		c.response.enabled = false
		var through := {}
		var close := {}
		var outside := {}
		var rang := 0
		for i in 60 * 50:
			await physics_frame
			if not g in c.daily.rings: continue
			rang += 1
			if rang < 240: continue
			for p in c.people.list:
				if not p.on_ground() or p.duty: continue
				var d := Vector2(p.pos.x - g[0].x, p.pos.z - g[0].z).length()
				if not p.node.visible or p.spot and p.spot.at.distance_to(g[0]) < g[1] + 0.5: outside.erase(p)
				if d > g[1] + 0.5 and p.node.visible: outside[p] = true
				if d < g[1] - 0.9 and outside.has(p): through[p] = "%s %s act=%s dest=%d d=%.1f v=%s" % [p.state, p.pos.round(), p.spot.act if p.spot else "-", p.dest, d, p.dir.round()]
				elif d < g[1] + 6.0: close[p] = true
		check("they are at it: " + t[1], rang > 600, "%d s" % (rang / 60))
		check("nobody walks through them", through.is_empty(), "%d did, %d passed near %s" % [through.size(), close.size(), through.values()])

## The wheel: the eye looks where the car goes, not where the mouse goes.
func wheel() -> void:
	await fresh(Vector3(0, 0, 60))
	c.response.enabled = false
	h.enter()
	h.on = true
	await secs(0.5)
	var b := sit_in("sedan", Vector3(2.7, 0, 60), 0.0)
	h.stick = Vector2(0, 1)
	var cam: Camera3D = c.cam
	for inside in [false, true]:
		if h.inside != inside: h.look_from()
		await secs(1.0)
		var worst := 0.0
		var wag := 0.0
		var last := -cam.global_basis.z
		for i in 60 * 4:
			h.stick = Vector2(0.5 if i % 120 < 60 else -0.5, 0.5)
			var e := InputEventMouseMotion.new()
			e.relative = Vector2(90, 40)
			h.takes(e)
			await physics_frame
			await process_frame
			var f := -b.global_basis.z
			var l := -cam.global_basis.z
			worst = maxf(worst, Vector2(f.x, f.z).angle_to(Vector2(l.x, l.z)) if absf(Vector2(f.x, f.z).angle_to(Vector2(l.x, l.z))) > worst else 0.0)
			wag = maxf(wag, l.angle_to(last))
			last = l
		check("%s: looks ahead" % ("from the seat" if inside else "from behind"), absf(worst) < 0.7 and wag < 0.12, "off by %.2f, turns %.3f a tick" % [worst, wag])
		var d := cam.global_position.distance_to(b.global_position)
		check("  and is where it should be", d < 2.0 if inside else d > 4.0, "%.1f m" % d)
	h.get_out(true)
	await secs(0.3)
	check("the bodywork is back when it gets out", (b.get_node("Look") as Node3D).visible)

## A flat slab drops in front of a car: the driver brakes, he does not push it down the street.
func slab() -> void:
	await fresh(Vector3(68, 0, 30))
	c.response.enabled = false
	await secs(4.0)
	var car: Traffic.Car
	for i in 1200:
		await physics_frame
		for k in c.traffic.cars:
			if not k.waiting and not k.path[0].has("turn") and k.along() < -42.0 and k.along() > -52.0 and k.v > 6.0 and k.why == "":
				car = k
				break
		if car: break
	check("a car drives along", car != null)
	if car == null: return
	var b := RigidBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 0.34, 1.3)
	var cs := CollisionShape3D.new()
	cs.shape = box
	b.add_child(cs)
	c.add_child(b)
	Matter.make(b, "concrete", 1.07)
	b.contact_monitor = true
	b.max_contacts_reported = 6
	b.global_position = car.pos + car.dir * 5.0 + Vector3(0, 0.3, 0)
	b.linear_velocity = car.dir * 4.0
	b.reset_physics_interpolation()
	c.forces.watch(b)
	await secs(0.5)
	var from := b.global_position
	var fast := 0.0
	for i in 60 * 10:
		await physics_frame
		if i > 90: fast = maxf(fast, b.linear_velocity.length())
	check("nobody pushes a slab down the street", from.distance_to(b.global_position) < 10.0 and fast < 3.0, "%.1f m, %.1f m/s, %.2f t" % [from.distance_to(b.global_position), fast, b.mass])
	b.queue_free()
	await secs(1.0)

## A cyclist runs into cars that nobody drives any more: wide awake or fast asleep, from behind and from the side.
func riders() -> void:
	await fresh(Vector3(34, 0, 0))
	c.response.enabled = false
	c.cycles.set_physics_process(false)
	c.traffic.set_physics_process(false)
	for k in c.traffic.cars: k.body.global_position.y = -60.0
	for r in c.cycles.rides: c.cycles._hide(r)
	for how in [["awake, from behind", false, 0.0], ["asleep, from behind", true, 0.0], ["awake, in the side", false, PI * 0.5], ["asleep, in the side", true, PI * 0.5], ["with another bicycle in between", true, 0.0]]:
		var b: RigidBody3D = c._car(Vector3(36, 0.3, 0), -PI * 0.5 + how[2], Color.RED)
		while not b.get_meta("kind") in ["sedan", "hatch", "taxi"]:
			b.free()
			c.props.pop_back()
			b = c._car(Vector3(36, 0.3, 0), -PI * 0.5 + how[2], Color.RED)
		b.remove_meta("driven")
		c.traffic.wrecks.append(b)
		await secs(2.0)
		for i in 60 * 6:
			if how[1] == b.sleeping or not how[1]: break
			b.sleeping = true
			await physics_frame
		var from := b.global_position
		var r: Cycles.Ride = c.cycles.rides[0]
		r.out = true
		r.dir = Vector3.RIGHT; r.side = 0.0; r.path = []; r.v = 5.5
		r.body.visible = true
		var o: RigidBody3D = r.body
		r.pos = from - Vector3(6, 0, 0)
		var lies: RigidBody3D
		if how[0].begins_with("with"):      # the one before fell over right behind it
			r.pos = from - Vector3(3.1, 0, 0)
			c.cycles._move(r, 1.0)
			c.cycles._wreck(r, Vector3.ZERO)
			lies = o
			await secs(1.5)
			from = b.global_position
			r.out = true
			r.body.visible = true
			r.v = 5.5
			o = r.body
			r.pos = from - Vector3(9, 0, 0)
		var worst := 0.0
		for i in 60 * 5:         # keeps pedalling as hard as it can
			if o.freeze:
				r.v = move_toward(r.v, 5.5, 1.6 / 60.0)
				r.pos += r.dir * r.v / 60.0
				c.cycles._move(r, 1.0)
			await physics_frame
			worst = maxf(worst, Vector2(b.global_position.x - from.x, b.global_position.z - from.z).length())
		check("a bicycle does not push a car away: " + how[0], worst < 0.5, "%.1f t, moved %.2f m, the bicycle %s" % [b.mass, worst, "stopped" if o.freeze else "fell over"])
		c.cycles._hide(r)
		c.props.erase(b)
		c.traffic.wrecks.erase(b)
		b.free()
		for x in [o, lies]:
			if is_instance_valid(x) and x != r.body:
				c.traffic.wrecks.erase(x)
				x.free()
		await secs(0.3)
	# and on its real way through the town it sees the wreck in the cycle lane
	c.cycles.set_physics_process(true)
	c.traffic.set_physics_process(true)
	var w: RigidBody3D
	while w == null or not w.get_meta("kind") in ["sedan", "hatch", "taxi"]:
		if w: w.free(); c.props.pop_back()
		w = c._car(Vector3(34, 0.3, Cycles.E), PI * 0.5, Color.RED)
	w.remove_meta("driven")
	c.traffic.wrecks.append(w)
	await secs(2.0)
	var at := w.global_position
	var came := 0
	var far := 0.0
	var met := {}
	for i in 60 * 60:
		await physics_frame
		far = maxf(far, Vector2(w.global_position.x - at.x, w.global_position.z - at.z).length())
		for r in c.cycles.rides:
			if r.out and r.pos.distance_to(at) < 9.0 and absf(r.pos.z - at.z) < 1.5 and not met.has(r): met[r] = true
		if i % 600 == 0 and met.size() < 3:      # one more on its way there
			var r: Cycles.Ride = c.cycles.rides[i / 600 % c.cycles.rides.size()]
			if not r.out or not met.has(r):
				r.dir = Vector3.RIGHT
				r.at = Vector3(68, 0, 0)
				r.pos = Vector3(20, 0, Cycles.E)
				r.s = 0.0
				r.side = 0.0; r.still = 0.0; r.v = 4.0; r.state = Cycles.RIDE; r.walker = null
				r.path = [{"p": r.pos, "d": r.dir, "len": 68.0 - 20.0 - 10.0}]
				r.out = true
				r.body.visible = true
				c.cycles._place(r)
				c.cycles._move(r, 1.0)
		came = met.size()
		if came >= 3 and i > 60 * 40: break
	check("cyclists go round a wreck in their lane", far < 0.3 and came > 0, "%d came, it moved %.2f m" % [came, far])

## The works crews clear the street, but not the car the child sits in.
func towed() -> void:
	await fresh(Vector3(34, 0, 0))
	h.enter()
	await secs(0.3)
	var b := sit_in("digger", Vector3(40, 0, 3), 0.0)
	var w: RigidBody3D = c._car(Vector3(30, 0.3, 3), 0.0, Color.RED)
	w.remove_meta("driven")
	c.traffic.wrecks.append(w)
	var n := Response.Incident.new()
	n.at = Vector3(36, 0, 0)
	var junk: Array = c.response.repair._junk(n)
	check("the works crews tow away a wreck, but never the child's digger", w in junk and not b in junk, "%d things to clear" % junk.size())
	# a car of the traffic that touches it is taken away to another place: that must not hurl it through the town
	var jolt := 0.0
	c.traffic.set_physics_process(false)
	for o: Traffic.Car in c.traffic.cars.slice(0, 6):
		b.global_transform = Transform3D(Basis(Vector3.UP, 0.0), Vector3(40, 0.05, 3))
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		o.dir = Vector3.RIGHT
		o.pull = 0.0
		o.pos = Vector3(40 - 1.1 - 2.15, 0, 3)      # right beside it, and away past it
		c.traffic._move(o)
		for k in 2: await physics_frame
		o.body.freeze = true         # still the traffic's
		c.traffic._move(o)
		await physics_frame
		var was := b.linear_velocity.length()
		o.body.freeze = true
		o.pos = Vector3(584, 0, 30)
		c.traffic._move(o)
		for k in 20:
			await physics_frame
			jolt = maxf(jolt, b.linear_velocity.length() - was)
	check("a car that is taken away does not hurl what it touched", jolt < 1.5, "%.2f m/s faster" % jolt)
	c.traffic.set_physics_process(true)
	# and it gets away from the hole it has dug itself, whichever way it turns
	c.response.enabled = false
	var stuck := []
	for k in 6:
		var last := b
		b = sit_in("digger", Vector3([-20, 2, 24, 46, 136, 70][k], 0, 3), PI * 0.5)      # where the way out is a street
		h.left.erase(last)
		c.props.erase(last)
		last.queue_free()
		await secs(0.5)
		h.tool = true
		await secs(5.5)
		h.tool = false
		await secs(1.5)
		var to := b.global_transform * (Vector3(0, 0, -12).rotated(Vector3.UP, [-1.3, -0.8, -0.3, 0.3, 0.8, 1.3][k]))
		var near := INF
		for i in 60 * 14:
			var way := (to - b.global_position).slide(Vector3.UP)
			near = minf(near, way.length())
			if near < 2.5: break
			var turn := wrapf(atan2(-way.x, -way.z) - Hero.yaw_of(b), -PI, PI)
			h.stick = Vector2(clampf(-turn * 2.0, -1, 1), 0.35 if absf(turn) > 0.6 else 0.9)
			await physics_frame
		h.stick = Vector2.ZERO
		if near >= 2.5: stuck.append([k, snappedf(near, 0.1), b.global_position.snappedf(0.1)])
	check("a digger climbs out of its own hole", stuck.is_empty(), str(stuck))
