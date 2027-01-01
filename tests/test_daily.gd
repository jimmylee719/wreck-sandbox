extends SceneTree
## Ordinary days (C32).
##   godot --headless --path . --script res://tests/test_daily.gd -- --part=1
## 1 what stands where, a morning in the park · 2 the street: terraces, dogs, buses, all kinds of cars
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
	if "--part=1" in args: await park()
	if "--part=2" in args: await street()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

const HERE := Vector3(102, 1, 102)      # the middle of a park

func look(p: Vector3) -> void:
	c.target = p
	c.people.focus = p

func doing(what: String) -> int:
	return c.people.list.reduce(func(n, p): return n + (1 if p.state == People.PLAY and p.spot.act.begins_with(what) else 0), 0)

func park() -> void:
	c.response.enabled = false
	check("benches, stalls, tables, shelters", Daily.things.size() > 90 and Daily.spots.size() > 260, "%d things, %d places" % [Daily.things.size(), Daily.spots.size()])
	var bad := []
	for q in Daily.things:
		if City.building_at(q[2].x, q[2].z, 0.2) != null or Railway.blocked(q[2].x, q[2].z, 0.3):
			bad.append(q)
	check("none stands in a wall", bad.is_empty(), "%s" % [bad.slice(0, 3)])
	var alone := 0
	for i in 40:
		var s: Daily.Spot = Daily.spots.pick_random()
		alone += 1 if Daily.spots.any(func(o): return o != s and o.at.distance_to(s.at) < 0.3 and not o.act.begins_with("tag")) else 0
	check("a place each", alone < 3, "%d shared" % alone)
	look(HERE)
	c.city.hour = 6.6
	c.city.speed = 0.0
	await seconds(20)
	var market := 0                         # people come and go: look for forty seconds, not at one moment
	for i in 40:
		await seconds(1)
		market += 1 if doing("sell") + doing("buy") > 0 else 0
	var calm := 0
	var h := {}
	for w in ["taichi", "sit", "eat", "sell", "buy", "ball", "tag", "swing", "feed", "dance"]:
		h[w] = doing(w)
	check("early: exercise and the market", h.taichi > 0 and market > 12 and h.dance == 0, "somebody at the stalls %d of 40 s %s" % [market, h])
	c.city.hour = 16.5
	await seconds(45)
	for w in h:
		h[w] = doing(w)
	check("in the afternoon they play", h.ball + h.tag + h.swing > 2 and h.taichi == 0, "%s" % [h])
	for p in c.people.list:
		if p.state == People.PLAY and p.spot.high > 0.0 and p.pos.distance_to(p.spot.at) < 0.2:
			calm += 1
	check("some sit", calm > 2, "%d" % calm)
	c.detonate(HERE + Vector3(0, -1, 0), 4.0)
	await seconds(1.5)
	var n: int = c.people.list.reduce(func(k, p): return k + (1 if p.state == People.PLAY and p.pos.distance_to(HERE) < 60.0 else 0), 0)
	check("a bomb: everybody runs", n == 0, "%d still there" % n)
	check("and the pigeons fly up", c.daily._bird.any(func(b): return b[3]))

func street() -> void:
	c.response.enabled = false
	c.city.hour = 8.0
	c.city.speed = 0.0
	look(Vector3(0, 1, -68))
	await seconds(50)
	var kinds := {}
	for q in c.traffic.cars:
		var k: String = q.body.get_meta("kind")
		kinds[k] = kinds.get(k, 0) + 1
	check("all kinds of cars", kinds.size() >= 8, "%s" % [kinds])
	var on: int = c.daily._dog.reduce(func(n, d): return n + (1 if d[0] else 0), 0)
	var close: bool = c.daily._dog.all(func(d): return d[0] == null or d[1].distance_to(d[0].pos) < 6.0)
	check("dogs are walked", on > 1 and close, "%d" % on)
	var jog: int = c.people.list.reduce(func(n, p): return n + (1 if p.jog and p.node.visible else 0), 0)
	check("somebody jogs", jog > 0, "%d" % jog)
	for i in 60:
		if c.daily.boarded > 0:
			break
		await seconds(2)
	check("a bus stops and people get on", c.daily.boarded > 0, "%d" % c.daily.boarded)
	check("coffee in front of the shops", doing("eat") > 0, "%d" % doing("eat"))
	check("shops have names", c.daily._signs.size() > 20, "%d" % c.daily._signs.size())
