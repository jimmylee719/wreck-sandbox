extends SceneTree
## The crossing (C01–C04): holes, subway, water main, undermined towers.
##   godot --headless --path . --script res://tests/test_crossing.gd
## Three parts that can run side by side: add `-- --part=1` (holes, water, subway), `2` (traffic, people) or `3` (towers).
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh() -> Node:
	var old := current_scene
	if old:
		old.free()
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	current_scene.response.enabled = false      # nobody comes to repair anything
	for i in 8: await physics_frame
	return current_scene

func blow(c: Node, at: Vector3, r: float) -> void:
	c.detonate(at, r)
	while c.terrain.busy() or c.reacting > 0: await process_frame

func depth(c: Node, x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 3, z), Vector3(x, -40, z), 0xffffffff)
	# rubble may lie on the ground: look only at the ground itself
	var skip: Array[RID] = []
	for i in 80:
		q.exclude = skip
		var hit: Dictionary = c.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return -999.0
		if hit.collider.get_parent() is DigTerrain:
			return hit.position.y
		skip.append(hit.rid)
	return -999.0

func _initialize() -> void:
	create_timer(200.0, true, false, true).timeout.connect(func():      # a script error must not hang the run
		print("FAIL  timed out")
		quit(99))
	var args := OS.get_cmdline_user_args()
	var all := not ("--part=1" in args or "--part=2" in args or "--part=3" in args)
	if all or "--part=1" in args: await ground()
	if all or "--part=2" in args: await street_life()
	if all or "--part=3" in args: await towers()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func ground() -> void:
	var c := await fresh()
	check("street is flat before any bomb", absf(depth(c, 3, 20)) < 0.05 and absf(depth(c, 25, 1)) < 0.05)
	var line: Subway = c.metro.lines[0]
	var tr: Subway.Train = line.trains[0]
	check("train runs", c.metro.running and tr.cars.size() == Subway.CARS)
	line.reset_train(tr, -75.0)
	tr.next = 1
	tr.speed = Subway.SPEED
	var z0 := tr.head
	for i in 30: await physics_frame
	check("train moves along the track", absf(tr.head - z0 - Subway.SPEED * 0.5) < 0.5, "moved %.2f m" % (tr.head - z0))

	# the player's own way: a left click drops a bomb where the mouse points
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = c.get_viewport().get_visible_rect().size * 0.5
	c._unhandled_input(e)
	for i in 75: await physics_frame
	check("left click drops a bomb", c.bombs == 1, "bombs=%d" % c.bombs)
	while c.terrain.busy() or c.reacting > 0: await process_frame
	c = await fresh()

	# hole sizes follow the bomb; far from the tunnel and the pipe
	await blow(c, Vector3(28, 0, -2), 4.0)
	await blow(c, Vector3(-28, 0, -3), 7.0)
	await physics_frame
	var d1 := depth(c, 28, -2)
	var d2 := depth(c, -28, -3)
	check("small bomb digs a hole", d1 < -2.0 and d1 > -5.0, "y=%.2f" % d1)
	check("bigger bomb digs deeper", d2 < d1 - 1.0, "y=%.2f" % d2)
	check("ground outside the hole is untouched", absf(depth(c, 14, -26)) < 0.05)
	check("small hole does not reach the subway", not c.metro.breached and c.metro.running)

	# water main
	check("pipe burst under the bigger bomb", c.water.jets.size() > 0, "jets=%d" % c.water.jets.size())
	var y0: float = c.water.pools[0].mesh.position.y
	for i in 60: await physics_frame
	await process_frame
	check("water rises in the hole", c.water.pools[0].mesh.position.y > y0, "%.2f -> %.2f" % [y0, c.water.pools[0].mesh.position.y])

	var wreck := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	wreck.add_child(shape)
	c.add_child(wreck)
	c._loose.append(wreck)
	var over: Vector3 = c.water.pools[0].mesh.global_position
	var deep := over
	var bottom := INF
	for q in 49:                 # where no rubble sticks out of the water
		var at := over + Vector3((q % 7 - 3) * 1.2, 0, (q / 7 - 3) * 1.2)
		var hit: Dictionary = c.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 9, 0), at + Vector3(0, -9, 0)))
		if hit and hit.position.y < bottom:
			bottom = hit.position.y
			deep = at
	wreck.position = deep + Vector3(0, 9, 0)
	for i in 120: await physics_frame
	check("things that fall into the water splash", c.water.splashes > 0, "splashes=%d" % c.water.splashes)

	# subway: broken track derails the train, which does not leave the world
	c = await fresh()
	line = c.metro.lines[0]
	tr = line.trains[0]
	line.reset_train(tr, -112.0)
	tr.next = 1
	tr.speed = Subway.SPEED
	await blow(c, Vector3(0, 0, -68), 11.0)
	check("big bomb opens the tunnel", line.breached)
	check("track is gone in the hole", not line.track_ok(-68.0) and line.track_ok(-100.0))
	var n := 0
	while tr.running and n < 900:
		n += 1
		await physics_frame
	check("train derails at the gap", not tr.running, "after %.1f s" % (n / 60.0))
	for i in 360: await physics_frame
	var low := INF
	var fastest := 0.0
	for t in tr.cars:
		low = minf(low, t.global_position.y)
		fastest = maxf(fastest, t.linear_velocity.length())
	check("cars stay in the ground and come to rest", low > -20.0 and fastest < 2.5, "lowest y=%.1f fastest=%.2f" % [low, fastest])
	var lost: int = c.props.filter(func(b): return b.global_position.y < -61.0 and not b.has_meta("driven")).size()
	check("no car, lamp or tree falls out of the world", lost == 0, "lost=%d" % lost)
	var floating: int = c.props.filter(func(b): return b.freeze and not c.terrain.solid_at(b.global_position + Vector3(0, -1, 0))).size()
	check("nothing is left standing on air", floating == 0, "floating=%d" % floating)

	check("train, water jet and splash sounds load", c.sfx.has("train_pass") and c.sfx.has("water_jet_loop") and c.sfx.has("water_splash"))

func street_life() -> void:
	var c := await fresh()
	seed(4)
	var ran_red := 0
	var crossed := 0
	var overlaps := 0
	var walkers_hit := 0
	var far_moved := 0.0
	var before := {}
	for car in c.traffic.cars: before[car] = car.pos
	for i in 1500:
		await physics_frame
		for car in c.traffic.cars:
			if car.waiting or car.path[0].has("turn"): continue
			var line: float = -car.along() - Traffic.STOP_AT
			if line < 0.0 and line > -0.12 and car.v > 1.0 and c.traffic.light(car.dir, car.at) == 2: ran_red += 1
		if i % 10 == 0:
			for a in c.traffic.cars.size():
				var p: Traffic.Car = c.traffic.cars[a]
				if p.waiting: continue
				for b in range(a + 1, c.traffic.cars.size()):
					var q: Traffic.Car = c.traffic.cars[b]
					if not q.waiting and Traffic.seat(p).distance_to(Traffic.seat(q)) < 1.9:
						overlaps += 1
						print("OVERLAP %s %s pull %.1f / %s %s pull %.1f" % [p.kind, p.pos.round(), p.pull, q.kind, q.pos.round(), q.pull])
			for w in c.people.list:
				if w.crossing: crossed += 1
				if w.state == People.FLY: walkers_hit += 1
	check("cars stop at red", ran_red == 0, "ran=%d" % ran_red)
	check("cars never drive through each other", overlaps == 0, "overlaps=%d" % overlaps)
	check("people use the zebra crossings", crossed > 20, "samples=%d" % crossed)
	check("nobody is thrown about without a bomb", walkers_hit == 0 and c.traffic.wrecks.is_empty(), "thrown=%d wrecks=%d" % [walkers_hit, c.traffic.wrecks.size()])
	var stuck: int = c.traffic.cars.filter(func(k): return not k.waiting and k.still > 20.0).size()
	check("traffic keeps flowing", stuck <= 4, "stuck=%d" % stuck)
	await blow(c, Vector3(0, 0, 0), 7.0)
	for i in 40: await physics_frame
	var fleeing: int = c.people.list.filter(func(w): return w.state in [People.RUN, People.FLY, People.REACT, People.RISE]).size()
	check("people run from a bomb", fleeing > 40, "fleeing=%d" % fleeing)
	for i in 1200: await physics_frame
	var jammed: int = c.traffic.cars.filter(func(k): return not k.waiting and k.still > 15.0).size()
	if jammed > 3: print(c.traffic.cars.filter(func(k): return not k.waiting and k.still > 15.0).map(func(k): return "%s %s at %s from %s still %.0f back %.1f" % [k.kind, k.why, k.at.round(), (k.pos - k.at).round(), k.still, k.back]))
	check("drivers turn round at the hole", jammed <= 3, "still stuck=%d" % jammed)
	var in_air: int = c.traffic.cars.filter(func(k): return not k.waiting and not c.terrain.solid_at(k.pos + Vector3(0, -1, 0))).size()
	check("no car drives across the hole", in_air == 0, "cars=%d wrecks=%d" % [in_air, c.traffic.wrecks.size()])
	print("in the air or on the ground: ", c.people.list.filter(func(w): return w.state == People.FLY).map(func(w): return "%s %.1f s v %.1f" % [w.node.position.round(), w.time, w.body.linear_velocity.length()]))
	var lying: int = c.people.list.filter(func(w): return w.state == People.FLY and w.time > 8.0).size()      # not somebody who has only just slipped
	check("people who were thrown get up again", lying == 0, "still lying=%d" % lying)

# undermining: a tower whose ground is gone comes down, the far one stays
func towers() -> void:
	var c := await fresh()
	var s: Structure = c.towers[3]
	var far: Structure = c.towers[1]
	var h0 := s.standing_height()
	await blow(c, Vector3(13, 0, -13), 11.0)
	for i in 300: await physics_frame
	check("undermined tower comes down", s.standing_height() < h0 * 0.5, "%.1f -> %.1f m" % [h0, s.standing_height()])
	check("tower across the street stands", far.standing_height() > 14.0, "%.1f m" % far.standing_height())
