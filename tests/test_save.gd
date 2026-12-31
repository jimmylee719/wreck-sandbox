extends SceneTree
## A city that is saved and loaded is the same city.
##   godot --headless --path . --script res://tests/test_save.gd -- --part=1      (1: a wrecked city, 2: files and repairs)
var fails := 0
var c: Node

func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok: fails += 1

func secs(s: float) -> void:
	for i in int(s * 60): await physics_frame

func calm() -> void:
	while c.terrain.busy() or c.reacting > 0 or not c.arsenal.falling.is_empty(): await physics_frame

func scene_() -> void:
	change_scene_to_file("res://crossing.tscn")
	await process_frame
	while current_scene == null or current_scene == c or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	for i in 8: await physics_frame

func bottom(p: Vector3) -> int:
	var y := 2
	while y > -59 and not c.terrain.solid_at(Vector3(p.x, y, p.z)): y -= 1
	return y

func ground() -> Array:
	var out := []
	for x in range(-90, 91, 3):
		for z in range(-90, 91, 3): out.append(bottom(Vector3(x, 0, z)))
	return out

func standing() -> Dictionary:
	var out := {}
	for b in c.buildings.real:
		var s: Structure = c.buildings.real[b]
		if not Buildings.unhurt(s): out[b.seed] = s.pieces.filter(func(p): return is_instance_valid(p) and not p.released).size()
	return out

func torn() -> Array:
	return [c.utilities.segs.filter(func(s): return not s.whole).size(), c.grid.segs.filter(func(s): return not s.whole).size(),
		c.waters.reduce(func(n, w): return n + w.segs.count(null), 0), c.scenery.items.filter(func(i): return not i.standing()).size(),
		c.railway.pillars.filter(func(p): return p.body == null).size(), c.railway.segs.filter(func(p): return p.body == null).size(),
		c.highway.every_span().filter(func(s): return s.broken > 0.0).size(),
		c.metro.lines.reduce(func(n, l): return n + l.rings.reduce(func(m, r): return m + r.count(null), 0), 0)]

func _initialize() -> void:
	create_timer(420.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	Saves.dir = "user://test_cities/"
	await scene_()
	if "--part=2" in OS.get_cmdline_user_args(): await files()
	else: await wrecked()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)

func wrecked() -> void:
	c.response.enabled = false
	var rail: Vector3 = c.railway.pillars[4].pos
	var road: Vector3 = c.highway.spans[20].foot
	for q in [[Vector3(4, 0, 4), 2], [Vector3(24, 0, -20), 1], [Vector3(-24, 0, 24), 1], [Vector3(68, 0, 8), 2], [Vector3(rail.x, 0, rail.z), 1], [Vector3(road.x, 0, road.z), 2]]:
		c.drop(q[0], q[1])
		await secs(2.0)
	await calm()
	await secs(25.0)
	c.city.hour = 14.5
	c.city.day = 3
	var before := [ground(), standing(), torn()]
	print("      ", before[1], " ", before[2])
	var t0 := Time.get_ticks_msec()
	var d := Saves.take(c)
	var t1 := Time.get_ticks_msec()
	var packed := Saves.pack(d)
	print("      taken in %d ms, packed in %d ms, %d kB" % [t1 - t0, Time.get_ticks_msec() - t1, packed.size() / 1024])
	check("taking the picture does not hold up the game", t1 - t0 < 60, "%d ms" % (t1 - t0))
	Saves.pending = Saves.unpack(packed)
	t0 = Time.get_ticks_msec()
	await scene_()
	c.response.enabled = false
	print("      loaded in %d ms" % (Time.get_ticks_msec() - t0))
	check("the clock is where it was", c.city.day == 3 and absf(c.city.hour - 14.5) < 0.1)
	var now := [ground(), standing(), torn()]
	var off := 0
	for i in now[0].size(): off += 1 if now[0][i] != before[0][i] else 0
	check("every hole is there again", off == 0 and before[0].min() < -8, "%d places differ, deepest %d" % [off, before[0].min()])
	check("the same houses are damaged", now[1].keys().all(func(k): return before[1].has(k)) and now[1].size() == before[1].size(), str(now[1]))
	check("with the same pieces standing", before[1].keys().all(func(k): return now[1].get(k, -1) == before[1][k]))
	check("pipes, cables, lamps, rails and tunnels are torn where they were", now[2] == before[2], "%s %s" % [before[2], now[2]])
	await secs(12.0)
	var later := standing()
	var lost := 0
	for k in before[1]: lost += before[1][k] - later.get(k, 0)
	check("what stood stays up", lost <= 6, "%d pieces came down after loading" % lost)
	c.drop(Vector3(28, 0, 28), 1)
	await secs(4.0)
	await calm()
	check("and it can be bombed again", bottom(Vector3(28, 0, 28)) < -2)

func files() -> void:
	Saves.forget("one")
	check("no city, no trouble", Saves.read("one").is_empty() and not Saves.has("one"))
	c.city.hour = 9.0
	Saves.write("one", Saves.take(c), true)
	c.city.hour = 11.0
	Saves.write("one", Saves.take(c), true)
	check("the last one counts", absf(Saves.read("one").hour - 11.0) < 0.1)
	var f := FileAccess.open(Saves.path("one"), FileAccess.WRITE)      # cut off in the middle
	f.store_32(Saves.MAGIC)
	f.close()
	check("a broken file: the one before it is taken", absf(Saves.read("one").get("hour", 0.0) - 9.0) < 0.1)
	check("something else is not a city", Saves.unpack("hello, this is no city at all".to_utf8_buffer()).is_empty())
	Saves.forget("one")
	# the works go on after loading
	c.drop(Vector3(-34, 0, 20), 1)       # a hole that is being filled, and a small house that has to be built again
	await secs(3.0)
	await calm()
	var b: City.Building
	for q in City.buildings:
		if q.works == Works.RC and q.out != Vector3.ZERO and q.floors >= 3 and q.pos.length() > 90.0 and (b == null or q.floors < b.floors): b = q
	var s: Structure = c.buildings.promote(b)
	for i in 3: await physics_frame
	s.explode(b.pos + Vector3(0, 2, 0), 5000.0, 9.0)
	await secs(0.5)
	var n := 0
	while n < 200 and not c.response.list.any(func(q): return q.phase == Response.REPAIR):
		await secs(1.0)
		n += 1
	n = 0
	c.response.repair._start(b)
	while n < 150 and not c.repair_sites().any(func(q): return q[1] >= 6):
		await secs(1.0)
		n += 1
	var was: Array = c.repair_sites()
	check("a house is being rebuilt", not was.is_empty(), "%s after %d s" % [was, n])
	var hurt := standing().keys()      # what fell on the neighbours: nobody was told of it, for no bomb fell there
	hurt.erase(b.seed)
	Saves.pending = Saves.unpack(Saves.pack(Saves.take(c)))
	await scene_()
	check("the crane goes on where it was", c.repair_sites().size() == was.size() and not was.is_empty() and c.repair_sites()[0][1] >= was[0][1], str(c.repair_sites()))
	check("the street is still closed", c.response.list.size() == 1 and c.response.list[0].phase == Response.REPAIR)
	c.city.speed = 10.0
	n = 0
	while (not c.response.list.is_empty() or not c.response.repair.sites.is_empty()) and n < 330:
		await secs(1.0)
		n += 1
	check("and in the end all is well", c.response.list.is_empty() and standing().keys().all(func(k): return k in hurt) and bottom(Vector3(-34, 0, 20)) >= -1, "%d s, %s, before: %s" % [n, standing().keys(), hurt])
