extends SceneTree
## Bicycles, couriers, parcel vans, hydrants (C36).
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_cycles.gd
## `-- --part=1` (a lunch hour in the streets), `2` (hydrants, and a bomb).
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh(hour: float) -> Node:
	var c: Node = load("res://crossing.tscn").instantiate()
	c.city.hour = hour
	root.add_child(c)
	current_scene = c
	for i in 8: await physics_frame
	return c

func _initialize() -> void:
	create_timer(420.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(4)
	var args := OS.get_cmdline_user_args()
	if not "--part=2" in args: await lunch()
	if current_scene: current_scene.free()
	if not "--part=1" in args: await broken()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

## Do two boxes overlap, seen from above? half: (across, along)
static func touch(a: Vector3, da: Vector3, ha: Vector2, b: Vector3, db: Vector3, hb: Vector2) -> bool:
	for n: Vector3 in [da, Traffic.right(da), db, Traffic.right(db)]:
		var ra := absf(n.dot(da)) * ha.y + absf(n.dot(Traffic.right(da))) * ha.x
		var rb := absf(n.dot(db)) * hb.y + absf(n.dot(Traffic.right(db))) * hb.x
		if absf((a - b).dot(n)) > ra + rb:
			return false
	return true

func lunch() -> void:
	var c := await fresh(12.0)
	c.city.speed = 0.0
	c.response.enabled = false
	var y: Cycles = c.cycles
	check("a kerb to stop at in front of most doors", range(City.in_town_count).filter(func(n): return not Cycles.kerb(n).is_empty()).size() > 250, "%d" % range(City.in_town_count).filter(func(n): return not Cycles.kerb(n).is_empty()).size())
	check("shops that sell something to eat", y._food.size() > 12, "%d" % y._food.size())
	check("they are on the road", y._count() > 12, "%d of %d" % [y._count(), y._wanted()])
	var cars := {}
	var pillars := {}
	var walls := {}
	var red := 0
	var jumps := 0
	var before := {}
	var vans := 0
	var why := {}
	var stuck := 0.0
	var who := ""
	for i in 60 * 180:
		await physics_frame
		for r in y.rides:
			if not r.out:
				before.erase(r)
				continue
			var at: Vector3 = r.pos + Traffic.right(r.dir) * r.side
			if before.has(r):
				if before[r][0].distance_to(at) > 0.4:
					jumps += 1
					print("JUMP %s -> %s at %s state %d %s" % [before[r][0], at, r.at, r.state, r.path[0] if not r.path.is_empty() else {}])
				if before[r][1] < -Cycles.STOP_AT and r.along() >= -Cycles.STOP_AT and r.at == before[r][2] and c.traffic.light(r.dir, r.at) == 2 and not r.path[0].has("over"): red += 1
			before[r] = [at, r.along(), r.at]
			if i % 6 == 0:
				if r.still > stuck:
					stuck = r.still
					who = "%s %s at %s side %.1f %s" % [r.why, r.state, (r.pos - r.at).snapped(Vector3.ONE * 0.1), r.side, r.path[0].keys()]
				if r.v < 0.05 and r.state == Cycles.RIDE: why[r.why] = why.get(r.why, 0) + 1
				if City.building_at(at.x, at.z, 0.2): walls[r.get_instance_id()] = at.round()
				if Railway.blocked(at.x, at.z, 0.1): pillars[r.get_instance_id()] = at.round()
				for k in c.traffic.cars:
					if not k.waiting and k.pos.distance_to(at) < 5.0 and touch(at, r.dir, Vector2(0.22, 0.8), Traffic.seat(k), k.dir, Vector2(0.9, 2.1) if k.kind not in ["scooter", "moto"] else Vector2(0.3, 0.9)):
						cars["%d %d" % [r.get_instance_id(), k.body.get_instance_id()]] = "%s at %s, bike %s v%.1f d%s '%s' / %s v%.1f d%s at %s left %s" % [r.kind, (at - r.at).snapped(Vector3.ONE * 0.1), "over" if not r.path.is_empty() and r.path[0].has("over") else "", r.v, r.dir.round(), r.why, k.kind, k.v, k.dir.snapped(Vector3.ONE * 0.1), (k.pos - r.at).snapped(Vector3.ONE * 0.1), k.path[0].keys()]
		vans = maxi(vans, c.traffic.cars.filter(func(k): return k.parked).size())
	check("nobody rides through a car", cars.is_empty(), "%d %s" % [cars.size(), cars.values().slice(0, 5)])
	check("nor through a pillar or a house", pillars.is_empty() and walls.is_empty(), "%s %s" % [pillars.values(), walls.values()])
	check("they wait for the green light", red == 0, "%d" % red)
	check("none of them jumps", jumps == 0, "%d" % jumps)
	check("meals are fetched", y.fetched > 0, "%d" % y.fetched)
	check("and brought to a front door", y.delivered > 0, "%d" % y.delivered)
	check("parcel vans stop at the kerb", vans > 0, "%d at a time" % vans)
	check("and the drivers bring the parcels", y.parcels > 0, "%d" % y.parcels)
	print("why they stand ", why, " longest %.0f s %s" % [stuck, who], " riding ", y._count(), " cars ", c.traffic.driving)
	check("the walk sign follows the lights", range(c.curbside._said.size()).filter(func(i): return c.curbside._said[i] == 0 and c.traffic.signals[i].at.length() < 150.0).all(func(i): return c.traffic.light(c.traffic.signals[i].d, c.traffic.signals[i].at) == 0 or c.traffic._phase(c.traffic.signals[i].d, c.traffic.signals[i].at) > 26.0))

func broken() -> void:
	var c := await fresh(12.0)
	c.city.speed = 0.0
	var near := Curbside.hydrants.duplicate()
	near.sort_custom(func(a, b): return a.length() < b.length())
	check("hydrants all over the city", near.size() > 200, "%d" % near.size())
	var h: Vector3 = near[0]
	c.scenery.ensure(h, 2.0)
	for i in 5: await physics_frame
	for k in c.scenery.items:
		if k.mesh == "hydrant" and k.at == h:
			k.body.freeze = false
			k.body.linear_velocity = Vector3(3, 3, 0)
	for i in 60: await physics_frame
	check("one that is knocked over sprays", c.curbside.jets.size() == 1)
	c.scenery.mend(h, 3.0)
	for i in 60: await physics_frame
	check("and stops when it is mended", c.curbside.jets.is_empty())
	var y: Cycles = c.cycles
	for what in ["turn", "hook"]:      # a lorry asks for room, wherever he is at that moment
		var who: Cycles.Ride = null
		for i in 60 * 120:
			await physics_frame
			for r in y.rides:
				if r.out and r.state == Cycles.RIDE and not r.path.is_empty() and r.path[0].has(what) and (what == "turn" or r.path[0].has("back")): who = r
			if who: break
		var room := false
		var leap := 0.0
		if who:
			who.v = 0.0
			who.give = 4.0
			var was: Vector3 = who.pos + Traffic.right(who.dir) * who.side
			for i in 60 * 8:
				await physics_frame
				if not who.out: break
				var now: Vector3 = who.pos + Traffic.right(who.dir) * who.side
				leap = maxf(leap, now.distance_to(was))
				was = now
				room = room or who.side >= 1.2
		check("a cyclist makes room for a lorry (%s)" % what, room and leap < 0.4, "leap %.2f" % leap)
	var at := Vector3.ZERO
	for i in 60 * 40:
		await physics_frame
		var r: Array = y.rides.filter(func(r): return r.out and r.state == Cycles.RIDE and r.v > 2.0)
		if not r.is_empty():
			at = r[0].pos
			break
	var had: int = c.traffic.wrecks.size()
	c.detonate(at, 5.0)
	for i in 120: await physics_frame
	check("a bomb throws the bicycle", c.traffic.wrecks.size() > had)
	var wrong := {}
	for i in 60 * 60:
		await physics_frame
		if i % 10 == 0:
			for r in y.rides:
				if r.out and not c.terrain.solid_at(r.pos + Vector3(0, -1, 0)): wrong[r.get_instance_id()] = r.pos.round()
	check("nobody rides across the hole", wrong.is_empty(), "%s" % [wrong.values()])
	check("and there are still cyclists about", y._count() > 5, "%d" % y._count())
