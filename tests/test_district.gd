extends SceneTree
## The whole district (C13): what is far from the middle works just as well, and things that are only drawn
## turn into real ones (and back) without anything going missing.
##   godot --headless --path . --script res://tests/test_district.gd
## Two parts that can run side by side: add `-- --part=1` or `-- --part=2`.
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

func ray(c: Node, from: Vector3, to: Vector3) -> Dictionary:
	return c.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 0xffffffff))

func _initialize() -> void:
	create_timer(150.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(7)
	var args := OS.get_cmdline_user_args()
	if not "--part=2" in args: await swapping()
	if not "--part=1" in args: await services()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func swapping() -> void:
	var c := await fresh()
	var all := City.buildings
	check("a district full of buildings", all.size() > 400, "buildings=%d" % all.size())
	var clash := 0
	for a in all:
		if a.works >= Works.PIER: continue      # the rides stand on the pier, test_park looks at them
		if City.ground_kind(a.pos) != 2: clash += 1
		for b: City.Building in City.by_block[a.block]:
			if a != b and a.rect(0.0).intersects(b.rect(0.0)): clash += 1
	check("no building stands in another or on a street", clash == 0, "clashes=%d" % clash)
	check("only the middle is made of blocks at first", c.towers.size() == Buildings.KEEP, "real=%d" % c.towers.size())
	# one far from the middle
	var b: City.Building = City.by_block[Vector2i(2, 2)][0]
	var top := b.size().y
	var hit := ray(c, b.pos + Vector3(0, top + 20, 0), b.pos + Vector3(0, 1, 0))
	check("a painted building is solid", not hit.is_empty() and hit.position.y > top - 0.5, "roof at %.1f of %.1f m" % [hit.get("position", Vector3.ZERO).y, top])
	var s: Structure = c.buildings.promote(b)
	for i in 3: await physics_frame
	check("the real one has the same size", absf(s.standing_height() - top) < 0.6 or absf(s.floors * s.storey - top) < 0.6, "%.1f / %.1f m" % [s.standing_height(), top])
	for i in 60: await physics_frame
	check("the real one stands by itself", Buildings.unhurt(s) and s.dynamic.is_empty())
	c.buildings._demote(b)
	for i in 3: await physics_frame
	hit = ray(c, b.pos + Vector3(0, top + 20, 0), b.pos + Vector3(0, 1, 0))
	check("and turns back into a painted one", not c.buildings.real.has(b) and not is_instance_valid(s) and hit.collider.has_meta("building"))
	# a bomb there
	await blow(c, b.pos, 11.0)
	for i in 300: await physics_frame
	var r: Structure = c.buildings.real[b]
	check("a far building comes down like the ones in the middle", r.standing_height() < top * 0.5, "%.1f -> %.1f m" % [top, r.standing_height()])
	check("the middle did not notice", Buildings.unhurt(c.towers[0]) and Buildings.unhurt(c.towers[1]))
	var air := 0
	for i in c.scenery.items:
		if i.standing() and not (i.kind == "box" and i.at.y > 1.0) and not c.park.solid(i.at + Vector3(0, -1.0, 0)): air += 1      # containers stand on one another
	check("no lamp, tree or light is left hanging over the hole", air == 0, "in the air=%d" % air)
	var twice: int = all.filter(func(x): return c.buildings.real.has(x) == c.buildings._bodies.has(x)).size()
	check("every building is there exactly once", twice == 0, "wrong=%d" % twice)

func services() -> void:
	var c := await fresh()
	# the beach
	var a := 0.3
	var shore := City.coast(a) - 12.0
	var p := Vector3(cos(a) * shore, 0, sin(a) * shore)
	p.y = City.height(p.x, p.z)
	await blow(c, p, 7.0)
	check("the beach can be dug up", not c.terrain.solid_at(p + Vector3(0, -2, 0)) and c.terrain.solid_at(p + Vector3(0, -14, 0)))
	# subway far from the middle
	await blow(c, Vector3(0, 0, -200), 11.0)
	check("the tunnel opens far from the middle too", c.metro.breached and not c.metro.track_ok(-200.0) and c.metro.track_ok(0.0))
	# electricity: a cut in one of the rows
	c.grid.blast(Vector3(60, 0, 2 * City.BLOCK - 7.8), 4.0, c.terrain.solid_at)
	for i in 90: await physics_frame
	var off := func(b: Vector2i) -> bool: return not c.grid.loads.filter(func(l): return l.pos.distance_to(Vector3(b.x + 0.5, 0.1, b.y + 0.5) * City.BLOCK) < 1.0)[0].on
	check("a cut row is dark behind the cut only", off.call(Vector2i(2, 1)) and not off.call(Vector2i(-2, 1)) and not off.call(Vector2i(2, 0)) and not off.call(Vector2i(2, 2)))
	check("its traffic lights are out, the others work", c.traffic.dark.has(Vector3(3, 0, 2) * City.BLOCK) and c.traffic.powered)
	# traffic all over town
	var places := {}
	for i in 900:
		await physics_frame
		if i % 30 == 0:
			for k in c.traffic.cars:
				if not k.waiting: places[k.at] = true
	check("cars drive all over the district", places.size() > 60, "crossings=%d of 81" % places.size())
	var lost: int = c.traffic.cars.filter(func(k): return not k.waiting and City.ground_kind(k.pos) == 2).size()
	check("no car leaves the streets", lost == 0, "lost=%d" % lost)
	# people turn up where the player looks
	c.target = Vector3(136, 0, 136)
	for i in 400: await physics_frame
	var near: int = c.people.list.filter(func(w): return w.node.visible and w.pos.distance_to(c.target) < 140.0).size()
	check("people are where the player looks", near > 60, "people=%d" % near)
	var inside: Array = c.people.list.filter(func(w): return w.node.visible and City.building_at(w.pos.x, w.pos.z, 0.0) != null and not (w.state == People.ROUTE and w.aim in ["in", "street"]))      # those are in a doorway
	check("nobody walks through a building", inside.is_empty(), str(inside.map(func(w): return [w.state, w.aim, w.pos, w.floor_y])))
