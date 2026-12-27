extends SceneTree
## The airport and everything that flies (C15).
##   godot --headless --path . --fixed-fps 60 --script res://tests/test_airport.gd
## Three parts: `-- --part=1` (its day, the way there), `2` (bombs on the ground), `3` (hit in the air).
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh(hour: float) -> Node:
	var old := current_scene
	if old:
		old.free()
	var c: Node = load("res://crossing.tscn").instantiate()
	c.city.hour = hour
	root.add_child(c)
	current_scene = c
	for i in 8: await physics_frame
	c.response.enabled = false
	return c

func wait(sec: float) -> void:
	for i in roundi(sec * 60): await physics_frame

func _initialize() -> void:
	create_timer(170.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(5)
	var args := OS.get_cmdline_user_args()
	var all := not (args.has("--part=1") or args.has("--part=2") or args.has("--part=3"))
	if all or "--part=1" in args: await the_day()
	if all or "--part=2" in args: await on_the_ground()
	if all or "--part=3" in args: await in_the_air()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func ours() -> Array:
	return City.buildings.filter(func(b): return b.works in [Works.TERMINAL, Works.ATC, Works.HANGAR] or b.pos.z > 440.0)

func the_day() -> void:
	var c := await fresh(10.0)
	var a: Airport = c.airport
	var made := []
	for b: City.Building in ours():
		if b.works in [Works.TERMINAL, Works.ATC, Works.HANGAR] and not Land.AQUA.has_point(Vector2(b.pos.x, b.pos.z)):      # the aquarium's hall is built like a terminal
			made.append(c.buildings.promote(b))
	await wait(1.5)
	check("terminal, tower and hangars stand by themselves", made.size() == 6 and made.all(func(s): return s.dynamic.is_empty() and s.broken_count == 0), str(made.map(func(s): return "%s %d/%d" % [Works.NAMES[s.works], s.dynamic.size(), s.pieces.size()])))
	var sea := 0
	for x in range(int(Airport.WEST), int(Airport.EAST), 20):
		for z: float in [-18.0, 18.0]:
			if absf(City.height(x, Airport.RWY_Z + z)) > 0.05: sea += 1
	check("the runway is flat and 840 m long", sea == 0 and Airport.EAST - Airport.WEST >= 700.0)
	# ten minutes of it, with nothing else going on
	a.set_physics_process(false)
	var two := 0
	var low := 0
	var inside := {}
	var close := {}
	var jump := 0.0
	var spin := 0.0
	var steep := 0.0
	var on_cart := {}
	var held := 0.0
	var states := {}
	var was := {}
	var sunk := INF
	for i in 60 * 600:
		a._physics_process(1.0 / 60.0)
		if i % 6 != 0:
			continue
		var on := 0
		for p in a.fleet:
			if p.state == Airport.AWAY:
				was.erase(p)
				continue
			if not states.has(p): states[p] = {}
			states[p][p.state] = true
			held = maxf(held, p.waiting)
			if absf(p.pos.z - Airport.RWY_Z) < 21.0 and p.pos.x > Airport.WEST and p.pos.x < Airport.EAST and p.pos.y < 15.0: on += 1
			if p.pos.y < maxf(City.height(p.pos.x, p.pos.z), 0.0) - 0.01 or (p.flying() and Land.height(p.pos.x, p.pos.z) > p.pos.y - 5.0 and p.pos.y > 5.0): low += 1
			if p.state != Airport.GATE and was.has(p):
				jump = maxf(jump, was[p][0].distance_to(p.pos) / 0.1 - p.v)
				spin = maxf(spin, absf(wrapf(was[p][1] - p.head, -PI, PI)) / 0.1)
			was[p] = [p.pos, p.head]
			steep = maxf(steep, maxf(absf(p.pitch), absf(p.roll) * 0.6))
			var k: Dictionary = Aircraft.KINDS[p.kind]
			var t: Transform3D = p.node.global_transform
			for q: Vector3 in [Vector3(0, k.axis, k.nose), Vector3(0, k.axis, k.nose + k.len), Vector3(k.half, k.axis, k.le + k.sweep), Vector3(-k.half, k.axis, k.le + k.sweep), Vector3.ZERO]:
				var w := t * q
				var b := City.building_at(w.x, w.z, 0.0)
				if b and w.y < b.pos.y + b.size().y: inside["%s in %s" % [p.kind, Works.NAMES[b.works]]] = true
				if p.state == Airport.ROLL or p.state == Airport.LANDED: sunk = minf(sunk, w.y)
			for o in a.fleet:
				if o != p and o.state != Airport.AWAY and absf(o.pos.y - p.pos.y) < 10.0 and o.pos.distance_to(p.pos) < 27.0:
					close["%d %d" % [p.stand, o.stand]] = [p.state, o.state, p.pos, o.pos]
			if i % 30 == 0:
				for v in a.carts:
					if v.what in ["tug", "crew"]: continue
					var q: Vector3 = p.node.to_local(v.node.position)
					if absf(q.x) < k.r + 0.6 and q.z > k.nose and q.z < k.nose + k.len * 0.75: on_cart["%s %d state %d" % [v.what, p.stand, p.state]] = true
		if on > 1:
			two += 1
	check("aircraft land and take off", a.landings >= 4 and a.takeoffs >= 4, "%d landed, %d left in ten minutes" % [a.landings, a.takeoffs])
	var whole := 0
	for p in states:
		if [Airport.FINAL, Airport.LANDED, Airport.GATE, Airport.PUSH, Airport.TAXI, Airport.ROLL, Airport.CLIMB].all(func(s): return states[p].has(s)): whole += 1
	check("they land, taxi, park, are pushed back and leave again", whole >= 2, "%d all the way round" % whole)
	check("never two on the runway", two == 0, "%d" % two)
	check("never below the ground", low == 0 and sunk > -0.01, "%d, lowest part %.2f m" % [low, sunk])
	check("never through a building", inside.is_empty(), str(inside.keys()))
	check("never into each other", close.is_empty(), str(close))
	check("they move smoothly", jump < 2.0 and spin < 0.6, "%.2f m/s, %.2f rad/s" % [jump, spin])
	check("and fly like airliners", steep < 0.32, "%.2f" % steep)
	check("the vehicles go round them", on_cart.is_empty(), str(on_cart.keys()))
	check("nobody waits for ever", held < 150.0 and a.fleet.all(func(p): return p.state != Airport.ORBIT), "%.0f s" % held)
	check("there is something in the sky", a.planes().size() > 0, "%d" % a.planes().size())
	# at night nobody but the freight
	c.city.hour = 1.0
	var before: int = a.takeoffs
	for i in 60 * 200:
		a._physics_process(1.0 / 60.0)
	check("quiet at night", a.takeoffs - before <= 4, "%d" % (a.takeoffs - before))
	a.set_physics_process(true)
	# a car from the city drives there
	c.city.hour = 12.0
	var k: Country = c.country
	var gate: Dictionary = k.gates.filter(func(g): return g.road.name == "airport causeway")[0]
	var slot: Country.Slot
	for s in k.slots:
		if s.b == Airport.halls[0].seed - 1 and s.car == null: slot = s
	var body: RigidBody3D = k.make_car.call(Vector3(204, 0, 330), 0.0, Traffic.COLS[0])
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	k.take(body, 8.0, slot, gate)
	var car: Country.Auto = k.cars[-1]
	for i in 60 * 110:
		await physics_frame
		if car.state == Country.PARKED: break
	check("a car drives to the terminal", car.state == Country.PARKED and car.pos.distance_to(slot.at) < 1.0, "at %.0f %.0f" % [car.pos.x, car.pos.z])

func on_the_ground() -> void:
	var c := await fresh(11.0)
	var a: Airport = c.airport
	var coming: Airport.Flight = a.fleet[2]
	check("one is coming in", coming.state == Airport.FINAL)
	c.detonate(Vector3(825, 0.5, Airport.RWY_Z), 11.0)
	await wait(3.0)
	check("a bomb on the runway closes it", a.closed)
	var gone := 0
	for m in a._marks.values(): gone += m[1].filter(func(q): return q.size() > 4).size()
	check("the paint goes with the asphalt", gone > 5, "%d" % gone)
	await wait(12.0)
	check("the one coming in goes round", coming.state in [Airport.AROUND, Airport.ORBIT] and coming.pos.y > 20.0, "state %d, %.0f m up" % [coming.state, coming.pos.y])
	var before: int = a.takeoffs
	# a bomb beside one at the terminal
	var p: Airport.Flight = a.fleet[3]
	c.detonate(p.pos + Vector3(3, 0.5, 2), 7.0)
	await wait(1.0)
	check("a bomb breaks an airliner into pieces", p.state == Airport.GONE and a.loose.size() >= 5, "%d pieces" % a.loose.size())
	check("and they burn", c.fires.list.size() > 0 if "list" in c.fires else not c.fires.near(p.pos, 40.0).is_empty())
	await wait(6.0)
	var under: int = a.loose.filter(func(b): return is_instance_valid(b) and b.global_position.y < -14.0).size()
	check("the pieces lie on the ground", under == 0, "%d fell through" % under)
	check("nobody leaves a closed airport", a.takeoffs == before)
	var hangar := City.buildings.filter(func(b): return b.works == Works.HANGAR)[0] as City.Building
	c.detonate(Airport.tower.pos + Vector3(0, 1, 0), 11.0)
	c.detonate(hangar.pos + Vector3(0, 1, 15), 11.0)
	c.detonate(Airport.halls[0].pos + Vector3(10, 1, 10), 11.0)
	await wait(8.0)
	var t: Structure = c.buildings.real.get(Airport.tower)
	var down: int = t.pieces.filter(func(q): return not is_instance_valid(q) or q.released).size() if t else 0
	check("the tower falls", t != null and down > t.pieces.size() / 2, "%d parts" % down)
	check("the terminal and the hangar are damaged", [hangar, Airport.halls[0]].all(func(b): return c.buildings.real.has(b) and c.buildings.real[b].pieces.any(func(q): return not is_instance_valid(q) or q.released)))
	# the hole is filled in: it opens again
	for q in a.loose.duplicate():
		if is_instance_valid(q): q.free()
	a.loose.clear()
	c.terrain.fill(Vector3(825, 0.0, Airport.RWY_Z), 24.0, 0.0)
	Airport.tower = null
	await wait(4.0)
	check("mended, it opens again", not a.closed)

func in_the_air() -> void:
	var c := await fresh(12.0)
	var a: Airport = c.airport
	var hits := []
	a.crash = func(at: Vector3, r: float) -> void:
		hits.append(at)
		c.detonate(at, r)
	var p: Airport.Flight = a.fleet[2]
	c.detonate(p.pos + Vector3(0, -6, 0), 7.0)
	await wait(0.2)
	check("a hit airliner falls", p.state == Airport.FALLING)
	var s := 0.0
	while p.state == Airport.FALLING and s < 40.0:
		await wait(0.5)
		s += 0.5
	check("and crashes", p.state == Airport.GONE and hits.size() == 1 and hits[0].y < 40.0, "after %.0f s at %s" % [s, hits])
	check("in pieces", a.loose.size() >= 5)
	check("it is no longer among those in the air", not a.planes().has(p.node))
	var n: int = a.planes().size()
	a.shoot_down(a.cub)
	s = 0.0
	while a.cub.state == Airport.FALLING and s < 40.0:
		await wait(0.5)
		s += 0.5
	check("the little one too", a.cub.state == Airport.GONE and hits.size() == 2 and n > 0, "%.0f s" % s)
	check("the jets have a runway to start from", c.terrain.solid_at(a.scramble_from() + Vector3(0, -1, 0)))
	c.depths.wake_one(0, Vector3(102, 0, 60))
	s = 0.0
	while (c.war._target(Vector3.ZERO).is_empty() or not a.lend_runway(0.0)) and s < 90.0:
		await wait(0.5)
		s += 0.5
	c.war._jets.clear()
	c.war._new_jets(true)
	var jet: Array = c.war._jets[0]
	check("they stand on it", jet[5] != null and jet[0].position.y < 2.0 and absf(jet[0].position.z - Airport.RWY_Z) < 15.0, str(jet[0].position))
	var low := 0
	var jump := 0.0
	var was: Vector3 = jet[0].position
	for i in 60 * 24:
		await physics_frame
		if not is_instance_valid(jet[0]) or jet[4]: break
		low += 1 if jet[0].position.y < 2.0 else 0
		jump = maxf(jump, jet[0].position.distance_to(was))
		was = jet[0].position
	check("they roll, climb and attack without a jump", low > 240 and jump < 3.2 and jet[4], "%d ticks on the ground, %.2f m at most in a tick, attacked %s" % [low, jump, jet[4]])
