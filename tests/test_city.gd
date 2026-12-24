extends SceneTree
## The crossing's city services (C06, C08, C09): electricity, blackout, dark traffic lights, left turns, tree roots.
##   godot --headless --path . --script res://tests/test_city.gd
## Two halves that can run side by side: add `-- --part=1` (electricity) or `-- --part=2` (left turns, trees).
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh() -> Node:
	var old := current_scene
	if old:
		old.free()
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	for i in 8: await physics_frame
	return current_scene

func blow(c: Node, at: Vector3, r: float) -> void:
	c.detonate(at, r)
	while c.terrain.busy() or c.reacting > 0: await process_frame

func lit(c: Node) -> int:
	return c.lamps.filter(func(l): return l.light.visible).size()

func dark_windows(s: Structure) -> int:
	return s.pieces.filter(func(p): return is_instance_valid(p) and p.home and not p.released and p.get_children().any(func(m): return m is MeshInstance3D and m.material_override != null)).size()

func _initialize() -> void:
	create_timer(150.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(3)
	var args := OS.get_cmdline_user_args()
	if not "--part=2" in args:
		await electricity()
	if not "--part=1" in args:
		await turns_and_trees()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func electricity() -> void:
	var c := await fresh()
	check("everything has electricity", c.grid.segs.all(func(s): return s.live) and c.grid.loads.all(func(l): return l.on), "cable=%d users=%d" % [c.grid.segs.size(), c.grid.loads.size()])
	check("street lamps are off by day", lit(c) == 0)
	c.set_night(1.0)
	c._night_to = 1.0
	check("street lamps burn at night", lit(c) == c.lamps.size(), "lit=%d of %d" % [lit(c), c.lamps.size()])
	check("cars drive with their lights on", c.traffic.cars.all(func(k): return k.body.get_node("Beam").visible))

	# a hole that misses every cable
	await blow(c, Vector3(28, 0, 0), 4.0)
	check("a hole beside the cables cuts nothing", c.grid.segs.all(func(s): return s.live))

	# the south branch: only what hangs behind it goes dark
	await blow(c, Vector3(-7.8, 0, 14), 4.0)
	for i in 90: await physics_frame
	await process_frame
	check("cut cable: the south-west corner is dark", not c.grid.is_on("south") and dark_windows(c.towers[1]) > 5, "dark windows=%d" % dark_windows(c.towers[1]))
	check("cut cable: the other corners stay lit", dark_windows(c.towers[0]) == 0 and dark_windows(c.towers[3]) == 0 and c.traffic.powered)
	check("sparks at the torn end", c.grid.sparks.size() > 0)
	var some := lit(c)
	check("some street lamps left", some > 2 and some < c.lamps.size(), "lit=%d" % some)

	# a flattened transformer darkens its corner
	c = await fresh()
	c.set_night(1.0)
	c._night_to = 1.0
	c.grid.boxes.se.freeze = false
	c.grid.refresh()
	for i in 90: await physics_frame
	await process_frame
	check("a knocked-over transformer darkens its corner only", dark_windows(c.towers[0]) > 5 and dark_windows(c.towers[1]) == 0)

	# the main feed: all dark, and traffic goes in turns
	c.grid.blast(Vector3(-20, 0, -7.8), 4.0, c.terrain.solid_at)
	for i in 90: await physics_frame
	await process_frame
	check("without the feed everything is dark", lit(c) == 0 and not c.traffic.powered and c.grid.loads.all(func(l): return not l.on), "lit=%d" % lit(c))
	var passed := {}
	var both := 0
	var overlaps := 0
	for i in 1500:
		await physics_frame
		if i % 5: continue
		var inside: Array = c.traffic.cars.filter(func(k): return not k.waiting and maxf(absf(k.pos.x), absf(k.pos.z)) < 5.0)
		for k in inside: passed[k] = true
		if i > 400 and inside.size() > 1: both += 1
		for a in inside:
			for b in inside:
				if a != b and a.pos.distance_to(b.pos) < 1.9: overlaps += 1
	check("dark traffic lights: cars still get across", passed.size() > 3, "cars=%d" % passed.size())
	check("dark traffic lights: one at a time", overlaps == 0 and both < 40, "together=%d overlaps=%d" % [both, overlaps])

func turns_and_trees() -> void:
	# left turns
	var c := await fresh()
	var turned := {}
	var overlaps := 0
	for i in 1800:
		await physics_frame
		if i % 5: continue
		for k in c.traffic.cars:
			if not k.waiting and k.left and k.path[0].has("turn"): turned[k] = true
		for a in c.traffic.cars:
			for b in c.traffic.cars:
				if a != b and not a.waiting and not b.waiting and a.pos.distance_to(b.pos) < 1.9: overlaps += 1
	check("cars turn left", turned.size() > 0, "cars=%d" % turned.size())
	check("left-turning cars hit nobody", overlaps == 0, "overlaps=%d" % overlaps)

	# trees
	c = await fresh()
	var trees: Array = c.props.filter(func(b): return b.has_meta("tree"))
	check("trees stand off the road", trees.all(func(b): return minf(absf(b.position.x), absf(b.position.z)) > 7.0))
	var near: RigidBody3D = null
	var other: RigidBody3D = null
	for b in trees:
		if b.position.distance_to(Vector3(-8.2, 0, 36)) < 1.0: near = b
		if b.position.distance_to(Vector3(8.2, 0, -27)) < 1.0: other = b
	await blow(c, Vector3(-5.5, 0, 33), 4.0)
	var clods: int = c.blast_fx.chunks.size()
	for i in 240: await physics_frame
	check("a tree by the hole comes out with its roots", not near.freeze and near.global_basis.y.y < 0.8 and near.global_position.y > -20.0, "upright=%.2f clods=%d" % [near.global_basis.y.y, clods])
	check("a tree far away keeps standing", other.freeze)
	check("electric and wood sounds load", c.sfx.has("spark_zap") and c.sfx.has("power_down") and c.sfx.has("wood_crack"))
