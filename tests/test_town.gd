extends SceneTree
## Banks, shops, buses on their lines, rubbish (C36).
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_town.gd -- --part=1
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh(hour: float, at := Vector3.ZERO) -> Node:
	var c: Node = load("res://crossing.tscn").instantiate()
	c.city.hour = hour
	root.add_child(c)
	current_scene = c
	for i in 8: await physics_frame
	c.city.speed = 0.0
	c.target = at
	return c

func _initialize() -> void:
	create_timer(300.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(4)
	var args := OS.get_cmdline_user_args()
	if not "--part=2" in args: await lines()
	if current_scene: current_scene.free()
	if not "--part=1" in args: await money()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func lines() -> void:
	var c := await fresh(12.0)
	var t: Traffic = c.traffic
	var stops := {}
	var guess := {}
	var off := []
	var signed := []             # later than the board said, or earlier
	var lost := 0
	var errand := [0, 0]         # looks at the armoured van, and how often it had something to do
	for i in 60 * 170:
		await physics_frame
		if i % 60 == 0:
			for k in t.cars:
				if k.kind == "armored":
					errand[0] += 1
					errand[1] += int(k.waiting or not k.goal.is_empty() or not k.drop.is_empty())
		for k in t.cars:
			if k.waiting: continue
			if k.kind == "bus":
				var s := Buses.along(k.line, k.pos, k.dir)
				if i % 30 == 0 and s < 0.0 and not k.path[0].has("turn"): lost += 1
				if k.bus > 0.0:
					stops[k.served] = true
					for g in guess.keys():
						if g[0] == k.line and g[1].distance_to(k.pos) < 1.5:
							off.append(absf((i - guess[g][0]) / 60.0 - guess[g][1]))
							signed.append(roundi((i - guess[g][0]) / 60.0 - guess[g][1]))
							guess.erase(g)
		if i == 60 * 30:
			for s in Daily.stops:
				for line in 4:
					var at := Buses.along(line, s[0], s[1])
					var due: float = c.buses.due(line, at) if at >= 0.0 else -1.0
					if due > 12.0 and due < 70.0: guess[[line, s[0]]] = [i, due]
	var n: int = t.cars.filter(func(k): return k.kind == "bus" and not k.waiting).size()
	check("the buses are out", n >= 6, "%d" % n)
	check("they stay on their lines", lost < 25, "%d samples off" % lost)
	check("they serve many stops", stops.size() > 18, "%d" % stops.size())
	off.sort()
	signed.sort()
	print("  late by ", signed)
	check("the board at the stop is about right", off.size() > 5 and off[off.size() / 2] < 25.0, "median %.0f s off, %d buses" % [off[off.size() / 2] if off else -1.0, off.size()])
	check("taxis pick people up and set them down", t.fares + t.dropped > 0, "%d in, %d out" % [t.fares, t.dropped])
	check("cars get where they want to go", t.arrived > 25, "%d" % t.arrived)
	check("the armoured van fetches the takings or is on its way", errand[0] > 60 and errand[1] > errand[0] * 0.6, "%d of %d looks, %d sacks" % [errand[1], errand[0], c.cycles.takings])
	check("no standstill", t.cars.filter(func(k): return not k.waiting and not k.parked and k.still > 45.0).size() < 3, "%d" % t.cars.filter(func(k): return not k.waiting and k.still > 45.0).size())

func money() -> void:
	City.banks = []
	var c := await fresh(11.0)
	check("two banks", City.banks.size() == 2)
	var b := City.banks[0]
	c.target = b.door
	for i in 60 * 25: await physics_frame
	check("a guard stands at the door", c.bank.guards[0].node.visible and c.bank.guards[0].pos.distance_to(b.door) < 2.5)
	var users: int = Daily.spots.filter(func(s): return s.act.begins_with("atm") and s.who).size()
	check("somebody is at the cash machine", users > 0, "%d" % users)
	check("columns along the front", Daily.things.filter(func(q): return q[1] == "bankcol").size() >= 6, "%d" % Daily.things.filter(func(q): return q[1] == "bankcol").size())
	var shut: int = c.bank._shut.filter(func(s): return s[0].visible).size()
	c.city.hour = 3.5
	for i in 130: await physics_frame
	var late: int = c.bank._shut.filter(func(s): return s[0].visible).size()
	check("shutters come down at night", late > shut + 8, "%d, by day %d" % [late, shut])
	check("the rubbish is put out", c.bank.piles.filter(func(q): return q[1]).size() > 40, "%d" % c.bank.piles.filter(func(q): return q[1]).size())
	c.city.hour = 11.0
	for i in 130: await physics_frame
	check("and gone in the morning", c.bank.piles.filter(func(q): return q[1]).is_empty())
	c.detonate(b.door + Vector3(0, 0.5, 0) + b.out, 5.0)
	for i in 90: await physics_frame
	check("money comes out", c.events._notes.size() > 150, "%d" % c.events._notes.size())
	var v: RigidBody3D = c.bank.vaults[b]
	for i in 60 * 6: await physics_frame
	check("the vault is whole", is_instance_valid(v) and v.position.y > -12.0, "%s" % v.position.round())
	check("people pick it up", c.people.list.any(func(p): return p.state == People.GRAB))
	check("fire escapes, water towers and screens", c.facades.escapes > 10 and c.facades.tanks > 10 and c.facades.screens == 8, "%d %d %d" % [c.facades.escapes, c.facades.tanks, c.facades.screens])
	var e: Facades.Extra = c.facades.extras.filter(func(q): return q.tank != Vector3.INF)[0]
	c.target = e.b.pos
	c.detonate(e.b.pos + e.b.out * (e.b.size().x * 0.5), 6.0)
	for i in 60: await physics_frame
	check("a water tower comes down with its house", c.facades.toppled > 0 and not e.node.visible)
