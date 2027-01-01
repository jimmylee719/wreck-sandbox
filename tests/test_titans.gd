extends SceneTree
## The giants one can call, and the new things to throw (C11).
##   godot --headless --path . --script res://tests/test_titans.gd -- --part=reef
## reef crab kraken manta bear mountain mole trio prism rex: it comes, goes about, breaks houses, has enough, goes home and
## leaves nothing behind · hard: bowling ball, ray, black hole · soft: pranks that break next to nothing · menu: four pages
const WHO := {"reef": Bestiary.REEF, "crab": Bestiary.CRAB, "kraken": Bestiary.KRAKEN, "manta": Bestiary.MANTA, "bear": Bestiary.BEAR, "mountain": Bestiary.MOUNTAIN, "mole": Bestiary.MOLE, "trio": Bestiary.TRIO, "prism": Bestiary.PRISM, "rex": Bestiary.REX}
var fails := 0
var c: Node
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func seconds(s: float) -> void:
	for i in int(s * 60.0): await physics_frame

func broken() -> int:
	return c.towers.reduce(func(n, s): return n + (s.broken_count if is_instance_valid(s) else 0), 0)

func _initialize() -> void:
	create_timer(560.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	for i in 8: await physics_frame
	c.response.enabled = false
	c.war.enabled = false
	for a in OS.get_cmdline_user_args():
		var p := a.get_slice("=", 1)
		if WHO.has(p): await giant(WHO[p])
		elif p == "hard": await hard()
		elif p == "soft": await soft()
		elif p == "menu": await menu()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func giant(i: int) -> void:
	var at := Vector3(60, 0, 60)
	c.target = at
	var people: int = c.people.list.size()
	var b: Beast = c.bestiary.call_up(i, at)
	check("it answers the call", b != null and b.state != Beast.ASLEEP, b.name_key)
	var news := []
	c.response.news.connect(func(t, _a = null, _b = null): news.append(t))
	var t := 0
	while b.state != Beast.HUNT and t < 60 * 30:
		await physics_frame
		t += 1
	check("it arrives", b.state == Beast.HUNT, "%.1f s" % (t / 60.0))
	check("the camera has found it", c._chase == b or c.bestiary._watch == b)
	var was := broken()
	var path := 0.0
	var slip := 0.0
	var torn := 0.0
	var jump := 0.0
	var inside := {}
	var worst := 0.0
	var walker := b as Brute
	for k in 60 * 30:
		var here := b.middle()
		var feet := walker._legs.map(func(q): return [q[2], q[5]]) if walker else []
		var was_busy := walker and walker.busy()
		await physics_frame
		if b.state != Beast.HUNT: break
		if k % 15 == 0:              # nothing of a house may stay inside it
			var now := {}
			for o in b.bulk.through(): now[o] = inside.get(o, 0.0) + 0.25
			inside = now
			for o in now: worst = maxf(worst, now[o])
		path += here.distance_to(b.middle())
		jump = maxf(jump, here.distance_to(b.middle()))
		if walker and not was_busy and not walker.busy():
			for n in feet.size():
				if feet[n][1] < 0.0 and walker._legs[n][5] < 0.0: slip = maxf(slip, (feet[n][0] as Vector3).distance_to(walker._legs[n][2]))
				var long: float = (walker.bone[0] + walker.bone[1]) if walker.bone.size() else 23.0
				torn = maxf(torn, walker._legs[n][2].distance_to(walker._frame() * (walker.hips[n] as Vector3)) - long)
	check("it gets about", path > 15.0, "%.0f m" % path)
	check("without jumping from place to place", jump < 2.5, "%.2f m in a step" % jump)
	if walker:
		check("feet on the ground do not slide", slip < 0.01, "%.3f" % slip)
		check("legs are never torn off", torn < 3.5, "%.1f m too long" % torn)
	check("it does not walk through walls", worst < 1.0 and b.bulk.knocked > 0, "%.2f s inside, %d blocks knocked off" % [worst, b.bulk.knocked])
	check("it breaks houses", broken() > was + 30, "%d joints" % (broken() - was))
	for k in 60 * 20:            # a mole deep in the ground cannot be hit: wait until it is up again
		if walker == null or not walker.loose: break
		await physics_frame
	var h := b.health
	c.detonate(b.middle(), 7.0)
	check("a bomb hurts it", b.health < h - 50.0 or not b.alive(), "%.0f -> %.0f" % [h, b.health])
	b.health = minf(b.health, 1.0)
	b.hit(b.middle(), 12.0, 400.0)
	check("then it has had enough", b.state in [Beast.DIZZY, Beast.LEAVING], "state %d" % b.state)
	t = 0
	while is_instance_valid(b) and b.state != Beast.GONE and t < 60 * 60:
		await physics_frame
		t += 1
	check("it goes home by itself", not is_instance_valid(b) or b.state == Beast.GONE, "%.1f s" % (t / 60.0))
	await seconds(4)
	check("nothing of it is left standing about", not is_instance_valid(b) or not b.visible or b.bodies.is_empty())
	check("nobody is missing", c.people.list.size() >= people)
	check("no longer on the list", c.bestiary.called.is_empty() and not c.depths.beasts.any(func(q): return q == b and q.state != Beast.GONE))

func hard() -> void:
	var l: Array = City.buildings.filter(func(b): return b.works == Works.STEEL or b.size().y > 12.0)
	var b: City.Building = l[3 % l.size()]
	var out := b.out if b.out != Vector3.ZERO else Vector3.FORWARD
	var half: float = absf(out.x) * b.size().x * 0.5 + absf(out.z) * b.size().z * 0.5
	c.target = b.pos
	c.buildings.promote(b)
	await seconds(1)
	var was := broken()
	var from := b.pos + out * (half + 14.0)
	c.use(Arsenal.BOWLING, c.arsenal.surface(from), Vector3.UP, -out)
	var ball: RigidBody3D = c.arsenal.rolling[0][0]
	var start := ball.global_position
	var far := 0.0
	for i in 60 * 8:
		await physics_frame
		if is_instance_valid(ball): far = maxf(far, ball.global_position.distance_to(start))
	check("the bowling ball rolls", far > 15.0, "%.0f m" % far)
	check("and knocks down what is in its way", broken() > was + 10, "%d joints" % (broken() - was))
	await seconds(20)
	check("then it is taken away", c.arsenal.rolling.is_empty())
	was = broken()
	b = l[9 % l.size()]
	c.target = b.pos
	c.use(Arsenal.RAY, c.arsenal.surface(b.pos), Vector3.UP, Vector3.RIGHT)
	await seconds(7)
	check("the ray cuts", c.arsenal.cuts > 6 and broken() > was + 10, "%d cuts, %d joints" % [c.arsenal.cuts, broken() - was])
	was = broken()
	b = l[15 % l.size()]
	out = b.out if b.out != Vector3.ZERO else Vector3.FORWARD
	c.target = b.pos
	c.use(Arsenal.HOLE, c.arsenal.surface(b.pos + out * (absf(out.x) * b.size().x + absf(out.z) * b.size().z) * 0.6), Vector3.UP, -out)
	await seconds(4.4)
	check("the black hole pulls houses apart", broken() > was + 10, "%d joints" % (broken() - was))
	await seconds(3)
	check("and spits it all out again", c.arsenal.swallowed > 3, "%d" % c.arsenal.swallowed)
	check("nothing is left of it", c.arsenal._flying.is_empty())

func soft() -> void:
	var b: City.Building = City.buildings.filter(func(q): return q.size().y > 9.0 and q.pos.length() < 130.0)[2]
	var out := b.out if b.out != Vector3.ZERO else Vector3.FORWARD
	var half: float = absf(out.x) * b.size().x * 0.5 + absf(out.z) * b.size().z * 0.5
	var street := b.pos + out * (half + 7.0)
	c.target = b.pos
	c.buildings.promote(b)
	await seconds(2)
	var holes: int = c.terrain.holes.size() if "holes" in c.terrain else 0
	for w: int in Arsenal.SOFT:
		if w in [Arsenal.CONFETTI, Arsenal.DUCK]: continue
		var was := broken()
		var wall := w in [Arsenal.PEBBLE, Arsenal.PIE]
		c.use(w, b.pos + out * half + Vector3(0, 4, 0) if wall else c.arsenal.surface(street), out if wall else Vector3.UP, -out)
		await seconds(9)
		var n := broken() - was
		check("%s breaks next to nothing" % Arsenal.LIST[w][0], n <= 4, "%d joints" % n)
	check("each was thrown", c.trifles.used.size() == Arsenal.SOFT.size() - 2, "%s" % c.trifles.used)
	check("no holes in the road", not "holes" in c.terrain or c.terrain.holes.size() == holes)
	c.use(Arsenal.BUBBLES, c.arsenal.surface(street), Vector3.UP, -out)
	await seconds(18)
	check("all bubbles burst", c.trifles._bubbles.is_empty(), "%d" % c.trifles._bubbles.size())
	check("nobody was hurt", c.people.list.all(func(p): return not p.harm or p.body == null))

func menu() -> void:
	var m: Menu = c.menu
	var all := []
	for p in Menu.pages(): all.append_array(p)
	check("everything is on one page, once", all.size() == Arsenal.LIST.size() + Bestiary.LIST.size() + Events.LIST.size() and all.all(func(q): return all.count(q) == 1), "%d cards" % all.size())
	check("each has a picture", all.all(func(q): return q >= Menu.MONSTER or not Icons.scene_of("%s%d" % ["e" if q >= Menu.EVENT else "w", q % 100]).is_empty()))
	check("each has a name and a hint in Chinese", all.all(func(q): return Lang.ZH.has(Menu.about(q)[0]) and Lang.ZH.has(Menu.about(q)[1])), "%s" % [all.filter(func(q): return not Lang.ZH.has(Menu.about(q)[0]) or not Lang.ZH.has(Menu.about(q)[1])).map(func(q): return Menu.about(q)[0])])
	var seen := []
	for i in 4:
		m.turn()
		seen.append(Menu.page_of(m.weapon))
	check("Tab goes through four pages", seen == [1, 2, 3, 0], str(seen))
	for p in 4:
		await process_frame
		var row: Control = m._rowbox[p]
		check("page %d fits the screen" % p, row.get_combined_minimum_size().x <= 1600.0, "%.0f" % row.get_combined_minimum_size().x)
	var b := 0
	for i in 5:
		if c.bestiary.call_up(Bestiary.MOLE, Vector3(60 + i * 40, 0, 60)) != null: b += 1
	check("three giants at a time, no more", b == Bestiary.AT_ONCE, "%d" % b)
