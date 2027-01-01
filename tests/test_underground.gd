extends SceneTree
## The underground city (C28): metro stations, shops, ducts and sewers.
##   godot --headless --path . --script res://tests/test_underground.gd
## Three parts that can run side by side: `-- --part=1` (how it is built, trains), `2` (people) or `3` (bombs).
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh(hour := 12.0) -> Node:
	if current_scene:
		current_scene.free()
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	current_scene.city.hour = hour
	current_scene.response.enabled = false      # nobody comes to repair anything
	for i in 8: await physics_frame
	return current_scene

func blow(c: Node, at: Vector3, r: float) -> void:
	c.detonate(at, r)
	while c.terrain.busy() or c.reacting > 0: await process_frame

func ray(c: Node, from: Vector3, to: Vector3) -> Dictionary:
	return c.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))

func _initialize() -> void:
	create_timer(105.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	var args := OS.get_cmdline_user_args()
	var all := not ("--part=1" in args or "--part=2" in args or "--part=3" in args)
	if all or "--part=1" in args: await built()
	if all or "--part=2" in args: await passengers()
	if all or "--part=3" in args: await bombs()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func built() -> void:
	var c := await fresh()
	var m: Metro = c.metro
	check("three stations, two directions", m.halls.size() == 3 and m.stops.size() == 6)
	# nothing lies inside anything else
	var bad := []
	for h in m.halls:
		for s: float in [-1.0, 1.0]:
			for x: float in [18.3, 20.0, 22.0, 24.9]:
				for z: float in [-1.4, 1.4]:
					if City.building_at(s * x, h.exit + z, 0.0): bad.append("building at %s %.0f" % [h.name, s * x])
	for i in c.scenery.items:
		if Metro.blocked(i.at.x, i.at.z, 0.2): bad.append(i.kind)
	for b in City.buildings:
		if b.out != Vector3.ZERO and Metro.blocked(b.door.x + b.out.x, b.door.z + b.out.z, 0.3): bad.append("door")
	check("the way down is not in the way of anything", bad.is_empty(), str(bad))
	# one can walk all the way from the street to the platform
	var gaps := []
	for st in m.stops:
		var way := st.way_up()
		for i in way.size() - 1:
			for k in 6:
				var p := way[i].lerp(way[i + 1], k / 6.0) + Vector3(0.05, 0, 0.05)      # not down a joint
				var hit := ray(c, p + Vector3(0, 1.6, 0), p + Vector3(0, -0.9, 0))
				if hit.is_empty() or absf(hit.position.y - p.y) > 0.75: gaps.append([st.name, i, snapped(p.y, 0.1), snapped(hit.position.y, 0.1) if hit else 99])
				var ahead := ray(c, p + Vector3(0, 1.0, 0), way[i].lerp(way[i + 1], (k + 1) / 6.0) + Vector3(0.05, 1.0, 0.05))
				if ahead: gaps.append([st.name, i, "wall", snapped(ahead.position, Vector3.ONE * 0.1)])
	check("a walk from the street to the platform: a floor everywhere, no wall in the way", gaps.is_empty(), str(gaps.slice(0, 5)))
	check("open ground above the stairs, closed ground next to them", not c.terrain.solid_at(Vector3(22, -1, 9)) and c.terrain.solid_at(Vector3(22, -1, 14)) and c.terrain.solid_at(Vector3(0, -1, 9)))
	# pipes and the station keep out of each other's way
	var cross := 0
	for s in c.utilities.segs:
		if absf(s.pos.x) < 9.5 and s.pos.y - 0.85 < Metro.ROOF: cross += 1
	check("ducts pass above the station, sewers beside it", cross == 0, "inside=%d" % cross)
	# trains
	for n: Node in [c.people, c.traffic, c.railway, c.buildings]: n.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 6.0
	Engine.max_physics_steps_per_frame = 12
	var called := {}
	var off := 0.0
	var speed := 0.0
	var open_moving := 0
	m.opened.connect(func(t: Railway.Train, st: Metro.Stop): called[st.index] = true)
	for i in 2000:
		await physics_frame
		for l in m.lines:
			for t: Subway.Train in l.trains:
				speed = maxf(speed, t.speed)
				if not t.standing and t.open > 0.0: open_moving += 1
				if t.standing: off = maxf(off, absf(t.head - Subway.LEN * 0.5 - l.stops[t.next]))
	check("trains call at every platform, both ways", called.size() == 6, "%d of 6" % called.size())
	check("they stop at the doors in the screen", off < 0.1, "off by %.2f m" % off)
	check("doors are closed while it moves", open_moving == 0)
	check("no faster than allowed", speed <= Subway.SPEED + 0.01, "%.1f m/s" % speed)
	# last train
	c.city.hour = 1.0
	for i in 1800: await physics_frame
	check("after the last train they stand in the stations", m.trains.filter(func(t): return t.standing).size() >= 4, "%d of 6" % m.trains.filter(func(t): return t.standing).size())
	Engine.time_scale = 1.0

func passengers() -> void:
	var c := await fresh(8.3)
	c.target = Vector3(0, -7, 14)
	var closed: int = c.people.list.filter(func(p): return p.node.visible and p.floor_y < -5.0).size()
	c.look_below(2)
	for i in 60: await physics_frame
	var below := func() -> Array: return c.people.list.filter(func(p): return p.node.visible and p.floor_y < -5.0 and p.st is Metro.Stop)
	check("the open station is full of people", below.call().size() > 30, "%d, closed %d" % [below.call().size(), closed])
	check("some are at the shops", below.call().filter(func(p): return absf(p.pos.x) > 4.4 and p.pos.z > 14.0).size() > 5)
	Engine.time_scale = 3.0
	Engine.max_physics_steps_per_frame = 6
	var went := {}
	var came := {}
	var up := {}
	var was := {}
	var walls := []
	for i in 3600:
		await physics_frame
		for p in c.people.list:
			var under: bool = p.st is Metro.Stop
			if under and was.get(p) == People.ROUTE and p.state == People.ABOARD: went[p] = true
			if under and was.get(p) == People.ABOARD and p.state == People.ROUTE: came[p] = true
			if was.has(p) and was.get([p]) == true and p.floor_y > -0.2 and p.state in [People.WALK, People.RUN]: up[p] = true
			was[p] = p.state
			was[[p]] = p.floor_y < -5.0 and p.node.visible and p.state == People.ROUTE or (was.get([p]) == true and p.state == People.ROUTE)
		if i % 60 == 0:
			for p in below.call():
				if absf(p.pos.x) > 8.3 and absf(p.pos.z - p.st.hall.exit) > 1.1: walls.append(p.pos)
				if absf(p.floor_y - Metro.PLATFORM) < 0.1 and absf(p.pos.x) > 3.65 and p.aim != "board" and p.time > 1.5 and p.state == People.PLATFORM: walls.append(p.pos)
	check("people get on the metro", went.size() > 3, "%d" % went.size())
	check("and get off", came.size() > 3, "%d" % came.size())
	check("and come up to the street", up.size() > 3, "%d" % up.size())
	check("nobody walks through a wall", walls.is_empty(), str(walls.slice(0, 4)))
	c.look_below(0)
	for i in 60: await physics_frame
	check("closed over again, nobody is drawn below", below.call().size() < 12, "%d" % below.call().size())
	var shown := 0
	for h in c.metro.halls:
		for g in h.groups:
			for pic in g.pics:
				if pic.visible and pic.get_meta("level") < 3: shown += 1
	check("nor is the station", shown == 0, "%d" % shown)

func bombs() -> void:
	var c := await fresh()
	var m: Metro = c.metro
	var h: Metro.Hall = m.halls[1]
	await blow(c, Vector3(0, 0, 38), 4.0)
	check("a small bomb does not get through the roof", not h.breached)
	check("but it tears up the duct, and the gas burns", c.utilities.segs.any(func(s): return s.duct and not s.whole) and c.utilities.fires.size() > 0, "fires=%d" % c.utilities.fires.size())
	c = await fresh()
	m = c.metro
	h = m.halls[1]
	c.target = Vector3(0, 0, 40)
	await blow(c, Vector3(0, 0, 40), 7.0)
	var gone := func(n: String) -> int: return current_scene.metro.halls[1].groups.reduce(func(a, g): return a + g.parts.filter(func(p): return p.gone and p.name.begins_with(n)).size(), 0)
	check("a big bomb opens the shopping street", h.breached and h.shown and gone.call("roof") > 2 and gone.call("base") == 0, "roof %d, base %d" % [gone.call("roof"), gone.call("base")])
	check("it was full of people", c.people.list.filter(func(p): return p.st is Metro.Stop and p.floor_y < 0.0 or p.body != null).size() > 10)
	check("the other stations are untouched", not m.halls[0].breached and not m.halls[2].breached and m.lines[0].track_ok(-140.0))
	c = await fresh()
	m = c.metro
	h = m.halls[1]
	c.target = Vector3(0, 0, -10)
	await blow(c, Vector3(0, 0, -10), 11.0)
	check("the biggest gets down to the platforms", gone.call("floor") > 3 and not (m.lines[0].track_ok(-10.0) and m.track_ok(-10.0)), "floor %d" % gone.call("floor"))
	for i in 420: await physics_frame
	var air := 0
	var fast := 0.0
	var lost := 0
	for g in h.groups:
		for p in g.parts:
			if p.body == null or not is_instance_valid(p.body): continue
			if p.body.freeze and p.level < 3 and not p.on.is_empty():
				var held: int = p.on.filter(func(n): return g.find(n) == null or not g.find(n).gone).size()
				if held < mini(p.need, p.on.size()): air += 1
			if not p.body.freeze:
				fast = maxf(fast, p.body.linear_velocity.length())
				if p.body.global_position.y < -61.0: lost += 1
	check("no slab hangs in the air without its columns", air == 0, "%d" % air)
	check("what fell has come to rest and not left the world", fast < 1.5 and lost == 0, "fastest %.2f, lost %d" % [fast, lost])
	var hangs := func(p) -> bool: return p.st is Metro.Stop and p.state in [People.ROUTE, People.PLATFORM] and p.floor_y < -3.0 and p.time > 0.5 and not m.holds(Vector3(p.pos.x, p.floor_y, p.pos.z))
	var hang: Array = c.people.list.filter(hangs)
	for i in 8: await physics_frame      # they look down every fourth tick: whoever has just stepped over the edge falls by then
	hang = hang.filter(hangs)
	check("nobody stands on air", hang.is_empty(), "%d" % hang.size())
	# electricity
	m.set_power(false)
	for i in 300: await physics_frame
	check("without power the trains stand still and the lights are out", m.trains.all(func(t): return not t.running or t.speed < 0.01) and h.lights.all(func(l): return not l.visible))
