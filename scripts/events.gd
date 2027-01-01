class_name Events
extends Node3D
## Things to let loose on the city without breaking anything oneself (C31). How the people cope is up to them.

const LIST := [                  # name, what it does
	["100 rats", "They come out of the sewer. The city tries cats, then a piper."],
	["100 aliens", "Something falls from the sky, and it is not alone. More than one lands if you like."],
	["Money rain", "A plane drops bank notes. Watch what people do."],
	["Fireworks", "A big show. People stop and look up."],
	["Meteor shower", "Burning rocks all over the district."],
	["Volcano", "The mountain wakes: lava, ash, and glowing stones that fly as far as the town."]]
enum { RATS, ALIENS, MONEY, SHOW, METEORS, VOLCANO }
const CATS := 12
const NOTES := 420

var scene: Node3D
var rats: Swarm
var aliens: Swarm
var swarm: Swarm                 # the one that came last
var _cats: MultiMesh
var _cat: Array = []             # [where, which way, rat it is after, pause]
var _piper: Node3D
var _way: Array[Vector3] = []
var _piper_yaw := 0.0
var _tune := 0.0
var _notes: Array = []           # [where, down?, phase]
var _cash: MultiMesh
var _cash_at := Vector3.ZERO
var _rockets: Array = []         # [node, speed, fuse, colour]
var _show_left := 0
var _show_at := Vector3.ZERO
var _show_next := 0.0
var _rocks: Array = []           # [node, speed, target]
var _t := 0.0

func start(which: int, at: Vector3) -> void:
	at.y = City.height(at.x, at.z)
	match which:
		RATS: _plague(at)
		ALIENS: _landing(at)
		MONEY: _money(at)
		SHOW: _show(at)
		METEORS: _meteors(at)
		VOLCANO: scene.volcano.erupt(at, 26.0)

func _begin(kind: int, at: Vector3) -> void:
	var s := rats if kind == Swarm.RATS else aliens
	if not is_instance_valid(s) or not s.alive():
		s = Swarm.new()
		s.scene = scene
		s.kind = kind
		add_child(s)
		s.start()
		s.over.connect(_over)
		if kind == Swarm.RATS: rats = s
		else:
			aliens = s
			scene.war.add(s)
	swarm = s
	if s.pour(at) == 0:
		scene.response.say(Lang.t("There is no room for any more of them!"), "", 0.0)

func _over(s: Swarm) -> void:
	if s.kind == Swarm.RATS:
		scene.response.say(Lang.t("The last rats are back in their holes. The city can breathe again"), "", 0.0)
	else:
		scene.war.beaten += 1
		scene.response.say(Lang.t("The last aliens float home in their bubbles. The city is saved"), "", 0.0)

# ---------------------------------------------------------------- rats

func _plague(at: Vector3) -> void:
	scene.fx.puff(at + Vector3(0, 0.5, 0), 1.6, 14, true)
	scene.sfx.play("collapse_rumble", at, -6.0, 1.4, 0.1)
	var more := is_instance_valid(rats) and rats.alive()
	_begin(Swarm.RATS, at)
	if more: return
	scene.response.say(Lang.f("Rats! A hundred of them pour out of the sewer at %s", [Lang.place(at)]), "", 0.0)
	_cat.clear()
	if _piper:
		_piper.queue_free()
		_piper = null

static func cat_mesh() -> ArrayMesh:
	return Swarm._mesh(1.0, func(_st, box: Callable):
		var c := Color(0.93, 0.58, 0.24)
		var w := Color(0.96, 0.93, 0.88)
		box.call(0.0, 0.0, Vector3(0, 0.36, 0.05), Vector3(0.24, 0.26, 0.66), c)
		for z: float in [-0.12, 0.08, 0.28]:
			box.call(0.0, 0.0, Vector3(0, 0.40, z), Vector3(0.25, 0.20, 0.07), c.darkened(0.22))
		box.call(0.0, 0.0, Vector3(0, 0.27, -0.1), Vector3(0.20, 0.12, 0.42), w)
		box.call(0.0, 0.0, Vector3(0, 0.52, -0.40), Vector3(0.27, 0.25, 0.25), c)
		box.call(0.0, 0.0, Vector3(0, 0.46, -0.54), Vector3(0.15, 0.10, 0.08), w)
		for s: float in [-1.0, 1.0]:
			box.call(0.0, 0.0, Vector3(s * 0.09, 0.69, -0.38), Vector3(0.08, 0.12, 0.06), c.darkened(0.1))
			box.call(0.0, 0.0, Vector3(s * 0.07, 0.55, -0.53), Vector3(0.05, 0.05, 0.03), Color(0.35, 0.65, 0.3))
			for z: float in [-0.2, 0.3]:
				box.call(s * 0.5, (0.0 if s * z > 0.0 else PI), Vector3(s * 0.08, 0.12, z), Vector3(0.08, 0.26, 0.09), c if z > 0.0 else w)
		box.call(0.0, 0.0, Vector3(0, 0.62, 0.46), Vector3(0.07, 0.46, 0.07), c.darkened(0.12), Basis(Vector3.RIGHT, 0.35)))

func _send_cats() -> void:
	if _cats == null:
		_cats = MultiMesh.new()
		_cats.transform_format = MultiMesh.TRANSFORM_3D
		_cats.use_custom_data = true
		_cats.mesh = cat_mesh()
		_cats.instance_count = CATS
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = _cats
		mi.custom_aabb = AABB(Vector3(-1200, -20, -1200), Vector3(2400, 60, 2400))
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
	var m := City.crossing_at(rats.middle()) + Vector3(City.BLOCK, 0, 0)
	for i in CATS:
		var a := i * 2.4
		_cat.append([m + Vector3(cos(a), 0, sin(a)) * randf_range(1, 7), Vector3.LEFT, -1, randf()])
	_cats.visible_instance_count = CATS
	scene.response.say(Lang.t("The city lets the cats out"), "", 0.0)

func _hunt(dt: float) -> void:
	var on := is_instance_valid(rats) and rats.alive()
	for i in _cat.size():
		var c: Array = _cat[i]
		c[3] -= dt
		var v := 0.0
		if c[3] < 0.0 and on:
			if c[2] < 0 or rats._state[c[2]] != Swarm.RUN:
				c[2] = rats.nearest(c[0], 60.0) if (Engine.get_physics_frames() + i) % 9 == 0 else -1
			if c[2] >= 0:
				var to: Vector3 = rats._pos[c[2]] - c[0]
				to.y = 0.0
				if to.length() < 0.8:
					rats._send(c[2])      # back into its hole
					rats.caught += 1
					c[2] = -1
					c[3] = randf_range(0.5, 2.0)      # pleased with itself
				else:
					c[1] = c[1].slerp(to.normalized(), 0.2) if c[1].dot(to.normalized()) > -0.9 else to.normalized()
					v = 9.0
		elif not on:             # home, one by one
			v = 3.0
		if v > 0.0:
			var q: Vector3 = c[0] + c[1] * v * dt
			if City.building_at(q.x, q.z, 0.3) != null:
				c[1] = c[1].rotated(Vector3.UP, 0.5 if i % 2 else -0.5)
			else:
				c[0] = Vector3(q.x, rats._floor(q) if on else City.height(q.x, q.z), q.z)
		var d: Color = _cats.get_instance_custom_data(i)
		d.r += v * dt * 5.5
		d.g = 1.0 if v > 0.0 else 0.0
		_cats.set_instance_custom_data(i, d)
		_cats.set_instance_transform(i, Transform3D(Basis.looking_at(c[1]).scaled(Vector3.ONE * 1.3), c[0]))
	if not on and not _cat.is_empty() and not is_instance_valid(rats):
		_cat.clear()
		_cats.visible_instance_count = 0

## A van with loudspeakers and coloured stripes; all the rats follow the tune. It drives down to the sea.
func _send_piper() -> void:
	var from := rats.middle()
	var a := City.crossing_at(from)
	var best := Vector3.INF
	for i in 32:                 # the nearest piece of open coast
		var d := Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0))
		var s := 40.0
		while s < 1100.0 and Land.shore(a.x + d.x * s, a.z + d.z * s) < 8.0:
			s += 8.0
		var q := a + d * s
		if s < 1100.0 and (best == Vector3.INF or q.distance_to(a) < best.distance_to(a)) and not Park.within(q.x, q.z):
			best = q
	_way = [a] as Array[Vector3]
	var here := a
	while maxf(absf(here.x), absf(here.z)) < City.EDGE - 1.0 and _way.size() < 20:
		var step := Vector3(signf(best.x - here.x), 0, 0) if absf(best.x - here.x) > absf(best.z - here.z) else Vector3(0, 0, signf(best.z - here.z))
		here += step * City.BLOCK
		_way.append(here)
	var out := (best - here)
	for k in range(1, 9):        # over the grass, round what stands there
		var q := here + out * k / 8.0
		for r in 10:
			if City.building_at(q.x, q.z, 3.0) == null:
				break
			q += Vector3(-out.z, 0, out.x).normalized() * 4.0
		_way.append(q)
	_piper = Node3D.new()
	_piper.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var m := MeshInstance3D.new()
	m.mesh = MeshUtil.cached("piper_van", func(st: SurfaceTool):
		var c := Color(0.55, 0.32, 0.72)
		Fleet._cab(st, -2.6, -1.0, 2.1, c)
		MeshUtil.add_box(st, Vector3(0, 1.35, 0.9), Vector3(1.96, 1.9, 3.6), c)
		for k in 5:
			MeshUtil.add_box(st, Vector3(0, 0.75 + k * 0.32, 0.9), Vector3(2.0, 0.16, 3.62), Color.from_hsv(k / 5.0, 0.7, 0.95))
		for x: float in [-0.55, 0.55]:
			for z: float in [0.0, 1.9]:
				MeshUtil.add_box(st, Vector3(x, 2.62, z), Vector3(0.8, 0.62, 0.8), Color(0.16, 0.16, 0.18), Basis(Vector3.UP, x * z * 0.3))
				MeshUtil.add_box(st, Vector3(x, 2.62, z - 0.42), Vector3(0.52, 0.42, 0.06), Color(0.98, 0.82, 0.24))
		Fleet._wheels(st, [-1.7, 1.7]))
	_piper.add_child(m)
	add_child(_piper)
	_piper.position = a
	scene.response.say(Lang.t("A piper offers his help: his van leads the rats to the sea for a swim"), "", 0.0)

func _lead(dt: float) -> void:
	var on := is_instance_valid(rats) and rats.alive()
	_tune -= dt
	if _tune < 0.0 and on:
		_tune = [0.28, 0.28, 0.56, 0.28][int(_t * 3.0) % 4]
		scene.sfx.play("door_chime", _piper.position, 0.0, [1.0, 1.26, 1.5, 1.26, 1.12, 1.5][randi() % 6], 0.1, 0.0)
	if not on and _way.is_empty():
		_piper.queue_free()
		_piper = null
		return
	var speed := 5.0
	if on:                       # not faster than they can follow
		var far := rats.middle().distance_to(_piper.position)
		speed = 1.2 if far > 45.0 else 5.0
		rats.lead = _piper.position
	if _way.is_empty():
		rats.lead = _piper.position + (_piper.position - City.crossing_at(_piper.position)).normalized() * 30.0      # into the water
		return
	var to := _way[0] - _piper.position
	to.y = 0.0
	if to.length() < 2.0:
		_way.pop_front()
		return
	_piper_yaw = rotate_toward(_piper_yaw, atan2(-to.x, -to.z), 1.6 * dt)
	var d := Vector3(-sin(_piper_yaw), 0, -cos(_piper_yaw))
	_piper.position += d * speed * clampf(d.dot(to.normalized()), 0.1, 1.0) * dt
	_piper.position.y = City.height(_piper.position.x, _piper.position.z)
	_piper.rotation.y = _piper_yaw

# ---------------------------------------------------------------- aliens

func _landing(at: Vector3) -> void:
	scene.response.say(Lang.t("Unknown object enters the atmosphere"), "", 0.0)
	_rock(at, 3.4, Color(0.13, 0.14, 0.19), Color(0.10, 0.85, 0.72, 0.0), func():
		scene.detonate(at, 6.0)
		get_tree().create_timer(1.6, false, true).timeout.connect(func():
			_begin(Swarm.ALIENS, at + Vector3(0, -2.0, 0))
			scene.response.trouble(at, 6.0, 12.0)
			scene.response.say(Lang.f("Creatures from space swarm through %s!", [Lang.place(at)]), "", 0.0)))

# ---------------------------------------------------------------- burning rocks

func _rock(at: Vector3, size: float, col: Color, hot: Color, then: Callable) -> void:
	var n := MeshInstance3D.new()
	n.mesh = MeshUtil.cached("meteor%s" % col.to_html(), func(st: SurfaceTool):
		Beast.boulder(st, Transform3D(), Vector3.ONE * 1.0, hot, 3, 7)
		for k in 6:
			var d := Vector3(cos(k * 1.05), sin(k * 2.1) * 0.7, sin(k * 1.05)).normalized()
			Beast.boulder(st, Transform3D(Basis(), d * 0.26), Vector3.ONE * 0.62, col, 10 + k, 6))
	n.material_override = MeshUtil.indoor_material()
	n.scale = Vector3.ONE * size
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(n)
	var a := randf_range(-0.5, 0.5)
	var from := at + Vector3(sin(a) * 160.0, 230.0, -cos(a) * 160.0)
	n.position = from
	scene.buildings.prepare(at, 7.0)
	_rocks.append([n, (at - from) / 2.4, at, then])
	scene.sfx.play("heavy_whoosh", at, 4.0, 0.5, 0.1)

func _meteors(at: Vector3) -> void:
	scene.response.say(Lang.t("Meteor shower! Get away from the windows"), "", 0.0)
	for i in 12:
		get_tree().create_timer(0.2 + i * randf_range(0.45, 0.75), false, true).timeout.connect(func():
			var a := randf() * TAU
			var q := at + Vector3(cos(a), 0, sin(a)) * 75.0 * sqrt(randf()) if i > 0 else at
			q = scene.arsenal.surface(q)
			var big := randf_range(2.4, 5.0) if i != 6 else 8.0
			_rock(q, big * 0.62, Color(0.30, 0.26, 0.25), Color(1.0, 0.5, 0.14, 0.0), func():
				scene.detonate(q, big)
				scene.burn(q, big * 1.6, 3)))

# ---------------------------------------------------------------- money

## Notes shoot up out of a bank that was hit.
func burst(at: Vector3, out: Vector3, n: int) -> void:
	_print()
	_cash_at = at
	while _notes.size() > NOTES - n:
		_notes.pop_back()
	for i in n:
		_notes.append([at + Vector3(randf_range(-2, 2), randf_range(-1, 2), randf_range(-2, 2)), false, randf() * TAU, out * randf_range(1, 9) + Vector3(randf_range(-6, 6), randf_range(9, 24), randf_range(-6, 6))])

func _money(at: Vector3) -> void:
	scene.response.say(Lang.f("It is raining money at %s", [Lang.place(at)]), "", 0.0)
	_print()
	_cash_at = at
	_notes.clear()
	for i in NOTES:
		var a := randf() * TAU
		_notes.append([at + Vector3(cos(a) * 30.0 * sqrt(randf()), 48.0 + i * 0.09, sin(a) * 30.0 * sqrt(randf())), false, randf() * TAU, Vector3.ZERO])
	scene.sfx.play("jet_pass", at + Vector3(0, 50, 0), -6.0, 0.6, 0.1)

func _print() -> void:
	if _cash == null:
		_cash = MultiMesh.new()
		_cash.transform_format = MultiMesh.TRANSFORM_3D
		_cash.mesh = MeshUtil.cached("note", func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.62, 0.015, 0.30), Color(0.46, 0.74, 0.48))
			MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.18, 0.02, 0.18), Color(0.90, 0.94, 0.82)))
		_cash.instance_count = NOTES
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = _cash
		mi.custom_aabb = AABB(Vector3(-1200, -20, -1200), Vector3(2400, 300, 2400))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)

func _fall_notes(dt: float) -> void:
	for i in range(_notes.size() - 1, -1, -1):
		var n: Array = _notes[i]
		if n[1]:
			continue
		n[2] += dt * 3.0
		n[3] = n[3].move_toward(Vector3.ZERO, 15.0 * dt)
		n[0] += n[3] * dt
		n[0] += Vector3(sin(n[2]) * 1.6, -3.4 + sin(n[2] * 2.0), cos(n[2] * 0.8) * 1.4) * dt
		if n[0].y < 30.0 and City.building_at(n[0].x, n[0].z, 0.2) != null:      # off the roofs
			n[0] += Vector3(sin(i), 0, cos(i)) * 5.0 * dt
		if n[0].y < City.height(n[0].x, n[0].z) + 0.05:
			n[0].y = City.height(n[0].x, n[0].z) + 0.05
			n[1] = true
			if City.building_at(n[0].x, n[0].z, 0.0) != null:
				_notes.remove_at(i)
	for i in _notes.size():
		var n: Array = _notes[i]
		_cash.set_instance_transform(i, Transform3D(Basis(Vector3.UP, n[2]) * (Basis() if n[1] else Basis(Vector3.RIGHT, sin(n[2] * 2.0) * 0.9)), n[0]))
	_cash.visible_instance_count = _notes.size()
	# everybody drops what they are doing
	for p in scene.people.list:
		if p.duty or not p.node.visible:
			continue
		if p.state in [People.WALK, People.WAIT, People.WATCH, People.PLAY] and p.pos.distance_to(_cash_at) < 110.0 and p.floor_y > -1.0:
			p.state = People.GRAB
			p.goal = Vector3.INF
			p.time = 0.0
			p.crossing = false
		if p.state != People.GRAB:
			continue
		if _notes.is_empty() or p.time > 70.0:
			scene.people._calm(p)
			continue
		if p.goal == Vector3.INF:
			var best := INF
			for k in 24:
				var n: Array = _notes[randi() % _notes.size()]
				var d := Vector2(n[0].x - p.pos.x, n[0].z - p.pos.z).length() + (0.0 if n[1] else 12.0)
				if d < best:
					best = d
					p.goal = Vector3(n[0].x, 0, n[0].z)
		elif p.pos.distance_to(p.goal) < 0.7:
			for k in _notes.size():
				var q: Vector3 = _notes[k][0]
				if _notes[k][1] and absf(q.x - p.pos.x) < 1.3 and absf(q.z - p.pos.z) < 1.3:
					_notes.remove_at(k)
					break
			p.goal = Vector3.INF

# ---------------------------------------------------------------- fireworks

func _show(at: Vector3) -> void:
	_show_left = 46
	_show_at = at
	_show_next = 0.0
	scene.response.say(Lang.f("Fireworks tonight at %s", [Lang.place(at)]), "", 0.0)

func _launch(dt: float) -> void:
	_show_next -= dt
	if _show_next < 0.0 and _show_left > 0:
		_show_left -= 1
		_show_next = randf_range(0.25, 1.1) if _show_left > 12 else 0.16      # the finale
		var n := MeshInstance3D.new()
		n.mesh = MeshUtil.box_mesh(Vector3(0.3, 1.2, 0.3), Color(1.0, 0.85, 0.5, 0.0))
		n.material_override = MeshUtil.indoor_material()
		add_child(n)
		n.position = _show_at + Vector3(randf_range(-9, 9), 0.5, randf_range(-9, 9))
		_rockets.append([n, Vector3(randf_range(-6, 6), randf_range(48, 62), randf_range(-6, 6)), randf_range(1.5, 2.0), Color.from_hsv(randf(), 0.75, 1.0)])
		scene.sfx.play("firework", n.position + Vector3(0, 40, 0), 2.0, 1.0, 0.25, 0.15)
		for p in scene.people.list:      # they stop and look
			if p.state in [People.WALK, People.WATCH] and not p.crossing and p.pos.distance_to(_show_at) < 120.0:
				p.state = People.WATCH
				p.fear = _show_at
				p.time = 6.0
	for i in range(_rockets.size() - 1, -1, -1):
		var r: Array = _rockets[i]
		r[1] += Vector3(0, -Matter.G, 0) * dt
		r[0].position += r[1] * dt
		r[2] -= dt
		if r[2] < 0.0:
			_burst(r[0].position, r[3])
			r[0].queue_free()
			_rockets.remove_at(i)

func _burst(at: Vector3, col: Color) -> void:
	for k in 2:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 90 if k == 0 else 40
		p.lifetime = 2.0
		var m := BoxMesh.new()
		m.size = Vector3(0.34, 0.34, 0.34)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color(2.2, 2.2, 2.2)
		m.material = mat
		p.mesh = m
		p.direction = Vector3.UP
		p.spread = 180.0
		p.initial_velocity_min = (19.0 if k == 0 else 7.0)
		p.initial_velocity_max = (22.0 if k == 0 else 11.0)
		p.damping_min = 9.0
		p.damping_max = 10.0
		p.gravity = Vector3(0, -4.5, 0)
		var c := Curve.new()
		c.add_point(Vector2(0, 1.0))
		c.add_point(Vector2(0.6, 0.8))
		c.add_point(Vector2(1, 0.0))
		p.scale_amount_curve = c
		p.color = col if k == 0 else Color(1.0, 0.95, 0.75)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		p.position = at
		p.emitting = true
		p.finished.connect(p.queue_free)
	var l := OmniLight3D.new()
	l.light_color = col
	l.omni_range = 95.0
	l.light_energy = 6.0
	add_child(l)
	l.position = at
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 1.1)
	tw.tween_callback(l.queue_free)

# ---------------------------------------------------------------- every tick

func _physics_process(dt: float) -> void:
	_t += dt
	if is_instance_valid(rats) and rats.alive():
		if rats.age > 16.0 and _cat.is_empty():
			_send_cats()
		if rats.age > 42.0 and _piper == null:
			_send_piper()
	if not _cat.is_empty():
		_hunt(dt)
	if _piper:
		_lead(dt)
	if not _notes.is_empty():
		_fall_notes(dt)
	elif _cash and _cash.visible_instance_count > 0:
		_cash.visible_instance_count = 0
		for p in scene.people.list:
			if p.state == People.GRAB:
				scene.people._calm(p)
	if _show_left > 0 or not _rockets.is_empty():
		_launch(dt)
	for i in range(_rocks.size() - 1, -1, -1):
		var r: Array = _rocks[i]
		r[0].position += r[1] * dt
		r[0].rotation += Vector3(2.0, 1.3, 0) * dt
		if Engine.get_physics_frames() % 3 == 0:
			scene.fx.puff(r[0].position, r[0].scale.x * 0.6, 4)
		if r[0].position.y <= r[2].y + 0.5:
			r[0].queue_free()
			_rocks.remove_at(i)
			r[3].call()
