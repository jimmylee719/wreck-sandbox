extends SceneTree
## The elevated railway (C14): timetable, stations, passengers, and what happens when it breaks.
##   godot --headless --path . --script res://tests/test_railway.gd
## Three parts that can run side by side: `-- --part=1` (line and timetable), `2` (passengers), `3` (breaking, blackout).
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

func _initialize() -> void:
	create_timer(150.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(11)
	var args := OS.get_cmdline_user_args()
	var all := not ("--part=1" in args or "--part=2" in args or "--part=3" in args)
	if all or "--part=1" in args: await timetable()
	if all or "--part=2" in args: await passengers()
	if all or "--part=3" in args: await breaking()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func timetable() -> void:
	var c := await fresh()
	var w: Railway = c.railway
	var jump := 0.0
	for i in int(Railway.LOOP):
		jump = maxf(jump, Railway.at(i).origin.distance_to(Railway.at(i + 1).origin))
	check("the line is a closed loop without a kink", jump < 1.01, "largest step=%.2f" % jump)
	var touching := 0
	for g in w.segs:
		for x: float in ([-2.2, 6.7] if g.st else [-2.2, 2.2]):
			var p := g.x * Vector3(x, 0, 0)
			if City.building_at(p.x, p.z, 0.0): touching += 1
	for p in w.pillars:
		if City.ground_kind(p.pos) == 1 or absf(p.pos.x) > Railway.X + 3.0: touching += 1
	for p in City.street_trees + City.palms:
		if Railway.blocked(p.x, p.z, 0.4): touching += 1
	check("it runs clear of buildings and trees", touching == 0, "touching=%d" % touching)
	# four minutes of railway, without the rest of the city
	var seen := {}
	var off_mark := 0.0
	var early := 0
	var late := 0.0
	var close := INF
	var was := {}
	for i in 60 * 250:
		w._physics_process(1.0 / 60.0)
		for t in w.trains:
			if t.standing:
				off_mark = maxf(off_mark, absf(fposmod(t.s - Railway.stop_at(w.stations[t.next]) + 5.0, Railway.LOOP) - 5.0))
				if t.open == 1.0: seen[[t.index, t.next]] = true
			if was.get(t, false) and not t.standing:
				if w.clock < was[t] - 0.05: early += 1
				late = maxf(late, w.clock - was[t])
			was[t] = t.due if t.standing else false
			for o in w.trains:
				if o != t: close = minf(close, fposmod(o.s - Railway.LEN - t.s, Railway.LOOP))
	check("every train calls at every station", seen.size() == Railway.TRAINS * w.stations.size(), "%d of 24" % seen.size())
	check("they stop at the mark", off_mark < 0.1, "%.3f m" % off_mark)
	check("they keep to the timetable", early == 0 and late < 5.0, "too early=%d, at most %.1f s late, a round takes %.0f s" % [early, late, w._cycle])
	check("trains keep their distance", close > 8.0, "%.0f m" % close)

func passengers() -> void:
	var c := await fresh()
	c.target = Vector3(68, 1, 102)
	c.people.focus = c.target
	var boarded := {}
	var got_out := {}
	var wrong := 0
	var waited := {}
	var state := {}
	for i in 60 * 62:
		await physics_frame
		for p in c.people.list:
			var before: int = state.get(p, -1)
			if p.state == People.PLATFORM: waited[p] = true
			if before == People.ROUTE and p.state == People.ABOARD: boarded[p] = true
			if before == People.ROUTE and p.state == People.WALK: got_out[p] = true
			if p.state == People.WALK and p.floor_y > 1.0: wrong += 1
			if p.state == People.FLY: wrong += 1
			state[p] = p.state
	check("people wait on the platform", waited.size() > 3, "people=%d" % waited.size())
	check("people board the train", boarded.size() > 1, "people=%d" % boarded.size())
	check("people get out and walk on", got_out.size() > 1, "people=%d" % got_out.size())
	check("nobody falls off or walks on air", wrong == 0, "wrong=%d" % wrong)
	var stairs := 0
	for p in c.people.list:
		if p.state == People.WALK and p.node.visible and Railway.blocked(p.pos.x, p.pos.z, -0.1): stairs += 1
	check("walkers go round the stairs", stairs == 0, "inside=%d" % stairs)

func breaking() -> void:
	var c := await fresh()
	var w: Railway = c.railway
	await blow(c, Vector3(28, 0, 0), 7.0)
	check("a bomb in the next street does not harm it", not w.broken)
	var pillar: Railway.Pillar = w.pillars.filter(func(p): return p.pos.distance_to(Vector3(68, 0, 119)) < 1.0)[0]
	await blow(c, pillar.pos + Vector3(3, 0, 0), 4.0)
	check("a small bomb takes out a pillar", pillar.body == null and w.broken)
	for i in 240: await physics_frame
	var i0: int = w.pillars.find(pillar)
	var hanging: int = w.segs.filter(func(g): return g.body != null and (g.span == i0 or g.span == posmod(i0 - 1, w.pillars.size()))).size()
	check("the beams on it come down", hanging == 0 and not w.track_ok(pillar.s), "still up=%d" % hanging)
	check("the rest of the line stands", w.segs.filter(func(g): return g.body == null).size() < 14, "down=%d of %d" % [w.segs.filter(func(g): return g.body == null).size(), w.segs.size()])
	check("the station there is closed", not w.stations[0].usable())
	for i in 900: await physics_frame
	var over := 0
	for t in w.trains:
		if t.running and not (w.track_ok(t.s) and w.track_ok(t.s - Railway.LEN)): over += 1
	check("no train rides on air", over == 0)
	var high: int = c.people.list.filter(func(p): return p.state in [People.PLATFORM, People.ROUTE] and p.st == w.stations[0] and p.time >= 0.0 and p.floor_y > 1.0).size()
	check("nobody is left standing where the platform was", high == 0, "people=%d" % high)
	var lost: int = w.loose.filter(func(b): return is_instance_valid(b) and b.global_position.y < -61.0).size()
	check("no part of it falls through the ground", lost == 0, "lost=%d" % lost)
	# a train over the gap
	c = await fresh()
	w = c.railway
	var t: Railway.Train = w.trains[0]
	await blow(c, Vector3(t.cars[1].position.x, 0, t.cars[1].position.z), 11.0)
	for i in 300: await physics_frame
	check("a train on a bombed bridge comes down", not t.running and t.cars.any(func(k): return k.global_position.y < Railway.TOP - 2.0), "y=%s" % [t.cars.map(func(k): return snappedf(k.global_position.y, 0.1))])
	check("no carriage leaves the world", t.cars.all(func(k): return k.global_position.y > -20.0))
	# blackout
	c = await fresh()
	w = c.railway
	c.grid.blast(Vector3(2 - PowerGrid.END, 0, -7.8), 4.0, c.terrain.solid_at)
	for i in 1100: await physics_frame
	check("without electricity the trains stand still", not w.power[0] and not w.power[1] and w.trains.all(func(k): return k.v < 0.05 and k.running), "speeds=%s" % [w.trains.map(func(k): return snappedf(k.v, 0.1))])
