extends SceneTree
## Farms and the zoo (C37, C38).
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_farm.gd
## `-- --part=1` (a working day on the farms), `2` (the zoo), `3` (bombs: fences down, animals out, everybody home again).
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
	return c

func _initialize() -> void:
	create_timer(420.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(6)
	var args := OS.get_cmdline_user_args()
	var part := 0
	for a in args:
		if a.begins_with("--part="): part = int(a.substr(7))
	if part in [0, 1]: await day()
	if current_scene: current_scene.free()
	if part in [0, 2]: await zoo()
	if current_scene: current_scene.free()
	if part in [0, 3]: await bang()
	if current_scene: current_scene.free()
	if part in [0, 4]: await crop()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func outside(p: Animals.Pen) -> int:
	return p.here.filter(func(b): return b.state != Animals.INSIDE and not p.rect.grow(0.6).has_point(Vector2(b.pos.x, b.pos.z))).size()

func day() -> void:
	var c := await fresh(12.0, Vector3(-104, 0, -462))
	c.city.speed = 0.0
	c.response.enabled = false
	var f: Farm = c.farm
	check("every farmyard has a meadow and a field", f.yards.all(func(y): return y.pen != null and y.fields.size() >= 1), str(f.yards.map(func(y): return y.fields.size())))
	check("every meadow has a gate and a fence round it", f.yards.all(func(y): return y.pen == null or y.pen.gate != Vector3.INF and y.pen.items.size() > 15))
	var hit := {}
	var worst := 0.0
	var was := {}
	var out := 0
	var through := 0
	for i in 60 * 150:
		await physics_frame
		if i % 1800 == 0:        # look at one farm after the other
			c.target = f.yards[(i / 1800) % 6].at
		for y in f.yards:
			if y.at.distance_to(c.people.focus) > 290.0:
				was.erase(y.tractor)
				was.erase(y.combine)
				continue
			for m: Farm.Machine in [y.tractor, y.combine]:
				if m.state == 0:
					continue
				if was.has(m):
					worst = maxf(worst, was[m].distance_to(m.pos))
				was[m] = m.pos
				var b := City.building_at(m.pos.x, m.pos.z, 0.6)
				if b:
					hit["%d %s" % [y.n, "combine" if m.node.reel else "tractor"]] = m.pos
				for p in c.herd.pens:
					if p.gate != Vector3.INF and p.rect.has_point(Vector2(m.pos.x, m.pos.z)):
						hit["%d in a meadow" % y.n] = m.pos
		if i % 60 == 0:
			for y in f.yards:
				if y.pen: out = maxi(out, outside(y.pen))
	check("machines never drive through a building or a meadow", hit.is_empty(), str(hit))
	check("they move smoothly", worst < 0.2, "%.2f m in one frame" % worst)
	check("rows get done", f.harvested + f.ploughed + f.sown >= 6, "%d cut, %d ploughed, %d sown" % [f.harvested, f.ploughed, f.sown])
	check("the herds stay in their meadows at noon", out == 0, "%d outside" % out)
	c.city.hour = 19.2           # evening: home to the barn
	c.target = f.yards[0].at
	var herd: Animals.Pen = f.yards[0].pen
	for i in 60 * 160:
		await physics_frame
		if i > 60 * 20 and herd.here.all(func(b): return b.state == Animals.INSIDE) and f.yards[0].tractor.state in [0, 3] and f.yards[0].combine.state in [0, 3]: break
	check("in the evening they go to the barn", herd.here.filter(func(b): return b.state == Animals.INSIDE).size() == herd.here.size(), "%d of %d; the rest %s" % [herd.here.filter(func(b): return b.state == Animals.INSIDE).size(), herd.here.size(), herd.here.filter(func(b): return b.state != Animals.INSIDE).map(func(b): return [b.state, b.pos.round(), b.goal.round()])])
	check("the machines are parked", f.yards.all(func(y): return y.at.distance_to(c.people.focus) > 290.0 or y.tractor.state in [0, 3] and y.combine.state in [0, 3]))
	c.city.hour = 7.0
	var grazing := func() -> int: return herd.here.filter(func(b): return herd.rect.has_point(Vector2(b.pos.x, b.pos.z)) and b.state != Animals.INSIDE).size()
	var sec := 0
	while sec < 160 and (sec < 20 or grazing.call() < herd.here.size()):      # one behind the other through the gate: as long as in the evening
		sec += 1
		for i in 60: await physics_frame
	print("  after ", sec, " s; ", herd.here.map(func(b): return [b.state, b.pos.round(), b.goal.round()]))
	check("in the morning they come out again", herd.here.filter(func(b): return herd.rect.has_point(Vector2(b.pos.x, b.pos.z)) and b.state != Animals.INSIDE).size() >= herd.here.size() - 1, "%d of %d" % [herd.here.filter(func(b): return herd.rect.has_point(Vector2(b.pos.x, b.pos.z)) and b.state != Animals.INSIDE).size(), herd.here.size()])

func crop() -> void:
	var c := await fresh(12.0, Vector3.ZERO)
	await _round_him(c)
	var f: Farm = c.farm
	c.target = f.yards[0].at
	for i in 30: await physics_frame
	# a whole crop, quickly
	var y: Farm.Yard = f.yards[0]
	var fl: Farm.Field = y.fields[0]
	c.city.hour = 12.0
	fl.stage = Farm.BARE
	fl.grown = 0.0
	fl.row = fl.count() - 1
	y.tractor.state = 0
	y.tractor.pos = y.tractor.home
	y.tractor.wait = 0.0
	y.combine.state = 0
	y.combine.pos = y.combine.home
	y.combine.wait = 999.0
	for o in y.fields:
		if o != fl: o.stage = Farm.YOUNG
	for i in 60 * 110:
		await physics_frame
		if fl.stage == Farm.YOUNG: break
		if i % 900 == 899:
			var m: Farm.Machine = y.tractor
			var near: Array = c.people.list.filter(func(p): return p.pos.distance_to(m.pos) < 8.0).map(func(p): return [p.state, p.on_ground(), p.pos])
			print("  tractor state %d %s v %.1f row %d, blocked %s, road %.1f, people %s, animals %s, cars %s" % [m.state, m.pos.round(), m.v, m.row, f._blocked(m), Land.near_road(m.pos.x, m.pos.z), near, f.herd.all.filter(func(b): return b.pos.distance_to(m.pos) < 8.0).map(func(b): return [b.state, b.pos]), c.country.cars.filter(func(o): return o.pos.distance_to(m.pos) < 30.0).map(func(o): return [o.state, o.v, o.pos.round()])])
	check("a field is sown and comes up", fl.stage == Farm.YOUNG, "stage %d, tractor %d at %s" % [fl.stage, y.tractor.state, y.tractor.pos.round()])
	fl.grown = 0.999
	c.city.speed = 1.0
	for i in 60 * 6: await physics_frame
	check("it ripens, and stands there in three dimensions", fl.stage == Farm.RIPE and fl.mi != null)

func zoo() -> void:
	var c := await fresh(11.4, Vector3(62, 0, -400))
	c.response.enabled = false
	c.city.speed = 0.0
	var z: Zoo = c.zoo
	for i in 60 * 5: await physics_frame
	var there := z.crowd.folks.filter(func(g): return g.p.state == People.DUTY)
	check("visitors", there.size() > 20, "%d" % there.size())
	var bad := {}
	var out := 0
	for i in 60 * 90:
		await physics_frame
		if i % 20: continue
		for g in z.crowd.folks:
			if g.p.state == People.DUTY:
				for p in Zoo.pens:
					if p.rect.has_point(Vector2(g.p.pos.x, g.p.pos.z)):
						bad[p.name] = g.p.pos.round()
				if City.building_at(g.p.pos.x, g.p.pos.z, 0.0): bad["building"] = g.p.pos.round()
		for p in Zoo.pens: out = maxi(out, outside(p))
	check("nobody walks through a fence", bad.is_empty(), str(bad))
	check("the animals stay in", out == 0, "%d" % out)
	check("they stop and look", z.crowd.visits > 30, "%d times" % z.crowd.visits)
	c.city.hour = 13.1
	var most := 0
	var hip: Animals.Pen = Zoo.pens[3]
	for i in 60 * 70:
		await physics_frame
		most = maxi(most, hip.here.filter(func(b): return b.pos.distance_to(hip.gate) < 9.0).size())
	check("feeding time: they come to the keeper", z.meals > 0 and most >= 3, "%d of %d came, %d meals" % [most, hip.here.size(), z.meals])
	c.city.hour = 18.5
	for i in 60 * 110: await physics_frame
	check("it closes in the evening", z.crowd.folks.filter(func(g): return g.p.state == People.DUTY).size() <= 3, "%d still there" % z.crowd.folks.filter(func(g): return g.p.state == People.DUTY).size())
	c.city.hour = 22.0
	for i in 60 * 30: await physics_frame
	var lying := 0
	for p in Zoo.pens: lying += p.here.filter(func(b): return b.state == Animals.LIE).size()
	check("at night they sleep", lying > 50, "%d lie down" % lying)

func bang() -> void:
	var c := await fresh(12.0, Vector3(62, 0, -400))
	c.city.speed = 0.0
	c.response.enabled = false
	for i in 60 * 3: await physics_frame
	var h: Animals = c.herd
	var n := h.all.size()
	var lion: Animals.Pen = Zoo.pens[2]
	c.detonate(lion.gate + Vector3(4, 0, 0), 5.0)
	for i in 60 * 14: await physics_frame
	check("a bomb at the fence lets them out", h.escaped > 0, "%d out, %d thrown" % [h.escaped, h.thrown])
	check("nobody is lost", h.all.size() == n and h.all.all(func(b): return b.pos.y > -40.0))
	var fell := h.all.filter(func(b): return b.state == Animals.FLY)
	check("whoever was thrown is on its feet again", fell.is_empty(), "%d" % fell.size())
	for i in 60 * 170:
		await physics_frame
		if h.loose.is_empty() and i > 60 * 30: break
	check("they all come home", h.loose.is_empty(), "%d still out: %s" % [h.loose.size(), h.loose.slice(0, 4).map(func(b): return [b.kind, b.state, b.pos.round(), b.goal.round(), b.pen.upset])])
	check("and are really inside", Zoo.pens.all(func(p): return p.here.all(func(b): return p.rect.grow(1.0).has_point(Vector2(b.pos.x, b.pos.z)))), str(Zoo.pens.map(func(p): return outside(p))))
	var y: Farm.Yard = c.farm.yards[0]
	c.target = y.at
	for i in 60: await physics_frame
	var t: Farm.Machine = y.tractor
	c.farm.blast(t.pos + Vector3(2, 0, 0), 5.0)
	check("a tractor is thrown over", t.body != null)
	for i in 60 * 5: await physics_frame
	check("and does not fall through the ground", t.body.position.y > -6.0, "%.1f" % t.body.position.y)
	t.pos = Vector3(900, 0, 900)
	c.farm._replace(t)
	check("the farmer gets a new one", y.tractor != t and y.tractor.body == null)

## Somebody waits for his bus right in front of the tractor and does not move: slowly round him.
func _round_him(c: Node3D) -> void:
	var m: Farm.Machine = c.farm.yards[0].tractor
	c.target = m.home
	for i in 30: await physics_frame
	m.field = c.farm.yards[0].fields[0]
	m.pos = m.home + m.yard.out * 3.0
	m.dir = m.yard.out
	m.way = [m.pos + m.dir * 30.0]
	m.state = 3
	var p: People.Person = c.people.hire(1)[0]
	var at := m.pos + m.dir * 9.0
	at.y = City.height(at.x, at.z)
	var near := INF
	var turned := 0.0
	for i in 60 * 40:
		p.state = People.WAIT
		p.node.visible = true
		p.pos = at
		p.time = 9.0
		await physics_frame
		var rel := (at - m.pos) * Vector3(1, 0, 1)
		near = minf(near, Vector2(maxf(absf(rel.dot(m.dir)) - 2.0, 0.0), maxf(absf(rel.dot(Traffic.right(m.dir))) - 1.0, 0.0)).length())
		if (m.pos - at).dot(m.yard.out) > 6.0: break
	check("the tractor goes round somebody who stands there", (m.pos - at).dot(m.yard.out) > 6.0 and near > 0.3, "%.1f m past him, %.2f m between them" % [(m.pos - at).dot(m.yard.out), near])
