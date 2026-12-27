extends SceneTree
## The funfair on the pier (C23).
##   godot --headless --path . --script res://tests/test_park.gd
## Three parts: `-- --part=1` (how it stands and runs), `2` (the wheel rolls into town), `3` (everything else comes down).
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
	create_timer(170.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(5)
	var args := OS.get_cmdline_user_args()
	var all := not (args.has("--part=1") or args.has("--part=2") or args.has("--part=3"))
	if all or "--part=1" in args: await running()
	if all or "--part=2" in args: await the_wheel()
	if all or "--part=3" in args: await the_rest()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func plan_of(b: City.Building) -> Works.Plan:
	return Works.plan(b.works, b.local_bays(), b.floors, b.bay, b.storey)

func running() -> void:
	var c := await fresh(15.0)
	var park: Park = c.park
	# the plans: everything rests on something, nothing on air
	var n := 0
	for b in City.buildings:
		if b.works < Works.PIER:
			continue
		n += 1
		var s: Structure = c.buildings.promote(b)
		s._dirty = true
	await wait(1.0)
	var fallen := 0
	for b in City.buildings:
		if b.works >= Works.PIER:
			fallen += c.buildings.real[b].dynamic.size()
	check("the pier and its rides stand", n > 25 and fallen == 0, "%d of them, %d parts fell" % [n, fallen])
	var wet := 0
	for m: Vector2i in Park.sections:
		if City.height(Park.sections[m].pos.x, Park.sections[m].pos.z) < WorksPark.BED: wet += 1
	check("all piles reach the sea bed", wet == 0)
	# the track
	var t := WorksPark.track()
	var steep := 0.0
	var close := INF
	var out := 0
	for i in t[0].size():
		var p: Vector3 = t[0][i]
		var q: Vector3 = t[0][(i + 1) % t[0].size()]
		steep = maxf(steep, absf(q.y - p.y) / p.distance_to(q))
		var g := p + Park.COASTER
		if not Park.on_deck(g.x - 1.3, g.z - 1.3) or not Park.on_deck(g.x + 1.3, g.z + 1.3): out += 1
		for k in range(i + 40, t[0].size() - 40, 3):
			if absf(p.x - t[0][k].x) < 2.4 and absf(p.z - t[0][k].z) < 2.4:
				close = minf(close, absf(p.y - t[0][k].y))
	check("the track is over the pier and passes well over itself", out == 0 and close > 5.0 and close < INF, "%.0f m long, %.1f m clear, steepest %.2f" % [t[2], close, steep])
	check("the rides run", park.running)
	# one round
	var fast := 0.0
	var slow := INF
	var jump := 0.0
	var tight := 0.0
	var was := park.cars[0].position
	var rounds := park.rounds
	for i in 60 * 80:
		await physics_frame
		fast = maxf(fast, park.pace)
		if park.rest <= 0.0 and park.pace > 0.0 and park.at > 20.0: slow = minf(slow, park.pace)
		jump = maxf(jump, park.cars[0].position.distance_to(was))
		was = park.cars[0].position
		for k in Park.CARS - 1:
			tight = maxf(tight, absf(park.cars[k].position.distance_to(park.cars[k + 1].position) - Park.GAP))
		if park.rounds > rounds and park.rest < 13.0: break
	check("the train goes round and stops at the platform", park.rounds > rounds and park.pace == 0.0 and absf(park.at - Park.STOP) < 0.2, "fastest %.0f km/h" % (fast * 3.6))
	check("it moves smoothly", jump < 0.5 and tight < 0.35 and fast > 12.0, "%.2f m a tick, %.2f m between cars" % [jump, tight])
	check("the wheel turns, the ship swings", park.turned > 1.0 and absf(park.spin) > 0.1)
	var low := INF
	for k in park.cabins: low = minf(low, k[0].position.y - 2.6)
	check("no cabin touches the deck", low > Park.DECK + 0.6, "%.2f m" % (low - Park.DECK))
	# visitors
	c.target = Vector3(400, 1, 0)
	c.people.focus = c.target
	await wait(25.0)
	var on := 0
	var odd := 0
	for p in c.people.list:
		if p.state == People.AWAY or p.state == People.ABOARD: continue
		if Park.within(p.pos.x, p.pos.z):
			on += 1
			if p.floor_y < Park.floor_at(p.pos.x, p.pos.z) - 0.25 or p.floor_y > Park.DECK + 2.0: odd += 1
			if City.building_at(p.pos.x, p.pos.z, -0.1) != null: odd += 1
		elif Land.shore(p.pos.x, p.pos.z) > 3.0: odd += 1
	check("there are visitors, all of them on the deck", on > 25 and odd == 0, "%d, %d not" % [on, odd])
	c.city.hour = 3.0
	await wait(40.0)
	check("closed at night", not park.running and park.spin == 0.0 and park._whirl == 0.0 and park.swing == 0.0, "%.2f %.2f %.2f" % [park.spin, park._whirl, park.swing])

func the_wheel() -> void:
	var c := await fresh(12.0)
	var park: Park = c.park
	await wait(1.0)
	c.target = Vector3(382, 1, 0)
	c.detonate(Vector3(386, Park.DECK, 6), 7.0)
	await wait(0.5)
	check("a bomb at its foot throws the wheel off its axle", park.wheel_loose)
	var west := 999.0
	var jump := 0.0
	var thud := 0.0
	var was := park.wheel.position
	var deep := 0.0
	for i in 60 * 90:
		await physics_frame
		if park.wheel_gone: break
		var p := park.wheel.position
		c.target = Vector3(p.x, 1, p.z)
		west = minf(west, p.x)
		if p.distance_to(was) > 0.8: print("   JUMP %s -> %s hits %s" % [was, p, park.wheel.get_colliding_bodies()])
		if absf(park.wheel.basis.z.y) < 0.5: jump = maxf(jump, p.distance_to(was))
		else: thud = maxf(thud, p.distance_to(was))      # it falls over, against a house perhaps: that gives way with a jolt
		was = p
		if i % 60 == 0: print("   %2d s  x %.0f  z %.1f  y %.1f  v %.1f  axis %.2f  knocks %d" % [i / 60, p.x, p.z, p.y, park.wheel.linear_velocity.length(), park.wheel.basis.z.y, park.knocks])
	check("it rolls all the way into town", west < 150.0, "as far as x = %.0f" % west)
	check("it rolls smoothly", jump < 0.7, "%.2f m a tick" % jump)
	check("it falls over without leaping about", thud < 3.0, "%.2f m a tick" % thud)
	check("its cabins drop off on the way", park.cabins.filter(func(k): return k[0] == null).size() > 12)
	var hit: bool = c.railway.broken or c.buildings.real.values().any(func(s): return s.broken_count > 0 and s.position.x < 280.0)
	check("it does damage there", hit)
	var gap: int = c.railway.segs.filter(func(g): return g.body == null and absf(g.x.origin.z) < 6.0 and g.x.origin.x > 0.0).size()
	check("it takes the elevated railway with it", gap >= 2, "%d pieces over the street" % gap)
	check("it does not stay standing on its rim", park.wheel_gone or absf(park.wheel.basis.z.y) > 0.6)
	var mad := 0
	var fast := park.loose.filter(func(b): return is_instance_valid(b) and b.linear_velocity.length() > 60.0)
	for i in 10: await physics_frame
	for b in park.loose:
		if is_instance_valid(b) and (b.linear_velocity.length() > 60.0 and b in fast or b.global_position.length() > 1500.0):
			mad += 1
			print("   MAD %s v %s at %s" % [b.name, b.linear_velocity, b.global_position])
	check("nothing flies off", mad == 0)

func the_rest() -> void:
	var c := await fresh(12.0)
	var park: Park = c.park
	while park.at < 60.0 or park.rest > 0.0:
		await physics_frame
	var seg := WorksPark.on_track(150.0).origin + Park.COASTER
	c.detonate(Vector3(seg.x, Park.DECK, seg.z), 7.0)
	for i in 60 * 40:
		await physics_frame
		if park.derailed: break
	check("the train runs off the end of a broken track", park.derailed, "%.0f m on, %.0f km/h" % [park.at, park.pace * 3.6])
	var s: Structure = c.buildings.real[Park.frames.coaster]
	check("only a part of the track came down", s.dynamic.size() > 4 and s.dynamic.size() < s.pieces.size() * 0.75, "%d of %d" % [s.dynamic.size(), s.pieces.size()])
	c.detonate(Park.CAROUSEL + Vector3(3, 0, 6), 7.0)
	await wait(1.0)
	check("the merry-go-round takes off", park.carousel_loose)
	c.detonate(Park.SHIP + Vector3(6, 0, 3), 7.0)
	await wait(3.0)
	check("the pirate ship falls", park.ship_loose)
	var sect: Structure = c.buildings.real[Park.sections[Vector2i(1, 2)]]
	var gone := 0
	for i in 16:
		if sect.pieces[i].released: gone += 1
	check("there is a hole in the deck", gone > 1 and gone < 16, "%d of 16 squares" % gone)
	var float_ := 0
	for b in City.buildings:
		if b.works <= Works.PIER or not c.buildings.real.has(b): continue
		var r: Structure = c.buildings.real[b]
		for p in r.pieces:
			if is_instance_valid(p) and not p.released:
				for l in p.links:
					if l.b == null and not l.broken and not park.holds(p.global_position - Vector3(0, p.half.y + 0.6, 0)) and p.half.y < 3.0: float_ += 1
	check("nothing stands on a hole", float_ == 0, "%d" % float_)
	c.grid.blast(Vector3(200, 0, -20), 1.0, func(_p): return true)
	park.set_power(false)
	await wait(1.0)
	check("no electricity, no rides", not park.running)
