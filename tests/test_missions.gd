extends SceneTree
## Every mission can be won, by the means its hint names (D02). One part each:
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_missions.gd -- --part=metro
var fails := 0
var c: Node
var m: Missions

func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok: fails += 1

func secs(s: float) -> void:
	for i in int(s * 60): await physics_frame

func _initialize() -> void:
	create_timer(460.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out  %s" % ([m.lines(), m.time, c.hero.global_position] if m and m.state != Missions.NONE else ""))
		quit(99))
	var part := "metro"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	Missions.wanted = part
	change_scene_to_file("res://crossing.tscn")
	await process_frame
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	m = c.missions
	check("it begins", m.state == Missions.RUN and m.on.id == part)
	await secs(1.0)
	await call("do_" + part)
	for i in 60 * 12:
		if m.state != Missions.RUN: break
		await physics_frame
	check("it is won", m.state == Missions.OVER and m.given > 0, "%s  %.0f %s, %d stars" % [m.lines(), m.used(), m.on.by, m.given])
	check("three stars are within reach", m.given == 3 or part in ["tower", "beast", "bridge", "ambulance", "rings", "balloon"], "%s needs %s" % [m.used(), m.on.three])
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)

func shoot(w: int, at: Vector3, out := Vector3.UP) -> void:
	c.arsenal.fire(w, at, out, Vector3.FORWARD)
	await secs(1.5)
	while not c.quiet(): await physics_frame

func bottom(p: Vector3) -> Vector3:
	var y := 2.0
	while y > -59 and not c.terrain.solid_at(Vector3(p.x, y, p.z)): y -= 1.0
	return Vector3(p.x, y + 0.5, p.z)

func do_metro() -> void:
	for i in 4:
		if m.state != Missions.RUN: return
		await shoot(Arsenal.BUNKER, bottom(Vector3(0, 0, 34)))

func do_fountain() -> void:
	for x: float in [24.0, 44.0, 92.0, -24.0, -44.0]:
		if m.state != Missions.RUN: return
		await shoot(Arsenal.SMALL, Vector3(x, 0, c.waters[4].position.z + 3.0))
		print("      %d" % m.now)

func do_dark() -> void:
	for z: float in [-7.1, -7.1]:
		if m.state != Missions.RUN: return
		await shoot(Arsenal.BUNKER, bottom(Vector3(-240, 0, z)))
		await secs(1.0)
		print("      %d dark" % m.now)

func do_lava() -> void:
	for i in 10:
		if m.state != Missions.RUN: return
		await shoot(Arsenal.BUNKER, bottom(Vector3(102, 0, 102)))
		print("      %s" % bottom(Vector3(102, 0, 102)))

func charges(b: City.Building, n: int) -> void:
	var s := b.size() * 0.5
	for i in n:
		var u := (i + 0.5) / n * 2.0 - 1.0
		c.arsenal.fire(Arsenal.DYNAMITE, b.pos + Vector3(u * s.x * 0.8, 2.0, s.z + 0.1), Vector3.BACK, Vector3.FORWARD)
	c.arsenal.blow()
	await secs(9.0)
	print("      %.2f stands, neighbours hurt %d" % [m._down(), m._hurt_others()])

func do_tower() -> void:
	for i in 2:
		if m.state != Missions.RUN: return
		await charges(m._house, 4)

func do_neat() -> void:
	print("      %s %d storeys %s" % [m._house.pos, m._house.floors, Works.NAMES[m._house.works]])
	for i in 3:
		if m.state != Missions.RUN: return
		await charges(m._house, 3)
		await secs(4.0)

func do_beast() -> void:
	for i in 6:
		if m.now > 0: break
		await shoot(Arsenal.BUNKER, bottom(m._mark.position))
	check("it wakes", m.now == 1)
	var b: Beast = c.depths.beasts[0]
	for i in 60:
		if m.state != Missions.RUN: return
		await secs(3.0)
		if b.seen(): c.arsenal.fire(Arsenal.MISSILE, b.middle(), Vector3.UP, Vector3.FORWARD)

func do_balloon() -> void:
	var h: Hero = c.hero
	h.puppet = true
	for i in 60 * 170:
		if m.state != Missions.RUN: return
		await physics_frame
		var best: People.Person
		var near := 40.0
		for p in c.pranks._crowd(h.global_position, 40.0):
			var d: float = p.pos.distance_to(h.global_position)
			if d < near and not (p.joke > 0.0):
				near = d
				best = p
		if best == null: continue
		var to: Vector3 = best.pos + best.dir * 0.8 - h.global_position
		h.yaw = atan2(-to.x, -to.z)
		h.pitch = -0.42 + clampf(near * 0.028, 0.0, 0.5)
		h.stick = Vector2(0, 1) if near > 7.0 else Vector2.ZERO
		if near < 11.0 and i % 30 == 0: c.pranks.throw_()

func toward(p: Vector3, fast: float) -> void:
	var h: Hero = c.hero
	if h.car == null: return
	var b := h.car.body
	var way := (p - b.global_position).slide(Vector3.UP).normalized()
	var turn := wrapf(atan2(-way.x, -way.z) - Hero.yaw_of(b), -PI, PI)
	h.stick = Vector2(clampf(-turn * 2.0, -1, 1), clampf((fast * (0.35 if absf(turn) > 0.6 else 1.0) - h.car.speed) * 0.4, -1, 1))

func do_treasure() -> void:
	var h: Hero = c.hero
	h.puppet = true
	check("the child sits in a digger", h.car != null and h.car.kind == "digger" and m._chests.size() == 3, str(m._chests.map(func(q): return q[0].position)))
	var stuck := 0.0
	for i in 60 * 290:
		if m.state != Missions.RUN: return
		await physics_frame
		var at := m._aim()
		if at == Vector3.INF: continue
		var b := h.car.body
		var d := Vector2(at.x - b.global_position.x, at.z - b.global_position.z).length()
		var spot := b.global_transform * Vector3(0, 0, -5.0)
		var off := Vector2(spot.x - at.x, spot.z - at.z).length()
		if off < 1.3:
			h.stick = Vector2.ZERO
			h.tool = absf(h.car.speed) < 0.4
		else:
			h.tool = false
			toward(at, clampf((d - 5.0) * 1.2, -2.0, 6.0))
			if d < 4.6: h.stick = Vector2(0, -0.7)

const B := 68.0
func lines_(p: Vector3) -> Array:      # crossings at the ends of the street it stands in
	var out := []
	var c_ := Vector3(roundf(p.x / B) * B, 0, roundf(p.z / B) * B)
	if absf(p.z - c_.z) < absf(p.x - c_.x) or absf(p.z - c_.z) < 9.0: out += [Vector3(floorf(p.x / B) * B, 0, c_.z), Vector3(ceilf(p.x / B) * B, 0, c_.z)]
	if absf(p.x - c_.x) < absf(p.z - c_.z) or absf(p.x - c_.x) < 9.0: out += [Vector3(c_.x, 0, floorf(p.z / B) * B), Vector3(c_.x, 0, ceilf(p.z / B) * B)]
	return out.filter(func(q): return City.is_crossing(q))

func route(from: Vector3, to: Vector3) -> Array:      # along the streets
	from.y = 0.0
	to.y = 0.0
	if (absf(from.x - to.x) < 6.0 or absf(from.z - to.z) < 6.0) and from.distance_to(to) < B * 0.9: return [from, to]
	var best := []
	var short := INF
	for a in lines_(from):
		for b in lines_(to):
			for e in [Vector3(a.x, 0, b.z), Vector3(b.x, 0, a.z)]:
				var l: float = from.distance_to(a) + a.distance_to(e) + e.distance_to(b) + b.distance_to(to)
				if City.is_crossing(e) and l < short:
					short = l
					best = [from, a, e, b, to]
	var out := []
	for q in best: if out.is_empty() or out[-1].distance_to(q) > 1.0: out.append(q)
	return out

func drive(limit: float) -> void:
	var h: Hero = c.hero
	h.puppet = true
	check("the child sits in it", h.car != null and h.car.kind == m.on.ride, str(h.global_position))
	var stuck := 0.0
	var back := 0.0
	var side := 2.6
	var way := []
	var goal := Vector3.INF
	var leg := 0
	for i in int(60 * limit):
		if m.state != Missions.RUN: return
		await physics_frame
		if h.car == null: continue
		var p: Vector3 = m._aim()
		if p == Vector3.INF:
			h.stick = Vector2.ZERO
			goal = p
			continue
		if p != goal:
			goal = p
			way = route(h.global_position, p)
			leg = 0
			print("      %.0f s  %s" % [m.time, way])
		var at := h.global_position * Vector3(1, 0, 1)
		var d := at.distance_to(p * Vector3(1, 0, 1))
		while leg < way.size() - 2 and at.distance_to(way[leg + 1]) < 10.0: leg += 1
		var a: Vector3 = way[leg]
		var e: Vector3 = way[mini(leg + 1, way.size() - 1)]
		var dir := (e - a).normalized()
		var left := (e - at).dot(dir)
		var last := leg >= way.size() - 2
		var aim := e - dir * maxf(left - 9.0, 0.0) + (Vector3(-dir.z, 0, dir.x) * side if left > 12.0 or not last else Vector3.ZERO)
		if back > 0.0:
			back -= 1.0 / 60.0
			h.stick = Vector2(0.0, -1.0)
		elif d < m._spots[m._spot][1] * 0.6: h.stick = Vector2(0, clampf(-h.car.speed * 0.6, -1, 1))
		else: toward(aim, clampf(left * 0.4, 4.0, 12.0) if last else clampf(left * 0.35, 5.0, 12.0))
		stuck = stuck + 1.0 / 60.0 if absf(h.car.speed) < 0.5 and back <= 0.0 and d > 5.0 else maxf(stuck - 0.002, 0.0)
		if stuck > 1.5:      # somebody is in the way: back a little, and past him on the other side
			stuck = 0.0
			back = 1.6
			side = -2.6 if side > 0.0 else 2.6
		if i % 1200 == 0: print("      %.0f s  %s -> %s  %s" % [m.time, h.global_position.round(), p, m.lines()[2]])

func do_ambulance() -> void: await drive(295.0)
func do_bridge() -> void:
	check("the bridge has a gap", c.highway.spans.filter(func(s): return s.broken > 0.0).size() == 3)
	await drive(420.0)
	check("it is whole again", c.highway.spans.all(func(s): return s.broken == 0.0))

func do_rings() -> void:
	var h: Hero = c.hero
	h.puppet = true
	check("the child sits in the Skylark", h.car != null and h.car.kind == "flyer")
	for i in 60 * 235:
		if m.state != Missions.RUN: return
		await physics_frame
		var p: Vector3 = m._spots[m._spot][0]
		var to := p - h.global_position
		var flat := Vector2(to.x, to.z).length()
		var turn := wrapf(atan2(-to.x, -to.z) - Hero.yaw_of(h.car.body), -PI, PI)
		h.stick = Vector2(clampf(-turn * 2.0, -1, 1), 1.0 if absf(turn) < 0.5 and (flat > 12.0 or absf(to.y) < 5.0) else 0.0)
		h.jump = to.y > 1.0
		h.run = to.y < -1.0
