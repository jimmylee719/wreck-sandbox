extends SceneTree
## Game-level checks: crane ball, let go, TNT, reset.  godot --headless --path . --script res://tests/test_game.gd
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	for i in 30: await physics_frame
	var main: Node = current_scene
	check("crane holds a ball", main.crane.ball != null and main.crane.ball.attached)
	var b: WreckBall = main.crane.ball
	var rope_ok := absf(b.global_position.distance_to(main.crane.hook_position()) - main.crane.rope) < 0.2
	check("ball hangs at rope length", rope_ok, "d=%.2f rope=%.2f" % [b.global_position.distance_to(main.crane.hook_position()), main.crane.rope])
	main.release_or_new_ball()
	check("space lets go", not b.attached and main.crane.ball == null)
	main.release_or_new_ball()
	check("space again gives a new ball", main.crane.ball != null)
	var s: Structure = main.structures[0]
	main.detonate(s.to_global(s.columns_by_storey[0][0].position), 2600.0, 3.2)
	for i in 20: await physics_frame
	check("TNT breaks links", s.broken_count > 0, "broken=%d" % s.broken_count)
	var glass_fx: int = main.fx.get_children().filter(func(c): return c is GPUParticles3D).size()
	check("TNT blows out windows with flying glass", s.windows_broken > 0 and glass_fx > 0, "windows=%d glass_fx=%d" % [s.windows_broken, glass_fx])
	main.reset()
	for i in 10: await physics_frame
	var m2: Node = current_scene
	check("reset rebuilds the building", m2 != main and m2.structures[0].broken_count == 0 and m2.structures[0].pieces.size() == 266)
	# sound banks found (name_1/_2 grouped into one bank)
	var need := ["ball_hit_concrete", "concrete_break", "debris_fall", "collapse_rumble", "explosion", "glass_shatter",
		"heavy_whoosh", "cable_creak", "ball_drop_ground", "fuse_burning", "crane_diesel_idle", "ambience_wind_loop"]
	var missing := need.filter(func(n): return not m2.sfx.has(n))
	check("all sound banks load", missing.is_empty(), "missing=%s" % [missing])
	# two hit-stops 30 ms apart: time must come back to 1.0 after the longer one
	m2.hit_stop(0.06)
	await create_timer(0.03, true, false, true).timeout
	m2.hit_stop(0.10)
	var slowed := Engine.time_scale < 1.0
	await create_timer(0.2, true, false, true).timeout
	check("overlapping hit-stops restore time", slowed and is_equal_approx(Engine.time_scale, 1.0), "time_scale=%.2f" % Engine.time_scale)
	# trauma decays to zero within 1/decay seconds
	m2.add_trauma(1.0)
	await create_timer(1.0, true, false, true).timeout
	check("camera shake settles", m2.trauma == 0.0, "trauma=%.2f" % m2.trauma)
	# crane: the ball is a plain pendulum (no energy from nowhere) and the boom never hits a building
	var cr: Crane = m2.crane
	m2.mode = "test"     # no keyboard: the test drives the crane
	var bb: WreckBall = cr.ball
	var hk := cr.hook_position()
	bb.global_position = hk + (Vector3(0, -1, 0).rotated(Vector3.BACK, 0.3)) * cr.rope   # 0.3 rad out, away from the wall
	bb.linear_velocity = Vector3.ZERO
	bb.sleeping = false
	await physics_frame
	var e0 := _swing_energy(bb, cr)
	var e_max := e0
	var v_max := 0.0
	for i in 180:
		await physics_frame
		e_max = maxf(e_max, _swing_energy(bb, cr))
		v_max = maxf(v_max, bb.linear_velocity.length())
	check("crane: ball swings as a pendulum, gains no energy by itself", e_max <= e0 * 1.03 and v_max > 2.0, "E0=%.1f max=%.1f v_max=%.1f" % [e0, e_max, v_max])
	var tower: AABB = m2.structures[0].crane_obstacle_aabb()
	var gap0 := _boom_gap(cr, tower)
	cr.in_slew = -1.0   # swing the boom toward the tower...
	cr.in_luff = -1.0   # ...and lower it as far as it goes
	var min_gap := INF
	for i in 480:
		await physics_frame
		min_gap = minf(min_gap, _boom_gap(cr, tower))
	cr.in_slew = 0.0
	cr.in_luff = 0.0
	check("crane: boom stops short of the tower (slew in + boom down)", min_gap >= Crane.CLEARANCE - 0.05 and min_gap < gap0,
		"gap %.2f -> min %.2f (limit %.1f) luff=%.1f deg" % [gap0, min_gap, Crane.CLEARANCE, rad_to_deg(cr.luff)])
	check("crane: motions ramp, top slew speed is crawler-crane slow", absf(cr._slew_v) <= Crane.SLEW_MAX + 0.001 and Crane.SLEW_MAX <= 0.35)
	# build recording: every town piece belongs to a ROADMAP item; the tower assembles and loops
	var road := FileAccess.get_file_as_string("res://ROADMAP.md")
	var parts := {}
	for n in m2.get_tree().get_nodes_in_group("build_piece"):
		parts[n.get_meta("build_part", "")] = parts.get(n.get_meta("build_part", ""), 0) + 1
	var unknown: Array = parts.keys().filter(func(k): return not ("] %s " % k) in road)
	check("town pieces are tagged with ROADMAP items", unknown.is_empty() and parts.get("A02", 0) == 266, "parts=%s unknown=%s" % [parts, unknown])
	# light: every face of a box-built mesh is wound clockwise seen from outside, so its normal isn't turned around
	var turned := 0
	for mesh in [MeshUtil.box_mesh(Vector3(1, 2, 3), Color.WHITE), Beach._canopy(0, Color.RED)] + Beach.palm_parts(0).map(func(q): return q[0]):
		var arr: Array = mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for k in range(0, vs.size(), 3):
			if (vs[k + 1] - vs[k]).cross(vs[k + 2] - vs[k]).dot(ns[k]) > 1e-6:
				turned += 1
	check("light: no face of a box, palm or umbrella is lit from behind", turned == 0, "turned faces=%d" % turned)
	# beach (A07)
	var beach: Beach = m2.town.beach
	check("beach: palms, boardwalk, umbrellas and tower exist", parts.get("A07", 0) >= 800 and beach.palms.size() >= 40, "A07=%d palms=%d" % [parts.get("A07", 0), beach.palms.size()])
	var bad := []
	for p in beach.palms:
		var q: Vector3 = p.pos
		if Town.is_road(q) or q.y < Island.SEA_Y + 0.3:
			bad.append(q)
		for bl in Town.BLOCKS:
			if absf(q.x - bl[0].x) < bl[1].x * 0.5 + 1.0 and absf(q.z - bl[0].z) < bl[1].z * 0.5 + 1.0:
				bad.append(q)
	check("beach: no palm on a street, in the sea or in a building", bad.is_empty(), str(bad.slice(0, 3)))
	var loose := beach.get_children().filter(func(c): return c is RigidBody3D)
	var fell := loose.filter(func(c): return c.global_basis.y.y < 0.95 or c.global_position.y < Island.SEA_Y)
	check("beach: umbrellas and loungers stand on the sand", loose.size() >= 20 and fell.is_empty(), "loose=%d fallen=%d" % [loose.size(), fell.size()])
	beach.blast(Vector3.ZERO, 2600.0)
	var peak := 0.0
	var away := true
	for i in 90:
		await process_frame
		await physics_frame
		for p in beach.palms:
			if p.bend.length() > peak:
				peak = p.bend.length()
				away = p.bend.dot(p.pos) > 0.0
	check("beach: a blast bends the palms away from it", peak > 0.25 and peak <= Beach.SWAY_MAX and away, "peak=%.2f m" % peak)
	for i in 300:
		await physics_frame
	var swing: float = beach.palms.map(func(p): return p.bend.length()).max()
	check("beach: palms come back upright", swing < 0.1, "left=%.3f m" % swing)
	# coast road, lamps, traffic lights (A08) and night
	var cr8: CoastRoad = m2.town.coast_road
	var off_land := 0
	for i in 360:
		var a8 := deg_to_rad(i)
		for dd in [CoastRoad.D_IN, CoastRoad.D_OUT + CoastRoad.PATH_W]:
			var q8 := CoastRoad._pt(a8, dd)
			var in_block := Town.BLOCKS.any(func(bl): return absf(q8.x - bl[0].x) < bl[1].x * 0.5 and absf(q8.z - bl[0].z) < bl[1].z * 0.5)
			if not Island.on_land(q8) or in_block:
				off_land += 1
	check("coast road: goes all the way round, on land, clear of the buildings", parts.get("A08", 0) >= 900 and off_land == 0, "A08=%d bad=%d" % [parts.get("A08", 0), off_land])
	var on_lane := []
	for p in beach.palms:
		if CoastRoad.covers(p.pos):
			on_lane.append(p.pos)
	for b8 in cr8.bodies:
		if CoastRoad.covers(b8.position) or Town.is_road(b8.position):
			on_lane.append(b8.position)
	check("coast road: no palm, lamp or traffic light stands on a road", on_lane.is_empty(), str(on_lane.slice(0, 3)))
	var tilted := cr8.bodies.filter(func(c): return c.global_basis.y.y < 0.995)
	check("lamps and traffic lights stand upright on their own", cr8.lamps.size() >= 40 and cr8.signals.size() == 7 and tilted.is_empty(), "lamps=%d signals=%d tilted=%d" % [cr8.lamps.size(), cr8.signals.size(), tilted.size()])
	var day_on := cr8.lamps.filter(func(l): return l.light.visible).size()
	m2.town.set_night(1.0, 1.0)
	var night_on: int = cr8.set_power(1.0)
	var half_on: int = cr8.set_power(0.5)
	m2.town.set_night(0.0, 0.0)
	check("lamps are off by day, come on one after another, all lit at night", day_on == 0 and night_on == cr8.lamps.size() and half_on > 0 and half_on < night_on, "day=%d half=%d night=%d" % [day_on, half_on, night_on])
	var clash := 0
	for k in 390:
		cr8.set_clock(k * 0.05)
		var go := [false, false]
		for sg in cr8.signals:
			if sg.lens[0].get_instance_shader_parameter("lit") < 0.5:
				go[sg.axis] = true
		clash += 1 if go[0] and go[1] else 0
	check("traffic lights: never green or amber both ways", clash == 0, "clashes=%d" % clash)
	var tower_a := deg_to_rad(Beach.BEACH_A + 3.0)
	var tw8 := Beach.at(tower_a, 9.0)
	var near_palm: float = beach.palms.map(func(p): return Vector2(p.pos.x - tw8.x, p.pos.z - tw8.z).length()).min()
	check("beach: palm crowns keep clear of the lifeguard tower", near_palm > 5.0, "nearest %.1f m" % near_palm)
	# island (A06): land where the town stands, sea around it, nothing built on a street
	check("island: ocean and coastline pieces exist", parts.get("A06", 0) >= 400, "A06=%d" % parts.get("A06", 0))
	var sp: PhysicsDirectSpaceState3D = m2.get_world_3d().direct_space_state
	var holes := 0
	var under := 0
	for i in 72:
		var a := (i + 0.37) / 72.0 * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		for r in [30.0, 45.0, 49.9, 50.3, 58.0, Island.coast(a) - 0.5, Island.coast(a) + 0.5]:
			var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(dir * r + Vector3(0, 60, 0), dir * r + Vector3(0, -20, 0)))
			if not hit or hit.position.y < -0.05:
				holes += 1
		var sea: Vector3 = dir * (Island.coast(a) + 25.0)
		var h2 := sp.intersect_ray(PhysicsRayQueryParameters3D.create(sea + Vector3(0, 60, 0), sea + Vector3(0, -20, 0)))
		if h2 and h2.position.y < Island.SEA_Y - 0.5 and Island.beach_y(25.0) < Island.SEA_Y:
			under += 1
	check("island: solid ground to the coast, sea floor under water", holes == 0 and under == 72, "holes=%d underwater=%d/72" % [holes, under])
	var on_street := []
	for n in m2.get_tree().get_nodes_in_group("crane_obstacle"):
		if n.has_meta("crane_aabb"):
			var box: AABB = n.get_meta("crane_aabb")
			for c in 25:
				var q := box.position + Vector3(box.size.x * (c % 5) / 4.0, 0, box.size.z * int(c / 5.0) / 4.0)
				if Town.is_road(q) or not Island.on_land(q):
					on_street.append(q)
	for n in m2.town.get_children():
		if n is MeshInstance3D and n.get_meta("build_part", "") == "A04" and Town.is_road(n.position):
			on_street.append(n.position)
	var merged: int = m2.town.island.get_children().filter(func(c): return c is MeshInstance3D and c.visible).size()
	check("island: drawn as a few merged meshes while playing", merged <= 4, "visible meshes=%d" % merged)
	check("no building or tree stands on a street or in the sea", on_street.is_empty(), str(on_street.slice(0, 3)))
	m2.demo_len = 19.5
	m2.build_part = "A02"
	m2._build_setup()
	var bld: Array = m2._build
	m2._build_apply(0.0)
	var hidden0 := bld.all(func(e): return not e[0].visible)
	for k in 50:
		m2._build_apply(k / 49.0)
	var home := bld.all(func(e): return e[0].visible and e[0].global_transform.origin.distance_to(e[1].origin) < 0.001)
	check("build: tower pieces drop in and land in place", hidden0 and home and m2._build_shown == m2._build_town, "pieces=%d shown=%d/%d" % [bld.size(), m2._build_shown, m2._build_town])
	var hides_ground: bool = m2._build_others.any(func(o): return o[0].get_meta("build_part") == "A01")
	check("build: camera never hides the roads", not hides_ground, "hideable=%d" % m2._build_others.size())
	var c_end: float = m2.build_clock(19.5 - 1.0 / 60.0)
	check("build: clock loops (nothing built on the first and last frame)", m2.build_clock(0.0) == 0.0 and c_end == 0.0 and m2.build_clock(12.0) > 0.5, "end=%.3f" % c_end)
	PhysicsServer3D.set_active(true)
	# release demo: the ball breaks the wall early by swinging, and the boom keeps clear the whole time
	m2.queue_free()
	for i in 3: await physics_frame
	var d: Node = load("res://main.tscn").instantiate()
	d.mode = "demo"
	d.demo_len = 19.5
	root.add_child(d)
	var first_break := -1.0
	var demo_gap := INF
	while d.rt < 8.0:
		await physics_frame
		var st: Structure = d.structures[0]
		if first_break < 0.0 and st.broken_count > 0:
			first_break = d.rt
		for p in st.pieces:
			if is_instance_valid(p):
				demo_gap = minf(demo_gap, _boom_gap(d.crane, AABB(p.global_position - p.half, p.half * 2.0)))
	check("demo: swinging ball breaks the wall within 2.5 s", first_break > 0.0 and first_break < 2.5, "first break at %.2f s" % first_break)
	check("demo: boom never comes near the tower", demo_gap >= Crane.CLEARANCE - 0.05, "min gap %.2f m" % demo_gap)
	# rewind: the rope runs from the boom head to the ball in every frame, however fast the pose changes
	d._start_rewind()
	d.set_process(false)
	var rope_gap := 0.0
	for k in 12:
		var fr: Array = d._rec[int((1.0 - k / 11.0) * (d._rec.size() - 1))]
		d.crane.slew = fr[1][0]
		d.crane.luff = fr[1][1]
		d.crane._apply_pose()
		var wb: WreckBall = d.crane.ball
		wb.global_transform = fr[0][d._rec_nodes.find(wb)]
		await process_frame
		d.crane._process(0.0)
		var segs: Array = d.crane.rope_segs
		var first: Transform3D = segs[0].global_transform
		var last: Transform3D = segs[-1].global_transform
		rope_gap = maxf(rope_gap, (first.origin - first.basis.y * 0.5).distance_to(d.crane.hook_position()))
		rope_gap = maxf(rope_gap, (last.origin + last.basis.y * 0.5).distance_to(wb.global_transform * Vector3(0, wb.radius + 0.3, 0)))
	check("rewind: rope stays on the boom and the ball", rope_gap < 0.02, "max gap %.3f m" % rope_gap)
	d.queue_free()
	for i in 3: await physics_frame
	quit(1 if fails > 0 else 0)

## Pendulum energy per kg, relative to the hook (the hook is still here).
func _swing_energy(b: WreckBall, cr: Crane) -> float:
	return 0.5 * b.linear_velocity.length_squared() + 9.8 * (b.global_position.y - (cr.hook_position().y - cr.rope))

## Gap between the boom surface (lattice + head) and a box, measured here, not by the crane's own limiter.
func _boom_gap(cr: Crane, box: AABB) -> float:
	var g := INF
	var pts := cr.boom_points(cr.slew, cr.luff)
	for i in pts.size():
		g = minf(g, Crane.point_aabb_dist(pts[i], box) - (Crane.TIP_R if i >= pts.size() - 2 else Crane.BOOM_R))
	return g
