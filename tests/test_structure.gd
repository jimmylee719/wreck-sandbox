extends SceneTree
## Headless physics tests: godot --headless --path . --script res://tests/test_structure.gd

var fails := 0

func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func make_world() -> Node3D:
	var w := Node3D.new()
	root.add_child(w)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(200, 2, 200)
	cs.shape = bs
	ground.add_child(cs)
	ground.position.y = -1
	w.add_child(ground)
	return w

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	# 1. idle building stays put
	var w := make_world()
	var s := Structure.new()
	w.add_child(s)
	await frames(120)
	check("idle: nothing breaks", s.broken_count == 0, "pieces=%d links=%d" % [s.pieces.size(), s.links.size()])
	var h0 := s.standing_height()
	check("idle: every window whole", s.window_total == 140 and s.windows_broken == 0, "windows=%d broken=%d" % [s.window_total, s.windows_broken])
	var shattered := []
	s.window_shattered.connect(func(pos: Vector3, out_dir: Vector3, _a: Vector3, _sz: Vector2, _pw: float): shattered.append([pos, out_dir]))

	# 2. wrecking-ball-sized hit on a wall: walls break, columns hold, building stands
	var ball := WreckBall.new()
	ball.radius = 1.1
	ball.mass = 40.0
	w.add_child(ball)
	ball.global_position = Vector3(9.0, 13.0, 0.75)
	ball.linear_velocity = Vector3(-11, 0, 0)
	ball.gravity_scale = 0.0
	await frames(90)
	check("ball hit: walls broke", s.broken_by_kind[Structure.WALL] > 0, "broken=%s" % [s.broken_by_kind])
	check("ball hit: columns mostly hold", s.broken_by_kind[Structure.COLUMN] <= 2, "col broken=%d" % s.broken_by_kind[Structure.COLUMN])
	check("ball hit: building still standing", absf(s.standing_height() - h0) < 0.01, "h=%.2f" % s.standing_height())
	var out_ok := shattered.all(func(e): return (e[1] as Vector3).dot(Vector3(e[0].x, 0, e[0].z)) > 0.0)
	check("ball hit: windows near the hit shatter outward", s.windows_broken >= 1 and s.windows_broken < 40 and out_ok,
		"broken=%d signals=%d outward=%s" % [s.windows_broken, shattered.size(), out_ok])
	var intact_meshes := {}
	for p in s.pieces:
		if p.kind == Structure.WALL and p.glass:
			intact_meshes[(p.get_child(1) as MeshInstance3D).mesh] = true
	var holes := s.pieces.filter(func(p): return p.kind == Structure.WALL and not p.glass)
	var hole_ok: bool = not holes.is_empty() and holes.all(func(p): return not intact_meshes.has((p.get_child(1) as MeshInstance3D).mesh))
	check("ball hit: broken windows show an empty frame", hole_ok, "holes=%d" % holes.size())
	s.restore_windows(0)
	var mended: bool = s.windows_broken == 0 and holes.all(func(p): return p.glass and intact_meshes.has((p.get_child(1) as MeshInstance3D).mesh))
	check("rewind: broken windows can be put back", mended, "windows_broken=%d" % s.windows_broken)
	ball.queue_free()

	# 3. blast the ground-floor columns: upper part must come down
	for c in s.columns_by_storey[0]:
		s.explode(c.global_position, 2500.0, 2.0)
	await frames(420)
	var top := 0.0
	for p in s.pieces:
		if is_instance_valid(p) and p.level == s.floors - 1 and p.kind == Structure.SLAB:
			top = maxf(top, p.global_position.y)
	check("ground floor gone: top slab fell", top < h0 - 6.0, "top slab y=%.2f (was %.2f) broken=%d" % [top, h0, s.broken_count])
	w.queue_free()

	# 4. blast one side of the ground floor: building leans over and falls
	var w2 := make_world()
	var s2 := Structure.new()
	w2.add_child(s2)
	await frames(10)
	for c in s2.columns_by_storey[0]:
		if c.position.x > 1.0:
			s2.explode(c.position + Vector3(0.7, -0.8, 0), 2600.0, 3.2)
	await frames(300)
	var top2 := 0.0
	for p in s2.pieces:
		if p.level == s2.floors - 1 and p.kind == Structure.SLAB:
			top2 = maxf(top2, p.global_position.y)
	check("side blast: building toppled", top2 < 12.0, "top slab y=%.2f broken=%d moving=%d" % [top2, s2.broken_count, s2.moving_count()])
	quit(1 if fails > 0 else 0)
