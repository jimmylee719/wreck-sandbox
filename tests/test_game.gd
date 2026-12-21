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
	# build recording: every town piece belongs to a ROADMAP item; the tower assembles and loops
	var road := FileAccess.get_file_as_string("res://ROADMAP.md")
	var parts := {}
	for n in m2.get_tree().get_nodes_in_group("build_piece"):
		parts[n.get_meta("build_part", "")] = parts.get(n.get_meta("build_part", ""), 0) + 1
	var unknown: Array = parts.keys().filter(func(k): return not ("] %s " % k) in road)
	check("town pieces are tagged with ROADMAP items", unknown.is_empty() and parts.get("A02", 0) == 266, "parts=%s unknown=%s" % [parts, unknown])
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
	quit(1 if fails > 0 else 0)
