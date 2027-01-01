class_name Titan
extends Brute
## Giants of every build (C11): they walk on two, four, six or eight legs like the Brute, and differ in what hangs from the hips.
## Each kind has its own file with its body, its trick, where it comes from and how it goes home again. This is what they share:
## a body whose parts hang from each other, arms, necks, breath, and the ways of coming and going.

signal landed

var arrives := "ground"          # "sea", "ground", "volcano", "hill", "parcel", "storm"
var leaves := "sea"              # "sea", "ground", "volcano", "hill", "balloons", "storm"
var came := ""                   # what the news says; %s is the place
var ask := Vector3.ZERO          # where the player wants it
var root := Node3D.new()         # the body, from the hips up
var chest: AnimatableBody3D
var head: Node3D
var arms: Array = []             # [shoulder (Node3D), upper arm, forearm, hand at rest, upper length, lower length, side, where the hand is]
var necks: Array = []            # [bits, head, foot of the neck, head at rest, phase, looks at]
var breath := ""                 # what comes out of its mouth: see Beam
var beam: Beam
var _blowing := 0.0
var _aim := Vector3.ZERO
var _met := false                # it has reached the place it was called to
var _sunk := 0.0
var _start := Vector3.ZERO
var _prop: Node3D                # the cloud, the parcel or the balloons
var _ends: Array = []            # tails: [bits, points, place, gap]

func _init() -> void:
	rears = 0.10
	swims = true
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(root)

# ---------------------------------------------------------------- how they are built

## A part that hangs from another.
func piece(under: Node3D, at_: Vector3, mesh: Mesh, boxes: Array, r: float) -> AnimatableBody3D:
	var b := part(mesh, boxes, r)
	b.reparent(under, false)
	b.position = at_
	return b

func pivot(under: Node3D, at_: Vector3) -> Node3D:
	var n := Node3D.new()
	under.add_child(n)
	n.position = at_
	return n

func mesh_of(what: String, made: Callable) -> ArrayMesh:
	return MeshUtil.cached("%s_%s" % [name_key, what], made)

func leg(thigh: Mesh, shin: Mesh) -> void:
	_legs.append([limb(thigh, self), limb(shin, self), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, -1.0])

func arm(under: Node3D, at_: Vector3, upper: Mesh, fore: Mesh, rest: Vector3, l1: float, l2: float) -> void:
	arms.append([pivot(under, at_), _solid(upper), _solid(fore), rest, l1, l2, signf(at_.x), Vector3.INF])

## An arm is as hard as the rest of it.
func _solid(m: Mesh) -> AnimatableBody3D:
	var q := m.get_aabb()
	return part(m, [[q.size * 0.7, q.get_center()]], minf(q.size.x, q.size.z) * 0.5)

func tail(under: Node3D, at_: Vector3, n: int, gap_: float, w0: float, w1: float, made: Callable) -> void:
	var bits := []
	var pts: Array[Vector3] = []
	for i in n:
		var w := lerpf(w0, w1, i / float(n - 1))
		bits.append(part(mesh_of("tail%d_%d" % [_ends.size(), i], func(st: SurfaceTool): made.call(st, i, w)), [[Vector3(w * 0.8, w * 0.75, gap_ * 1.05), Vector3.ZERO]], w * 0.5))
		pts.append(home)
	_ends.append([bits, pts, pivot(under, at_), gap_, w0 * 0.5, w1 * 0.5])

func portrait() -> void:
	for e in _ends:
		for i in e[1].size(): e[1][i] = Vector3(0, 0, 20.0 + 4.0 * i)
	super()

func middle() -> Vector3:
	return chest.global_position if chest and state not in [ASLEEP, WAKING] else home

func crown() -> Vector3:
	return (head.global_position if head else middle()) + Vector3(0, 8.0, 0)

func mouth() -> Vector3:
	return head.global_transform * Vector3(0, -1.0, -6.0)

# small things many of them wear

## A branch of coral with knobs at the ends.
static func coral(st: SurfaceTool, a: Vector3, d: Vector3, h: float, c: Color, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	d = d.normalized()
	var top := a + d * h
	loft(st, [[a - d, h * 0.13, h * 0.13, c], [a + d * h * 0.5, h * 0.09, h * 0.09, c], [top, h * 0.07, h * 0.07, c.lightened(0.15)]], 6)
	boulder(st, Transform3D(Basis(), top), Vector3.ONE * h * 0.24, c.lightened(0.35), seed, 6)
	for k in 5:
		var u := 0.25 + 0.14 * k
		var n := (d + Vector3(rng.randf_range(-1, 1), rng.randf_range(0.0, 0.8), rng.randf_range(-1, 1))).normalized()
		var p := a + d * h * u
		var q := p + n * h * (0.55 - 0.05 * k)
		loft(st, [[p, h * 0.075, h * 0.075, c], [q, h * 0.05, h * 0.05, c.lightened(0.12)]], 5)
		boulder(st, Transform3D(Basis(), q), Vector3.ONE * h * 0.17, c.lightened(0.35), seed + k, 5)

## An eye with a white, a coloured ring that shines and a pupil, looking along `d`.
static func eye(st: SurfaceTool, p: Vector3, d: Vector3, r: float, c: Color) -> void:
	d = d.normalized()
	var b := Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
	boulder(st, Transform3D(b, p), Vector3.ONE * r * 2.0, Color(0.96, 0.96, 0.92), 3, 10)
	for q in [[0.70, 1.25, c], [0.94, 0.72, Color(0.05, 0.05, 0.08)], [1.06, 0.26, Color(1, 1, 1)]]:
		var at_: Vector3 = p + d * r * q[0] + (b.x * 0.18 + b.y * 0.2) * r * (1.0 if q[1] < 0.3 else 0.0)
		loft(st, [[at_ - d * r * 0.2, r * q[1] * 0.5, r * q[1] * 0.5, q[2]], [at_ + d * r * 0.08, r * q[1] * 0.42, r * q[1] * 0.42, q[2]]], 10)

static func pine(st: SurfaceTool, p: Vector3, h: float, c: Color) -> void:
	loft(st, [[p - Vector3(0, 0.6, 0), h * 0.06, h * 0.06, Color(0.42, 0.29, 0.20)], [p + Vector3(0, h * 0.3, 0), h * 0.05, h * 0.05, Color(0.42, 0.29, 0.20)]], 5)
	for k in 3: spike(st, p + Vector3(0, h * (0.2 + 0.24 * k), 0), p + Vector3(0, h * (0.62 + 0.20 * k), 0), h * (0.56 - 0.13 * k), c.lightened(0.05 * k), 7)

# ---------------------------------------------------------------- how they move

func _pose(dt: float) -> void:
	_springs(dt)
	var x := _frame()
	root.global_transform = x
	var to := 0.0
	if _goal and state == HUNT:
		to = clampf(wrapf(atan2(-(_goal.pos.x - at.x), -(_goal.pos.z - at.z)) - yaw - slew, -PI, PI), -0.8, 0.8)
	_look = lerpf(_look, to + 0.12 * sin(age * 0.9), 1.0 - exp(-2.0 * dt))
	move(dt)
	_hold(dt)
	_crane(dt)
	for k in _ends.size():
		var e: Array = _ends[k]
		var swing := sin(age * 1.1 + k) * 0.24 + (_side * 0.8 * sin(clampf(_strike / 1.3, 0.0, 1.0) * TAU) if _strike >= 0.0 else 0.0)
		_drag(e[0], e[1], e[2].global_position, x.basis.z, swing, e[3], e[4], e[5], dt)
	_breathe(dt)

## What only this kind does with its body.
func move(_dt: float) -> void:
	pass

## How far through a stride: -1 the left foot is ahead, 1 the right one.
func gait() -> float:
	if _legs.size() < 2: return 0.0
	var f := _turned(Vector3.FORWARD)
	return clampf(((_legs[1][2] as Vector3) - _legs[0][2]).dot(f) / 10.0, -1.0, 1.0)

## Arms swing against the legs; for a blow one of them goes up and comes down.
func _hold(dt: float) -> void:
	for a: Array in arms:
		var s: Node3D = a[0]
		var base: Node3D = s.get_parent()
		var side: float = a[6]
		var far: float = a[4] + a[5]
		var rest: Vector3 = a[3]
		var goal := rest + Vector3(0, 0.5 * absf(gait()), gait() * side * far * 0.22)
		if state == DIZZY:
			goal = rest + Vector3(side * 2.0, far * 0.12 * sin(age * 5.0 + side), 0)
		elif state == RISING or state == LEAVING:
			goal = rest + Vector3(side * far * 0.3, far * (0.55 + 0.12 * sin(age * 7.0 + side)), -far * 0.2)
		elif _blowing > 0.0:
			goal = rest + Vector3(side * far * 0.25, far * 0.2, far * 0.15)
		var quick := 7.0
		if _strike >= 0.0 and side == -_side:
			var k := _strike / 1.2
			var up := s.position + Vector3(side * far * 0.25, far * 0.75, -far * 0.25)
			var down := s.position + Vector3(-side * far * 0.15, -far * 0.25, -far * 0.9)
			goal = goal.lerp(up, smoothstep(0.0, 0.32, k)).lerp(down, smoothstep(0.38, 0.55, k)).lerp(goal, smoothstep(0.72, 1.0, k))
			quick = 22.0
		if a[7] == Vector3.INF: a[7] = goal
		a[7] = (a[7] as Vector3).lerp(goal, 1.0 - exp(-quick * dt))
		var h := s.global_position
		var f: Vector3 = base.global_transform * (a[7] as Vector3)
		if f.distance_to(h) > far - 0.3: f = h + (f - h).normalized() * (far - 0.3)
		var front := -base.global_basis.z.normalized()
		var n := knee(h, f, a[4], a[5], (base.global_basis * Vector3(side * 0.8, -0.3, 0.9)).normalized())
		a[1].global_transform = along(h, n, front)
		a[2].global_transform = along(n, f, front)

## A neck of `n` bits from `foot` (on the body) to a head that rests at `rest`.
func neck(n: int, foot: Vector3, rest: Vector3, bit: Callable, skull: AnimatableBody3D) -> void:
	var bits := []
	for i in n:
		bits.append(limb(mesh_of("neck%d" % i, func(st: SurfaceTool): bit.call(st, i)), root))
	necks.append([bits, skull, foot, rest, necks.size() * 2.1, Vector3.ZERO, rest])

func _crane(dt: float) -> void:
	for q: Array in necks:
		var t: float = age * 1.3 + q[4]
		var long: float = (q[3] as Vector3).distance_to(q[2])
		var goal: Vector3 = q[3] + Vector3(sin(t) * 1.6 + _look * long * 0.5, sin(t * 1.4) * 1.1, cos(t * 0.8) * 1.0)
		if state == DIZZY: goal = q[3] + Vector3(sin(age * 3.0 + q[4]) * 3.5, -long * 0.35, cos(age * 3.0 + q[4]) * 3.0)
		if _strike >= 0.0 and signf(q[3].x + 0.01) == -_side or _strike >= 0.0 and absf(q[3].x) < 1.0:
			goal += Vector3(0, long * 0.15, long * 0.3) * smoothstep(0.0, 0.4, _strike) + Vector3(0, -long * 0.4, -long * 0.9) * (smoothstep(0.42, 0.62, _strike) - smoothstep(0.9, 1.4, _strike))
		q[6] = (q[6] as Vector3).lerp(goal, 1.0 - exp(-5.0 * dt))
		var a: Vector3 = q[2]
		var d: Vector3 = q[6]
		var look := Basis(Vector3.UP, clampf(-_look * 0.6, -0.7, 0.7)) * Basis(Vector3.RIGHT, 0.1 * sin(t * 1.7) + 0.15)
		q[1].transform = Transform3D(look, d)
		var b := a + Vector3(0, long * 0.55, long * 0.12)
		var c := d + look * Vector3(0, 0, long * 0.42)
		var bits: Array = q[0]
		for i in bits.size():
			var u := (i + 0.5) / bits.size()
			var p := a.bezier_interpolate(b, c, d, u)
			var v := a.bezier_derivative(b, c, d, u)
			bits[i].transform = Transform3D(Basis.looking_at(v, Vector3.UP if absf(v.normalized().y) < 0.97 else Vector3.BACK), p)

# ---------------------------------------------------------------- breath

func special(to: Vector3) -> void:
	if breath == "":
		_vomit(to)
		return
	var b := _goal if _goal else null
	_aim = b.pos + Vector3(0, b.size().y * 0.55, 0) if b and City.gap(b, at) < 110.0 else Vector3(to.x, City.height(to.x, to.z) + 2.0, to.z)
	scene.buildings.prepare(_aim, 6.0)
	_blowing = 3.4
	roar(1.15)

func busy() -> bool:
	return _blowing > 0.0

func _breathe(dt: float) -> void:
	if _blowing <= 0.0:
		return
	_blowing -= dt
	if state != HUNT: _blowing = 0.0
	if _blowing > 2.6: return        # it takes a deep breath
	if beam == null:
		beam = Beam.new()
		beam.scene = scene
		beam.kind = breath
		beam.own = bodies
		add_child(beam)
	if _blowing <= 0.0:
		beam.stop()
		return
	var side := (_aim - middle()).cross(Vector3.UP).normalized()
	beam.blow(mouth(), _aim + side * (sin(_blowing * 2.4) * 11.0) + Vector3(0, sin(_blowing * 1.7) * 5.0, 0), dt)

# ---------------------------------------------------------------- where they go

func _next_goal() -> City.Building:
	if not _met and ask != Vector3.ZERO:
		if Vector2(at.x - ask.x, at.z - ask.z).length() < 60.0: _met = true
		else:                    # first to where it was called, whatever stands nearest the way
			var d := (ask - at).normalized()
			return prey(at + d * 70.0, d, 75.0, _tried) if City.buildings_near(at + d * 45.0, 40.0).size() > 0 else prey(ask, Vector3.ZERO, 120.0, _tried)
	return prey(at, _fwd(), 230.0, _tried)

## Across the fields it hurries: nobody wants to wait for it.
func hurry(away: float) -> float:
	return 1.0 + 1.1 * smoothstep(40.0, 110.0, away)

# ---------------------------------------------------------------- how they come

func live(dt: float) -> void:
	if state == WAKING and arrives != "ground":
		visible = false
		if age <= dt * 1.5: _herald()
		if age > (5.5 if arrives == "volcano" else 2.5): _start_rising()
		_fly_balls(dt)
		return
	super(dt)

## Where it starts from. Called before it wakes.
func place(p: Vector3) -> void:
	ask = p
	match arrives:
		"sea": home = Titan.offshore(p, 70.0)
		"hill": home = Titan.outskirts(p)
		"volcano": home = Volcano.TOP
		"ground": home = Vector3(p.x, City.height(p.x, p.z) + Depths.SLEEP, p.z)
		_:
			var q := City.crossing_at(p) if maxf(absf(p.x), absf(p.z)) < City.EDGE + 30.0 else p
			home = Vector3(q.x, City.height(q.x, q.z), q.z)
	_start = home

func _herald() -> void:
	match arrives:
		"volcano": scene.volcano.erupt(ask, 16.0)
		"storm":
			_prop = limb(Cloud.mesh(), self)
			_prop.global_position = home + Vector3(0, 130, 0)
			_prop.scale = Vector3.ONE * 0.05

## The nearest open water to `p`, `deep` metres out.
static func offshore(p: Vector3, deep: float) -> Vector3:
	var best := Vector3(p.x, City.SEA_Y, p.z)
	var near_ := INF
	for i in 48:
		var d := Vector3(cos(i * TAU / 48.0), 0, sin(i * TAU / 48.0))
		var s := 20.0
		while s < minf(near_, 1500.0) and Land.shore(p.x + d.x * s, p.z + d.z * s) < deep: s += 12.0
		if s < near_ and not Park.near(p + d * s, 130.0) and not Park.near(p + d * (s - 90.0), 90.0):
			near_ = s
			best = p + d * s
	return Vector3(best.x, City.SEA_Y, best.z)

## Open country just outside the town.
static func outskirts(p: Vector3) -> Vector3:
	var best := Vector3(City.EDGE + 60.0, 0, 0)
	var near_ := INF
	for i in 72:
		for s: float in [55.0, 80.0, 110.0]:
			var a := i * TAU / 72.0
			var d := Vector3(cos(a), 0, sin(a))
			var q := d / maxf(absf(d.x), absf(d.z)) * (City.EDGE + s)
			if q.distance_to(p) > near_ or Land.shore(q.x, q.z) > -35.0 or City.height(q.x, q.z) < -0.2: continue
			if not City.buildings_near(q, 18.0).is_empty() or Railway.blocked(q.x, q.z, 16.0) or Land.airport(q.x, q.z) < 20.0: continue
			near_ = q.distance_to(p)
			best = q
	return Vector3(best.x, City.height(best.x, best.z), best.z)

func _start_rising() -> void:
	if arrives == "ground":
		super()
		for e in _ends:
			for i in e[1].size(): e[1][i] = home + Vector3(0, -5.0 * i, 0)
		return
	state = RISING
	age = 0.0
	visible = true
	at = Vector3(home.x, 0, home.z)
	_from = home
	var to := ask - at
	if arrives in ["storm", "parcel"]:
		var first := prey(at, Vector3.ZERO, 150.0)
		to = first.pos - at if first else -at
	to.y = 0.0
	if to.length() > 1.0: yaw = atan2(-to.x, -to.z)
	match arrives:
		"volcano":               # it lands on a crossing, where there is room
			_to = City.crossing_at(ask) if maxf(absf(ask.x), absf(ask.z)) < City.EDGE + 30.0 else ask
			_to.y = City.height(_to.x, _to.z)
			to = _to - at
			yaw = atan2(-to.x, -to.z)
		"parcel": _wrap()
	for e in _ends:
		for i in e[1].size(): e[1][i] = at + _turned(Vector3(0, -30, 5.0 * i))

func _rise(dt: float) -> void:
	match arrives:
		"ground": super(dt)
		"sea": _wade(dt)
		"hill": _stand_up(dt)
		"volcano": _hurled(dt)
		"parcel": _unpack(dt)
		"storm": _float_down(dt)

func _arrived(loud := true) -> void:
	state = HUNT
	age = 0.0
	_sag = 0.0
	_again = 0
	for l in _legs:
		l[2].y = ground(l[2].x, l[2].z)
		l[5] = -1.0
	scene.people.flee(at, 130.0)
	scene.response.trouble(at, 10.0, 8.0)
	if loud:
		_voice = -9.0
		roar()
	landed.emit()

func _tell(p: Vector3) -> void:
	scene.response.say(Lang.f(came, [Lang.place(p)]), "beast", 1.0)

## Legs that stand under the body wherever it is; `hang` metres short of the ground, kicking by `kick`.
func _under(hang: float, kick := 0.0) -> void:
	var x := _frame()
	for i in _legs.size():
		var f: Vector3 = at + _turned(feet[i])
		f.y = ground(f.x, f.z) - hang if kick == 0.0 else (x * (feet[i] + Vector3(0, -hip + kick + kick * 0.7 * sin(age * 7.0 + i * PI * 0.5), 0))).y
		if kick != 0.0:
			var g: Vector3 = x * (feet[i] + Vector3(0, -hip + kick, 0))
			f.x = g.x
			f.z = g.z
		_legs[i][2] = f
		_draw_leg(i, x)

## Out of the sea: first the top of its head, then all of it, and the water runs off.
func _wade(dt: float) -> void:
	var u := clampf(age / 5.5, 0.0, 1.0)
	_sunk = (hip * 2.7) * (1.0 - smoothstep(0.0, 1.0, u))
	if age - dt <= 0.0: _tell(Titan.offshore(ask, -20.0))
	at += _fwd() * pace * 0.7 * dt
	_y = ground(at.x, at.z) + hip - _sunk
	_tilt = Vector2(0.05 * sin(age * 1.6), 0.04 * sin(age * 2.3))
	if Engine.get_physics_frames() % 7 == 0:
		var a := randf() * TAU
		scene._sea_splash(Vector3(at.x + cos(a) * hip * 0.5, City.SEA_Y, at.z + sin(a) * hip * 0.5), 2.6)
	if int(age) != int(age - dt): scene.add_trauma(0.12 * near())
	_pose(dt)
	_under(_sunk)
	if u >= 1.0: _arrived()

## A hill gets to its feet.
func _stand_up(dt: float) -> void:
	var u := clampf(age / 7.0, 0.0, 1.0)
	if age - dt <= 0.0: _tell(at)
	_sunk = hip * 1.25 * (1.0 - smoothstep(0.0, 1.0, u))
	_y = ground(at.x, at.z) + hip - _sunk
	_tilt = Vector2(-0.5 * (1.0 - smoothstep(0.2, 0.95, u)), 0.05 * sin(age * 3.0) * (1.0 - u))
	scene.add_trauma(dt * 0.5 * near())
	if Engine.get_physics_frames() % 6 == 0:
		var a := randf() * TAU
		scene.fx.puff(Vector3(at.x + cos(a) * 14.0, City.height(at.x, at.z) + 1.0, at.z + sin(a) * 14.0), 2.6, 9)
		scene.sfx.play("debris_fall", at, 0.0, 0.6, 0.5)
	_pose(dt)
	_under(_sunk)
	if u >= 1.0: _arrived()

## Shot out of the crater, across half the island.
func _hurled(dt: float) -> void:
	const AIR := 6.5
	var k := clampf(age / AIR, 0.0, 1.0)
	if age - dt <= 0.0:
		_tell(_to)
		scene.sfx.play("explosion", home, 6.0, 0.5, 0.1)
		scene.buildings.prepare(_to, 8.0)
	var p := _from.lerp(_to + Vector3(0, hip, 0), k)
	at = Vector3(p.x, 0, p.z)
	_y = p.y + 4.0 * k * (1.0 - k) * 230.0
	_tilt = Vector2(lerpf(0.9, -0.25, k), 0.15 * sin(age * 3.0))
	_gape = 0.9
	if Engine.get_physics_frames() % 3 == 0:
		scene.fx.puff(Vector3(at.x, _y, at.z), 4.0, 5, true)
	_pose(dt)
	_under(0.0, 3.0)
	if k >= 1.0:
		_crash_down(6.0)
		_arrived()

func _crash_down(r: float) -> void:
	scene.terrain.carve(at + Vector3(0, 1.0, 0), r, true)
	scene.blast_fx.ground_blast(at, r + 2.0)
	scene.blast_fx.rubble(at, r, City.ground_kind, func(_p): return true)
	scene.trample(at, r + 5.0)
	scene.sfx.play("explosion", at, 6.0, 0.6, 0.05)
	scene.add_trauma(0.8 * near())

## Down from the cloud, which stays above it.
func _float_down(dt: float) -> void:
	var u := clampf(age / 5.0, 0.0, 1.0)
	if age - dt <= 0.0: _tell(at)
	_y = lerpf(118.0, ground(at.x, at.z) + hip, pow(smoothstep(0.0, 1.0, u), 1.4))
	_tilt = Vector2(0.2 * sin(age * 2.0), 0.15 * sin(age * 1.5)) * (1.0 - u)
	_pose(dt)
	_under(0.0, 4.0 * (1.0 - u) + 0.01)
	if u >= 1.0:
		scene.trample(at, 9.0)
		_arrived()

## The cloud grows, follows and flickers.
func _process(dt: float) -> void:
	if _prop == null or arrives != "storm" or state in [ASLEEP, GONE]: return
	var big := 1.0 if state != LEAVING else clampf(1.0 - (age - 6.5) / 2.5, 0.02, 1.0)
	_prop.scale = _prop.scale.lerp(Vector3.ONE * big, 1.0 - exp(-1.6 * dt))
	var over := Vector3(at.x, 96.0 + 2.0 * sin(scene.t * 0.7), at.z) if state != WAKING else home + Vector3(0, 110, 0)
	_prop.global_position = _prop.global_position.lerp(over, 1.0 - exp(-1.2 * dt))

func _wrap() -> void: pass
func _unpack(_dt: float) -> void: pass

# ---------------------------------------------------------------- how they go

const HOME := {
	"volcano": "The beast has had enough: it leaps from %s back into its warm volcano",
	"hill": "The beast is tired: it lies down at %s and is a hill again",
	"storm": "The beast has had enough: its cloud picks it up at %s and drifts away",
	"balloons": "The spring has run down at %s: balloons carry the big toy back to the toy shop"}

func _leave() -> void:
	if _blowing > 0.0 and beam: beam.stop()
	_blowing = 0.0
	if leaves == "ground":
		way = "dig"
		super()
		return
	stars(Vector3.INF)
	state = LEAVING
	age = 0.0
	_done = 0
	_from = Vector3(at.x, _y, at.z)
	roar(1.3)
	match leaves:
		"sea": _to = Titan.offshore(at, 80.0) + Vector3(0, -3.0, 0)
		"volcano": _to = Volcano.TOP
		"balloons": _tie_on()
	way = leaves
	scene.response.say(Lang.f(HOME.get(leaves, "The beast has had enough: it leaps over the roofs of %s into the sea"), [Lang.place(at)]), "", 0.0)

func _make_off(dt: float) -> void:
	match leaves:
		"sea": _leap(dt)
		"ground": _dig_in(dt)
		"volcano": _jump_home(dt)
		"hill": _lie_down(dt)
		_: _lifted(dt)

func _jump_home(dt: float) -> void:
	const CROUCH := 0.9
	const AIR := 7.0
	var out := _to - _from
	yaw = rotate_toward(yaw, atan2(-out.x, -out.z), dt * 2.6)
	var t := age - CROUCH
	if t < 0.0:
		_y = _from.y - 4.0 * sin(clampf(age / CROUCH, 0.0, 1.0) * PI * 0.5)
	else:
		if _done == 0:
			_done = 1
			scene.trample(at, 9.0)
			scene.add_trauma(0.6 * near())
			scene.sfx.play("explosion", at, 2.0, 0.6, 0.1)
			for i in 8: scene.fx.puff(at + Vector3(cos(i * 0.8) * 9.0, 1.0, sin(i * 0.8) * 9.0), 2.6, 10, true)
		var k := minf(t / AIR, 1.0)
		var p := _from.lerp(_to, k)
		at = Vector3(p.x, 0, p.z)
		_y = p.y + 4.0 * k * (1.0 - k) * 230.0
		_tilt = Vector2(lerpf(0.7, -1.0, k), 0.0)
		if k < 0.12: _barge(Vector3(at.x, _y, at.z), dt)
		if k >= 1.0:
			scene.volcano.gulp()
			gone()
			return
	_pose(dt)
	if t < 0.0:
		var x := _frame()
		for i in _legs.size(): _draw_leg(i, x)
	else: _under(0.0, 3.5)

func _lie_down(dt: float) -> void:
	var u := clampf(age / 7.0, 0.0, 1.0)
	_sunk = (hip + 26.0) * smoothstep(0.1, 1.0, u)
	_y = _from.y - _sunk
	_tilt = _tilt.lerp(Vector2(-0.45, 0.04 * sin(age * 2.0)), 1.0 - exp(-1.5 * dt))
	if Engine.get_physics_frames() % 6 == 0:
		var a := randf() * TAU
		scene.fx.puff(Vector3(at.x + cos(a) * 11.0, ground(at.x, at.z) + 1.0, at.z + sin(a) * 11.0), 2.2, 8)
	_pose(dt)
	_under(_sunk)
	if u >= 1.0:
		_bloom()
		gone()

func _bloom() -> void: pass

## Up and away, under a cloud or a bunch of balloons.
func _lifted(dt: float) -> void:
	var s := maxf(age - 1.5, 0.0)
	_y = _from.y + 2.2 * s * s
	at += Vector3(0.6, 0, -0.8) * s * 1.2 * dt
	_tilt = _tilt.lerp(Vector2(0.12 * sin(age * 1.7), 0.12 * sin(age * 1.3)), 1.0 - exp(-2.0 * dt))
	_pose(dt)
	_under(0.0, minf(s * 2.0, 4.0) + 0.01)
	if _y > 210.0 or leaves == "storm" and _y > 92.0: gone()

func _tie_on() -> void: pass

func gone() -> void:
	if beam: beam.stop()
	super()
