extends SceneTree
## The aquarium and the outlet village (C47, C48).
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_places.gd
## `-- --part=1` (the aquarium), `2` (the outlet village).
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh(hour: float, at: Vector3) -> Node:
	var c: Node = load("res://crossing.tscn").instantiate()
	c.city.hour = hour
	root.add_child(c)
	current_scene = c
	c.target = at
	for i in 8: await physics_frame
	c.city.speed = 0.0
	c.response.enabled = false
	return c

func _initialize() -> void:
	create_timer(420.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(9)
	var args := OS.get_cmdline_user_args()
	if not "--part=2" in args: await sea()
	if current_scene: current_scene.free()
	if not "--part=1" in args: await mall()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func inside(c: Crowd) -> Dictionary:
	var bad := {}
	for g in c.folks:
		if g.p.state == People.DUTY and g.p.node.visible:
			for r in c.walls:
				if r.grow(-0.5).has_point(Vector2(g.p.pos.x, g.p.pos.z)): bad["fence"] = g.p.pos.round()
			if City.building_at(g.p.pos.x, g.p.pos.z, -0.4): bad["building"] = g.p.pos.round()
	return bad

func sea() -> void:
	var c := await fresh(11.6, Vector3(130, 0, 372))
	var a: Aquarium = c.aquarium
	check("it stands on dry land in the sea", City.height(98, 400) > -0.3 and City.height(98, 445) < -2.0, "%.1f %.1f" % [City.height(98, 400), City.height(98, 445)])
	var out := 0
	var bad := {}
	for i in 60 * 40:
		await physics_frame
		if i % 10 == 0:
			for f in a.tank.fish:
				if f.state == Aquarium.SWIM and not Aquarium.TANK.grow(0.1).has_point(f.pos): out += 1
			bad.merge(inside(a.crowd))
	check("the fish stay in the water", out == 0, "%d" % out)
	check("visitors walk where they can", bad.is_empty() and a.crowd.visits > 40, "%s, %d visits" % [bad, a.crowd.visits])
	c.city.hour = 13.2
	for i in 60 * 45: await physics_frame
	c.city.hour = 13.6
	var most := 0
	var high := 0.0
	for i in 60 * 40:
		await physics_frame
		if i % 20 == 0:
			most = maxi(most, a.crowd.folks.filter(func(g): return g.p.state == People.DUTY and g.p.pos.distance_to(Aquarium.POOL) < 22.0 and g.p.floor_y > 0.3).size())
			for f in a.pool.fish: high = maxf(high, f.pos.y)
	check("the dolphins jump through the hoop", a.jumps >= 8 and a.through >= a.jumps - 1, "%d jumps, %d through, %.1f m high" % [a.jumps, a.through, high])
	check("people sit on the stands", most >= 8, "%d" % most)
	c.detonate(Aquarium.TANK.get_center() + Vector3(0, -2.0, 7.0), 5.0)
	for i in 60 * 5: await physics_frame
	check("the tank bursts and everybody leaps into the sea", a.tank.broken and a.tank.level < 0.05 and a.tank.fish.all(func(f): return f.state == Aquarium.SEA), "level %.2f, in the sea %d of %d" % [a.tank.level, a.tank.fish.filter(func(f): return f.state == Aquarium.SEA).size(), a.tank.fish.size()])
	c.terrain.fill(Vector3(98, 0, 372), 13.0, 0.0)      # somebody fills the hole
	for i in 60 * 100:
		await physics_frame
		if not a.tank.broken and a.tank.fish.all(func(f): return f.state == Aquarium.SWIM): break
	check("it is mended, filled, and they come home", not a.tank.broken and a.tank.fish.all(func(f): return f.state == Aquarium.SWIM and Aquarium.TANK.grow(0.3).has_point(f.pos)), "broken %s, panes %d, level %.2f, home %d" % [a.tank.broken, a.tank.done, a.tank.level, a.tank.fish.filter(func(f): return f.state == Aquarium.SWIM).size()])

func mall() -> void:
	var c := await fresh(14.0, Vector3(-46, 0, -355))
	var o: Outlet = c.outlet
	check("nine shops and a tower", Outlet.shops.size() == 9 and Outlet.tower != null)
	var bad := {}
	var worst := 0.0
	var was: Vector3 = o.train[0].position
	var hit := 0
	for i in 60 * 120:
		await physics_frame
		worst = maxf(worst, was.distance_to(o.train[0].position))
		was = o.train[0].position
		if i % 10 == 0:
			bad.merge(inside(o.crowd))
			for n in o.train:
				if City.building_at(n.position.x, n.position.z, 0.3): hit += 1
	check("shoppers walk where they can", bad.is_empty() and o.crowd.visits > 60, "%s, %d visits" % [bad, o.crowd.visits])
	check("they come out with bags", o.crowd.bought > 10 and o.crowd.folks.any(func(g): return g.bag.visible), "%d" % o.crowd.bought)
	check("the train goes round", o.run > 60.0 and worst < 0.1 and hit == 0, "%.0f m, %.2f m in one frame, %d" % [o.run, worst, hit])
	c.detonate(o.train[0].position + Vector3(2, 0, 0), 4.0)
	for i in 60: await physics_frame
	check("a bomb throws it about", o.train.is_empty() and o.wreck.size() == Outlet.CARS)
	for i in 60 * 7: await physics_frame
	check("shoppers run", o.crowd.folks.filter(func(g): return g.home or g.p.state != People.DUTY).size() > 25, "%d" % o.crowd.folks.filter(func(g): return g.home or g.p.state != People.DUTY).size())
	var b: City.Building = Outlet.shops[5]
	c.detonate(b.pos + Vector3(0, 2, 0), 9.0)
	for i in 60 * 6: await physics_frame
	var node: Node3D = c.daily._signs.filter(func(s): return s[1] == b)[0][0]
	check("a shop that falls takes its front with it", not node.visible)
