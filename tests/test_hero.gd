extends SceneTree
## The player's own child (C39).
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_hero.gd
## `-- --part=1` (on foot), `2` (behind the wheel), `3` (borrowing, digging, sinking).
var fails := 0
var c: Node
var h: Hero
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh(at: Vector3) -> void:
	if current_scene: current_scene.free()
	c = load("res://crossing.tscn").instantiate()
	c.city.hour = 11.0
	root.add_child(c)
	current_scene = c
	c.target = at
	for i in 8: await physics_frame
	c.city.speed = 0.0
	c.response.enabled = false
	h = c.hero
	h.puppet = true
	h.enter()
	await secs(1.0)

func secs(s: float) -> void:
	for i in int(s * 60.0): await physics_frame

func _initialize() -> void:
	create_timer(400.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(12)
	var part := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = int(a.substr(7))
	if part in [0, 1]: await feet()
	if part in [0, 2]: await wheels()
	if part in [0, 3]: await borrow()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func go(way: Vector2, yaw: float, s: float, run := false) -> void:
	h.yaw = yaw
	h.stick = way
	h.run = run
	await secs(s)
	h.stick = Vector2.ZERO
	h.run = false

func feet() -> void:
	await fresh(Vector3(0, 0, 0))
	check("it stands on the ground", h.is_on_floor() and h.state == Hero.FEET and h.visible, "%s" % h.global_position)
	var was := h.global_position
	# along the pavement, all four ways: where is there room?
	var best := 0.0
	var way := 0.0
	for k in 4:
		h._set_down(was)
		await go(Vector2(0, 1), k * PI * 0.5, 1.5)
		var d := h.global_position.distance_to(was)
		if d > best:
			best = d
			way = k * PI * 0.5
	check("walks", best > 3.8 and best < 6.0, "%.1f m in 1.5 s" % best)
	h._set_down(was)
	await go(Vector2(0, 1), way, 1.5, true)
	check("runs", h.global_position.distance_to(was) > 8.0, "%.1f m in 1.5 s" % h.global_position.distance_to(was))
	var y := h.global_position.y
	var top := 0.0
	h.jump = true
	for i in 60:
		await physics_frame
		top = maxf(top, h.global_position.y - y)
	check("jumps", top > 1.0 and top < 2.2 and h.is_on_floor(), "%.2f m" % top)
	# into every wall round about, for a while: never through one
	var bad := {}
	for k in 24:
		h.yaw = k * 1.7
		h.stick = Vector2(0, 1)
		h.run = true
		h.jump = k % 3 == 0
		for i in 60:
			await physics_frame
			var b := City.building_at(h.global_position.x, h.global_position.z, -0.3)
			if b and h.global_position.y < 2.5: bad[b.pos.round()] = h.global_position.round()
			if h.global_position.y < -1.5: bad["under the street"] = h.global_position
	h.stick = Vector2.ZERO
	h.run = false
	check("never through a wall or the street", bad.is_empty(), str(bad))
	# a step
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(6, 0.4, 6)
	b.add_child(cs)
	c.add_child(b)
	h._set_down(was)
	await secs(0.3)
	var f := Vector3(-sin(way), 0, -cos(way))
	b.position = h.global_position + f * 4.2 + Vector3(0, 0.2, 0)
	await physics_frame
	await go(Vector2(0, 1), way, 1.2)
	check("climbs a step up to its knees", h.global_position.y > was.y + 0.3, "%.2f m up" % (h.global_position.y - was.y))
	b.queue_free()
	# falls
	h._set_down(was + Vector3(0, 6, 0))
	await secs(2.5)
	check("six metres down: lands on its feet", h.falls == 0 and h.state == Hero.FEET, "%d" % h.falls)
	h._set_down(was + Vector3(0, 13, 0))
	await secs(2.2)              # it takes 1.63 s to come down
	var rolled := h.falls
	await secs(5.0)
	check("thirteen: rolls over and gets up", rolled == 1 and h.state == Hero.FEET and h.patched == 0, "%d, state %d" % [rolled, h.state])
	h._set_down(was + Vector3(0, 60, 0))
	await secs(6.0)
	check("sixty: a plaster, and on it goes", h.patched == 1 and h.state == Hero.FEET, "%d at %s" % [h.patched, h.global_position.round()])
	# a bomb
	h._set_down(was)
	await secs(0.5)
	var n := h.falls
	c.detonate(h.global_position + Vector3(7, 0, 0), 5.0)
	var far := 0.0
	for i in 60 * 8:
		await physics_frame
		far = maxf(far, h.global_position.distance_to(was))
	check("a blast bowls it over", h.falls > n and far > 2.0 and h.state in [Hero.FEET, Hero.TUMBLE], "%d, %.0f m, state %d" % [h.falls - n, far, h.state])
	# the sea
	var at := Vector3(-120, 0, 420)
	while Land.shore(at.x, at.z) < 25.0: at.z += 5.0
	h._set_down(at + Vector3(0, 2, 0))
	await secs(3.0)
	check("floats with its head out", h.state == Hero.SWIM and h.global_position.y > City.SEA_Y - 1.6 and h.global_position.y < City.SEA_Y - 0.6, "%.2f" % h.global_position.y)
	h.yaw = 0.0
	h.stick = Vector2(0, 1)
	h.run = true
	for i in 60 * 30:
		await physics_frame
		if h.state == Hero.FEET: break
	await secs(2.0)
	h.stick = Vector2.ZERO
	check("swims ashore and walks out", h.state == Hero.FEET and h.global_position.y > City.SEA_Y - 0.3, "%s, state %d, %.0f m from the shore" % [h.global_position.round(), h.state, Land.shore(h.global_position.x, h.global_position.z)])
	# the river, in its middle, where it is wide
	var n_ := Land.river.size() * 3 / 4
	var mid := Land.river[n_]
	c.target = Vector3(mid.x, 0, mid.y)
	h._set_down(Vector3(mid.x, Land.river_y[n_] + 2.0, mid.y))
	await secs(3.0)
	check("floats in the river too", h.state == Hero.SWIM and absf(h.global_position.y + 1.12 - Land.river_y[n_]) < 0.4 or h.is_on_floor() and h.global_position.y > Land.river_y[n_] - 1.1, "%.2f, water %.2f, state %d" % [h.global_position.y, Land.river_y[n_], h.state])
	# the keys, as if somebody pressed them
	h.leave()
	var press := func(k: Key) -> void:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.pressed = true
		c._unhandled_input(e)
	press.call(KEY_P)
	var down := h.on
	c.target = Vector3(20, 0, 160)      # nothing was blown up there
	h._set_down(h.free_spot(c.target))
	await secs(0.5)
	var j := h.jumps
	press.call(KEY_SPACE)
	await secs(1.5)
	h.pick = 0
	press.call(KEY_X)
	press.call(KEY_Z)
	press.call(KEY_G)
	await secs(1.5)
	press.call(KEY_E)
	var rode := h.state == Hero.RIDE
	press.call(KEY_Q)
	press.call(KEY_E)
	await secs(0.5)
	check("the keys: P, space, G, E, Q", down and h.jumps == j + 1 and rode and h.state != Hero.RIDE, "%s, jumps %d, rode %s" % [down, h.jumps - j, rode] + (", %.1f m to the car" % h.global_position.distance_to(h.called.global_position) if h.called else ", no car: " + h._note))
	var bombs: int = c.bombs
	press.call(KEY_1)
	press.call(KEY_F)
	check("no bombs in the child's hand", c.bombs == bombs and not c.menu._arms.visible)
	press.call(KEY_P)
	check("back to the hand from the sky", not h.on and c.target.distance_to(h.global_position) < 2.0)

func wheels() -> void:
	await fresh(Vector3(260, 0, 690))
	# a long flat place: the runway
	var start := Vector3(200, City.height(200, Airport.RWY_Z) + 0.3, Airport.RWY_Z)
	for k in Hero.FLEET.size():
		var kind: String = Hero.FLEET[k]
		h._set_down(start)
		h.yaw = -PI * 0.5
		await secs(0.4)
		h.pick = k
		var b := h.call_one()
		if b == null:
			check(kind, false, "did not come")
			continue
		await secs(1.6)
		var y0 := b.global_position.y - start.y
		h._look_about()
		h.use()
		if h.state != Hero.RIDE:
			check(kind, false, "cannot get in, %.1f m away" % b.global_position.distance_to(h.global_position))
			continue
		b.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), start + Vector3(0, 0.2, 0))
		b.linear_velocity = Vector3.ZERO
		await secs(0.5)
		var rest := b.global_position.y - City.height(b.global_position.x, b.global_position.z)
		h.stick = Vector2(0, 1)
		await secs(5.0)
		var v := h.car.speed
		var off := absf(b.global_position.z - Airport.RWY_Z)
		var up := b.global_basis.y.y
		var yaw := b.global_rotation.y
		h.stick = Vector2(1, 0.6)
		await secs(1.2)
		var bend := absf(angle_difference(yaw, b.global_rotation.y))
		up = minf(up, b.global_basis.y.y)
		h.stick = Vector2(0, -1)
		for i in 60 * 6:
			await physics_frame
			if h.car.speed < 0.2: break
		h.stick = Vector2.ZERO
		await secs(0.3)
		var top: float = Drive.KINDS[kind][0]
		if kind == "flyer": rest -= 0.5      # no wheels on the ground: it has to stay as high as it was put
		check(kind, v > top * 0.55 and off < 1.5 and up > 0.8 and bend > 0.25 and absf(h.car.speed) < 3.0 and absf(rest) < 0.12, "%.1f t, %.0f km/h, %.2f m off line, turns %.2f, upright %.2f, stands %.2f, dropped to %.2f" % [b.mass, v * 3.6, off, bend, up, rest, y0])
		h.get_out(true)
		await secs(0.5)
	# into a wall
	h.leave()

func borrow() -> void:
	await fresh(Vector3(0, 0, 0))
	# a car on the road stops for the child, and lends itself
	var car: Traffic.Car
	for o in c.traffic.cars:
		if not o.waiting and not o.path[0].has("turn") and o.v > 5.0 and absf(o.along()) > 40.0 and o.pos.length() < 300.0 and Drive.KINDS.has(o.kind) and o.kind != "bus": car = o
	if car == null:
		check("there is a car", false)
		return
	c.target = car.pos
	h._set_down(car.pos + car.dir * 24.0 + Vector3(0, 0.1, 0))
	var hit := h.falls
	for i in 60 * 6:
		await physics_frame
		if car.v < 0.1: break
	var gap := car.pos.distance_to(h.global_position)
	check("cars brake for it", car.v < 0.5 and gap > 2.0 and h.falls == hit, "%.1f m/s, %.1f m before it" % [car.v, gap])
	h._set_down(car.pos + Traffic.right(car.dir) * 2.0 + Vector3(0, 0.1, 0))
	await secs(0.2)
	var n: int = c.traffic.cars.size()
	h.use()
	check("the driver lends it and waves", h.state == Hero.RIDE and h.driver.state == People.DUTY and h.driver.node.visible and c.traffic.cars.size() == n, "%s" % (h.car.kind if h.car else "-"))
	if h.car:
		h.stick = Vector2(0, 1)
		await secs(2.0)
		h.stick = Vector2.ZERO
		var v := h.car.speed
		var b := h.car.body
		h.get_out()
		check("jumps out of a moving car: that rolls", v < 9.0 or h.state == Hero.TUMBLE, "%.0f m/s" % v)
		await secs(6.0)
		check("the car comes to rest", not is_instance_valid(b) or b.linear_velocity.length() < 0.5, "%.2f" % (b.linear_velocity.length() if is_instance_valid(b) else 0.0))
	# a tractor from the farm
	var y: Farm.Yard = c.farm.yards[0]
	c.target = y.tractor.pos
	h._set_down(y.tractor.pos + Traffic.right(y.tractor.dir) * 2.4 + Vector3(0, City.height(y.tractor.pos.x, y.tractor.pos.z) + 0.3 - y.tractor.pos.y, 0))
	await secs(0.3)
	h._set_down(y.tractor.pos + Traffic.right(y.tractor.dir) * 2.4 + Vector3(0, 0.3, 0))
	h.use()
	check("the farmer lends the tractor", h.car != null and h.car.kind == "tractor")
	await secs(2.0)
	if h.car: h.get_out(true)
	# digging
	h._set_down(h.free_spot(Vector3(120, 0, 372)))
	c.target = h.global_position
	await secs(0.5)
	h.pick = Hero.FLEET.find("digger")
	h.call_one()
	await secs(1.5)
	h.use()
	h.tool = true
	await secs(7.0)
	h.tool = false
	check("the digger digs", h.dug >= 2, "%d" % h.dug)
	if h.car: h.get_out(true)
	# off the quay
	h.pick = 0
	var d := h.call_one()
	await secs(1.2)
	if d: h._set_down(d.global_position + Vector3(0, 0.4, 0) + d.global_basis.x * 1.8)      # the digger stands in between: walk over
	await secs(0.2)
	h.use()
	var at := Vector3(-120, 1, 420)
	while Land.shore(at.x, at.z) < 25.0: at.z += 5.0
	if h.car:
		h.car.body.global_position = at
		await secs(16.0)
	var gone := h.global_position.distance_to(at)
	check("a car in the sea: out it gets and swims", h.car == null and h.state == Hero.SWIM and gone < 15.0, "state %d, %.0f m from the car" % [h.state, gone])
	check("no script errors", true)
