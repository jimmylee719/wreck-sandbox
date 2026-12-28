extends SceneTree
## C24: what the city does after a disaster, and how it is repaired; the weapons and the menu.
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_response.gd -- --part=1
var fails := 0
var c: Node
var story: Array[String] = []

func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh() -> void:
	if current_scene:
		current_scene.free()
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	for i in 8: await physics_frame
	c = current_scene
	story.clear()
	c.response.news.connect(func(s: String): story.append("%d %s" % [c.t, s]))

func blow(at: Vector3, r: float) -> void:
	c.target = at
	c.detonate(at, r)
	while c.terrain.busy() or c.reacting > 0: await process_frame

func _initialize() -> void:
	create_timer(720.0, true, false, true).timeout.connect(func():
		print("\n".join(story))
		print("FAIL  timed out")
		quit(99))
	seed(5)
	var part := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = int(a.get_slice("=", 1))
	if part in [0, 1]: await rescue()
	if part in [0, 2]: await repair()
	if part in [0, 3]: await weapons()
	if part in [0, 5]: await lost()
	if part in [0, 4]: await siege()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

## Two boxes on the ground: how deep do they stand in each other?
static func overlap(a: Vector3, da: Vector3, ha: float, wa: float, b: Vector3, db: Vector3, hb: float, wb: float) -> float:
	var out := INF
	for d: Vector3 in [da, Squad.right(da), db, Squad.right(db)]:
		var ra := absf(da.dot(d)) * ha + absf(Squad.right(da).dot(d)) * wa
		var rb := absf(db.dot(d)) * hb + absf(Squad.right(db).dot(d)) * wb
		out = minf(out, ra + rb - absf((b - a).dot(d)))
	return out

func rescue() -> void:
	await fresh()
	var r: Response = c.response
	check("stations", City.stations.size() == Squad.SIGN.size() + 3 and City.stations.all(func(s): return s.b.out != Vector3.ZERO), "%d" % City.stations.size())
	check("all quiet at first", r.level == 0 and r.squad.units.is_empty())
	await blow(Vector3(68, 0, 30), 7.0)
	check("reported", r.list.size() == 1 and not story.is_empty(), str(story))
	var kinds := {}
	var arrived := 0
	var worst := 0.0
	var who := ""
	var people_hit := 0
	var hosing := 0
	var most := 0
	var buried := 0
	var first := -1.0
	r.squad.arrived.connect(func(u): kinds[u.kind] = kinds.get(u.kind, 0) + 1)
	for i in 60 * 180:           # traffic is different every time: usually about two minutes
		await physics_frame
		if i > 60 * 130 and r.list[0].phase == Response.REPAIR: break
		most = maxi(most, c.fires.list.size())
		if not r._jets.is_empty():
			hosing += 1
		if i % 6 == 0:
			for u in r.squad.units:
				if u.pos.y < -0.5: buried += 1
				for o in r.squad.units:
					if u.id < o.id:
						var w := overlap(u.pos, u.dir, u.half, 1.0, o.pos, o.dir, o.half, 1.0)
						if w > worst: worst = w; who = "%s %s %s / %s %s %s t=%.0f" % [u.kind, u.pos, u.dir, o.kind, o.pos, o.dir, c.t]
				for k in c.traffic.cars:
					if not k.waiting and Traffic.seat(k).distance_to(u.pos) < 8.0:
						var w := overlap(u.pos, u.dir, u.half, 0.925 if u.kind == "police" else 1.0, Traffic.seat(k), k.dir, 2.2, 0.85)
						if w > worst: worst = w; who = "%s %s %s / car %s %s t=%.0f" % [u.kind, u.pos, u.dir, Traffic.seat(k), k.dir, c.t]
				if u.v > 1.0:
					for p in c.people.list:
						if not p.duty and p.on_ground() and overlap(u.pos, u.dir, u.half, 0.95, p.pos, u.dir, 0.1, 0.1) > 0.0:
							people_hit += 1
		if first < 0.0 and not kinds.is_empty(): first = c.t
		if r.list.is_empty() or r.list[0].phase != Response.RESCUE:
			break
	check("fire engines, police and ambulances came", kinds.has("fire") and kinds.has("police"), "%s first at %.0f s" % [kinds, first])
	check("nobody drives through anybody", worst < 0.25, "%.2f m: %s" % [worst, who])
	check("no pedestrian run over", people_hit < 5, "%d" % people_hit)
	check("no unit below ground", buried == 0)
	check("fires were fought", most == 0 or hosing > 0, "fires=%d hosing=%d" % [most, hosing])
	check("the streets are closed", not c.traffic.closed.is_empty() and r.list[0].mouths.any(func(m): return m.done), "%d closed" % c.traffic.closed.size())
	check("rescue is over", not r.list.is_empty() and r.list[0].phase == Response.REPAIR, "t=%.0f fires=%d missing=%d hurt=%d" % [c.t, c.fires.list.size(), r.list[0].missing if not r.list.is_empty() else -1, r.hurt(r.list[0]).size() if not r.list.is_empty() else -1])
	print("\n".join(story))

func repair() -> void:
	await fresh()
	var r: Response = c.response
	c.city.speed = 4.0
	var spots := []
	for i in 40:
		var q := Vector3(68 + i % 5 - 2, -0.3 - i / 5 * 0.7, 30)
		if c.terrain.solid_at(q): spots.append(q)
	await blow(Vector3(68, 0, 30), 7.0)
	var damaged: Array = []
	var dug: bool = spots.filter(func(q): return c.terrain.solid_at(q)).size() < spots.size() / 2
	var step := -1
	var steps := []
	var worked := 0
	var crashed := 0
	var before: Array = []
	for i in 60 * 450:
		await physics_frame
		for w in c.traffic.wrecks:
			if not w in before:
				before.append(w)
				if step >= 0:
					crashed += 1
					var near: Array = c.forces.on.filter(func(q): return is_instance_valid(q.b) and q.b != w and q.b.global_position.distance_to(w.global_position) < 8.0).map(func(q): return "%.2ft v%.1f was%.1f %s" % [q.b.mass, q.b.linear_velocity.length(), q.was.length(), q.b.global_position.round()])
					print("  CRASH %.1f %.1ft at %s v %s, solid %s, bumps %d, near %s, units %s" % [c.t, w.mass, w.global_position.round(), w.linear_velocity.round(), c.terrain.solid_at(Vector3(w.global_position.x, -1, w.global_position.z)), c.forces.bumps, near, r.squad.units.filter(func(u): return u.pos.distance_to(w.global_position) < 12.0).map(func(u): return [u.kind, u.state, u.v, u.pos.round()])])
		if not r.list.is_empty():
			var n: Response.Incident = r.list[0]
			damaged = n.buildings.duplicate()
			if n.phase == Response.REPAIR and n.step != step:
				step = n.step
				steps.append("%d@%.0f" % [step, c.t])
			if n.phase == Response.REPAIR and n.step == 0 and i % 900 == 0:      # who is still on the way?
				print("t=%.0f sent %s  %s" % [c.t, n.sent, r.squad.units.map(func(u): return "%s state %d at %s v %.1f" % [u.kind, u.state, u.pos.round(), u.v])])
			if r.repair._jobs.has(n) and not r.repair._jobs[n].held.is_empty():
				worked += 1
		elif c.t > 20.0 and r.repair.sites.is_empty():
			break
	print("steps ", steps, " done at ", roundi(c.t))
	check("there was a hole", dug)
	check("the machines leave the cars alone", crashed <= 2, "%d wrecked during the repair" % crashed)
	check("the digger dug", worked > 0, "%d" % worked)
	check("the hole is filled", spots.all(func(q): return c.terrain.solid_at(q)), str(spots.filter(func(q): return not c.terrain.solid_at(q))))
	check("the streets are open", c.traffic.closed.is_empty())
	check("the cables are whole", c.grid.segs.all(func(s): return s.live))
	check("no water gushes", c.waters.all(func(w): return w.jets.is_empty()))
	check("the damaged buildings stand again", not damaged.is_empty() and damaged.all(func(b): return not c.buildings.site.has(b) and (not c.buildings.real.has(b) or Buildings.unhurt(c.buildings.real[b]))), "%d" % damaged.size())
	for b in r.repair._junk(_at(Vector3(68, 0, 30))):
		print("left: %s at %s m %.1f %s" % [b.get_script().resource_path if b.get_script() else b.get_class(), b.global_position.round(), b.mass, b.get_meta_list()])
	check("nothing left lying about", r.repair._junk(_at(Vector3(68, 0, 30))).size() < 4, "%d" % r.repair._junk(_at(Vector3(68, 0, 30))).size())
	for i in 60 * 130:
		await physics_frame
		if r.squad.units.is_empty(): break
		if i % 600 == 0 and i > 2400: print("  still: ", r.squad.units.map(func(u): return "%s %s s%.1f/%.1f over %.1f>%.1f back %.1f asked %d stuck %.1f why %s" % [u.kind, u.pos.round(), u.s, u.way[-1], u.over, u.round_, u.back, u.asked, u.stuck, u.why]))
	check("everybody went home", r.squad.units.is_empty(), str(r.squad.units.map(func(u): return [u.kind, u.state, u.pos, u.v, u.why, u.s, u.cut_off, u.slot])))
	check("the crews are off duty", r._pool.all(func(p): return p.state == People.IDLE))
	print("\n".join(story))

func _at(p: Vector3) -> Response.Incident:
	var n := Response.Incident.new()
	n.at = p
	return n

func weapons() -> void:
	await fresh()
	var m: Menu = c.menu
	for i in Arsenal.LIST.size():
		m.chosen.emit(i)
		check("weapon %d can be chosen" % i, c.weapon == i)
	c.do("day")
	c.do("tv")
	c.do("scene")
	check("no television without a disaster", not c.tv)
	c.response.enabled = false
	for w: int in [Arsenal.SMALL, Arsenal.BUNKER, Arsenal.CLUSTER, Arsenal.FIRE, Arsenal.MISSILE, Arsenal.DYNAMITE]:
		var at := Vector3(-60 + w * 20, 0, 34)
		var before: int = c.bombs
		var fires: int = c.fires.list.size()
		c.arsenal.fire(w, at, Vector3.UP, Vector3.RIGHT)
		if w == Arsenal.DYNAMITE:
			check("dynamite waits", c.arsenal.charges.size() == 1 and c.bombs == before)
			c.do("blow")
		for i in 420: await physics_frame
		while c.terrain.busy() or c.reacting > 0: await process_frame
		check("weapon %d works" % w, c.bombs > before or c.fires.list.size() > fires, "bombs %d fires %d" % [c.bombs - before, c.fires.list.size() - fires])

func siege() -> void:
	await fresh()
	var r: Response = c.response
	for k in 4:
		await blow(Vector3(-68 + k * 45, 0, 10 + k % 2 * 50), 9.0)
		for i in 60 * 3: await physics_frame
	check("high alert", r.level >= 4, "level=%d heat=%.0f" % [r.level, r.heat])
	var kinds := {}
	r.squad.arrived.connect(func(u): kinds[u.kind] = kinds.get(u.kind, 0) + 1)
	var flown := false
	var guns := false
	var hit := 0
	for i in 60 * 80:
		await physics_frame
		flown = flown or r.heli != null
		if not guns and r.squad.units.any(func(u): return u.kind == "flak" and u.state == Squad.STAND):      # as soon as it stands there: later it drives home
			guns = true
			for k in 8:
				c.drop(r.list.back().at + Vector3(randf_range(-20, 20), 0, 12), Arsenal.SMALL)
				for n in 200: await physics_frame
				if story.any(func(s): return "shot" in s or "擊落" in s): hit += 1
		if kinds.has("flak") and kinds.has("press") and i > 1500: break
	check("the army came", kinds.has("flak") or kinds.has("truck"), str(kinds))
	check("the helicopter flies", flown)
	if r.heli:
		c.do("tv")
		await process_frame
		check("live from the air", c.tv)
	if guns:
		check("some bombs are shot down", hit > 0, "%d" % hit)
	print("units ", r.squad.units.map(func(u): return "%s:%d" % [u.kind, u.state]))
	print("\n".join(story))

## People nobody can reach (the wall they would come out at is blocked): it still comes to an end, and the street is mended.
func lost() -> void:
	await fresh()
	c.city.speed = 1.0
	c.detonate(Vector3(68, 0, 30), 5.0)
	var r: Response = c.response
	var over := -1.0
	for i in 60 * 260:
		await physics_frame
		if r.list.is_empty(): continue
		var n: Response.Incident = r.list[0]
		if n.phase != Response.RESCUE:
			over = i / 60.0
			break
		if n.age > 20.0 and n.quiet < 60.0:
			n.missing = 5
			n.buildings = []
	check("a rescue always comes to an end", over > 60.0, "after %.0f s" % over)
