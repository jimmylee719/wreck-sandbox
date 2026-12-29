extends SceneTree
## Physics by the book, and the blows of heroes and aliens (C53).
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_might.gd -- --part=1
## 1 falling, sliding, bumping and thin walls against the formulas · 2 blows, throws and landings in the city
var fails := 0
var c: Node
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func ticks(n: int) -> void:
	for i in n: await physics_frame

func _initialize() -> void:
	create_timer(300.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(7)
	var args := OS.get_cmdline_user_args()
	if not "--part=2" in args: await book()
	if not "--part=1" in args: await city()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func thing(on: Node, size: Vector3, what: String, at: Vector3, still := false, mass := 0.0) -> PhysicsBody3D:
	var b: PhysicsBody3D = StaticBody3D.new() if still else RigidBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = size
	b.add_child(cs)
	if still: b.physics_material_override = Matter._grips(what)
	else: Matter.make(b, what, mass)
	b.position = at
	on.add_child(b)
	return b

func book() -> void:
	var w := Node3D.new()
	root.add_child(w)
	thing(w, Vector3(900, 2, 900), "asphalt", Vector3(0, -1, 0), true)
	await ticks(2)
	var worst := 0.0
	var said := ""
	for q in [["concrete", Vector3.ONE], ["car", Vector3(1.8, 1.4, 4.2)], ["sheet", Vector3(3, 0.06, 3)]]:
		for h: float in [20.0, 60.0]:
			var b: RigidBody3D = thing(w, q[1], q[0], Vector3(0, h + q[1].y * 0.5, 0))
			var behind := Matter.of(b).behind
			var most := Matter.top(behind)
			var want: float = most / Matter.G * acosh(exp(Matter.G * h / (most * most)))
			var n := 0
			var v := 0.0
			while b.global_position.y - q[1].y * 0.5 > 0.0 and n < 1200:
				v = -b.linear_velocity.y
				Matter.sail(b, b.linear_velocity.length(), behind)
				await physics_frame
				n += 1
				if b.linear_velocity.y > -v * 0.7 and n > 20: break
			worst = maxf(worst, maxf(absf(n / 60.0 / want - 1.0), absf(v / Matter.arrives(h, behind) - 1.0)))
			said += "%s %.0f m: %.2f s (%.2f), %.1f m/s (%.1f)  " % [q[0], h, n / 60.0, want, v, Matter.arrives(h, behind)]
			b.queue_free()
			await physics_frame
	check("falls as the formula says", worst < 0.04, said)
	var a: RigidBody3D = thing(w, Vector3(2.5, 3, 9), "lorry", Vector3(0, 40, -10))
	var b: RigidBody3D = thing(w, Vector3(2, 1.4, 4), "car", Vector3(0, 40, 0))
	for o in [a, b]: o.gravity_scale = 0.0
	a.linear_velocity = Vector3(0, 0, 14)
	var before := a.mass * 14.0
	await ticks(60)
	var after := a.mass * a.linear_velocity.z + b.mass * b.linear_velocity.z
	check("no push gets lost between two that meet", absf(after / before - 1.0) < 0.01 and b.linear_velocity.z > a.linear_velocity.z and a.linear_velocity.z > 11.0, "%.1f -> %.1f, the lorry goes on with %.1f, the car with %.1f" % [before, after, a.linear_velocity.z, b.linear_velocity.z])
	a.queue_free()
	b.queue_free()
	var past := 0
	for v: float in [40.0, 80.0, 120.0]:
		for k in 5:
			var wall := thing(w, Vector3(6, 6, 0.2), "concrete", Vector3(0, 60, 0), true)
			var o: RigidBody3D = thing(w, Vector3.ONE * 0.6, "concrete", Vector3(0, 60, -9.0 - k * 0.37))
			o.gravity_scale = 0.0
			o.linear_velocity = Vector3(0, 0, v)
			for i in 24:
				Matter.sail(o, o.linear_velocity.length(), Matter.of(o).behind)
				await physics_frame
			past += 1 if o.global_position.z > 0.3 else 0
			o.free()
			wall.free()
	check("nothing goes through a wall, however fast", past == 0, "%d of 15" % past)
	w.free()

func city() -> void:
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	c.response.enabled = false
	await ticks(30)
	var m: Might = c.might
	# the same punch for a car and for a lorry
	var at := Vector3(30, 0, 338)
	for x in range(-140, 200, 6):
		if City.building_at(x, 338.0, 14.0) == null and Land.shore(x, 338.0) < -20.0 and City.ground_kind(Vector3(x, 0, 338)) == 2:
			at = Vector3(x, 0, 338)
			break
	c.target = at
	Fleet.force = "sedan"
	var car: RigidBody3D = c._car(at + Vector3(0, 1.0, 0), 0.0, Color.RED)
	Fleet.force = "semi"
	var lorry: RigidBody3D = c._car(at + Vector3(9, 1.6, 0), 0.0, Color.BLUE)
	Fleet.force = ""
	for b in [car, lorry]: b.remove_meta("driven")
	await ticks(120)
	var went := {}
	for b: RigidBody3D in [car, lorry]:
		var from := b.global_position
		var got := m.strike(from + Vector3(0, 0.3, 1.8), Vector3.FORWARD, 26.0, 1.4)
		var top := 0.0
		for i in 150:
			await physics_frame
			top = maxf(top, b.linear_velocity.length())
		went[b] = [top, from.distance_to(b.global_position), b in got]
	check("a punch sends a car flying, a lorry hardly moves", went[car][2] and went[car][0] > 12.0 and went[car][1] > 10.0 and went[lorry][0] < 2.0 and went[lorry][1] < 1.5, "car %.1f t: %.0f m/s, %.0f m; lorry %.1f t: %.1f m/s, %.1f m" % [car.mass, went[car][0], went[car][1], lorry.mass, went[lorry][0], went[lorry][1]])
	# a car thrown at a house
	var house: City.Building
	for b in City.buildings_near(Vector3.ZERO, 120.0):
		if b.works == Works.RC and b.floors >= 4 and b.out != Vector3.ZERO: house = b
	c.target = house.pos
	var from := house.door + house.out * 14.0 + Vector3(0, 5.0, 0)
	Fleet.force = "sedan"
	var shot: RigidBody3D = c._car(from, 0.0, Color.YELLOW)
	Fleet.force = ""
	shot.remove_meta("driven")
	m.hurl(shot, -house.out * 45.0 + Vector3(0, 2, 0), Vector3(3, 0, 1))
	await ticks(150)
	var s: Structure = c.buildings.real.get(house)
	var deep := (shot.global_position - house.door).dot(-house.out)
	check("a car thrown at a house breaks the wall and does not come out at the back", s != null and s.broken_count > 3 and deep < house.size().z + house.size().x, "%d joints broken, %.1f m in, house %s" % [s.broken_count if s else 0, deep, "real" if s else "only a box"])
	# landing from high up
	var bowled := 0
	var n := 0
	for p: People.Person in c.people.list:
		if p.state == People.WALK and not p.duty and n < 5:
			p.pos = at + Vector3(cos(n * 1.2), 0, sin(n * 1.2)) * 4.0
			p.floor_y = City.height(p.pos.x, p.pos.z)
			n += 1
	var r := m.slam(at, 8.0, 38.0)
	for p: People.Person in c.people.list: bowled += 1 if p.state == People.FLY and p.pos.distance_to(at) < 20.0 else 0
	await ticks(40)
	check("a heavy landing leaves a dent and bowls people over", r > 2.0 and c.terrain.dug_at(at) and bowled >= 4, "%.1f m, %d people" % [r, bowled])
	await ticks(60 * 14)
	var hurt := 0
	for p: People.Person in c.people.list: hurt += 1 if p.harm and p.pos.distance_to(at) < 40.0 else 0
	check("and they all get up again", hurt == 0, "%d" % hurt)
	check("what was thrown behaves again", not shot.has_meta("hurled") and shot.linear_velocity.length() < 3.0)
