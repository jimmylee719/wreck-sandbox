extends SceneTree
## The city by the clock (C21): everybody has a home, a place to go and a plan for the day.
##   godot --headless --path . --script res://tests/test_city_life.gd
## Two parts that can run side by side: `-- --part=1` (the plans, and the morning), `2` (the night).
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh(hour: float, day := 0) -> Node:
	var old := current_scene
	if old:
		old.free()
	var c: Node = load("res://crossing.tscn").instantiate()
	c.city.hour = hour
	c.city.day = day
	root.add_child(c)
	current_scene = c
	for i in 8: await physics_frame
	c.response.enabled = false
	return c

func _initialize() -> void:
	create_timer(110.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(9)
	var args := OS.get_cmdline_user_args()
	if not "--part=2" in args: await plans_and_morning()
	if not "--part=1" in args: await night()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func plans_and_morning() -> void:
	var c := await fresh(7.4)
	var l: CityLife = c.city
	var cars := {}
	var crowd := {}
	var homes := {}
	for h in [3, 7, 10, 12, 15, 18, 21]:
		l.hour = h + 0.25
		cars[h] = l.cars()
		crowd[h] = l.crowd()
		var sum := 0.0
		for i in l.use.size():
			if l.use[i] == CityLife.HOME: sum += l.lights(i)
		homes[h] = sum / l.use.count(CityLife.HOME)
		check("everybody is somewhere at %d:15" % h, l.census().reduce(func(a, b): return a + b) >= CityLife.PEOPLE - 4 and l.census().min() >= 0, "%s" % [l.census()])
	check("rush hours in the morning and the evening", cars[7] > cars[10] * 2.0 and cars[18] > cars[15] * 2.0, "cars=%s" % [cars])
	check("people go out for lunch", crowd[12] > crowd[10] * 1.5 and crowd[12] > crowd[15] * 1.5)
	check("homes are lit in the evening and dark at 3 am", homes[21] > 0.5 and homes[3] < 0.05, "%.2f / %.2f" % [homes[21], homes[3]])
	l.hour = 7.25
	l.day = 6
	check("no rush hour on Sunday", l.cars() < cars[7] * 0.5)
	l.day = 0
	var blocked := 0
	for b in City.buildings:
		if b.out == Vector3.ZERO: continue
		for k in 7:
			var p := b.door + b.out * (0.6 + k * 0.4)
			if City.building_at(p.x, p.z, 0.0) or Railway.blocked(p.x, p.z, 0.1): blocked += 1
	check("the way to every front door is free", blocked == 0, "blocked=%d" % blocked)
	l.hour = 7.4
	var wall := 0
	for i in 60 * 40:
		await physics_frame
		if i % 10 == 0:
			for p in c.people.list:
				if p.state == People.WALK and City.building_at(p.pos.x, p.pos.z, 0.0): wall += 1
	check("people come out of their front doors", c.people.left_home > 3, "%d" % c.people.left_home)
	check("and go in where they were going", c.people.entered > 3, "%d" % c.people.entered)
	check("nobody walks through a wall", wall == 0, "%d" % wall)

func night() -> void:
	var c := await fresh(23.9)
	c.city.hour = 0.45
	for i in 60 * 42: await physics_frame
	check("after the last train they stand in the stations", not c.railway.service and c.railway.trains.all(func(t): return t.standing and t.open == 0.0))
	check("nobody waits on a platform or in a train", c.people.list.filter(func(p): return p.state in [People.PLATFORM, People.ABOARD]).size() < 3)
	c.city.hour = 2.5
	c.city.speed = 0.0
	for i in 110: await physics_frame
	var cars: int = c.traffic.cars.filter(func(k): return not k.waiting).size()
	check("hardly a car about in the middle of the night", cars < 25, "%d of %d" % [cars, c.traffic.cars.size()])
	var most := 0.0
	for b in City.buildings: most = maxf(most, c.buildings.glow[b] if c.city.use[b.seed - 1] == CityLife.HOME else 0.0)
	check("the painted houses go dark one by one", most < 0.3, "brightest=%.2f" % most)
	var s: Structure = c.towers[0]
	var share: float = c.buildings.glow[City.buildings[s.home_seed - 1]]
	check("breakable houses show the same windows", s.pieces.filter(func(p): return is_instance_valid(p) and p.home).all(func(p): return p.lit == (p.rank < share)), "share=%.2f" % share)
	c.city.hour = 5.2
	c.city.speed = 1.0
	for i in 60 * 12: await physics_frame
	check("the first train leaves in the morning", c.railway.trains.any(func(t): return not t.standing))
