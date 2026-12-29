extends SceneTree
## One rule for what things are made of (C49): heavy and light, thick and thin, high and low, what swims and what sinks.
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_matter.gd
## `-- --part=1` (a bare floor), `2` (in the city and in the sea).
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func _initialize() -> void:
	create_timer(400.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(4)
	var args := OS.get_cmdline_user_args()
	if not "--part=2" in args: await bare()
	if not "--part=1" in args: await city()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func thing(on: Node, size: Vector3, what: String, at: Vector3, mass := 0.0) -> RigidBody3D:
	var b := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	Matter.make(b, what, mass)
	b.position = at
	on.add_child(b)
	return b

## What forces.gd does in the city for everything that flies.
func air(w: Node) -> void:
	for b in w.get_children():
		if b is RigidBody3D: Matter.sail(b, b.linear_velocity.length(), Matter.of(b).behind)

func bare() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var floor_ := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(400, 2, 400)
	floor_.add_child(cs)
	floor_.position.y = -1.0
	w.add_child(floor_)
	await physics_frame
	var slab := thing(w, Vector3(3, 0.3, 3), "concrete", Vector3(0, 60, 0))
	var thin := thing(w, Vector3(3, 0.05, 3), "sheet", Vector3(10, 60, 0))
	var cube := thing(w, Vector3(1, 1, 1), "stone", Vector3(20, 60, 0))
	var pad := thing(w, Vector3(1, 0.2, 1), "cloth", Vector3(30, 60, 0))
	check("the size gives the weight", absf(slab.mass - 6.21) < 0.1 and thin.mass < 0.2 and cube.mass > 2.0, "slab %.2f t, tin %.2f t, stone %.2f t" % [slab.mass, thin.mass, cube.mass])
	var fat := thing(w, Vector3(3, 0.6, 3), "concrete", Vector3(-90, 1, 0))
	check("twice as thick is twice as heavy", absf(fat.mass - slab.mass * 2.0) < 0.05 and Matter.of(fat).behind > Matter.of(slab).behind * 1.5 and Matter.yields(fat) < Matter.yields(slab), "%.1f t" % fat.mass)
	var down := {}
	for i in 60 * 25:
		air(w)
		await physics_frame
		for b in [slab, thin, cube, pad]:
			if not down.has(b) and b.position.y < 1.2: down[b] = i / 60.0
		if down.size() == 4: break
	check("what is thin and light falls slowly", down.size() == 4 and absf(down[slab] - down[cube]) < 0.25 and down[thin] > down[slab] * 1.3 and down[pad] > down[thin], "stone %.1f s, slab %.1f s, tin %.1f s, cushion %.1f s" % [down.get(cube, 0), down.get(slab, 0), down.get(thin, 0), down.get(pad, 0)])
	check("the higher, the faster it arrives", Matter.arrives(5.0, 1.0) < Matter.arrives(20.0, 1.0) and absf(Matter.arrives(20.0, 9.0) - 19.8) < 1.0, "5 m: %.1f, 20 m: %.1f, 80 m: %.1f m/s" % [Matter.arrives(5.0, 1.0), Matter.arrives(20.0, 1.0), Matter.arrives(80.0, 1.0)])
	# the same push
	var far := {}
	var list := []
	for k in [["concrete", Vector3(3, 0.3, 3)], ["car", Vector3(1.85, 1.2, 4.3)], ["sheet", Vector3(2, 0.1, 2)], ["stone", Vector3(1.6, 1.6, 1.6)]]:
		var b := thing(w, k[1], k[0], Vector3(-60, 1.2, list.size() * 14.0 - 20.0))
		list.append([k[0], b])
	await physics_frame
	for q in list: Matter.push(q[1], Vector3(0.7, 0.7, 0), 12.0)
	for i in 60 * 6:
		air(w)
		await physics_frame
	for q in list: far[q[0]] = q[1].position.x + 60.0
	check("a blast throws the light ones further", far["car"] > far["concrete"] and far["concrete"] > far["stone"], str(far))
	var ball := thing(w, Vector3(0.6, 0.6, 0.6), "rubber", Vector3(60, 8, 0))
	var clod := thing(w, Vector3(0.6, 0.6, 0.6), "earth", Vector3(66, 8, 0))
	var top := [0.0, 0.0]
	for i in 60 * 5:
		await physics_frame
		if i > 90:
			top[0] = maxf(top[0], ball.position.y)
			top[1] = maxf(top[1], clod.position.y)
	check("rubber bounces, earth does not", top[0] > 1.6 and top[1] < 0.8, str(top))
	w.free()

func city() -> void:
	var c: Node = load("res://crossing.tscn").instantiate()
	c.city.hour = 11.0
	root.add_child(c)
	current_scene = c
	c.target = Vector3(10, 0, 330)
	for i in 8: await physics_frame
	c.city.speed = 0.0
	c.response.enabled = false
	var f: Forces = c.forces
	# into the sea, far from everything
	var at := Vector3(-120, 0, 420)
	while Land.shore(at.x, at.z) < 30.0 or c.terrain.solid_at(at + Vector3(0, -6, 0)): at.z += 10.0
	var swim := {}
	for k in [["wood", Vector3(2, 0.3, 0.3)], ["stone", Vector3(1, 1, 1)], ["car", Vector3(1.85, 1.2, 4.3)], ["plastic", Vector3(1, 1, 1)], ["steel", Vector3(0.3, 0.3, 4)]]:
		var b := thing(c, k[1], k[0], at + Vector3(swim.size() * 9.0, 9.0, 0))
		c.props.append(b)
		swim[k[0]] = b
	for i in 60 * 5: await physics_frame
	var y5 := {}
	for k in swim: y5[k] = snappedf(swim[k].global_position.y, 0.1)
	check("wood, plastic and an empty car swim; stone goes down", y5["wood"] > -2.0 and y5["plastic"] > -2.0 and y5["car"] > -2.5 and y5["stone"] < -4.0, str(y5))
	for i in 60 * 25: await physics_frame
	var y30 := {}
	for k in swim: y30[k] = snappedf(swim[k].global_position.y, 0.1)
	check("the car fills up and goes down, the wood does not", y30["car"] < -4.0 and y30["wood"] > -2.0 and y30["steel"] < -3.0, str(y30))
	var calm: Vector3 = swim["wood"].linear_velocity
	check("it lies quietly on the waves", calm.length() < 1.0 and f.afloat >= 2, "%.2f m/s, %d afloat" % [calm.length(), f.afloat])
	# cars from low and from high
	var place := Vector3(30, 0, 338)
	for x in range(-140, 200, 6):
		if City.building_at(x, 338.0, 9.0) == null and Land.shore(x, 338.0) < -12.0 and City.ground_kind(Vector3(x, 0, 338)) == 2:
			place = Vector3(x, 0, 338)
			break
	Fleet.force = "sedan"
	var low: RigidBody3D = c._car(place + Vector3(0, 2.5, 0), 0.0, Color.RED)
	var high: RigidBody3D = c._car(place + Vector3(0, 45, -9), 0.0, Color.BLUE)
	Fleet.force = ""
	for b in [low, high]: b.remove_meta("driven")
	check("a car weighs what a car weighs", low.mass > 0.15 and low.mass < 2.5, "%.2f t" % low.mass)
	for i in 60 * 6: await physics_frame
	var a: Vector3 = low.get_meta("buckled", Vector3.ONE)
	var b: Vector3 = high.get_meta("buckled", Vector3.ONE)
	check("the higher it falls, the flatter it gets", a.x * a.y * a.z > 0.93 and b.x * b.y * b.z < 0.8, "%.2f and %.2f of its size" % [a.x * a.y * a.z, b.x * b.y * b.z])
	# something really heavy
	var was := f.dents
	var block := thing(c, Vector3(2, 2, 2), "stone", place + Vector3(14, 50, 0))
	c.props.append(block)
	for i in 60 * 6: await physics_frame
	check("a heavy block from high up dents the ground", f.dents > was, "%d, %.0f t" % [f.dents - was, block.mass])
	# asleep on a floor that goes away
	var deck := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(4, 0.4, 4)
	deck.add_child(plate)
	deck.position = place + Vector3(-14, 9, 0)
	c.add_child(deck)
	var nap := thing(c, Vector3(1, 1, 1), "wood", deck.position + Vector3(0, 0.75, 0))
	c.props.append(nap)
	for i in 60 * 3: await physics_frame
	nap.sleeping = true
	deck.queue_free()
	for i in 60 * 9: await physics_frame
	check("nothing goes on sleeping in the air", nap.global_position.y < 4.0, "%.1f m up" % nap.global_position.y)
	# people
	c.target = Vector3.ZERO
	for i in 60 * 3: await physics_frame
	var who: Array = c.people.list.filter(func(p):      # under the open sky, with no roof beside them to land on
		if p.state != People.WALK or p.duty or City.building_at(p.pos.x, p.pos.z, 4.0): return false
		var top := Vector3(p.pos.x, p.floor_y + 2.2, p.pos.z)
		return c.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3(0, 30, 0))).is_empty())
	var p: People.Person = who[0]
	var q: People.Person = who[1]
	c.people._throw(p, Vector3(0, 3, 0))
	c.people._throw(q, Vector3(0, 19, 0))
	for i in 60 * 9: await physics_frame
	check("a small tumble is nothing, a high one needs the ambulance", not p.harm and q.harm, "%s %s, rose to %.0f m, state %d" % [p.harm, q.harm, q.high, q.state])
	check("nothing runs away", f.on.size() < Forces.MANY and f.on.all(func(t): return not is_instance_valid(t.b) or t.b.linear_velocity.length() < 60.0), "%d watched" % f.on.size())
