extends SceneTree
## Every weapon leaves its own kind of damage, fire stays in the hole it fell into, and the eye behind the hero keeps still.
##   godot --headless --path . --script res://tests/test_blast.gd -- --part=1      (1 or 2)
var fails := 0
var c: Node

func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok: fails += 1

func secs(s: float) -> void:
	for i in int(s * 60): await physics_frame

func calm() -> void:
	while c.terrain.busy() or c.reacting > 0 or not c.arsenal.falling.is_empty(): await physics_frame

func bottom(p: Vector3) -> float:
	var y := 2.0
	while y > -59.0 and not c.terrain.solid_at(Vector3(p.x, y, p.z)): y -= 1.0
	return y

func deepest(p: Vector3, r: int) -> float:
	var low := 9.0
	for x in range(-r, r + 1, 2):
		for z in range(-r, r + 1, 2): low = minf(low, bottom(p + Vector3(x, 0, z)))
	return low

func edges(p: Vector3) -> Array:
	return range(24).map(func(i): return c.terrain.edge(p, i * TAU / 24, 30.0))

func _initialize() -> void:
	create_timer(300.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	for i in 8: await physics_frame
	c.response.enabled = false
	if "--part=2" in OS.get_cmdline_user_args(): await eye()
	else: await weapons()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)

func weapons() -> void:
	var low := {}
	var out := {}
	var n := 0
	for w: int in [Arsenal.SMALL, Arsenal.BIG, Arsenal.BUNKER, Arsenal.MISSILE, Arsenal.FIRE]:      # each in a street of its own
		var at := Vector3(-170 + n * 68, 0, -68)
		n += 1
		c.arsenal.fire(w, at, Vector3.UP, Vector3.RIGHT)
		await secs(3.0)
		await calm()
		low[w] = deepest(at, 6)
		out[w] = edges(at)
	print("      deep ", low)
	check("a small bomb scoops, a big one digs", low[Arsenal.SMALL] < 0.0 and low[Arsenal.BIG] < low[Arsenal.SMALL] - 2.0)
	check("the bunker buster goes deepest", low[Arsenal.BUNKER] < low[Arsenal.BIG] - 2.0)
	check("fire hardly digs", low[Arsenal.FIRE] >= -1.0 and c.fires.list.size() > 5, "%d fires" % c.fires.list.size())
	for w in [Arsenal.SMALL, Arsenal.BIG, Arsenal.BUNKER]:
		check("weapon %d: not a round hole" % w, out[w].max() > out[w].min() * 1.2, "%.1f to %.1f m" % [out[w].min(), out[w].max()])
	var m: Array = out[Arsenal.MISSILE]
	check("the missile ploughs a furrow the way it flew", m[0] + m[12] > (m[6] + m[18]) * 1.15, "%.1f long, %.1f wide" % [m[0] + m[12], m[6] + m[18]])
	# the same bomb twice is not the same hole twice
	var two := []
	for k in 2:
		var at := Vector3(-102 + k * 68, 0, 68)
		c.arsenal.fire(Arsenal.BIG, at, Vector3.UP, Vector3.RIGHT)
		await secs(2.0)
		await calm()
		two.append(edges(at))
	check("no two holes alike", range(24).any(func(i): return absf(two[0][i] - two[1][i]) > 1.0))
	# fire down a hole
	var at := Vector3(34, 0, 0)
	for k in 3:
		c.detonate(Vector3(at.x, bottom(at) + 0.5, at.z), 7.0)
		await secs(2.0)
		await calm()
	c.fires.list.clear()
	var deep := bottom(at)
	c.arsenal.fire(Arsenal.FIRE, Vector3(at.x, deep + 1.0, at.z), Vector3.UP, Vector3.RIGHT)
	await secs(2.0)
	await calm()
	var near: Array = c.fires.list.filter(func(f): return Vector2(f.at.x - at.x, f.at.z - at.z).length() < 45.0)
	var up: Array = near.filter(func(f): return f.at.y > -1.0)
	check("it burns down there", near.size() >= 3 and deep < -8.0, "%d fires, %.0f m deep" % [near.size(), deep])
	check("and not up on the road", up.is_empty(), str(up.map(func(f): return f.at.round())))
	check("its smoke rises to the edge before the wind takes it", near.all(func(f): return absf(f.pit + f.at.y) < 0.6 or f.pit == 0.0))

func eye() -> void:
	var h: Hero = c.hero
	c.target = Vector3(20, 0, 20)
	h.enter()
	await secs(1.0)
	var was := h.yaw
	var move := InputEventMouseMotion.new()
	for i in 40:
		move.relative = Vector2(37 if i % 2 else -52, 20)
		h.takes(move)
		await physics_frame
	check("the mouse alone does not move the view", h.yaw == was and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_RIGHT
	b.pressed = true
	h.takes(b)
	move.relative = Vector2(200, 0)
	h.takes(move)
	check("with the right button held one looks around", absf(angle_difference(h.yaw, was)) > 0.5)
	b.pressed = false
	h.takes(b)
	var held := h.yaw
	h.takes(move)
	check("and no more once it is let go", h.yaw == held)
	# walks off to the right: the eye comes round behind it, without a jerk
	await secs(1.0)
	var start := h.yaw
	var most := 0.0
	var last := h.yaw
	h.stick = Vector2(1, 0)
	for i in 90:
		await process_frame
		most = maxf(most, absf(angle_difference(h.yaw, last)) * 60.0)
		last = h.yaw
	h.stick = Vector2.ZERO
	check("it comes round behind who walks to the side", angle_difference(start, h.yaw) < -0.3, "%.2f" % angle_difference(start, h.yaw))
	check("gently", most < 1.6, "%.2f rad/s" % most)
	await secs(1.0)
	start = h.yaw
	h.stick = Vector2(0, -1)
	await secs(1.0)
	h.stick = Vector2.ZERO
	check("walking towards it does not spin it", absf(angle_difference(start, h.yaw)) < 0.25, "%.2f" % angle_difference(start, h.yaw))
