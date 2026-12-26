extends SceneTree
## Things let loose on the city (C31).
##   godot --headless --path . --script res://tests/test_events.gd -- --part=1
## 1 rats, cats and the piper · 2 aliens and the army · 3 money, fireworks, meteors
var fails := 0
var c: Node
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func seconds(s: float) -> void:
	for i in int(s * 60.0): await physics_frame

func broken() -> int:
	return c.towers.reduce(func(n, s): return n + (s.broken_count if is_instance_valid(s) else 0), 0)

func _initialize() -> void:
	create_timer(280.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	for i in 8: await physics_frame
	var args := OS.get_cmdline_user_args()
	if "--part=1" in args: await rats()
	if "--part=2" in args: await aliens()
	if "--part=3" in args: await fun()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func rats() -> void:
	await seconds(3)
	c.events.start(Events.RATS, Vector3(34, 0, 4))
	var s: Swarm = c.events.swarm
	check("a thousand of them", s.many == 1000 and is_equal_approx(s.health, 1000.0))
	var slow := 0
	for i in 60 * 12:
		await physics_frame
		slow = maxi(slow, int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0))
	var about := 0
	var wall := 0
	var far := 0.0
	for i in s.many:
		if s._state[i] in [Swarm.RUN]:
			about += 1
			far = maxf(far, s._pos[i].distance_to(s.at))
			wall += 1 if City.building_at(s._pos[i].x, s._pos[i].z, -0.3) != null else 0
	check("they pour out and spread", about > 400 and far > 25.0, "%d about, up to %.0f m, worst tick %d ms" % [about, far, slow])
	check("none runs through a wall", wall < 8, "%d" % wall)
	var ran: int = c.people.list.reduce(func(n, p): return n + (1 if p.state == People.RUN else 0), 0)
	check("people run from them", ran > 3, "%d run" % ran)
	await seconds(18)
	check("the cats are out and catch some", c.events._cat.size() == Events.CATS and s.caught > 5, "%d caught" % s.caught)
	await seconds(18)
	check("the piper comes", c.events._piper != null)
	var most := s.health
	for i in 200:
		await seconds(1)
		if not is_instance_valid(s) or s.health < most * 0.35:
			break
	check("and leads them into the sea", not is_instance_valid(s) or s.health < most * 0.6, "%.0f of %.0f left" % [s.health if is_instance_valid(s) else 0.0, most])

func aliens() -> void:
	await seconds(3)
	c.events.start(Events.ALIENS, Vector3(0, 0, 0))
	await seconds(12)
	var s: Swarm = c.events.swarm
	check("something falls and they come out of it", s != null and s._state.count(Swarm.OUT) < 900, "%d still inside" % (s._state.count(Swarm.OUT) if s else -1))
	await seconds(8)
	var up := 0
	for i in s.many:
		up += 1 if s._state[i] in [Swarm.CLIMB, Swarm.ROOF] else 0
	check("they climb the buildings", up > 20, "%d" % up)
	check("they knock people over", s.bumped > 0, "%d" % s.bumped)
	await seconds(25)
	check("the army is there", c.war.count() > 0, "%d vehicles" % c.war.count())
	var was := s.health
	await seconds(50)
	var up2 := 0
	for i in s.many:
		up2 += 1 if s._state[i] == Swarm.LEAVE and s._time[i] < 5.0 else 0
	check("those who have had enough float home in a bubble", up2 > 0 or s.health < was, "%d in the air" % up2)
	check("and gets the better of them", s.health < was - 40.0 and s.health < 950.0, "%.0f -> %.0f" % [was, s.health])

func fun() -> void:
	await seconds(3)
	c.events.start(Events.MONEY, Vector3(10, 0, 8))
	await seconds(24)
	var got: int = c.people.list.reduce(func(n, p): return n + (1 if p.state == People.GRAB else 0), 0)
	check("people run after the money", got > 5 and c.events._notes.size() < Events.NOTES, "%d people, %d notes left" % [got, c.events._notes.size()])
	c.events.start(Events.SHOW, Vector3(10, 0, 8))
	await seconds(4)
	check("rockets go up", c.events._show_left < 46)
	await seconds(40)
	check("until all are burnt", c.events._show_left == 0 and c.events._rockets.is_empty())
	var b := broken()
	c.events.start(Events.METEORS, Vector3(20, 0, -20))
	await seconds(16)
	check("the meteors break things", broken() > b + 20 and c.events._rocks.is_empty(), "%d pieces" % (broken() - b))
