extends SceneTree
## What sleeps below (C30).
##   godot --headless --path . --script res://tests/test_beast.gd -- --part=1
## 1 the titan wakes, wrecks the town and digs itself in again · 2 the worm · 3 the army drives it off, over the roofs into
## the sea, and the cleaners collect its shell. Nothing dies.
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
	create_timer(280.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	for i in 8: await physics_frame
	var args := OS.get_cmdline_user_args()
	if "--part=1" in args: await titan()
	if "--part=2" in args: await worm()
	if "--part=3" in args: await army()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func titan() -> void:
	c.response.enabled = false
	c.war.enabled = false
	check("three lairs, far apart, under free ground", c.depths.lairs.size() == 3 and c.depths.lairs.all(func(l): return City.building_at(l.at.x, l.at.z, 0.0) == null))
	await seconds(6)
	var l: Depths.Lair = c.depths.lairs[0]
	var over := 0
	for i in Depths.FLOCK:
		var p: Vector3 = c.depths._p[i]
		over += 1 if Vector2(p.x - l.at.x, p.z - l.at.z).length() < 48.0 and p.y > 40.0 else 0
	check("crows circle over the lair", over >= Depths.FLOCK - 2, "%d of %d" % [over, Depths.FLOCK])
	c.target = l.at
	c.detonate(l.at, 7.0)
	await seconds(1)
	check("one bomb does not wake it", l.beast.state == Beast.ASLEEP)
	var n := 1
	while l.beast.state == Beast.ASLEEP and n < 16:      # dig
		var y := 1.0
		while y > -60.0 and not c.terrain.solid_at(Vector3(l.at.x, y, l.at.z)): y -= 1.0
		c.detonate(Vector3(l.at.x, y + 0.5, l.at.z), 7.0)
		n += 1
		await seconds(1.5)
	check("digging down to it does", l.beast.state != Beast.ASLEEP, "%d bombs" % n)
	var b: Brute = l.beast
	await seconds(11.5)
	check("it stands in the street", b.state == Beast.HUNT and b._y > 8.0, "state %d  hips %.1f" % [b.state, b._y])
	var was := broken()
	var from := b.at
	var worst := 0.0
	var slip := 0.0
	var path := 0.0              # it turns round for another house: what counts is how far it went
	for i in 60 * 22:
		var here := b.at
		var feet := b._legs.map(func(q): return [q[2], q[5]])
		await physics_frame
		path += here.distance_to(b.at)
		for k in 4:
			if feet[k][1] < 0.0 and b._legs[k][5] < 0.0:
				slip = maxf(slip, (feet[k][0] as Vector3).distance_to(b._legs[k][2]))
			worst = maxf(worst, b._legs[k][2].distance_to(b._frame() * (Brute.HIPS[k] as Vector3)))
	check("it walks", path > 15.0, "%.0f m, %.0f m from where it was" % [path, b.at.distance_to(from)])
	check("feet on the ground do not slide", slip < 0.01, "%.3f" % slip)
	check("legs are never torn off", worst < 23.0, "%.1f m" % worst)
	check("it tears down buildings", broken() > was + 60, "%d joints" % (broken() - was))
	var h := b.health
	c.detonate(b.middle() + Vector3(0, 0, 0), 7.0)
	check("a bomb hurts it", b.health < h - 100.0, "%.0f -> %.0f" % [h, b.health])
	for i in 40:
		if not b.alive(): break
		c.war.blast(b.middle(), 7.0)
		await seconds(0.1)
	b.way = "dig"
	check("when it has had enough it sits down with stars round its head", b.state == Beast.DIZZY and b.shell.size() == 9)
	await seconds(3)
	check("... and does not fall over", b._stars != null and b._y > 7.0 and b.bodies.all(func(q): return q.global_position.y > -3.0), "%.1f" % b._y)
	await seconds(9.5)
	check("then it digs itself in and is gone", b.state == Beast.GONE and not b.visible and c.depths.beasts.is_empty(), "state %d" % b.state)
	check("only its shell stays", b.shell.all(func(q): return is_instance_valid(q)))

func worm() -> void:
	c.response.enabled = false
	c.war.enabled = false
	var b: Worm = c.depths.wake_one(1, Vector3(102, 0, 60))
	c.target = Vector3(102, 0, 60)
	var up := 0
	var high := -99.0
	var gap := 0.0
	var was := false
	var was_broken := broken()
	for i in 60 * 40:
		await physics_frame
		var now := b._pos.y > 2.0
		if now and not was: up += 1
		was = now
		high = maxf(high, b._pos.y)
		if i > 60 * 9:
			for k in Worm.RINGS - 1:
				gap = maxf(gap, b._rings[k].global_position.distance_to(b._rings[k + 1].global_position))
	check("it comes up again and again", up >= 3, "%d times, up to %.0f m" % [up, high])
	check("its rings stay together", gap < Worm.GAP * 1.35, "%.1f m" % gap)
	check("it breaks things", broken() > was_broken + 20, str(broken() - was_broken))
	var bodies: int = c.find_children("*", "CollisionObject3D", true, false).size()
	check("the physics engine has room for everything", bodies < int(ProjectSettings.get_setting("physics/jolt_physics_3d/limits/max_bodies")) * 0.7, str(bodies))
	for i in 60 * 12:
		if b.seen() and b._pos.y > 6.0:
			c.war.blast(b.middle(), 11.0)
		if not b.alive(): break
		await physics_frame
	for i in 60:
		if not b.alive(): break
		c.war.blast(b.middle(), 11.0)
		await physics_frame
	for i in 60 * 20:
		if b.state == Beast.GONE: break
		await physics_frame
	check("it has had enough and tunnels away", b.state == Beast.GONE and not b.visible, "state %d" % b.state)

func army() -> void:
	var b: Brute = c.depths.wake_one(0, Vector3(34, 0, 0))
	b.way = "leap"
	c.target = Vector3(34, 0, 0)
	var seen := {}
	var from := Time.get_ticks_msec()
	for i in 60 * 240:
		await physics_frame
		if c.war.tanks.size() > 0: seen["tanks"] = true
		if c.war.choppers.any(func(h): return h.kind == "gunship"): seen["gunships"] = true
		if c.war._jets.size() > 0: seen["jets"] = true
		if c.war._ship: seen["ship"] = true
		if not b.alive(): break
	check("the army sends all it has", seen.size() == 4 or not b.alive(), str(seen.keys()))
	check("and beats it in the end", not b.alive(), "after %.0f s, %.0f left" % [c.war.clock, b.health])
	var high := 0.0
	var step := 0.0
	var last := b._frame().origin
	for i in 60 * 24:
		await physics_frame
		if b.state == Beast.GONE: break
		high = maxf(high, b._y)
		step = maxf(step, b._frame().origin.distance_to(last))
		last = b._frame().origin
	check("it leaps over the roofs into the sea and swims away", b.state == Beast.GONE and high > 60.0 and Land.shore(last.x, last.z) > 60.0, "%.0f m high" % high)
	check("in one smooth curve", step < 3.6, "%.1f m at most in a tick" % step)
	var left := -1
	for i in 60 * 200:
		await physics_frame
		left = c.war.litter.size()
		if left == 0: break
	check("the cleaners fly the shell away", left == 0 and c.war.removed >= 8, "%d pieces" % c.war.removed)
	check("nobody is left standing about", c.war.choppers.size() <= 3)
	print("      took %.0f s" % ((Time.get_ticks_msec() - from) / 1000.0))
