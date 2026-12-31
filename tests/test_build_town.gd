extends SceneTree
## The player's own town (D06). part 1: planning again gives the same town, and the changes take; part 2: a whole city with it.
##   godot --headless --path . --script res://tests/test_build_town.gd -- --part=1
var fails := 0
var c: Node

func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok: fails += 1

func _initialize() -> void:
	create_timer(400.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	Saves.dir = "user://test_cities/"
	if "--part=2" in OS.get_cmdline_user_args(): await whole()
	else: plans()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)

func census() -> Dictionary:
	return {"houses": City.buildings.size(), "town": City.in_town_count, "trees": City.street_trees.size(), "park": City.park_trees.size(), "palms": City.palms.size(), "lamps": City.lamps.size(),
		"banks": City.banks.size(), "stations": City.stations.size(), "roads": Land.roads.size(), "fields": Land.fields.size(), "woods": Land.woods.size(), "fences": Outskirts.fences.size(), "slots": Outskirts.slots.size(),
		"shops": Outlet.shops.size(), "zoo": Zoo.things.size(), "farm": Farm.things.size(), "outlet": Outlet.things.size(), "aqua": Aquarium.things.size(), "ramps": Highway.ramps.size(), "line": Highway.line.size(), "poles": Outlet.poles.size(),
		"pens": Zoo.pens.size(), "airport": Airport.halls.size(), "park sections": Park.sections.size()}

func looks() -> Array:
	return City.buildings.map(func(b): return [b.pos, b.works, b.floors, b.wall, b.seed, b.out])

func some() -> Dictionary:
	var e := {}
	var n := 0
	for i in range(City.MIDDLE.size() + City.LANDMARKS.size(), City.town_lots.size()):
		var b := City.town_lots[i]
		if City.stations.any(func(s): return s.b == b) or b in City.banks: continue
		n += 1
		if n % 5 == 0: e[b.lot] = [-1, 1, -1, 0]
		elif n % 3 == 0:
			var ways := Builder.ways(b)
			var how: int = ways[n % ways.size()]
			e[b.lot] = [how, Builder.storeys(b, how)[-1], n % 8, 0]
	return e

func plans() -> void:
	City.plan()
	Highway.plan()
	var first := census()
	var was := looks()
	City._stale = true
	City.plan()
	Highway.plan()
	check("planned again it is the same town", looks() == was)
	check("and nothing is there twice", census() == first, str(first.keys().filter(func(k): return census()[k] != first[k])))
	check("every house may stay as it is", City.town_lots.slice(12).all(func(b): return b.lot_floors in Builder.storeys(b, b.lot_works) or b.lot_works == Works.RC), str(City.town_lots.slice(12).filter(func(b): return not b.lot_floors in Builder.storeys(b, b.lot_works)).size()))
	var e := some()
	City.use(e)
	City.plan()
	Highway.plan()
	var trees := e.values().filter(func(q): return q[0] == -1).size()
	check("some lots have trees now", City.in_town_count == first.town - trees, "%d of %d houses, %d lots with trees" % [City.in_town_count, first.town, trees])
	var ok := 0
	for b in City.buildings.slice(0, City.in_town_count):
		if e.has(b.lot) and b.works == e[b.lot][0] and b.floors == e[b.lot][1]: ok += 1
	check("the others are built the way it was asked", ok == e.size() - trees, "%d of %d" % [ok, e.size() - trees])
	check("numbers and places still agree", range(City.buildings.size()).all(func(i): return City.buildings[i].seed == i + 1))
	check("firemen, police, doctors and builders still have their houses", City.stations.size() == first.stations and City.banks.size() == first.banks)
	var s := Builder.code(e)
	check("the town fits into a line of text", Builder.from_code(s) == e, "%d letters for %d changes" % [s.length(), e.size()])
	check("nonsense is no town", Builder.from_code("hello") == null and Builder.from_code("WRECK1-abcd") == null and Builder.clean({"x": 3, Vector2i(1, 1): [99, 3, 0, 0], Vector2i(2, 2): [0, 999, 77, 0]}) == {Vector2i(2, 2): [0, 15, 7, 0]})
	City.use({})
	City.plan()
	Highway.plan()
	check("and back again", looks() == was)

func scene_() -> void:
	change_scene_to_file("res://crossing.tscn")
	await process_frame
	while current_scene == null or current_scene == c or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	for i in 8: await physics_frame

func whole() -> void:
	City.plan()
	var e := some()
	Saves.pending = {"plan": e, "hour": 8.0, "day": 1, "speed": 1.0, "seed": 9, "view": [Vector3.ZERO, 0.2, -0.7, 60.0, 1]}
	await scene_()
	check("the new town stands", City.edits == e and City.in_town_count < City.town_lots.size(), "%d houses" % City.in_town_count)
	for i in 60 * 40: await physics_frame
	check("people live in it", c.city.census()[3] + c.city.census()[2] > 20, str(c.city.census()))
	c.drop(Vector3(4, 0, 4), 1)
	c.drop(Vector3(-100, 0, 0), 1)
	for i in 60 * 20: await physics_frame
	check("it can be bombed", c.bombs == 2 and c.terrain.solid_at(Vector3(4, -1, 4)) == false)
	var d := Saves.unpack(Saves.pack(Saves.take(c)))
	check("a saved city passes for one", Saves.sound(d))
	d.erase("houses")
	check("half a city does not", not Saves.sound(d))
	Missions.wanted = "fountain"
	await scene_()
	check("a mission is played in the town as it always was", City.edits.is_empty() and City.in_town_count == City.town_lots.size())
