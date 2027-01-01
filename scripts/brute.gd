class_name Brute
extends Beast
## Four legs, a back full of stone spires, a tail like a wrecking ball. It walks up to the tallest thing it can see and tears it
## down, treads on cars, and spits burning rock when it is angry. The feet stand still on the ground while they carry it: every
## step is worked out, not played back.

const HIP := 14.5                # height of the hips when it stands
const BONE := [9.4, 9.6]         # thigh, shin
const HIPS := [Vector3(-5.6, 0, -8.6), Vector3(5.6, 0, -8.6), Vector3(-5.2, -0.6, 9.4), Vector3(5.2, -0.6, 9.4)]
const FEET := [Vector3(-7.6, 0, -10.0), Vector3(7.6, 0, -10.0), Vector3(-7.0, 0, 9.0), Vector3(7.0, 0, 9.0)]
const STEP := 0.62               # seconds a foot is in the air
const PACE := 6.5                # metres a second
const TAIL := 7
const RISE := 6.5                # seconds from its cave to the street

# what other walkers have different (titan.gd)
var hip := HIP
var bone := BONE
var hips := HIPS
var feet := FEET
var step := STEP
var pace := PACE
var lift := 4.2                  # how high a foot is raised
var slack := 4.2                 # how far a foot may be left behind
var reach := 15.0                # from here it can hit a wall
var nimble := 0.42               # radians a second
var tread := 4.6
var rears := 0.34                # how far it rears up for a blow
var waddle := 0.035
var slew := 0.0                  # a crab does not go the way it looks
var swims := false
var loose := false               # not on its feet just now, though it is at large

var at := Vector3.ZERO           # on the ground, between the feet
var yaw := 0.0
var speed := 0.0
var _y := 0.0                    # height of the hips
var _tilt := Vector2.ZERO        # pitch, roll
var _spine: Array[AnimatableBody3D] = []
var _head: AnimatableBody3D
var _jaw: MeshInstance3D
var _tail: Array[AnimatableBody3D] = []
var _tail_at: Array[Vector3] = []
var _legs: Array = []            # [thigh, shin, foot at, from, to, time in the air or -1]
var _goal: City.Building
var _strike := -1.0              # seconds into a blow
var _side := 1.0
var _again := 0
var _spit := 9.0                 # until it spits next
var _gape := 0.0                 # how far the mouth is open
var _smashed := 0.0
var _scared := 0.0
var _look := 0.0
var _shake := Vector3.ZERO
var _lamp: OmniLight3D
var _balls: Array = []           # burning rocks in the air: [node, velocity]
var _spikes: Array[MeshInstance3D] = []
var way := ""                    # how it leaves: "dig" or "leap"
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _done := 0
var _tried := []                 # houses that would not fall

func _init() -> void:
	name_key = "Lava-back titan"

func build() -> void:
	var c := skin
	var g := glow
	var k := "brute%s_" % skin.to_html()
	for i in 3:                  # chest, belly, hips
		var size: Vector3 = [Vector3(13.0, 11.5, 11.0), Vector3(11.5, 9.8, 9.5), Vector3(12.0, 10.0, 10.0)][i]
		var b := part(MeshUtil.cached(k + "spine%d" % i, func(st: SurfaceTool):
			boulder(st, Transform3D(), size * 0.93, g, 5 + i, 8)                     # the fire inside shows between the plates
			var rng := RandomNumberGenerator.new()
			rng.seed = 40 + i
			for a in 7:          # plates round the body
				for z: float in [-0.27, 0.25]:
					var w := a / 7.0 * TAU + z
					var n := Vector3(sin(w), cos(w), 0)
					var p := Vector3(n.x * size.x * 0.37, n.y * size.y * 0.37, z * size.z)
					var x := Transform3D(Basis(Vector3.BACK, -w), p)
					boulder(st, x, Vector3(size.x * 0.40, size.y * 0.32, size.z * 0.50), c if n.y > -0.5 else c.lightened(0.10), 60 + a * 3 + i * 31 + int(z * 9), 6)), [[size * 0.86, Vector3.ZERO]], 6.0)
		_spine.append(b)
		for j in 5:              # the spires on its back
			var s := limb(MeshUtil.cached(k + "spire%d_%d" % [i, j], func(st: SurfaceTool):
				var h: float = [9.5, 7.0, 6.0, 5.0, 4.0][j] * [1.0, 1.1, 0.85][i]
				spike(st, Vector3(0, -1.5, 0), Vector3(0.4, h, 1.6), h * 0.42, c.lightened(0.08))
				spike(st, Vector3(0.6, -1.0, -0.9), Vector3(1.6, h * 0.55, 0.2), h * 0.26, c.lightened(0.16))
				spike(st, Vector3(-0.2, -1.4, 0.3), Vector3(-0.4, h * 0.62, 1.7), h * 0.30, g)), b)
			s.position = [Vector3(0, 4.6, -2.4), Vector3(0.6, 4.4, 2.6), Vector3(-3.0, 3.7, 0.4), Vector3(3.2, 3.6, 0.0), Vector3(-0.4, 4.4, 5.0)][j] * Vector3(1, size.y / 10.5, size.z / 10.5)
			s.rotation = Vector3(0.12, j * 1.3, -s.position.x * 0.12)
			_spikes.append(s)
	_head = part(MeshUtil.cached(k + "head", func(st: SurfaceTool):
		boulder(st, Transform3D(Basis(), Vector3(0, 0.4, 3.2)), Vector3(6.6, 6.0, 6.0), c, 91)               # neck
		boulder(st, Transform3D(Basis(), Vector3(0, 1.0, -1.6)), Vector3(7.0, 4.6, 7.4), c.lightened(0.04), 92)
		boulder(st, Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 0.5, -5.6)), Vector3(4.9, 3.1, 5.2), c.lightened(0.10), 93)
		MeshUtil.add_box(st, Vector3(0, -0.7, -3.6), Vector3(3.6, 0.7, 6.6), g)
		for s: float in [-1.0, 1.0]:
			spike(st, Vector3(s * 2.3, 2.4, -0.4), Vector3(s * 5.6, 5.4, -4.6), 1.9, Color(0.78, 0.74, 0.66))    # horns
			spike(st, Vector3(s * 2.9, 1.0, 0.8), Vector3(s * 6.2, 1.8, 1.6), 1.6, c.lightened(0.14))
			MeshUtil.add_box(st, Vector3(s * 2.75, 1.7, -3.5), Vector3(0.9, 0.55, 1.2), g, Basis(Vector3.BACK, s * -0.4))      # eyes
			MeshUtil.add_box(st, Vector3(s * 2.8, 2.3, -3.4), Vector3(1.5, 0.6, 2.0), c.darkened(0.2), Basis(Vector3.BACK, s * -0.35))
			for z in 4:
				spike(st, Vector3(s * 1.75, -0.7, -3.4 - z * 1.25), Vector3(s * 1.8, -2.3 + z * 0.12, -3.5 - z * 1.25), 0.7, Color(0.88, 0.85, 0.76), 4)
		spike(st, Vector3(0, 1.6, -7.0), Vector3(0, 4.0, -8.6), 1.5, Color(0.78, 0.74, 0.66))), [[Vector3(6.0, 5.0, 12.0), Vector3(0, 0.5, -1.6)]], 4.5)
	_jaw = limb(MeshUtil.cached(k + "jaw", func(st: SurfaceTool):
		boulder(st, Transform3D(Basis(), Vector3(0, -0.6, -3.2)), Vector3(4.9, 1.9, 7.6), c.lightened(0.06), 95)
		MeshUtil.add_box(st, Vector3(0, 0.25, -3.0), Vector3(2.9, 0.5, 5.6), g)
		for s: float in [-1.0, 1.0]:
			for z in 4:
				spike(st, Vector3(s * 1.6, 0.0, -2.0 - z * 1.3), Vector3(s * 1.65, 1.5, -2.1 - z * 1.3), 0.6, Color(0.88, 0.85, 0.76), 4)), _head)
	_jaw.position = Vector3(0, -1.5, -0.6)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(g.r, g.g, g.b)
	_lamp.omni_range = 26.0
	_lamp.light_energy = 0.0
	_lamp.position = Vector3(0, -1.5, -7)
	_head.add_child(_lamp)
	for i in TAIL:
		var w := lerpf(7.6, 2.8, i / float(TAIL - 1))
		_tail.append(part(MeshUtil.cached(k + "tail%d" % i, func(st: SurfaceTool):
			boulder(st, Transform3D(), Vector3(w * 0.80, w * 0.72, 5.2), g, 120 + i, 6)
			boulder(st, Transform3D(Basis(), Vector3(0, 0, 0.3)), Vector3(w, w * 0.92, 4.2), c.lightened(0.02 * i), 130 + i, 7)
			spike(st, Vector3(0, w * 0.35, 0), Vector3(0, w * 0.35 + w * 0.55, 1.8), w * 0.36, c.lightened(0.14))
			if i == TAIL - 1:    # the club at the end
				boulder(st, Transform3D(Basis(), Vector3(0, 0, 3.4)), Vector3(6.6, 5.6, 6.0), c.lightened(0.05), 151)
				for a in 7:
					var n := Vector3(cos(a * TAU / 7.0), sin(a * TAU / 7.0), 0.15)
					spike(st, Vector3(0, 0, 3.6) + n * 2.2, Vector3(0, 0, 3.8) + n * 5.0, 1.7, Color(0.78, 0.74, 0.66))), [[Vector3(w * 0.8, w * 0.75, 4.8), Vector3.ZERO]], w * 0.5))
		_tail_at.append(Vector3.ZERO)
	for i in 4:
		var thick := 1.12 if i < 2 else 1.0
		var thigh := limb(MeshUtil.cached(k + "thigh%d" % (i / 2), func(st: SurfaceTool):
			boulder(st, Transform3D(Basis(), Vector3(0, -3.9, 0)), Vector3(5.6, 11.6, 6.2) * Vector3(thick, 1, thick), c.lightened(0.05), 170 + i, 7)
			boulder(st, Transform3D(Basis(), Vector3(0, -BONE[0], 0)), Vector3(4.6, 3.8, 4.6), g, 175, 6)), self)
		var shin := limb(MeshUtil.cached(k + "shin%d" % (i / 2), func(st: SurfaceTool):
			boulder(st, Transform3D(Basis(), Vector3(0, -4.3, 0)), Vector3(4.6, 9.8, 4.8) * Vector3(thick, 1, thick), c, 180 + i, 7)
			spike(st, Vector3(0, -0.4, 1.2), Vector3(0, 1.6, 4.8), 2.2, c.lightened(0.14))
			boulder(st, Transform3D(Basis(), Vector3(0, -8.6, -0.6)), Vector3(6.2, 3.0, 7.0) * thick, c.lightened(0.07), 190 + i, 7)
			for a: float in [-0.5, 0.0, 0.5]:
				spike(st, Vector3(sin(a) * 2.6, -8.9, -cos(a) * 2.9), Vector3(sin(a) * 5.2, -9.7, -cos(a) * 5.8), 1.5, Color(0.78, 0.74, 0.66))), self)
		_legs.append([thigh, shin, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, -1.0])

## Stands still for its picture in the menu. No town is needed.
func portrait() -> void:
	at = Vector3.ZERO
	_y = hip
	loose = true
	for p in [_tail_at]:
		for i in p.size(): p[i] = Vector3(0, 0, 20.0 + 4.0 * i)
	for i in 40:
		age += 0.05
		_pose(0.1)
	for i in _legs.size():
		_legs[i][2] = _turned(feet[i])
		_draw_leg(i, _frame())

func middle() -> Vector3:
	return _spine[0].global_position if not _spine.is_empty() else home

func _fwd() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

func _turned(v: Vector3) -> Vector3:
	return v.rotated(Vector3.UP, yaw + slew)

# ---------------------------------------------------------------- life

func live(dt: float) -> void:
	match state:
		WAKING:
			visible = false
			scene.add_trauma(dt * 0.9 * near())
			if int(age * 6.0) != int((age - dt) * 6.0):
				var a := randf() * TAU
				scene.fx.puff(Vector3(home.x + cos(a) * 12.0, City.height(home.x, home.z) + 0.5, home.z + sin(a) * 12.0), 1.6, 8)
			if age > 4.0:
				_start_rising()
		RISING: _rise(dt)
		HUNT: _hunt(dt)
		DIZZY: _sit(dt)
		LEAVING: _make_off(dt)
	_fly_balls(dt)

func _start_rising() -> void:
	state = RISING
	age = 0.0
	visible = true
	at = Vector3(home.x, 0, home.z)
	var first := prey(at, Vector3.ZERO, 150.0)
	var to := (first.pos - at) if first else -at
	yaw = atan2(-to.x, -to.z)
	for i in _tail_at.size():
		_tail_at[i] = home + Vector3(0, -6.0 * i, 0)
	scene.sfx.play("collapse_rumble", at, 6.0, 0.6, 0.2)

## Up the shaft with its claws in the walls, over the edge, and there it stands.
func _rise(dt: float) -> void:
	var top := City.height(home.x, home.z)
	var u := clampf(age / RISE, 0.0, 1.0)
	var up := smoothstep(0.0, 0.72, u)
	var out := smoothstep(0.55, 1.0, u)
	at = Vector3(home.x, 0, home.z) + _fwd() * 27.0 * out
	_y = lerpf(home.y, top + hip + 5.0 * sin(out * PI), up)
	_tilt = Vector2(lerpf(1.25, 0.0, smoothstep(0.55, 0.95, u)), sin(age * 5.0) * 0.08 * (1.0 - out))
	_gape = 0.5 + 0.5 * sin(age * 2.0)
	var k := int(up * 6.0)
	if k != int(smoothstep(0.0, 0.72, clampf((age - dt) / RISE, 0.0, 1.0)) * 6.0) and k < 6:
		scene.terrain.carve(Vector3(home.x, lerpf(home.y, top, k / 6.0) + 3.0, home.z), 10.0, true)
		scene.add_trauma(0.25 * near())
	if u > 0.5 and _again == 0:   # the street bursts open
		_again = 1
		scene.terrain.slump(Vector3(home.x, top - 14.0, home.z), 11.0)
		scene.blast_fx.ground_blast(Vector3(home.x, top, home.z), 11.0)
		scene.blast_fx.rubble(Vector3(home.x, top, home.z), 11.0, City.ground_kind, func(_p): return true)
		scene.sfx.play("explosion", at, 6.0, 0.6, 0.05)
		scene.response.trouble(Vector3(home.x, 0, home.z), 16.0, 12.0)
		scene.response.say(Lang.f("A giant beast has come out of the ground at %s!", [Lang.place(home)]), "beast", 1.0)
		scene.people.flee(at, 130.0)
		roar()
	_pose(dt)
	var x := _frame()
	for i in _legs.size():
		var l: Array = _legs[i]
		var reach: Vector3 = feet[i] + Vector3(0, -hip + 3.0 + 3.5 * sin(age * 6.0 + i * PI * 0.5), 0)
		l[2] = x * reach
		if out > 0.6:            # the feet find the street
			var f: Vector3 = at + _turned(feet[i])
			l[2] = (l[2] as Vector3).lerp(Vector3(f.x, ground(f.x, f.z), f.z), smoothstep(0.6, 1.0, out))
		_draw_leg(i, x)
	if u >= 1.0:
		state = HUNT
		age = 0.0
		_again = 0
		for l in _legs:
			l[5] = -1.0
		scene.add_trauma(0.8 * near())

func _hunt(dt: float) -> void:
	_spit -= dt * (1.0 + 1.5 * (1.0 - health / most))
	_scared -= dt
	if _scared < 0.0:
		_scared = 1.2
		scene.people.flee(at, 75.0)
		scene.response.trouble(at, 3.0, 0.8)
	if _goal and (scene.buildings.site.has(_goal) or scene.buildings.real.has(_goal) and _ruined(scene.buildings.real[_goal])):
		_goal = null
		_again = 0
	if _goal == null and Engine.get_physics_frames() % 20 == 0:
		_goal = _next_goal()
	var want := 0.0
	var turn := 0.0
	var to := (_goal.pos if _goal else -at * 0.5) - at
	to.y = 0.0
	var off := wrapf(atan2(-to.x, -to.z) - yaw, -PI, PI)
	var away := City.gap(_goal, at) if _goal else to.length()
	if _strike >= 0.0:
		_blow(dt)
	elif busy():
		turn = clampf(off, -1.0, 1.0) * nimble * 0.4
	elif _goal and away < reach and absf(off) < 0.5:
		_strike = 0.0
		_side = -_side
		if randf() < 0.4:
			roar()
	else:
		turn = clampf(off, -1.0, 1.0) * nimble
		want = pace * hurry(away) * clampf(1.2 - absf(off) * 0.9, 0.12, 1.0) * lerpf(0.75, 1.0, health / most) * lerpf(1.0, 0.6, bulk.held)      # a house slows it down
		if _spit < 0.0 and absf(off) < 1.2:
			_spit = randf_range(10.0, 16.0)
			special(at + _fwd() * randf_range(45.0, 80.0))
	speed = move_toward(speed, want, dt * 4.0)
	yaw += turn * dt
	at += _fwd() * speed * dt
	_smashed -= dt
	if speed > 1.0 and _smashed < 0.0:       # straight through whatever is in the way (bulk.gd)
		_smashed = 0.45
		scene.buildings.prepare(at + _fwd() * (reach + 16.0), 7.0)
	if not swims and Land.shore(at.x, at.z) > -14.0:       # it does not like the water
		_goal = null
		to = -at
		yaw += clampf(wrapf(atan2(-to.x, -to.z) - yaw, -PI, PI), -1, 1) * dt
	_walk(dt)
	_pose(dt)
	var x := _frame()
	for i in _legs.size():
		_draw_leg(i, x)

func _next_goal() -> City.Building:
	return prey(at, _fwd(), 230.0, _tried)

## In the middle of something else: it stands still.
func busy() -> bool:
	return false

func hurry(_away: float) -> float:
	return 1.0

## What it does now and then besides hitting things.
func special(to: Vector3) -> void:
	_vomit(to)

static func _ruined(s: Structure) -> bool:
	return s.broken_count > s.links.size() * 0.3

## A foreleg comes up and goes through the wall; every third time it turns round and lets the tail do it.
func _blow(dt: float) -> void:
	var was := _strike
	_strike += dt
	var hit_at := 0.62
	if was < hit_at and _strike >= hit_at:
		var p := at + _fwd() * (reach + 2.0) + _turned(Vector3(-_side * 4.0, 0, 0))
		var high := clampf(_goal.size().y * randf_range(0.25, 0.7), 5.0, 22.0) if _goal else 10.0
		smash(Vector3(p.x, high, p.z), 8.5, 1.5)
		scene.add_trauma(0.4 * near())
		scene.response.trouble(p, 6.0, 1.5)
	if _strike > 1.5:
		_strike = -1.0
		_again += 1
		if _again > 4:           # it will not fall: something else then
			_again = 0
			_tried.append(_goal)
			if _tried.size() > 4:
				_tried.pop_front()
			_goal = null

func _walk(dt: float) -> void:
	var fly := 0
	for l in _legs:
		if l[5] >= 0.0:
			fly += 1
	for i in _legs.size():
		var l: Array = _legs[i]
		var rest := at + _turned(feet[i])
		if l[5] >= 0.0:
			l[5] += dt / step * (1.0 + 0.35 * maxf(speed / pace - 1.0, 0.0))
			var k: float = minf(l[5], 1.0)
			var to := rest + _fwd() * speed * 0.42
			l[4] = Vector3(to.x, ground(to.x, to.z), to.z)
			l[2] = (l[3] as Vector3).lerp(l[4], smoothstep(0.0, 1.0, k)) + Vector3(0, sin(k * PI) * lift, 0)
			if k >= 1.0:
				l[5] = -1.0
				_stamp(l[2])
		else:
			var d := Vector2(l[2].x - rest.x, l[2].z - rest.z).length()
			if d > slack and _may_step(i, fly) or d > slack * 2.15:
				l[3] = l[2]
				l[5] = 0.0
				fly += 1

func _may_step(i: int, fly: int) -> bool:
	var n := _legs.size()
	if fly == 0: return true
	if n == 4: return fly == 1 and _legs[3 - i][5] >= 0.0      # the one diagonally opposite may be in the air with it
	if n < 4 or fly > n / 2: return false
	for k: int in [i - 2, i + 2, i ^ 1]:      # left and right take turns along the body: nobody lifts a foot beside one in the air
		if k >= 0 and k < n and _legs[k][5] >= 0.0: return false
	return true

func _stamp(p: Vector3) -> void:
	_sag -= 1.1
	scene.add_trauma(0.16 * near())
	scene.sfx.play("beast_step", p, 2.0, tone, 0.1)
	scene.fx.puff(p + Vector3(0, 0.4, 0), 1.7, 9)
	scene.trample(p, tread)
	if City.ground_kind(p) < 2 and randf() < 0.5:
		scene.terrain.carve(p + Vector3(0, 0.6, 0), tread * 0.58, true)      # the road gives way

func _frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw + slew) * Basis.from_euler(Vector3(_tilt.x, 0, _tilt.y)), Vector3(at.x, _y, at.z) + _shake)

var _sag := 0.0
var _reel := Vector2.ZERO

## Height and lean of the body: springs over the feet that stand.
func _springs(dt: float) -> void:
	_shake = _shake.lerp(Vector3.ZERO, 1.0 - exp(-5.0 * dt))
	if state == HUNT and not loose:
		var h := 0.0
		for l in _legs:
			h += (l[2] as Vector3).y / _legs.size()
		var f := 0.0
		var s := 0.0
		if _legs.size() == 4:
			f = (_legs[0][2].y + _legs[1][2].y - _legs[2][2].y - _legs[3][2].y) * 0.5
			s = (_legs[0][2].y + _legs[2][2].y - _legs[1][2].y - _legs[3][2].y) * 0.5
		var rear := 0.0
		if _strike >= 0.0:
			rear = rears * sin(clampf(_strike / 1.1, 0.0, 1.0) * PI)
		# two hundred tonnes on four springs: it sinks into each step, leans over the legs that stand, and swings on a little
		var over := 0.0
		for i in _legs.size():
			if _legs[i][5] >= 0.0: over += waddle if i % 2 == 0 else -waddle
		_sag += ((h + hip + rear * 7.0 - _y) * 22.0 - _sag * 5.2) * dt
		_y += _sag * dt
		_reel += ((Vector2(clampf(f / 22.0, -0.25, 0.25) + rear, clampf(-s / 16.0, -0.15, 0.15) + over) - _tilt) * 20.0 - _reel * 5.0) * dt
		_tilt += _reel * dt
		var open := 0.75 if scene.t - _voice < 2.2 else (0.9 if _spit > 90.0 else 0.12 + 0.06 * sin(age * 1.7))
		_gape = lerpf(_gape, open, 1.0 - exp(-6.0 * dt))

func _pose(dt: float) -> void:
	_springs(dt)
	var x := _frame()
	var bend := clampf(_look * 0.5, -0.4, 0.4)
	var sway := sin(age * 2.2) * 0.04 * speed / PACE
	_spine[0].global_transform = x * Transform3D(Basis(Vector3.UP, sway), Vector3(0, 1.6, -8.4))
	_spine[1].global_transform = x * Transform3D(Basis(), Vector3(0, 1.4, 0.4))
	_spine[2].global_transform = x * Transform3D(Basis(Vector3.UP, -sway), Vector3(0, 0.6, 8.8))
	var to := 0.0
	if _goal and state == HUNT:
		to = clampf(wrapf(atan2(-(_goal.pos.x - at.x), -(_goal.pos.z - at.z)) - yaw, -PI, PI), -0.7, 0.7)
	_look = lerpf(_look, to + 0.12 * sin(age * 0.9), 1.0 - exp(-2.0 * dt))
	_head.global_transform = x * Transform3D(Basis(Vector3.UP, bend + _look * 0.6) * Basis(Vector3.RIGHT, 0.10 * sin(age * 1.3) - 0.08 + _gape * 0.12 - _tilt.x * 0.4 - clampf(_sag * 0.05, -0.12, 0.12)), Vector3(-sin(bend) * 5.0, 3.6, -17.4))
	_jaw.rotation.x = -_gape * 0.75
	_lamp.light_energy = _gape * 5.0
	# the tail trails behind, segment by segment, and swings when it hits
	var root := x * Vector3(0, 0.4, 13.6)
	var back := x.basis.z
	var swing := sin(age * 1.1) * 0.22 + (_side * 0.9 * sin(clampf(_strike / 1.3, 0.0, 1.0) * TAU) if _strike >= 0.0 else 0.0)
	var last := _drag(_tail, _tail_at, root, back, swing, 4.4, 3.4, 1.5, dt)
	if state == HUNT and _strike > 0.5 and _strike < 0.9 and Engine.get_physics_frames() % 12 == 0:
		if not City.buildings_near(last, 4.0).is_empty():
			smash(last + Vector3(0, 3, 0), 5.5)

## A tail of `bits`, each `gap` long, hung on `root`: every piece follows the one before. Returns where it ends.
func _drag(bits: Array, pts: Array[Vector3], root: Vector3, back: Vector3, swing: float, gap_: float, high: float, low_: float, dt: float) -> Vector3:
	var last := root
	var n := bits.size()
	var free := loose or state in [RISING, LEAVING]
	for i in n:
		var d := back.rotated(Vector3.UP, swing * (0.35 + i * 0.16))
		if not free: d.y = -0.10 - 0.05 * i
		var goal := last + d.normalized() * gap_
		var p := pts[i].lerp(goal, 1.0 - exp(-maxf(9.0 - i * 0.7, 3.0) * dt))
		p = last + (p - last).normalized() * gap_ if p.distance_to(last) > 0.1 else goal
		if not free: p.y = maxf(p.y, ground(p.x, p.z) + lerpf(high, low_, i / float(n - 1)))
		pts[i] = p
		bits[i].global_transform = Transform3D(Basis.looking_at(last - p, Vector3.UP if absf((p - last).normalized().y) < 0.95 else back.cross(Vector3.RIGHT)), (last + p) * 0.5)
		last = p
	return last

## Which way a knee points.
func knees(i: int) -> Vector3:
	return Vector3(signf(hips[i].x) * 0.75, 0.25, -0.6 if i < 2 else 0.9)

func _draw_leg(i: int, x: Transform3D) -> void:
	var l: Array = _legs[i]
	var h := x * (hips[i] as Vector3)
	var f: Vector3 = l[2] + Vector3(0, 1.0, 0)
	var out := _turned(knees(i))
	if _strike >= 0.0 and i == (0 if _side > 0.0 else 1):      # the claw that strikes
		var k := clampf(_strike / 1.2, 0.0, 1.0)
		var a: Vector3 = x * Vector3(hips[i].x * 1.9, 7.0, -13.0)
		var b: Vector3 = x * Vector3(-hips[i].x * 0.5, -5.0, -20.0)
		var p := f.lerp(a, smoothstep(0.0, 0.35, k)).lerp(b, smoothstep(0.38, 0.55, k)).lerp(f, smoothstep(0.7, 1.0, k))
		f = p
	var far: float = bone[0] + bone[1] - 0.3
	if f.distance_to(h) > far:
		f = h + (f - h).normalized() * far
	var n := knee(h, f, bone[0], bone[1], out)
	l[0].global_transform = along(h, n, _fwd())
	l[1].global_transform = along(n, f, _fwd())

# ---------------------------------------------------------------- burning rock

func mouth() -> Vector3:
	return _head.global_transform * Vector3(0, -1.6, -8.0)

func _vomit(to: Vector3) -> void:
	roar(1.1)
	for i in 3:
		get_tree().create_timer(0.5 + i * 0.28, false, true).timeout.connect(func():
			if not alive():
				return
			var m := MeshInstance3D.new()
			m.mesh = MeshUtil.cached("lavaball%s" % glow.to_html(), func(st: SurfaceTool):
				boulder(st, Transform3D(), Vector3.ONE * 2.6, glow, 7, 6)
				boulder(st, Transform3D(Basis(), Vector3(0.5, 0.5, 0.3)), Vector3.ONE * 1.8, skin, 8, 5))
			m.material_override = coat()
			add_child(m)
			m.global_position = mouth()
			var goal := to + Vector3(randf_range(-14, 14), 0, randf_range(-14, 14))
			var time := 2.0
			var v := (goal - m.global_position) / time + Vector3(0, Matter.G * 0.5 * time, 0)
			_balls.append([m, v])
			scene.sfx.play("rocket", m.global_position, 0.0, 0.7, 0.1))

func _fly_balls(dt: float) -> void:
	for i in range(_balls.size() - 1, -1, -1):
		var b: Array = _balls[i]
		var m: MeshInstance3D = b[0]
		var from := m.global_position
		b[1] += Vector3(0, -Matter.G, 0) * dt
		var to: Vector3 = from + b[1] * dt
		m.global_position = to
		m.rotation += Vector3(4, 3, 0) * dt
		if Engine.get_physics_frames() % 4 == 0:
			scene.fx.puff(from, 0.9, 3)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
		if hit and not hit.collider.has_meta("beast") or to.y < -8.0:
			_balls.remove_at(i)
			m.queue_free()
			var p: Vector3 = hit.position if hit else to
			scene.detonate(p, 3.5)
			scene.burn(p, 9.0, 4)

# ---------------------------------------------------------------- the end

func flinch(at_: Vector3, power: float) -> void:
	var d := middle() - at_
	d.y = 0.0
	_shake += d.normalized() * minf(power / 90.0, 2.5)
	speed *= 0.4
	_strike = -1.0

## Some of the spires break off and fall into the street.
func wound(_at: Vector3) -> void:
	for k in 3:
		if _spikes.is_empty():
			return
		var s: MeshInstance3D = _spikes.pop_at(randi() % _spikes.size())
		var b: RigidBody3D = scene._body(6.0, false)
		scene._solid(b, Vector3(1.8, 4.5, 1.8), Vector3(0, 2.0, 0))
		b.global_transform = s.global_transform.orthonormalized()
		s.reparent(b)
		b.linear_velocity = Vector3(randf_range(-9, 9), randf_range(6, 12), randf_range(-9, 9))
		b.angular_velocity = Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
		b.reset_physics_interpolation()
		scene._loose.append(b)
	scene.fx.explosion(middle() + Vector3(0, 5, 0), 4.0, scene.night, false)

func fall() -> void:
	_strike = -1.0
	_goal = null

## It has had enough: down on its haunches, swaying, with stars round its head.
func _sit(dt: float) -> void:
	speed = move_toward(speed, 0.0, dt * 9.0)
	at += _fwd() * speed * dt
	var e := smoothstep(0.0, 1.1, age)
	var low := ground(at.x, at.z)
	_y = lerpf(_y, low + hip * lerpf(1.0, 0.66, e), 1.0 - exp(-5.0 * dt))
	_tilt = _tilt.lerp(Vector2(0.16 * e, 0.13 * sin(age * 2.6) * e), 1.0 - exp(-5.0 * dt))
	_gape = lerpf(_gape, 0.35 + 0.15 * sin(age * 5.0), 1.0 - exp(-5.0 * dt))
	_look = 0.7 * sin(age * 2.6)
	_pose(dt)
	var x := _frame()
	for i in _legs.size():
		var l: Array = _legs[i]
		if l[5] >= 0.0:          # the foot that was in the air comes down
			l[2] = (l[2] as Vector3).move_toward(l[4], dt * 14.0)
			if l[2].distance_to(l[4]) < 0.1:
				l[5] = -1.0
		_draw_leg(i, x)
	stars(crown(), 6.0)
	if age > 5.0:
		_leave()

func crown() -> Vector3:
	return _head.global_position + Vector3(0, 7.5, 0)

func _leave() -> void:
	stars(Vector3.INF)
	state = LEAVING
	age = 0.0
	_from = Vector3(at.x, _y, at.z)
	var best := INF
	for i in 32:                 # is there open water within a jump?
		var d := Vector3(cos(i * TAU / 32.0), 0, sin(i * TAU / 32.0))
		var s := 60.0
		while s < minf(best, 430.0) and Land.shore(at.x + d.x * s, at.z + d.z * s) < 70.0:
			s += 15.0
		if s < minf(best, 430.0) and not Park.near(at + d * s):
			best = s
			_to = at + d * s
	if way == "":
		way = "leap" if best < 430.0 and randf() < 0.55 else "dig"
	if way == "leap" and best == INF:
		way = "dig"
	roar(1.3)
	if way == "dig":
		_to = _clearing()
		scene.buildings.prepare(_to, 10.0)
		scene.response.say(Lang.f("The beast has had enough: it digs itself back in at %s", [Lang.place(at)]), "", 0.0)
	else:
		_to.y = City.SEA_Y - 3.0
		scene.response.say(Lang.f("The beast has had enough: it leaps over the roofs of %s into the sea", [Lang.place(at)]), "", 0.0)

## Room to dig: the nearest open place, rather ahead than behind.
func _clearing() -> Vector3:
	var best := at + _fwd() * 15.0
	var most_of := -INF
	for i in 16:
		var a := i * TAU / 16.0
		var d := _fwd().rotated(Vector3.UP, a)
		for s: float in [12.0, 18.0, 25.0, 33.0]:
			var q := at + d * s
			var room := 14.0
			for b in City.buildings_near(q, 14.0):
				if not (scene.buildings.real.has(b) and _ruined(scene.buildings.real[b])):
					room = minf(room, City.gap(b, q))
			var v := room - s * 0.12 - absf(wrapf(a, -PI, PI)) * 0.8 - (30.0 if Land.shore(q.x, q.z) > -12.0 else 0.0)
			if v > most_of:
				most_of = v
				best = q
	return best

## Whatever still stands where it goes gives way.
func _barge(p: Vector3, dt: float) -> void:
	_smashed -= dt
	if _smashed < 0.0 and City.buildings_near(p, 6.0).any(func(b): return b.pos.y + b.size().y > p.y - 5.0):
		_smashed = 0.35
		smash(p, 7.5, 1.0)

func _make_off(dt: float) -> void:
	if way == "dig":
		_dig_in(dt)
	else:
		_leap(dt)

## Head first into the street, with all four paws throwing out earth.
func _dig_in(dt: float) -> void:
	var u := age / 6.5
	var face := Vector3(_to.x - _from.x, 0, _to.z - _from.z)
	if u < 0.5:
		yaw = rotate_toward(yaw, atan2(-face.x, -face.z), dt * 1.5)
		_barge(at + _fwd() * 10.0 + Vector3(0, 8, 0), dt)
	var top := City.height(_to.x, _to.z)
	at = Vector3(_from.x, 0, _from.z).lerp(Vector3(_to.x, 0, _to.z), smoothstep(0.10, 0.52, u))
	_y = lerpf(_from.y, top + hip * 0.7, smoothstep(0.0, 0.2, u)) - (hip + 52.0) * smoothstep(0.30, 1.0, u)
	_tilt = Vector2(lerpf(0.16, -1.25, smoothstep(0.05, 0.5, u)), 0.10 * sin(age * 9.0))
	_gape = 0.1
	if _done < 3 and u > [0.16, 0.30, 0.42][_done]:
		scene.terrain.carve(Vector3(_to.x, top + 2.0 - _done * 5.0, _to.z), 9.5, true)
		scene.blast_fx.ground_blast(Vector3(_to.x, top, _to.z), 7.0)
		scene.sfx.play("collapse_rumble", at, 4.0, 0.8, 0.1)
		scene.add_trauma(0.4 * near())
		if _done == 0:
			scene.people.flee(at, 60.0)
			scene.response.trouble(_to, 11.0, 3.0)
		_done += 1
	if u < 0.9 and Engine.get_physics_frames() % 5 == 0:
		var a := randf() * TAU
		scene.fx.puff(Vector3(_to.x + cos(a) * 8.0, top + 1.0, _to.z + sin(a) * 8.0), 2.2, 9)
	_pose(dt)
	var x := _frame()
	for i in _legs.size():
		_legs[i][2] = x * (feet[i] + Vector3(0, -hip + 4.0 + 3.5 * sin(age * 12.0 + i * PI * 0.5), -2.0 * cos(age * 12.0 + i * PI)))
		_draw_leg(i, x)
	if u >= 1.0:
		scene.fx.puff(Vector3(_to.x, top + 0.5, _to.z), 3.5, 16, true)
		gone()

## One huge jump over the roofs, a splash, and away it swims with only its spires above the water.
func _leap(dt: float) -> void:
	const CROUCH := 0.8
	var AIR := 4.6 * maxf(_from.distance_to(_to) / 430.0, 1.0)      # a longer way takes longer
	var out := Vector3(_to.x - _from.x, 0, _to.z - _from.z).normalized()
	yaw = rotate_toward(yaw, atan2(-out.x, -out.z), dt * 2.6)
	var t := age - CROUCH
	if t < 0.0:
		_y = _from.y - 3.0 * sin(clampf(age / CROUCH, 0.0, 1.0) * PI * 0.5)
	elif t < AIR:
		var k := t / AIR
		if _done == 0:
			_done = 1
			scene.sfx.play("explosion", at, 2.0, 0.6, 0.1)
			scene.add_trauma(0.6 * near())
			scene.trample(at, 9.0)
			for i in 8:
				scene.fx.puff(at + Vector3(cos(i * 0.8) * 9.0, 1.0, sin(i * 0.8) * 9.0), 2.6, 10, true)
		var p := _from.lerp(_to, k)
		at = Vector3(p.x, 0, p.z)
		_y = p.y + 4.0 * k * (1.0 - k) * (95.0 + _from.distance_to(_to) * 0.12)
		_tilt = Vector2(lerpf(0.75, -0.75, k), 0.0)
		_gape = 0.7
		if k < 0.35:
			_barge(Vector3(at.x, _y, at.z), dt)
	else:
		if _done == 1:
			_done = 2
			for i in 7:
				scene._sea_splash(Vector3(at.x + cos(i) * 9.0, City.SEA_Y, at.z + sin(i) * 9.0), 3.0)
			scene.sfx.play("collapse_rumble", at, 4.0, 0.7, 0.1)
		var s := t - AIR
		at += out * 13.0 * dt
		_tilt = _tilt.lerp(Vector2(0.05 * sin(age * 2.0), 0.06 * sin(age * 1.4)), 1.0 - exp(-3.0 * dt))
		_y = City.SEA_Y - 3.0 + 1.0 * sin(s * 1.6) - 16.0 * smoothstep(8.0, 12.0, s) - 34.0 * s * exp(-s * 1.4)      # under, and up again
		_gape = 0.1
		if Engine.get_physics_frames() % 40 == 0 and s < 9.0:
			scene._sea_splash(Vector3(at.x, City.SEA_Y, at.z) - out * 8.0, 1.2)
		if s > 12.5:
			gone()
			return
	_pose(dt)
	var x := _frame()
	for i in _legs.size():
		var tuck := 5.0 if t > 0.0 else 0.0
		var foot: Vector3 = x * (feet[i] + Vector3(0, -hip + tuck + (2.5 * sin(age * 4.0 + i * 1.6) if t > AIR else 0.0), 0))
		_legs[i][2] = foot if t > 0.0 else _legs[i][2]
		_draw_leg(i, x)
