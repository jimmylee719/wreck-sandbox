class_name Arsenal
extends Node3D
## What the player can throw at the city. `scene` is the crossing: it owns the ground, the sounds and the ordinary bombs.

const LIST := [                  # name, what it does
	["Small bomb", "A neat hole in the road."],
	["Big bomb", "Takes the front off a building."],
	["Bunker buster", "Digs down to the metro."],
	["Cluster bomb", "Opens in the air and scatters a dozen small ones."],
	["Air raid", "A bomber drops a row of six along the way you look."],
	["Fire bomb", "Little damage, a lot of fire."],
	["Missile", "Flies in low and hits the wall you point at."],
	["Dynamite", "Place as many as you like, then press F."],
	["Confetti bomb", "Breaks nothing. Everybody dances."],
	["Giant rubber duck", "Falls, bounces, squeaks. Floats too."],
	["Bowling ball", "Sixty tonnes, and it rolls the way you look."],
	["Sun ray", "A ray from space walks along the street and cuts whatever it crosses."],
	["Black hole", "Pulls in everything loose, whirls it round, and spits it out again."],
	["Pebble", "One window, at most."],
	["Firecrackers", "A lot of noise about nothing."],
	["Water balloon", "Splash! Puts out fires as well."],
	["Bouncy balls", "Twenty-six of them, in all colours."],
	["Cream pie", "Flies straight at what you point at."],
	["Snow bomb", "It snows on this one street. A snowman comes with it."],
	["Giant pudding", "Falls, wobbles, smiles."],
	["Squeaky hammer", "Everybody jumps, nothing breaks."],
	["Big fan", "Blows away hats, bins and bicycles."],
	["Soap bubbles", "Some people go for a ride in them."]]
enum { SMALL, BIG, BUNKER, CLUSTER, RAID, FIRE, MISSILE, DYNAMITE, CONFETTI, DUCK, BOWLING, RAY, HOLE, PEBBLE, CRACKERS, WATER, BALLS, PIE, SNOW, PUDDING, HAMMER, FAN, BUBBLES }
## How the menu sorts them: what breaks things, and what does not.
const HARD := [SMALL, BIG, BUNKER, CLUSTER, RAID, FIRE, MISSILE, DYNAMITE, BOWLING, RAY, HOLE]
const SOFT := [PEBBLE, CRACKERS, WATER, BALLS, PIE, SNOW, PUDDING, HAMMER, FAN, BUBBLES, CONFETTI, DUCK]
const PRIZE := {CONFETTI: "confetti", DUCK: "duck"}      # these have to be won (missions.gd)
const BOMBLET := 2.6
const STICK := 5.5               # one bomb of an air raid
const NAPALM := 3.0
const ROCKET := 6.0
const CHARGE := 5.0
const MAX_CHARGES := 20
## What each of them does to the ground: see DigTerrain.carve. force: what is left of the blast for the houses.
const HOW := {
	SMALL: {"shape": "dish", "crack": 0.8},
	BIG: {"shape": "funnel", "crack": 1.0},
	BUNKER: {"shape": "burrow", "crack": 1.0, "soot": 0.45, "force": 0.8},
	CLUSTER: {"shape": "dish", "crack": 0.6, "soot": 1.3},
	RAID: {"shape": "funnel", "crack": 1.0, "stretch": 1.3},
	FIRE: {"shape": "scorch", "crack": 0.0, "soot": 1.9, "force": 0.2, "stretch": 1.5},
	MISSILE: {"shape": "gouge", "crack": 0.7, "stretch": 1.45},
	DYNAMITE: {"shape": "", "crack": 1.0},
	RAY: {"shape": "gouge", "crack": 0.3, "soot": 1.7, "force": 0.3}}

## Has it been won yet?
static func ours(w: int) -> bool:
	return not PRIZE.has(w) or Missions.open(PRIZE[w])

static func how(w: int, along := Vector3.ZERO) -> Dictionary:
	var h: Dictionary = HOW[w].duplicate()
	if along != Vector3.ZERO:
		h.along = along
	return h

const OLIVE := Color(0.22, 0.26, 0.24)
const YELLOW := Color(0.92, 0.72, 0.16)

signal placed(n: int)            # so many charges wait for F
signal fired(w: int)

var scene: Node3D
var falling: Array[Node3D] = []  # bombs in the air: the army may shoot at them
var charges: Array[Node3D] = []
var _flying: Array = []          # missiles and bombers: [node, function(node, seconds) -> done?, age]
var _blink := 0.0

func setup() -> void:
	for r in [BOMBLET, STICK, NAPALM, ROCKET, CHARGE]:
		scene.blast_fx.prepare(r)

## `out`: which way the surface faces that was pointed at. `along`: the way the player looks.
func fire(w: int, at: Vector3, out: Vector3, along: Vector3) -> void:
	along = Vector3(along.x, 0, along.z).normalized()
	fired.emit(w)
	match w:
		SMALL, BIG, BUNKER:
			scene.drop(at, w)
		CLUSTER:
			_cluster(at)
		RAID:
			_raid(at, along)
		FIRE:
			fall(at, 1.1, NAPALM, func(): scene.burn(at, 13.0, 20, along), 60.0, true, firebomb_mesh(), how(FIRE, along))
		MISSILE:
			_missile(at, out, along)
		DYNAMITE:
			_charge(at, out)
		CONFETTI:
			scene.toys.confetti(at)
		DUCK:
			scene.toys.duck(at)
		BOWLING:
			_bowl(at, along)
		RAY:
			_sun_ray(at, along)
		HOLE:
			_hole(at)
		_:
			scene.trifles.throw_(w, at, out, along)

## A body turned on a lathe: `pts` are [along Z, radius, colour of the band up to the next one].
static func lathe(st: SurfaceTool, pts: Array, sides := 12) -> void:
	for k in pts.size() - 1:
		var a: Array = pts[k]
		var b: Array = pts[k + 1]
		for i in sides:
			var u := Vector3(cos(i * TAU / sides), sin(i * TAU / sides), 0)
			var v := Vector3(cos((i + 1) * TAU / sides), sin((i + 1) * TAU / sides), 0)
			var out := (u + v) + Vector3(0, 0, (a[1] - b[1]) * 2.0 / maxf(absf(b[0] - a[0]), 0.01) * signf(b[0] - a[0]))
			var p: Array = [u * a[1] + Vector3(0, 0, a[0]), v * a[1] + Vector3(0, 0, a[0]), v * b[1] + Vector3(0, 0, b[0]), u * b[1] + Vector3(0, 0, b[0])]
			if a[1] > 0.001:
				BlastFx._face(st, [p[0], p[1], p[2]], out, a[2])
			if b[1] > 0.001:
				BlastFx._face(st, [p[0], p[2], p[3]], out, a[2])

static func _fins(st: SurfaceTool, z: float, r: float, l: float, col: Color, ring := true) -> void:
	for k in 4:
		var b := Basis(Vector3.BACK, k * PI * 0.5 + PI * 0.25)
		MeshUtil.add_box(st, b * Vector3(r * 0.55, 0, z), Vector3(r * 1.1, 0.05, l), col, b)
		if ring:
			MeshUtil.add_box(st, Basis(Vector3.BACK, k * PI * 0.5) * Vector3(r * 0.80, 0, z - l * 0.2), Vector3(0.05, r * 1.62, l * 0.5), col.darkened(0.12), Basis(Vector3.BACK, k * PI * 0.5))

static func bomb_mesh() -> ArrayMesh:
	return MeshUtil.cached("bomb", func(st: SurfaceTool):
		var c := OLIVE.lightened(0.10)
		lathe(st, [[-1.35, 0.0, c], [-1.35, 0.13, c.darkened(0.1)], [-0.8, 0.24, c], [-0.2, 0.36, c.lightened(0.04)], [0.32, 0.385, YELLOW], [0.46, 0.38, c], [0.60, 0.365, YELLOW], [0.66, 0.35, c.lightened(0.04)], [0.98, 0.24, Color(0.62, 0.60, 0.55)], [1.18, 0.13, Color(0.78, 0.74, 0.66)], [1.32, 0.0, c]])
		_fins(st, -1.2, 0.52, 0.55, c.darkened(0.12))
		for z: float in [-0.15, 0.2]:
			MeshUtil.add_box(st, Vector3(0, 0.40, z), Vector3(0.07, 0.10, 0.10), Color(0.7, 0.7, 0.68)))

## Long, thin and very heavy.
static func buster_mesh() -> ArrayMesh:
	return MeshUtil.cached("buster", func(st: SurfaceTool):
		var c := Color(0.44, 0.48, 0.52)
		lathe(st, [[-1.7, 0.0, c], [-1.7, 0.20, c.darkened(0.15)], [-1.2, 0.27, c], [0.5, 0.29, Color(0.86, 0.26, 0.18)], [0.66, 0.29, c.lightened(0.08)], [1.1, 0.27, Color(0.25, 0.26, 0.28)], [1.9, 0.0, c]])
		_fins(st, -1.45, 0.62, 0.6, c.darkened(0.2), false)
		_fins(st, 0.0, 0.45, 0.5, c.darkened(0.2), false))

static func firebomb_mesh() -> ArrayMesh:
	return MeshUtil.cached("firebomb", func(st: SurfaceTool):
		var c := Color(0.78, 0.22, 0.15)
		lathe(st, [[-1.0, 0.0, c], [-1.0, 0.30, c.darkened(0.2)], [-0.85, 0.42, c], [-0.25, 0.44, Color(0.95, 0.93, 0.88)], [0.2, 0.44, c], [0.8, 0.40, Color(0.25, 0.25, 0.27)], [0.98, 0.18, Color(0.78, 0.74, 0.66)], [1.15, 0.0, c]])
		Beast.spike(st, Vector3(-0.16, 0.42, 0.0), Vector3(0.0, 0.50, 0.0), 0.2, Color(1.0, 0.62, 0.15), 4)
		_fins(st, -1.05, 0.5, 0.4, Color(0.28, 0.28, 0.30)))

static func missile_mesh() -> ArrayMesh:
	return MeshUtil.cached("missile", func(st: SurfaceTool):
		var c := Color(0.92, 0.92, 0.90)
		var red := Color(0.86, 0.22, 0.16)
		lathe(st, [[-1.7, 0.0, c], [-1.7, 0.17, Color(0.25, 0.26, 0.28)], [-1.5, 0.22, c], [-0.2, 0.22, red], [-0.05, 0.22, c], [0.85, 0.22, red], [1.05, 0.22, c.darkened(0.06)], [1.45, 0.17, Color(0.18, 0.22, 0.28)], [1.72, 0.09, Color(0.35, 0.55, 0.70)], [1.86, 0.0, c]])
		_fins(st, -1.3, 0.72, 0.5, Color(0.42, 0.45, 0.49), false)
		_fins(st, 0.35, 0.52, 0.36, Color(0.42, 0.45, 0.49), false)
		Beast.spike(st, Vector3(0, 0, -1.7), Vector3(0, 0, -2.9), 0.34, Color(1.0, 0.55, 0.15, 0.0), 6)
		Beast.spike(st, Vector3(0, 0, -1.72), Vector3(0, 0, -2.4), 0.2, Color(1.0, 0.9, 0.6, 0.0), 6))

static func dynamite_mesh() -> ArrayMesh:
	return MeshUtil.cached("dynamite", func(st: SurfaceTool):
		var tape := Color(0.14, 0.14, 0.15)
		for k in 7:
			var at := Vector3((k % 4 - 1.5) * 0.23 + (0.115 if k > 3 else 0.0), 0.13 + (0.2 if k > 3 else 0.0), 0)
			for i in 8:
				var u := Vector3(cos(i * TAU / 8), sin(i * TAU / 8), 0) * 0.112
				var v := Vector3(cos((i + 1) * TAU / 8), sin((i + 1) * TAU / 8), 0) * 0.112
				var red := Color(0.84, 0.17, 0.13)
				for q in [[-0.55, 0.55, red], [-0.62, -0.55, Color(0.93, 0.83, 0.66)], [0.55, 0.62, Color(0.93, 0.83, 0.66)]]:
					var a := at + Vector3(0, 0, q[0])
					var b := at + Vector3(0, 0, q[1])
					BlastFx._face(st, [a + u, a + v, b + v], u + v, q[2])
					BlastFx._face(st, [a + u, b + v, b + u], u + v, q[2])
				BlastFx._face(st, [at + Vector3(0, 0, 0.62), at + u + Vector3(0, 0, 0.62), at + v + Vector3(0, 0, 0.62)], Vector3.BACK, Color(0.80, 0.68, 0.50))
				BlastFx._face(st, [at + Vector3(0, 0, -0.62), at + u + Vector3(0, 0, -0.62), at + v + Vector3(0, 0, -0.62)], Vector3.FORWARD, Color(0.80, 0.68, 0.50))
		for z: float in [-0.33, 0.33]:
			MeshUtil.add_box(st, Vector3(0, 0.235, z), Vector3(1.0, 0.49, 0.12), tape)
		MeshUtil.add_box(st, Vector3(0, 0.56, 0), Vector3(0.56, 0.18, 0.40), Color(0.22, 0.24, 0.27))      # the clock
		MeshUtil.add_box(st, Vector3(-0.05, 0.655, 0.02), Vector3(0.36, 0.03, 0.20), Color(0.05, 0.08, 0.06))
		for k in 3:
			MeshUtil.add_box(st, Vector3(-0.16 + k * 0.11, 0.675, 0.02), Vector3(0.06, 0.02, 0.13), Color(1.0, 0.24, 0.16))
		MeshUtil.add_box(st, Vector3(0.21, 0.665, 0.02), Vector3(0.08, 0.05, 0.08), Color(0.95, 0.76, 0.2))
		for q in [[Vector3(0.2, 0.52, 0.28), 0.5, Color(0.95, 0.76, 0.2)], [Vector3(-0.22, 0.52, 0.28), -0.4, Color(0.25, 0.55, 0.9)], [Vector3(0.02, 0.53, -0.28), 0.1, Color(0.9, 0.3, 0.2)]]:
			MeshUtil.add_box(st, q[0], Vector3(0.05, 0.05, 0.5), q[2], Basis(Vector3.UP, q[1])))

static func bomber_mesh() -> ArrayMesh:
	return MeshUtil.cached("bomber", func(st: SurfaceTool):
		var g := Color(0.42, 0.47, 0.44)
		lathe(st, [[-9.6, 0.0, g], [-9.4, 0.35, g.darkened(0.08)], [-6.0, 0.9, g], [-1.0, 1.15, g.lightened(0.03)], [6.6, 1.1, g], [8.3, 0.75, Color(0.14, 0.19, 0.25)], [9.2, 0.3, Color(0.25, 0.27, 0.26)], [9.5, 0.0, g]], 10)
		MeshUtil.add_box(st, Vector3(0, 1.0, 6.4), Vector3(1.25, 0.55, 1.5), Color(0.14, 0.19, 0.25), Basis(Vector3.RIGHT, 0.18))
		for s: float in [-1.0, 1.0]:
			_wing(st, s, Vector3(0.7, 0.35, 1.7), Vector3(12.4, 0.75, -3.0), 3.8, 1.5, 0.34, g.darkened(0.08))
			_wing(st, s, Vector3(0.3, 0.5, -7.1), Vector3(4.7, 0.6, -8.7), 1.9, 1.0, 0.2, g.darkened(0.08))
			for x: float in [3.7, 7.2]:
				MeshUtil.add_box(st, Vector3(s * x, -0.05, 0.9 - x * 0.35), Vector3(0.25, 0.7, 1.6), g.darkened(0.14))
				_pod(st, Vector3(s * x, -0.62, 1.2 - x * 0.35), 0.5, 3.0)
			MeshUtil.add_box(st, Vector3(s * 9.0, 0.78, -2.1), Vector3(1.5, 0.06, 1.3), YELLOW)
			for k in 5:
				MeshUtil.add_box(st, Vector3(s * 1.08, 0.3, 3.8 - k * 1.2), Vector3(0.08, 0.3, 0.4), Color(0.14, 0.19, 0.25))
		MeshUtil.add_box(st, Vector3(0, 2.3, -8.3), Vector3(0.22, 3.2, 1.9), g.darkened(0.15), Basis(Vector3.RIGHT, -0.3))
		MeshUtil.add_box(st, Vector3(0, -1.06, 0.6), Vector3(1.0, 0.16, 4.6), Color(0.2, 0.22, 0.21)))

## A tapered wing from the root `a` to the tip `b` (their middles), `ca` and `cb` deep.
static func _wing(st: SurfaceTool, s: float, a: Vector3, b: Vector3, ca: float, cb: float, thick: float, col: Color) -> void:
	var m := func(v: Vector3) -> Vector3: return Vector3(v.x * s, v.y, v.z)
	var t := Vector3(0, thick * 0.5, 0)
	var q := [m.call(a + Vector3(0, 0, ca * 0.5)), m.call(b + Vector3(0, 0, cb * 0.5)), m.call(b - Vector3(0, 0, cb * 0.5)), m.call(a - Vector3(0, 0, ca * 0.5))]
	var tip := t * 0.45
	var up := [q[0] + t * 0.6, q[1] + tip, q[2] + tip * 0.4, q[3] + t * 0.4]
	var low := [q[0] - t * 0.6, q[1] - tip, q[2] - tip * 0.4, q[3] - t * 0.4]
	BlastFx._face(st, [up[0], up[1], up[2]], Vector3.UP, col.lightened(0.05))
	BlastFx._face(st, [up[0], up[2], up[3]], Vector3.UP, col.lightened(0.05))
	BlastFx._face(st, [low[0], low[1], low[2]], Vector3.DOWN, col.darkened(0.1))
	BlastFx._face(st, [low[0], low[2], low[3]], Vector3.DOWN, col.darkened(0.1))
	for e in [[0, 1, Vector3(0, 0, 1)], [2, 3, Vector3(0, 0, -1)], [1, 2, Vector3(s, 0, 0)]]:
		BlastFx._face(st, [up[e[0]], up[e[1]], low[e[1]]], e[2], col)
		BlastFx._face(st, [up[e[0]], low[e[1]], low[e[0]]], e[2], col)

static func _pod(st: SurfaceTool, at: Vector3, r: float, l: float) -> void:
	for i in 8:
		var u := Vector3(cos(i * TAU / 8), sin(i * TAU / 8), 0) * r
		var v := Vector3(cos((i + 1) * TAU / 8), sin((i + 1) * TAU / 8), 0) * r
		var a := at + Vector3(0, 0, l * 0.5)
		var b := at - Vector3(0, 0, l * 0.5)
		BlastFx._face(st, [a + u, a + v, b + v * 0.7], u + v, Color(0.34, 0.37, 0.36))
		BlastFx._face(st, [a + u, b + v * 0.7, b + u * 0.7], u + v, Color(0.34, 0.37, 0.36))
		BlastFx._face(st, [a, a + u, a + v], Vector3.BACK, Color(0.12, 0.13, 0.14))
		BlastFx._face(st, [b, b + u * 0.7, b + v * 0.7], Vector3.FORWARD, Color(0.12, 0.13, 0.14))

static func _shell(st: SurfaceTool, pts: Array, w: float, col: Color) -> void:
	var l := pts.map(func(p): return Vector3(-w, p.y, p.x))
	var r := pts.map(func(p): return Vector3(w, p.y, p.x))
	var n := pts.size()
	for i in n:
		var j := (i + 1) % n
		var mid: Vector3 = (l[i] + r[j]) * 0.5
		BlastFx._face(st, [l[i], l[j], r[j]], mid, col)
		BlastFx._face(st, [l[i], r[j], r[i]], mid, col)
	for i in range(1, n - 1):
		BlastFx._face(st, [l[0], l[i], l[i + 1]], Vector3.LEFT, col)
		BlastFx._face(st, [r[0], r[i], r[i + 1]], Vector3.RIGHT, col)

## A bomb falls on `at` and goes off there; `then` is what else happens.
func fall(at: Vector3, size: float, r: float, then := Callable(), from := 60.0, whoosh := true, mesh: Mesh = null, kind := {}) -> void:
	scene.buildings.prepare(at, r)      # while it falls
	var b := MeshInstance3D.new()
	b.mesh = mesh if mesh else bomb_mesh()
	b.scale = Vector3.ONE * size
	b.rotation.x = PI * 0.5      # nose down
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(b)
	b.position = at + Vector3(0, from, 0)
	falling.append(b)
	if whoosh:
		scene.sfx.play("heavy_whoosh", at, 0.0, 0.7, 0.05)
	var tw := b.create_tween()   # ends with the bomb, should somebody shoot it down
	tw.tween_property(b, "position", at + Vector3(0, 0.6, 0), 0.75 * sqrt(from / 60.0)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		falling.erase(b)
		b.queue_free()
		scene.detonate(at, r, kind)
		if then.is_valid():
			then.call())

## The army has hit it.
func shot_down(b: Node3D) -> void:
	falling.erase(b)
	scene.fx.explosion(b.global_position, 3.0, scene.night, false)
	scene.sfx.play("explosion", b.global_position, 0.0, 1.5, 0.05)
	b.queue_free()

## The surface below (or above) a point: ground, roof or deck.
func surface(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 140, p.z), Vector3(p.x, DigTerrain.Y0 - 2, p.z))
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if hit else Vector3(p.x, 0, p.z)

func _cluster(at: Vector3) -> void:
	var can := MeshInstance3D.new()
	can.mesh = bomb_mesh()
	can.scale = Vector3.ONE * 1.5
	can.rotation.x = PI * 0.5
	add_child(can)
	can.position = at + Vector3(0, 70, 0)
	falling.append(can)
	scene.sfx.play("heavy_whoosh", at, 0.0, 0.8, 0.05)
	var tw := can.create_tween()
	tw.tween_property(can, "position", at + Vector3(0, 30, 0), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		falling.erase(can)
		can.queue_free()
		scene.fx.puff(can.position, 2.0, 12, true)
		scene.sfx.play("explosion", can.position, -8.0, 1.8, 0.05)
		for i in 12:
			var a := i * 2.4
			var p := at + Vector3(cos(a), 0, sin(a)) * (2.0 + 4.0 * sqrt(i)) + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
			get_tree().create_timer(0.03 + i * 0.09, false, true).timeout.connect(func(): fall(surface(p), 0.5, BOMBLET, Callable(), 28.0, false, null, how(CLUSTER))))

func _raid(at: Vector3, along: Vector3) -> void:
	var plane := MeshInstance3D.new()
	plane.mesh = bomber_mesh()
	add_child(plane)
	const V := 62.0
	const HIGH := 82.0
	var from := at - along * 260.0 + Vector3(0, HIGH, 0)
	plane.basis = Basis.looking_at(-along)
	plane.position = from
	scene.sfx.play("jet_pass", at + Vector3(0, 30, 0), 6.0, 0.9, 0.05, 0.0)
	var left := [0, 1, 2, 3, 4, 5]
	_flying.append([plane, func(n: Node3D, age: float) -> bool:
		n.position = from + along * V * age
		for k: int in left.duplicate():
			var p := at + along * (k - 2.5) * 13.0
			if (n.position - p).dot(along) > -V * 0.45:      # it still flies on while it falls
				left.erase(k)
				fall(surface(p), 1.2, STICK, Callable(), HIGH - 4.0, k == 0, null, how(RAID, along))
		return age * V > 640.0, 0.0])

func _missile(at: Vector3, out: Vector3, along: Vector3) -> void:
	scene.buildings.prepare(at, ROCKET)
	var m := MeshInstance3D.new()
	m.mesh = missile_mesh()
	m.material_override = MeshUtil.indoor_material()
	add_child(m)
	falling.append(m)
	var side := (along if out.y > 0.7 or along.dot(out) < 0.0 else -out) as Vector3
	var a := at - side * 170.0 + Vector3(0, 46, 0)
	var mid := at - side * 60.0 + Vector3(0, 16.0 if out.y < 0.7 else 52.0, 0)
	m.position = a
	scene.sfx.play("rocket", at - side * 40.0, 0.0, 1.5, 0.05)
	var smoke := [0.0]
	_flying.append([m, func(n: Node3D, age: float) -> bool:
		var u := minf(pow(age / 1.5, 1.4), 1.0)
		var p := a.lerp(mid, u).lerp(mid.lerp(at, u), u)
		if p.distance_to(n.position) > 0.01:
			n.look_at_from_position(p, p + (n.position - p), Vector3.UP)
		smoke[0] -= 1.0
		if smoke[0] <= 0.0:
			smoke[0] = 3.0
			scene.fx.puff(p, 0.7, 3)
		if u >= 1.0:
			falling.erase(n)
			scene.detonate(at - out * 0.6, ROCKET, how(MISSILE, side))
			return true
		return false, 0.0])

static func bowling_mesh() -> ArrayMesh:
	return MeshUtil.cached("bowling_ball", func(st: SurfaceTool):
		var c := Color(0.16, 0.20, 0.46)
		for k in 9:
			var a := -1.0 + k / 4.5
			var b := a + 1.0 / 4.5
			Beast.loft(st, [[Vector3(0, a, 0), sqrt(maxf(1.0 - a * a, 0.0)) + 0.01, sqrt(maxf(1.0 - a * a, 0.0)) + 0.01, c.lightened(0.16 if k in [3, 5] else 0.0) if k != 4 else Color(0.96, 0.96, 0.98)], [Vector3(0, b, 0), sqrt(maxf(1.0 - b * b, 0.0)) + 0.01, sqrt(maxf(1.0 - b * b, 0.0)) + 0.01, c]], 18)
		for q: Vector3 in [Vector3(-0.2, 0.72, -0.66), Vector3(0.2, 0.72, -0.66), Vector3(0, 0.38, -0.92)]:
			Beast.loft(st, [[q * 0.9, 0.13, 0.13, Color(0.04, 0.04, 0.07)], [q * 1.015, 0.13, 0.13, Color(0.04, 0.04, 0.07)]], 10))

const ROLL := 3.2                # its radius
var rolling: Array = []          # [body, seconds, speed a moment ago, until the next blow, which way it was going]
var felled := 0

func _bowl(at: Vector3, along: Vector3) -> void:
	if along.length() < 0.1: along = Vector3.FORWARD
	var b: RigidBody3D = scene._body(1.0, false)
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = ROLL
	cs.shape = s
	b.add_child(cs)
	var m := MeshInstance3D.new()
	m.mesh = bowling_mesh()
	m.scale = Vector3.ONE * ROLL
	b.add_child(m)
	Matter.make(b, "steel", 60.0)
	b.continuous_cd = true
	b.global_position = at + Vector3(0, ROLL + 5.0, 0)
	b.linear_velocity = along * 27.0
	b.angular_velocity = Vector3.UP.cross(along) * 27.0 / ROLL
	b.reset_physics_interpolation()
	b.set_meta("bowling", true)
	scene.buildings.prepare(at + along * 25.0, 6.0)
	scene.sfx.play("ball_drop_ground", at, 4.0, 0.6, 0.05)
	rolling.append([b, 0.0, 27.0, 0.0, along])
	if rolling.size() > 4: rolling.pop_front()[0].queue_free()

## It knocks over what it meets, and every blow costs it some of its speed.
func _roll(dt: float) -> void:
	for i in range(rolling.size() - 1, -1, -1):
		var q: Array = rolling[i]
		if not is_instance_valid(q[0]) or q[0].is_queued_for_deletion():
			rolling.remove_at(i)
			continue
		var b: RigidBody3D = q[0]
		q[1] += dt
		q[3] -= dt
		var v := b.linear_velocity
		var fast := maxf(v.length(), q[2] * (1.0 - 2.0 * dt))
		q[2] = fast
		if q[3] < 0.0 and fast > 5.0 and q[1] > 0.25:
			q[3] = 0.1
			var dir := (v if v.length() > 2.0 else b.angular_velocity.cross(Vector3.UP)) * Vector3(1, 0, 1)
			dir = dir.normalized()
			var back: bool = dir.dot(q[4]) < 0.0      # thrown back by a wall between two blows: it is not done with that wall
			if back: dir = q[4]
			var nose := b.global_position + dir * ROLL
			scene.buildings.prepare(nose + dir * 16.0, 5.0)
			scene.scenery.ensure(nose, ROLL + 3.0)
			var got: Array = scene.might.strike(nose, dir, fast * 3.0, ROLL * 0.95, [b])
			felled += got.size()
			scene.trample(Vector3(nose.x, City.height(nose.x, nose.z), nose.z), ROLL * 0.7)
			q[4] = dir if "wall" in got or not back else -dir
			if "wall" in got:
				b.linear_velocity = dir * fast * 0.90 + Vector3(0, v.y, 0)
				scene.add_trauma(0.15)
			if got.size() > 0: scene.sfx.play("wood_crack", nose, 2.0, 0.8, 0.15)
		if q[1] > 24.0 or b.global_position.y < -50.0 or q[1] > 6.0 and fast < 0.4:
			scene.fx.puff(b.global_position, 3.0, 12, true)
			scene.props.erase(b)
			b.queue_free()
			rolling.remove_at(i)

var cuts := 0
func _sun_ray(at: Vector3, along: Vector3) -> void:
	if along.length() < 0.1: along = Vector3.FORWARD
	var beam := Beam.new()
	beam.scene = scene
	beam.kind = "sun"
	add_child(beam)
	scene.buildings.prepare(at, 7.0)
	scene.sfx.play("power_down", at, 4.0, 1.6, 0.05)
	var next := [0.0]
	_flying.append([beam, func(n: Node3D, age: float) -> bool:
		if age < 0.5: return false
		var u := (age - 0.5) / 5.0
		var p := at + along * lerpf(-22.0, 26.0, u) + along.cross(Vector3.UP) * 2.5 * sin(age * 2.2)
		beam.blow(Vector3(p.x, 165.0, p.z) - along * 22.0, p, get_physics_process_delta_time())
		if age >= next[0]:
			next[0] = age + 0.4
			var q := surface(p)
			cuts += 1
			if q.y < City.height(q.x, q.z) + 0.6: scene.terrain.carve(q + Vector3(0, 0.4, 0), 2.3, true, how(RAY, along))
			else:
				for s: Structure in scene.towers.duplicate():
					if is_instance_valid(s) and s.reach(q) < 2.0: s.explode(q, 2300.0, 3.4)
			scene.fx.explosion(q + Vector3(0, 1, 0), 1.8, scene.night, false)
			for w in scene.people.list:
				if w.pos.distance_to(p * Vector3(1, 0, 1)) < 9.0: w.fear = p
			scene.people.flee(p * Vector3(1, 0, 1), 26.0)
			scene.response.trouble(p * Vector3(1, 0, 1), 4.0, 1.0)
		return u >= 1.0, 0.0])

static func hole_mesh() -> ArrayMesh:
	return MeshUtil.cached("black_hole", func(st: SurfaceTool):
		Beast.boulder(st, Transform3D(), Vector3.ONE * 2.0, Color(0.02, 0.01, 0.04), 3, 12)
		for k in 40:
			var a := k * TAU / 40.0
			var b := (k + 1) * TAU / 40.0
			for q in [[1.5, 0.16, Color(1.0, 0.72, 0.30, 0.0)], [1.95, 0.12, Color(0.85, 0.35, 1.0, 0.0)], [2.4, 0.07, Color(0.35, 0.60, 1.0, 0.0)]]:
				Beast.loft(st, [[Vector3(cos(a), 0, sin(a)) * q[0], q[1], q[1] * 0.35, q[2]], [Vector3(cos(b), 0, sin(b)) * q[0], q[1], q[1] * 0.35, q[2]]], 5))

var swallowed := 0
const PULL := 30.0               # metres it reaches
func _hole(at: Vector3) -> void:
	var n := MeshInstance3D.new()
	n.mesh = hole_mesh()
	n.material_override = Beast.coat()
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(n)
	var c := at + Vector3(0, 13.0, 0)
	n.position = c
	n.scale = Vector3.ONE * 0.05
	scene.buildings.prepare(at, 9.0)
	scene.scenery.ensure(at, PULL)
	scene.sfx.play("collapse_rumble", at, 4.0, 0.5, 0.05)
	scene.sfx.play("power_down", at, 2.0, 0.6, 0.05)
	scene.response.trouble(at, 12.0, 8.0)
	var bites := [0.9]
	_flying.append([n, func(m: Node3D, age: float) -> bool:
		const LONG := 4.6
		m.rotation = Vector3(0.35, age * 5.0, 0.15)
		m.scale = Vector3.ONE * 3.0 * smoothstep(0.0, 0.8, age) * (1.0 + 0.05 * sin(age * 16.0)) * (1.0 - smoothstep(LONG - 0.35, LONG, age) * 0.95)
		if age > bites[0] and age < LONG - 0.8:      # walls come loose, piece by piece
			bites[0] = age + 0.75
			for s: Structure in scene.towers.duplicate():
				if is_instance_valid(s) and s.reach(c) < 15.0: s.explode(Vector3(c.x, minf(c.y, 14.0), c.z), 2600.0, 13.0)
			for w in scene.traffic.cars.duplicate():
				if w.body and w.pos.distance_to(at) < 17.0 and w.body.freeze: scene.forces.loosen(w.body, Vector3(0, 3.0, 0))
			for w in scene.people.list:
				if w.node.visible and w.body == null and w.pos.distance_to(at) < 15.0 and w.state not in [People.AWAY, People.ABOARD, People.IDLE, People.CARRIED]:
					w.fear = at
					scene.people._throw(w, Vector3(0, 4.0, 0))
					w.harm = false
		_suck(c, age >= LONG)
		if age >= LONG:
			scene.fx.puff(c, 6.0, 20, true)
			scene.sfx.play("firework", c, 4.0, 0.6, 0.05)
			scene.sfx.play("explosion", c, 0.0, 1.3, 0.05)
			scene.add_trauma(0.4)
			return true
		return false, 0.0])

func _suck(c: Vector3, out: bool) -> void:
	var dt := get_physics_process_delta_time()
	var lists: Array = [scene.props, scene.blast_fx.chunks, scene._loose, scene._things, scene.traffic.wrecks, scene.people.list.filter(func(p): return p.body != null).map(func(p): return p.body)]
	for s: Structure in scene.towers:
		if is_instance_valid(s) and s.reach(c) < PULL: lists.append(s.dynamic)
	for l in lists:
		for b in l:
			if not is_instance_valid(b) or not b is RigidBody3D or b.freeze: continue
			var off: Vector3 = c - b.global_position
			var d := off.length()
			if d > PULL: continue
			b.sleeping = false
			if out:
				if d < 12.0:
					swallowed += 1
					b.linear_velocity = (-off.normalized() + Vector3(0, 0.5, 0)) * randf_range(8.0, 15.0)
				continue
			# round and round, closer and closer: what is near turns with it instead of falling through
			var in_ := off / maxf(d, 0.1)
			var want := in_ * clampf((d - 5.0) * 1.6, -6.0, 17.0) + Vector3.UP.cross(in_).normalized() * lerpf(15.0, 3.0, clampf(d / PULL, 0.0, 1.0))
			var grip := clampf(1.3 - d / PULL, 0.0, 1.0) * clampf(6.0 / maxf(b.mass, 1.0), 0.25, 1.0)
			b.linear_velocity = b.linear_velocity.lerp(want, 1.0 - exp(-5.0 * grip * dt)) + Vector3(0, Matter.G * grip * dt, 0)
			b.linear_velocity = b.linear_velocity.limit_length(22.0)

func _charge(at: Vector3, out: Vector3) -> void:
	if charges.size() >= MAX_CHARGES:
		return
	var n := MeshInstance3D.new()
	n.mesh = dynamite_mesh()
	add_child(n)
	var x := out.cross(Vector3.FORWARD if absf(out.y) > 0.7 else Vector3.UP).normalized()
	n.transform = Transform3D(Basis(x, out, x.cross(out)), at)
	var lamp := MeshInstance3D.new()
	lamp.mesh = MeshUtil.box_mesh(Vector3.ONE * 0.16, Color(1.0, 0.15, 0.1))
	n.add_child(lamp)
	lamp.position.y = 0.72
	charges.append(n)
	scene.sfx.play("lamp_on", at, 0.0, 1.4, 0.05)
	placed.emit(charges.size())

## F: one after another.
func blow() -> void:
	var all := charges.duplicate()
	charges.clear()
	placed.emit(0)
	for n in all:
		scene.buildings.prepare(n.position, CHARGE)
	for i in all.size():
		get_tree().create_timer(0.05 + i * 0.16, false, true).timeout.connect(func():
			var p: Vector3 = all[i].position
			all[i].queue_free()
			scene.detonate(p, CHARGE, how(DYNAMITE)))

func _physics_process(dt: float) -> void:
	if not rolling.is_empty(): _roll(dt)
	for i in range(_flying.size() - 1, -1, -1):
		var f: Array = _flying[i]
		if not is_instance_valid(f[0]) or f[0].is_queued_for_deletion():
			_flying.remove_at(i)
			continue
		f[2] += dt
		if f[1].call(f[0], f[2]):
			f[0].queue_free()
			_flying.remove_at(i)
	_blink += dt
	for n in charges:
		n.get_child(0).visible = fmod(_blink, 0.8) < 0.4
