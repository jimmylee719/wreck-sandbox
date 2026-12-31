class_name Mischief
extends Node3D
## How cheeky the player's child is today (C40): pranks that make people laugh. Water balloons, a whoopee cushion, a dance the
## whole pavement joins in. Nobody is hurt or robbed and nobody calls the police; the cheekiest day ends in a big water fight.

## what -> points, name
const PRANKS := {"balloon": [9, "Splash! Got one"], "cushion": [7, "Whoopee cushion"], "dance": [6, "Everybody dances"], "honk": [5, "Made them jump"], "pigeons": [5, "Pigeon chase"],
	"dive": [6, "Belly flop"], "hole": [8, "Who dug that hole?"], "lawn": [6, "Across the lawn"], "leap": [9, "Flying start"], "monster": [14, "Splashed a monster"], "cow": [8, "A wet cow"], "taxi": [7, "Free car wash"], "skim": [10, "Low over the street"]}
const TITLES := ["Good as gold", "Little rascal", "Cheeky monkey", "Prank master", "Trouble on two legs", "King of mischief"]

class Balloon:
	var node: MeshInstance3D
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var time := 0.0
	var ours := true
	var spin := Vector3.ZERO

var scene: Node3D
var hero: Hero
var score := 0.0                 # 0 .. 100
var level := 0
var done := {}                   # prank -> how often
var laughs := 0
var wet := 0                     # people soaked by the child
var fights := 0
var dancing := 0.0
var _last := {}                  # prank -> when
var _calm := 0.0
var _balls: Array[Balloon] = []
var _load := 0.0
var _fight := 0.0
var _face: Faces
var _name: Label
var _crown: MeshInstance3D
var _t := 0.0
var _tick := 0
var _air := 0.0

class Faces:
	extends Control
	var m: Mischief
	func _draw() -> void:
		for k in 5:              # five faces, one after the other begins to grin
			var full := clampf(m.score / 20.0 - k, 0.0, 1.0)
			var c := Vector2(17 + k * 36, 17)
			draw_circle(c, 15.0, Color(0.10, 0.13, 0.20, 0.75), true, -1.0, true)
			if full > 0.0: draw_circle(c, 14.0 * lerpf(0.55, 1.0, full), Color(1.0, 0.80, 0.18), true, -1.0, true)
			var ink := Color(0.14, 0.12, 0.10) if full > 0.4 else Color(0.55, 0.60, 0.70, 0.7)
			draw_circle(c + Vector2(-4.6, -3.6), 2.0, ink, true, -1.0, true)
			if full > 0.8: draw_line(c + Vector2(2.6, -3.4), c + Vector2(7.0, -4.2), ink, 2.2, true)      # a wink
			else: draw_circle(c + Vector2(4.6, -3.6), 2.0, ink, true, -1.0, true)
			if full > 0.4:
				draw_arc(c + Vector2(0, 0.5), 7.0, 0.25, PI - 0.25, 12, ink, 2.4, true)
				if full > 0.8: draw_circle(c + Vector2(2.4, 8.2), 3.0, Color(0.95, 0.35, 0.38), true, -1.0, true)      # tongue out
			else: draw_line(c + Vector2(-4, 5), c + Vector2(4, 5), ink, 2.2, true)

func setup(s: Node3D) -> void:
	scene = s
	hero = s.hero
	hero.pranks = self
	_face = Faces.new()
	_face.m = self
	_face.custom_minimum_size = Vector2(180, 34)
	_face.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_face.position = Vector2(-90, 16)
	_face.set_anchors_preset(Control.PRESET_CENTER_TOP, true)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero._hud.add_child(_face)
	_name = Label.new()
	_name.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_name.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_name.offset_top = 54
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 18)
	_name.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.16, 0.9))
	_name.add_theme_constant_override("outline_size", 7)
	hero._hud.add_child(_name)
	_crown = MeshInstance3D.new()
	_crown.mesh = MeshUtil.cached("jester_hat", func(st: SurfaceTool):
		for k in 4:
			var a := k * TAU / 4.0 + 0.4
			var c: Color = [Color(0.92, 0.25, 0.55), Color(0.25, 0.75, 0.55), Color(0.98, 0.78, 0.20), Color(0.40, 0.45, 0.95)][k]
			MeshUtil.add_box(st, Vector3(cos(a) * 0.17, 0.12, sin(a) * 0.17), Vector3(0.36, 0.13, 0.14), c, Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.6))
			MeshUtil.add_box(st, Vector3(cos(a) * 0.35, 0.16, sin(a) * 0.35), Vector3(0.18, 0.10, 0.11), c, Basis(Vector3.UP, -a) * Basis(Vector3.BACK, -0.7))
			MeshUtil.add_box(st, Vector3(cos(a) * 0.43, 0.07, sin(a) * 0.43), Vector3.ONE * 0.10, Color(1.0, 0.88, 0.35)))
	_crown.material_override = MeshUtil.material()
	_crown.position.y = scene.people._mesh.get_aabb().end.y + 0.02
	_crown.scale = Vector3.ONE * 1.2
	_crown.visible = false
	hero._look.add_child(_crown)

## A prank. The same one again and again is only half as funny.
func did(what: String, p := Vector3.INF) -> void:
	if not hero.out or _t - float(_last.get(what, -99.0)) < 1.2: return
	var ago: float = _t - float(_last.get(what, -99.0))
	_last[what] = _t
	var first := not done.has(what)
	done[what] = done.get(what, 0) + 1
	_calm = 0.0
	score = minf(score + PRANKS[what][0] * (1.5 if first else (0.5 if ago < 12.0 else 1.0)), 100.0)
	if first:
		scene.sfx.play("sparkle", hero.global_position if p == Vector3.INF else p, -6.0, 1.0, 0.1)
		hero._tell("%s   %d / %d" % [Lang.t(PRANKS[what][1]), done.size(), PRANKS.size()], 2.6)
	_rank()

func _rank() -> void:
	var now := clampi(int(score / 20.0), 0, 5)
	if now > level:
		hero._tell(Lang.t(TITLES[now]) + "!", 3.0)
		scene.sfx.play("boing", hero.global_position, -4.0, 0.9 + now * 0.08, 0.1)
		if now >= 3: party(hero.global_position, 10.0 + now * 2.0)
		if now == 5: _fight = 11.0
		if now == 5: fights += 1
	level = now
	_crown.visible = level >= 4

# ---------------------------------------------------------------- what people do about it

func _crowd(at: Vector3, r: float) -> Array:
	return scene.people.list.filter(func(p): return p.node.visible and p.on_ground() and p.body == null and p != hero.ghost and not (p.duty and p.act != "") and absf(p.floor_y - at.y) < 3.0 and Vector2(p.pos.x - at.x, p.pos.z - at.z).length() < r)

## They stop for a moment: "wet" hops and shakes itself, "hop" leaps up with a laugh, "dance" dances.
func tease(p: People.Person, how: String, long: float) -> void:
	if p.joke <= 0.0: laughs += 1
	p.joke = long
	p.joke_kind = how
	p.joke_long = long

func party(at: Vector3, r: float) -> void:
	for p in _crowd(at, r): tease(p, "dance", randf_range(4.0, 7.0))

## Off the ground by this much; called by people.gd while it lasts.
func play(p: People.Person, dt: float) -> void:
	p.joke -= dt
	var t := p.joke_long - p.joke
	p.phase += dt * 6.0
	var to := hero.global_position - p.pos
	to.y = 0.0
	if to.length() > 0.4: p.dir = to.normalized()
	var up := 0.0
	match p.joke_kind:
		"hop":                   # one big start, then it holds its sides
			up = maxf(2.9 * t - 6.5 * t * t, 0.0)
			scene.people._show(p, 0.5 if up > 0.0 else 0.06, 0.9 if t < 0.5 else 0.26 + 0.05 * sin(t * 24.0))
		"wet":
			up = absf(sin(t * 8.0)) * 0.13 * clampf(1.6 - t, 0.0, 1.0)
			p.dir = p.dir.rotated(Vector3.UP, sin(t * 17.0) * 0.5 * clampf(1.8 - t, 0.0, 1.0))
			scene.people._show(p, 0.25, 0.42 + 0.30 * sin(t * 21.0))
		"dance":
			var beat := _t * 5.4 + p.speed * 2.0
			up = absf(sin(beat)) * 0.09
			p.dir = p.dir.rotated(Vector3.UP, sin(beat * 0.25) * 1.2)
			p.phase = beat
			scene.people._show(p, 0.55, 0.55 + 0.38 * sin(beat * 0.5 + p.speed * 4.0))
	p.node.position.y = p.floor_y + up

# ---------------------------------------------------------------- balloons

func throw_() -> void:
	if _load > 0.0: return
	_load = 0.38
	var from := hero.global_position + Vector3(0, 1.15, 0)
	var way := Vector3(0, 0, -1).rotated(Vector3.RIGHT, clampf(hero.pitch + 0.42, -0.5, 1.1)).rotated(Vector3.UP, hero.yaw)
	_launch(from + way * 0.5, way * 17.0 + hero.velocity * 0.6, true)
	hero._face = hero.yaw
	hero._throw = 0.35

func _launch(from: Vector3, v: Vector3, ours: bool) -> void:
	var b := Balloon.new()
	b.node = MeshInstance3D.new()
	b.node.mesh = MeshUtil.cached("water_balloon%d" % (randi() % 5), func(st: SurfaceTool):
		var c := Color.from_hsv(randf(), 0.75, 1.0)
		Beast.boulder(st, Transform3D(), Vector3(0.26, 0.32, 0.26), c, 2, 8)
		MeshUtil.add_box(st, Vector3(0, -0.17, 0), Vector3(0.07, 0.05, 0.07), c.darkened(0.2)))
	b.node.material_override = MeshUtil.material()
	b.p = from
	b.v = v
	b.ours = ours
	b.spin = Vector3(randf_range(-6, 6), randf_range(-3, 3), randf_range(-6, 6))
	add_child(b.node)
	b.node.global_position = from
	b.node.reset_physics_interpolation()
	_balls.append(b)
	scene.sfx.play("heavy_whoosh", from, -20.0, 2.2, 0.1)

func _fly(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	for i in range(_balls.size() - 1, -1, -1):
		var b := _balls[i]
		b.time += dt
		b.v.y -= 9.8 * dt
		b.v *= 1.0 - 0.12 * dt
		var q := PhysicsRayQueryParameters3D.create(b.p, b.p + b.v * dt)
		if b.ours: q.exclude = [hero.get_rid()] + ([hero.car.body.get_rid()] if hero.car else [])
		var h := space.intersect_ray(q)
		b.p += b.v * dt
		var who: People.Person
		for p in _crowd(b.p, 0.55):
			if b.p.y > p.floor_y - 0.1 and b.p.y < p.floor_y + 1.9: who = p
		if not b.ours and b.p.distance_to(hero.global_position + Vector3(0, 0.8, 0)) < 0.75:
			_burst(b, b.p, null, null)
		elif who or h: _burst(b, h.position if h else b.p, h.collider if h else null, who)
		elif b.time > 6.0 or b.p.y < -40.0: pass
		else:
			var wobble := 1.0 + 0.14 * sin(b.time * 22.0) * exp(-b.time * 1.5)      # full of water: it wobbles
			b.node.global_transform = Transform3D(Basis.from_euler(b.spin * b.time).scaled(Vector3(wobble, 2.0 - wobble, wobble)), b.p)
			continue
		b.node.queue_free()
		_balls.remove_at(i)

func _burst(b: Balloon, at: Vector3, on: Object, who: People.Person) -> void:
	scene.waters[0].splash(at, 0.42)
	scene.sfx.play("balloon_pop", at, -2.0, randf_range(0.9, 1.2), 0.04)
	scene.sfx.play("water_splash", at, -9.0, 1.7, 0.05)
	for p in _crowd(at, 1.7):
		if b.ours and not (p.joke > 0.0 and p.joke_kind == "wet"): wet += 1
		tease(p, "wet", randf_range(2.2, 3.2))
		who = p
	if not b.ours: return
	if who: did("balloon", at)
	var body := on as RigidBody3D
	if body and (body.has_meta("driven") or body.has_meta("kind")):
		did("taxi", at)
		scene.sfx.play("car_horn", at, -10.0, 1.2, 0.5)
	for foe in scene.war.threats:
		if foe is Beast and foe.middle().distance_to(at) < 16.0:
			foe.flinch(at, 0.3)
			did("monster", at)
	if scene.herd.near(at, 1.8):
		scene.herd.scare(at, 4.0)
		did("cow", at)
	scene.daily.scare(at, 5.0)

# ---------------------------------------------------------------- other nonsense

func cushion() -> void:
	if _t - float(_last.get("puff", -9.0)) < 1.0: return
	_last["puff"] = _t
	scene.sfx.play("raspberry", hero.global_position, 0.0, randf_range(0.85, 1.2), 0.1)
	scene.fx.puff(hero.global_position - Vector3(-sin(hero._face), -0.5, -cos(hero._face)) * Vector3(0.4, 1, 0.4), 0.3, 4, true)
	hero._dip = 0.22
	var n := 0
	for p in _crowd(hero.global_position, 6.0):
		tease(p, "hop", randf_range(1.8, 2.8))
		n += 1
	if n > 0: did("cushion")

func dance() -> void:
	dancing = 0.0 if dancing > 0.0 else 12.0

func honk() -> void:
	var n := 0
	for p in _crowd(hero.global_position, 8.0):
		if n < 6: tease(p, "hop", randf_range(1.4, 2.2))
		n += 1
	if n > 0: did("honk")

func _physics_process(dt: float) -> void:
	_t += dt
	_tick += 1
	_load -= dt
	_fly(dt)
	if not hero.out: return
	_calm += dt
	if _calm > 14.0 and score > 0.0:      # everybody forgets
		score = maxf(score - dt * 1.3, 0.0)
		if clampi(int(score / 20.0), 0, 5) < level: _rank()
	if dancing > 0.0:
		dancing -= dt
		if hero.stick.length() > 0.2 or hero.state != Hero.FEET: dancing = 0.0
		elif _tick % 45 == 0:
			var near := _crowd(hero.global_position, 9.0)
			for p in near:
				if p.joke <= 0.0 and randf() < 0.5: tease(p, "dance", randf_range(3.0, 6.0))
			if near.size() > 1: did("dance")
	if _fight > 0.0:             # they pay it back
		_fight -= dt
		if _tick % 14 == 0:
			var near := _crowd(hero.global_position, 16.0).filter(func(p): return p.pos.distance_to(hero.global_position) > 3.0)
			if not near.is_empty():
				var p: People.Person = near.pick_random()
				var from: Vector3 = p.pos + Vector3(0, p.floor_y + 1.8, 0)
				var to := hero.global_position + Vector3(randf_range(-0.8, 0.8), 0.9, randf_range(-0.8, 0.8)) - from
				var long := clampf(to.length() / 12.0, 0.4, 1.3)
				_launch(from, to / long + Vector3(0, 4.9 * long, 0), false)
				tease(p, "dance", 1.6)
		if _fight <= 0.0:
			score = 35.0
			_rank()
	if _tick % 6 == 0:
		if hero.on:
			_face.queue_redraw()
			_name.text = Lang.t(TITLES[level]) if score > 1.0 else ""
			_face.visible = score > 0.0
		_watch(dt * 6.0)

## Things it does without a key of their own.
func _watch(dt: float) -> void:
	var at := hero.global_position
	if hero.state == Hero.FEET and hero.velocity.length() > 5.0:
		for b in scene.daily._bird:
			if not b[3] and b[1].distance_squared_to(at) < 9.0:
				scene.daily.scare(at, 6.0)
				did("pigeons")
				break
	if hero.state != Hero.RIDE or hero.car == null or not is_instance_valid(hero.car.body): 
		_air = 0.0
		return
	var fast := hero.car.body.linear_velocity.length()
	if hero.car.kind == "flyer":
		if fast > 14.0 and at.y - City.height(at.x, at.z) < 6.0 and City.ground_kind(at) < 2 and maxf(absf(at.x), absf(at.z)) < City.EDGE: did("skim")
		return
	_air = _air + dt if hero.car.air > 0.0 and fast > 6.0 else 0.0
	if _air > 0.7: did("leap")
	if fast > 6.0 and City.ground_kind(at) == 2 and maxf(absf(at.x), absf(at.z)) < City.EDGE: did("lawn")
