extends "res://tests/test_real.gd"
## Flying cars (C52), giant billboards (C51) and the mischief of the player's child (C40).
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_fun.gd -- --part=1
func _initialize() -> void:
	create_timer(440.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(8)
	var part := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = int(a.substr(7))
	if part in [0, 1]: await sky()
	if part in [0, 2]: await pilot()
	if part in [0, 3]: await cheek()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func sky() -> void:
	await fresh(Vector3(76, 0, -76))
	c.response.enabled = false
	var s: Skyway = c.skyway
	check("pads on the roofs, cars in the air", s.pads.size() >= 6 and s.larks.size() >= 4, "%d pads, %d cars" % [s.pads.size(), s.larks.size()])
	check("giant screens downtown", c.facades.boards >= 10 and c.facades.screens >= 6, "%d boards on %d houses" % [c.facades.boards, c.facades.screens])
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.6, 0.9, 3.8)
	q.shape = box
	var bad := {}
	var jerk := 0.0
	var tilt := 0.0
	var was := {}
	var near := INF
	for i in 60 * 150:
		await physics_frame
		for l in s.larks:
			if l.state in [Skyway.CHUTE, Skyway.GONE]: continue
			if was.has(l) and l.state != Skyway.PAD: jerk = maxf(jerk, (l.v - was[l]).length() * 60.0)
			was[l] = l.v
			tilt = maxf(tilt, l.lean.length())
			if i % 6 == 0 and l.state != Skyway.PAD:
				q.exclude = [l.body.get_rid()]
				q.transform = Transform3D(Basis(Vector3.UP, l.yaw), l.pos + Vector3(0, 1.2, 0))
				var h := root.get_world_3d().direct_space_state.intersect_shape(q, 1)
				if not h.is_empty(): bad["%s %d %s %s" % [l.pos.round(), l.state, h[0].collider, h[0].collider.get_parent().name]] = true
				for o in s.larks:
					if o != l and o.state in [Skyway.FLY, Skyway.UP, Skyway.DOWN]: near = minf(near, l.pos.distance_to(o.pos))
	check("they land on other roofs", s.trips >= 4, "%d landings" % s.trips)
	check("never through anything", bad.is_empty(), str(bad.keys().slice(0, 4)))
	check("and keep apart", near > 4.0, "%.1f m" % near)
	check("weight in the bends", tilt > 0.15 and jerk < 7.0, "leans %.2f, %.1f m/s2" % [tilt, jerk])
	var l: Skyway.Lark = s.larks.filter(func(k): return k.state == Skyway.FLY)[0]
	var b: RigidBody3D = l.body
	s.hit(l, Vector3(3, 2, 1))
	var fast := 0.0
	for i in 60 * 25:
		await physics_frame
		if l.time > 2.5 and l.state == Skyway.CHUTE: fast = maxf(fast, -b.linear_velocity.y)
		if l.state == Skyway.GONE: break
	check("the one that is hit sails down on its parachute", l.state == Skyway.GONE and fast < 7.0 and s.chutes >= 1, "%.1f m/s, at %.1f m" % [fast, b.global_position.y])

func pilot() -> void:
	await fresh(Vector3(0, 0, 60))
	c.response.enabled = false
	h.enter()
	h.on = true
	await secs(0.5)
	var b := sit_in("flyer", Vector3(2.7, 0, 40), 0.0)
	await secs(1.0)
	check("it stands on its legs", absf(b.global_position.y) < 0.4, "%.2f m" % b.global_position.y)
	for i in 60 * 4:
		h.jump = true
		await physics_frame
	await secs(1.5)
	var y := b.global_position.y
	check("Space takes it up", y > 18.0, "%.0f m" % y)
	h.use()
	check("no way out up there", h.state == Hero.RIDE)
	h.stick = Vector2(0, 1)
	await secs(4.0)
	var v := b.linear_velocity.length()
	check("W flies it ahead, level", v > 20.0 and absf(b.global_position.y - y) < 4.0, "%.0f m/s, %.1f m" % [v, b.global_position.y - y])
	var yaw: float = Hero.yaw_of(b)
	h.stick = Vector2(1, 1)
	await secs(1.0)
	var bank := b.global_basis.x.y
	check("D turns right and leans into it", wrapf(Hero.yaw_of(b) - yaw, -PI, PI) < -0.5 and bank < -0.1, "%.2f rad, bank %.2f" % [wrapf(Hero.yaw_of(b) - yaw, -PI, PI), bank])
	h.stick = Vector2.ZERO
	await secs(4.0)
	check("let go: it stays where it is", b.linear_velocity.length() < 0.6 and b.global_basis.y.y > 0.97, "%.2f m/s" % b.linear_velocity.length())
	h.run = true
	var hard := 0.0
	for i in 60 * 14:
		await physics_frame
		if h._hang < 1.0: hard = maxf(hard, -b.linear_velocity.y)
		if h._hang < 0.15: break
	h.run = false
	await secs(0.5)
	check("Shift sets it down softly", h._hang < 0.5 and hard < 2.5, "%.2f m, %.1f m/s" % [h._hang, hard])
	h.use()
	check("and out", h.state != Hero.RIDE)

func cheek() -> void:
	await fresh(Vector3(34, 0, 8))
	c.response.enabled = false
	h.enter()
	h.on = true
	await secs(2.0)
	var m: Mischief = c.pranks
	var folk := func(r: float) -> Array: return c.people.list.filter(func(p): return p.state == People.WALK and not p.crossing and p.node.visible and p.pos.distance_to(h.global_position) < r)
	var sent: int = c.people.saved_n if "saved_n" in c.people else 0
	# up to somebody and splash
	for t in 12:
		var all: Array = folk.call(70.0)
		if all.is_empty(): break
		var p: People.Person = all[t % all.size()]
		var to: Vector3 = p.pos + p.dir * 5.0
		h._set_down(h.free_spot(to))
		await secs(0.3)
		var d := p.pos - h.global_position
		h.yaw = atan2(-d.x, -d.z)
		h.pitch = -0.36
		m._load = 0.0
		m.throw_()
		await secs(0.9)
		if m.done.has("balloon"): break
	check("a water balloon hits somebody", m.done.has("balloon"), str(m.done))
	var wet: Array = c.people.list.filter(func(p): return p.joke > 0.0)
	check("who hops, laughs and walks on", not wet.is_empty() and wet.all(func(p): return p.body == null))
	await secs(4.0)
	check("  a moment later", wet.all(func(p): return p.joke <= 0.0 and p.state not in [People.HURT, People.FLY]))
	for t in 10:
		if m.done.has("cushion"): break
		var all: Array = folk.call(70.0)
		if all.is_empty(): break
		h._set_down(h.free_spot(all[t % all.size()].pos))
		await secs(0.4)
		m.cushion()
		await secs(1.1)
	check("whoopee cushion", m.done.has("cushion"))
	var high := 0.0
	for p in c.people.list:
		if p.joke > 0.0: high = maxf(high, p.node.position.y - p.floor_y)
	for t in 4:
		m.dance()
		await secs(5.0)
		if m.done.has("dance"): break
		var all: Array = folk.call(90.0)
		if not all.is_empty(): h._set_down(h.free_spot(all[t % all.size()].pos))
	check("the pavement dances along", m.done.has("dance"), "%d laughs" % m.laughs)
	m.score = 99.0
	m.did("honk")
	check("king of mischief", m.level == 5 and m._crown.visible and m.fights == 1)
	var most := 0
	for i in 60 * 12:
		await physics_frame
		most = maxi(most, m._balls.size())
	check("they pay it back with balloons, then it is over", most > 0 and m.level < 5 and h.patched == 0, "%d in the air, score %.0f" % [most, m.score])
	await secs(5.0)
	var was := m.score
	m._calm = 20.0
	await secs(5.0)
	check("and everybody forgets", m.score < was, "%.0f -> %.0f" % [was, m.score])
