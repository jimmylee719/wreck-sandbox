extends SceneTree
## The island around the city (C16): land, suburb, farms, harbour, bridges, country roads.
##   godot --headless --path . --script res://tests/test_island.gd
## Three parts: `-- --part=1` (the map, digging), `2` (driving), `3` (coming down).
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh(hour: float) -> Node:
	var old := current_scene
	if old:
		old.free()
	var c: Node = load("res://crossing.tscn").instantiate()
	c.city.hour = hour
	root.add_child(c)
	current_scene = c
	for i in 8: await physics_frame
	c.response.enabled = false
	return c

func wait(sec: float) -> void:
	for i in roundi(sec * 60): await physics_frame

func _initialize() -> void:
	create_timer(110.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(5)
	var args := OS.get_cmdline_user_args()
	var all := not (args.has("--part=1") or args.has("--part=2") or args.has("--part=3"))
	if all or "--part=1" in args: await the_map()
	if all or "--part=2" in args: await driving()
	if all or "--part=3" in args: await coming_down()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func find(kind: int) -> City.Building:
	for b in City.buildings.slice(City.in_town_count):
		if b.works == kind:
			return b
	return null

func the_map() -> void:
	var c := await fresh(12.0)
	var t: DigTerrain = c.terrain
	check("there is a mountain", Land.height(-640, -640) > 100.0, "%.0f m" % Land.height(-640, -640))
	var up := 0
	for i in Land.river_y.size() - 1:
		if Land.river_y[i + 1] > Land.river_y[i]: up += 1
	check("the river runs downhill into the sea", up == 0 and Land.river_y[0] > 60.0 and Land.shore(Land.river[-1].x, Land.river[-1].y) > 0.0)
	var dry := 0
	for i in Land.river.size():
		if Land.height(Land.river[i].x, Land.river[i].y) > Land.river_y[i] - 0.5: dry += 1
	check("there is water in all of its bed", dry == 0, "%d" % dry)
	var steep := 0.0
	var off := 0
	for r in Land.roads:
		for i in r.pts.size() - 1:
			steep = maxf(steep, absf(r.h[i + 1] - r.h[i]) / r.pts[i].distance_to(r.pts[i + 1]))
			var s := float(i) / (r.pts.size() - 1) * r.len
			if not City.in_streets(r.pts[i].x, r.pts[i].y) and not r.bridges.any(func(b): return s > b[0] - 3 and s < b[1] + 3) and absf(City.height(r.pts[i].x, r.pts[i].y) - r.h[i]) > 0.7: off += 1
	check("no road is too steep, all lie on the ground", steep < 0.18 and off == 0, "%.2f, %d" % [steep, off])
	var bad := 0
	var out := City.buildings.slice(City.in_town_count).filter(func(b): return b.works < Works.PIER)      # the rides stand on the pier
	for i in out.size():
		for k in range(i + 1, out.size()):
			var row: bool = [out[i], out[k]].all(func(b): return Outlet.AREA.has_point(Vector2(b.pos.x, b.pos.z)))      # shops side by side
			if out[i].rect(-0.01 if row else 0.3).intersects(out[k].rect(-0.01 if row else 0.3)): bad += 1
	check("no two buildings outside the city touch", bad == 0 and out.size() > 120, "%d, %d buildings" % [bad, out.size()])
	bad = 0
	for w in Land.woods:
		if City.building_at(w[0].x, w[0].z, 1.0) or absf(w[0].y - City.height(w[0].x, w[0].z)) > 0.01 or Land.near_road(w[0].x, w[0].z) < 5.0: bad += 1
	check("the trees stand on free ground", bad == 0 and Land.woods.size() > 1200, "%d of %d" % [bad, Land.woods.size()])
	# the drawn ground, its collider and the numbers agree, also where somebody digs
	var space: PhysicsDirectSpaceState3D = c.get_world_3d().direct_space_state
	var worst := 0.0
	for p: Vector2 in [Vector2(-640, -640), Vector2(-500, -600), Vector2(-820, -480), Vector2(30, -640), Vector2(-560, 40), Vector2(-367, -100), Vector2(-350, 520)]:
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 300, p.y), Vector3(p.x, -30, p.y), 1))
		if h and not h.collider.has_meta("building"):
			worst = maxf(worst, absf(h.position.y - City.height(p.x, p.y)))
	check("one stands on the ground one sees", worst < 0.1, "%.2f" % worst)
	var top := Vector3(-600, City.height(-600, -560), -560)
	check("there is rock under the grass of the mountain", t.solid_at(top - Vector3(0, 2, 0)) and not t.solid_at(top + Vector3(0, 1.5, 0)))
	t.carve(top, 7.0, true)
	await wait(1.0)
	check("a bomb digs a hole into the mountain", not t.solid_at(top - Vector3(0, 2, 0)) and t.solid_at(top - Vector3(0, 9, 0)))
	var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3(0, 60, 0), top - Vector3(0, 30, 0), 1))
	check("and one falls into it", h and h.position.y < top.y - 2.0, "%.1f below" % (top.y - h.position.y if h else 0.0))
	h = space.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3(22, 90, 22), top + Vector3(22, -60, 22), 1))
	var beside := City.height(top.x + 22, top.z + 22)
	check("the slope beside it stays where it was", h and absf(h.position.y - beside) < 0.35, "%.2f" % (h.position.y - beside if h else 9.0))

func driving() -> void:
	var c := await fresh(7.4)
	var k: Country = c.country
	check("country roads lead into the city", k.gates.size() == 5, "%d" % k.gates.size())
	check("cars stand in front of the houses", k.cars.size() > 40, "%d" % k.cars.size())
	c.target = Vector3(-560, 0, 30)
	var went := {}
	var bodies := {}
	for a in k.cars: bodies[a.body] = true
	var close := 0
	var jump := 0.0
	var was := {}
	var away := 0
	var guests := {}      # cars from the city out in the country
	for i in 60 * 70:
		await physics_frame
		if i % 6 == 0:
			var on := k.cars.filter(func(a): return a.state != Country.PARKED)
			for a in k.cars:
				if not bodies.has(a.body): guests[a.body] = true
			for a in on:
				went[a.body] = true
				if was.has(a.body): jump = maxf(jump, was[a.body].distance_to(a.pos))
				for b in on:
					if a != b and a.pos.distance_to(b.pos) < 2.0: close += 1
				var ground := City.height(a.pos.x, a.pos.z)
				if k._bridge_at(a.road, a.s).is_empty() and a.state == Country.DRIVE and absf(a.pos.y - ground) > 1.2: away += 1
			was = {}
			for a in on: was[a.body] = a.pos
	var into: int = c.traffic.cars.filter(func(a): return bodies.has(a.body)).size()
	for i in 60 * 120:      # few live in the city and work outside: wait for the first of them
		if not guests.is_empty(): break
		await physics_frame
		for a in k.cars:
			if not bodies.has(a.body): guests[a.body] = true
	var from := guests.size()
	check("people drive to work", went.size() > 6, "%d" % went.size())
	check("some of them into the city", into > 0, "%d" % into)
	check("and others out of it", from > 0, "%d" % from)
	check("they do not run into each other", close < 6, "%d" % close)
	check("or jump about", jump < 3.0, "%.1f m" % jump)
	check("and stay on the road", away == 0, "%d" % away)
	var out: int = c.people.list.filter(func(p): return p.state == People.LANE).size()
	check("people walk along the lanes", out > 4, "%d" % out)

func coming_down() -> void:
	var c := await fresh(12.0)
	var kinds := [Works.HOUSE, Works.MILL, Works.SILO, Works.STACK, Works.CRANE, Works.SHIP, Works.ARCH, Works.STONE, Works.BEAMS, Works.DEPOT, Works.TANK]
	var made := {}
	for w: int in kinds:
		made[w] = c.buildings.promote(find(w))
	await wait(1.5)
	for w: int in kinds:
		var s: Structure = made[w]
		var least := s.pieces.filter(func(p): return p.need > 0 and p.rests.size() < p.need)
		check("%s stands by itself" % Works.NAMES[w], s.broken_count == 0 and s.dynamic.is_empty() and least.is_empty(), "blocks=%d" % s.pieces.size())
	# the arch bridge: one cut in the arch and the road comes down
	var arch: Structure = made[Works.ARCH]
	var rib: Piece = arch.pieces.filter(func(p): return p.role == Works.POST and p.level == 1 and p.position.z > 0.0)[4]
	for l in rib.links: arch._break(l)
	var stack: Structure = made[Works.STACK]
	for p in stack.pieces:
		if p.level == 0 and p.position.x > -0.5:
			for l in p.links: stack._break(l)
	var tanks := City.buildings.filter(func(b): return b.works == Works.TANK)
	c.drop(tanks[0].pos + Vector3(4, 0, 0), 1)
	c.drop(find(Works.HOUSE).pos, 1)
	await wait(9.0)
	var down := func(s: Structure) -> int: return s.pieces.filter(func(p): return not is_instance_valid(p) or p.released).size()
	check("cut an arch and the bridge comes down", down.call(arch) > arch.pieces.size() * 0.5, "%d of %d" % [down.call(arch), arch.pieces.size()])
	check("a chimney without its foot falls over", down.call(stack) > stack.pieces.size() * 0.7, "%d of %d" % [down.call(stack), stack.pieces.size()])
	check("one oil tank sets off the next", c.bombs > 3, "%d explosions" % c.bombs)
	check("nothing fell out of the world", c.towers.all(func(s): return s.fallen_out < 4), str(c.towers.map(func(s): return s.fallen_out)))
