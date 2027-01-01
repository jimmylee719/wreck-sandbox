extends SceneTree
## Nobody dies in this game (C34): everybody who gets hurt or falls into a hole comes out of it again.
##   godot --headless --path . --script res://tests/test_kind.gd -- --part=1
## 1 the deep hole, the helicopter, the hospital and home again · 2 lava, parachutes and what the words say
var fails := 0
var c: Node
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func seconds(s: float) -> void:
	for i in int(s * 60.0): await physics_frame

func _initialize() -> void:
	create_timer(420.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	for i in 8: await physics_frame
	var args := OS.get_cmdline_user_args()
	if "--part=1" in args: await hole()
	if "--part=2" in args: await sky()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func some(n: int) -> Array:
	return c.people.list.filter(func(p): return not p.duty and p.state == People.WALK).slice(0, n)

func hole() -> void:
	await seconds(2)
	for k in 5:
		var y := 1.0
		while y > -60.0 and not c.terrain.solid_at(Vector3(20, y, 0)): y -= 1.0
		c.detonate(Vector3(20, y + 0.5, 0), 7.0)
		await seconds(1.2)
	await seconds(3)
	var three := some(3)
	for i in 3:
		c.people._be_at(three[i], Vector3(19 + i, -6, 0))
		c.people._throw(three[i], Vector3.ZERO)
		three[i].harm = false
	for i in 60 * 25:            # until they have stopped rolling and stand on their feet
		await physics_frame
		if i > 60 * 3 and three.all(func(p): return p.state not in [People.FLY, People.RISE]): break
	var low: Array = three.filter(func(p): return p.state == People.STUCK and p.floor_y < Airlift.DEEP)
	check("some have fallen into a deep hole and wave", low.size() >= 2, str(three.map(func(p): return [p.state, snappedf(p.floor_y, 0.1)])))
	var a: Airlift = c.response.airlift
	var worst := 0.0
	var hung := 0
	var seen := {}
	var trace := []
	var rope := {}               # under an overhang no helicopter gets at them: the firemen pull those up (response.gd)
	for i in 60 * 170:
		await physics_frame
		if a.who and a.who.state == People.CARRIED:
			hung += 1
			worst = maxf(worst, Vector2(a.who.pos.x - a.node.position.x, a.who.pos.z - a.node.position.z).length())
		for q in low:            # should one of them get out some other way: how?
			if q.state == People.CLIMB and not rope.has(q): rope[q] = a._roofed.get(q, false)
			var now := [q.state, q.claimed]
			if seen.get(q, []) != now:
				seen[q] = now
				trace.append("  %.1f s  #%d state %d, %.1f m, at %s, helicopter %d, body %s" % [i / 60.0, low.find(q), q.state, q.floor_y, q.pos.round(), a.state, q.body.global_position.round() if q.body else null])
		if low.all(func(p): return p.state not in [People.STUCK, People.CARRIED, People.FLY, People.RISE]) and a.aboard.is_empty(): break
	var flown: Array = low.filter(func(p): return not rope.has(p))
	if a.lifted < low.size(): print("\n".join(trace))
	check("a helicopter pulls every one of them up", a.lifted >= flown.size() and not flown.is_empty() and hung > 60, "%d lifted, %d by rope" % [a.lifted, rope.size()])
	check("by rope only who stands under an overhang, and up they are", rope.values().all(func(x): return x) and rope.keys().all(func(p): return p.state != People.STUCK), str(rope.values()))
	check("they hang under it", worst < 1.6, "%.1f m" % worst)
	check("they are in hospital", flown.all(func(p): return p.state == People.AWAY or c.response.ward.any(func(w): return w[0] == p)) or c.response.healed > 0, "%d in bed, %s, helicopter %d" % [c.response.ward.size(), low.map(func(p): return p.state), a.state])
	var st: Dictionary = c.response.hospital(Vector3(170, 0, 60))
	c.target = st.at
	for i in 60 * 100:
		await physics_frame
		if flown.all(func(p): return not c.response.ward.any(func(w): return w[0] == p)): break
	check("and go home again, all of them", c.response.healed >= flown.size(), "%d well again" % c.response.healed)
	c.people.last_blast = -99.0
	var p: People.Person = some(1)[0]
	c.response.admit(p, st)
	check("a patient is not drawn and not counted", not p.node.visible and p.state == People.IDLE)
	c.response.ward[-1][1] = 0.0
	await seconds(0.5)
	check("out of the front door with a balloon", p.well != null and p.state == People.WALK and p.pos.distance_to(st.b.door) < 4.0, "state %d, %.1f m" % [p.state, p.pos.distance_to(st.b.door)])

func sky() -> void:
	c.response.enabled = false
	await seconds(1)
	var p: People.Person = some(1)[0]
	for y in range(-58, 2, 7):       # a shaft
		c.terrain.carve(Vector3(20, y, 0), 9.0, true)
	await seconds(2)
	c._lava(Vector3(20, DigTerrain.Y0 + 3.0, 0), 5.0)
	c.people._be_at(p, Vector3(20, -50, 0))
	c.people._throw(p, Vector3.ZERO)
	var top := -99.0
	for i in 60 * 14:
		await physics_frame
		if p.body: top = maxf(top, p.body.global_position.y)
	check("lava spits people out again", c.geysers > 0 and top > 0.0, "up to %.0f m" % top)
	check("and nobody is lost", p.state != People.FLY or p.body != null, "state %d" % p.state)
	c.parachutes.drop(Vector3(10, 90, 8), 12, Vector3(20, 0, 0))
	await seconds(4)
	check("parachutes open", c.parachutes._all.size() == 12 and c.parachutes._all.all(func(q): return q[3] <= 0.0 and q[1].y > -8.0), "%d" % c.parachutes._all.size())
	var inside := 0
	for i in 60 * 26:
		await physics_frame
		for q in c.parachutes._all:
			inside += 1 if q[5] < 0.0 and City.building_at(q[0].x, q[0].z, -1.0) != null and q[0].y < City.building_at(q[0].x, q[0].z, -1.0).size().y - 2.0 else 0
	check("all come down beside the houses", c.parachutes._all.is_empty() and c.parachutes.landed == 12 and inside == 0, "%d landed, %d in a wall" % [c.parachutes.landed, inside])
	var bad := []
	for k: String in Lang.ZH:
		for w in ["死", "屍", "殺", "罹難", "血"]:
			if w in Lang.ZH[k]: bad.append(Lang.ZH[k])
		for w in ["dead", "kill", "corpse", "carcass", "die ", "blood"]:
			if w in k.to_lower(): bad.append(k)
	check("no such words on the screen", bad.is_empty(), str(bad))
