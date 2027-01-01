class_name Beast
extends Node3D
## What sleeps under the city (C30): the part all of them share. They wake when somebody digs down to them, come up and wreck
## the town until bombs or the army have driven them off. A beast that has had enough sits down with stars round its head,
## sheds some plates of its shell and makes off, into the ground or into the sea (C34: nobody and nothing dies in this game).
## Cleaners collect the shell (war.gd). The two kinds are Brute (four legs) and Worm.

enum { ASLEEP, WAKING, RISING, HUNT, DIZZY, LEAVING, GONE }
const DARK := Color(0.20, 0.20, 0.24)
const GLOW := Color(1.0, 0.45, 0.10, 0.0)      # alpha 0: it shines

signal beaten(b: Beast)

var scene: Node3D                # the crossing
var state := ASLEEP
var name_key := "Titan"
var most := 2400.0
var health := 2400.0
var home := Vector3.ZERO         # where it sleeps
var tone := 1.0                  # pitch of its voice
var skin := DARK
var glow := GLOW
var age := 0.0                   # seconds in this state
var bodies: Array[AnimatableBody3D] = []
var _wounds := 0
var _voice := 0.0
var cry := "beast_roar"
var omen := "Seismographs go wild: something is moving under the city"
var shell: Array[Node3D] = []    # plates it has shed
var _stars: Node3D
var bulk := Bulk.new(self)       # its limbs knock down what they run into

## Where to aim at.
func middle() -> Vector3:
	return global_position

func alive() -> bool:
	return state in [WAKING, RISING, HUNT]

## Above ground, so that one can shoot at it.
func seen() -> bool:
	return state == HUNT or state == RISING and age > 3.5

func wake() -> void:
	if state != ASLEEP:
		return
	state = WAKING
	age = 0.0
	visible = true
	scene.sfx.play(cry, home, 4.0, 0.7 * tone, 1.0)
	scene.response.say(Lang.t(omen), "beast", 4.0)

## The distance from a point to its skin, roughly.
func gap(p: Vector3) -> float:
	var d := INF
	for b in bodies:
		d = minf(d, b.global_position.distance_to(p) - float(b.get_meta("r", 4.0)))
	return maxf(d, 0.0)

## Something went off at `at`.
func hit(at: Vector3, r: float, power: float) -> void:
	if not alive() or state == WAKING:
		return
	var f := 1.0 - gap(at) / (r * 1.6 + 2.0)
	if f <= 0.0:
		return
	health -= power * f
	if power * f > 60.0:
		flinch(at, power * f)
	var w := int((1.0 - health / most) * 5.0)
	if w > _wounds:
		_wounds = w
		wound(at)
		roar()
	if health <= 0.0:
		state = DIZZY
		age = 0.0
		_voice = -9.0
		roar(1.5)                # that hurt: a whimper
		fall()
		shed(9)
		beaten.emit(self)

func flinch(_at: Vector3, _power: float) -> void:
	pass

func wound(_at: Vector3) -> void:
	pass

func fall() -> void:
	pass

func roar(pitch := 0.85) -> void:
	if scene.t - _voice < 2.5:
		return
	_voice = scene.t
	scene.sfx.play(cry, middle(), 6.0, pitch * tone, 0.5)
	scene.add_trauma(0.25 * near())

## How close the player's eye is: 1 right there, 0.1 far off.
func near() -> float:
	return clampf(150.0 / maxf(middle().distance_to(scene.cam.global_position), 1.0), 0.1, 1.0)

## Plates of its shell come off and clatter into the street. That is all that stays behind.
func shed(n: int) -> void:
	for i in n:
		var b: RigidBody3D = scene._body(5.0, false)
		var s := Vector3(randf_range(3.0, 4.6), 1.1, randf_range(3.4, 5.2))
		scene._solid(b, s * Vector3(0.8, 0.8, 0.8), Vector3.ZERO)
		var m := MeshInstance3D.new()
		m.mesh = MeshUtil.cached("shell%s_%d" % [skin.to_html(), i % 4], func(st: SurfaceTool):
			boulder(st, Transform3D(), Vector3(4.0, 1.3, 4.4), skin.lightened(0.10 + 0.04 * (i % 4)), 210 + i % 4, 7)
			boulder(st, Transform3D(Basis(), Vector3(0, -0.35, 0)), Vector3(3.2, 0.9, 3.5), glow.darkened(0.25), 220, 6)
			for k in 3:
				spike(st, Vector3(k - 1.0, 0.3, 0.4 * k - 0.4), Vector3((k - 1.0) * 1.5, 1.5, 0.5 * k), 0.7, skin.lightened(0.22)))
		m.scale = Vector3(s.x / 4.0, 1.0, s.z / 4.4)
		b.add_child(m)
		var a := i * TAU / n + randf()
		var from := middle() + Vector3(cos(a) * 5.0, 3.0, sin(a) * 5.0)
		from.y = maxf(from.y, City.height(from.x, from.z) + 3.0)
		b.global_transform = Transform3D(Basis.from_euler(Vector3(randf(), randf() * TAU, randf())), from)
		b.linear_velocity = Vector3(cos(a) * randf_range(4, 10), randf_range(6, 12), sin(a) * randf_range(4, 10))
		b.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-1, 1), randf_range(-3, 3))
		b.set_meta("r", 2.4)
		b.reset_physics_interpolation()
		shell.append(b)

## Five little stars go round and round at `p`; Vector3.INF: no more.
func stars(p: Vector3, r := 7.0) -> void:
	if p == Vector3.INF:
		if _stars:
			_stars.queue_free()
			_stars = null
		return
	if _stars == null:
		_stars = Node3D.new()
		_stars.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_stars)
		for i in 5:
			var m := limb(MeshUtil.cached("dizzy_star", func(st: SurfaceTool):
				var c := Color(1.0, 0.86, 0.22, 0.0)
				boulder(st, Transform3D(), Vector3(1.0, 1.0, 0.6), c, 1, 5)
				for k in 5:
					var d := Vector3(sin(k * TAU / 5.0), cos(k * TAU / 5.0), 0)
					spike(st, d * 0.2, d * 1.5, 0.9, c, 4)), _stars)
			m.position = Vector3(cos(i * TAU / 5.0), 0.12 * (i % 2), sin(i * TAU / 5.0)) * r
	_stars.global_transform = Transform3D(Basis(Vector3.UP, scene.t * 3.2), p)
	for m in _stars.get_children():
		m.rotation.y = scene.t * 2.0

func _physics_process(dt: float) -> void:
	if state == ASLEEP:
		return
	age += dt
	live(dt)
	bulk.push(dt)

func live(_dt: float) -> void:
	pass

## Out of the story. Its lair still knows it, so it is only put away.
func gone() -> void:
	state = GONE
	age = 0.0
	stars(Vector3.INF)
	scene.depths.beasts.erase(self)
	bodies.clear()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

# ---------------------------------------------------------------- how they are built

## A part of the body that pushes things out of its way. `boxes`: [size, place].
func part(mesh: Mesh, boxes: Array, r: float) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.set_meta("r", r)
	b.set_meta("beast", self)
	for q in boxes:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = q[0]
		cs.shape = bs
		cs.position = q[1]
		b.add_child(cs)
	limb(mesh, b)
	add_child(b)
	bodies.append(b)
	return b

func limb(mesh: Mesh, under: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = coat()
	under.add_child(mi)
	return mi

static var _coat: ShaderMaterial
## Like everything else here, but what shines does so in its own colour.
static func coat() -> ShaderMaterial:
	if _coat == null:
		_coat = ShaderMaterial.new()
		_coat.shader = load("res://scripts/beast.gdshader")
	return _coat

## A smooth body through `rings`: [middle, half width, half height, colour]. What faces `low` gets the colour `belly`.
static func loft(st: SurfaceTool, rings: Array, sides := 10, belly := Color.TRANSPARENT, low := Vector3.DOWN) -> void:
	var all := []
	var n := rings.size()
	for k in n:
		var d: Vector3 = ((rings[mini(k + 1, n - 1)][0] as Vector3) - rings[maxi(k - 1, 0)][0]).normalized()
		var side := Vector3.RIGHT
		if absf(d.x) > 0.8: side = Vector3.BACK      # a wing or a fin
		var up := side.cross(d).normalized()
		side = d.cross(up).normalized()
		var ring := []
		for i in sides:
			var a := (i + 0.5) * TAU / sides
			ring.append(rings[k][0] + side * cos(a) * float(rings[k][1]) + up * sin(a) * float(rings[k][2]))
		all.append(ring)
	for k in n - 1:
		var mid: Vector3 = (rings[k][0] + rings[k + 1][0]) * 0.5
		for i in sides:
			var j := (i + 1) % sides
			var m: Vector3 = (all[k][i] + all[k][j] + all[k + 1][i] + all[k + 1][j]) * 0.25
			var c: Color = rings[k][3]
			if c.a > 0.5:
				if belly.a > 0.0 and (m - mid).normalized().dot(low) > 0.55: c = belly
				c = c.lightened(0.05 * ((i * 7 + k * 5) % 3))
			BlastFx._face(st, [all[k][i], all[k][j], all[k + 1][j]], m - mid, c)
			BlastFx._face(st, [all[k][i], all[k + 1][j], all[k + 1][i]], m - mid, c)
	for k: int in [0, n - 1]:
		var c: Vector3 = rings[k][0]
		var out := c - (rings[1][0] if k == 0 else rings[n - 2][0]) as Vector3
		for i in sides: BlastFx._face(st, [c, all[k][i], all[k][(i + 1) % sides]], out, rings[k][3])

## A faceted boulder of size `s` around `x.origin`.
static func boulder(st: SurfaceTool, x: Transform3D, s: Vector3, col: Color, seed: int, sides := 7) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rings := []
	for k in 4:
		var w: float = [0.62, 1.0, 0.94, 0.5][k]
		var y: float = [-0.5, -0.16, 0.2, 0.5][k]
		var ring := []
		for i in sides:
			var a := (i + rng.randf_range(-0.22, 0.22)) / sides * TAU
			var q := Vector3(cos(a) * w, y * 2.0 + rng.randf_range(-0.07, 0.07), sin(a) * w) * rng.randf_range(0.92, 1.05)
			ring.append(x * (q * s * 0.5))
		rings.append(ring)
	var mid := x.origin
	for k in 3:
		for i in sides:
			var j := (i + 1) % sides
			var a: Vector3 = rings[k][i]
			var b: Vector3 = rings[k][j]
			var c: Vector3 = rings[k + 1][j]
			var d: Vector3 = rings[k + 1][i]
			var tint := col.lightened(rng.randf_range(0.0, 0.10)) if col.a > 0.5 else col
			BlastFx._face(st, [a, b, c], (a + b + c) / 3.0 - mid, tint)
			BlastFx._face(st, [a, c, d], (a + c + d) / 3.0 - mid, tint)
	for k: int in [0, 3]:
		var c := x * (Vector3(0, (-0.5 if k == 0 else 0.52) * s.y, 0))
		for i in sides:
			BlastFx._face(st, [c, rings[k][i], rings[k][(i + 1) % sides]], c - mid, col)

## A spike from `a` to `b`, `w` thick at the foot.
static func spike(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color, sides := 5) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.BACK).normalized()
	var ring := []
	for i in sides:
		ring.append(a + side.rotated(up, i * TAU / sides) * w * 0.5)
	for i in sides:
		var p: Vector3 = ring[i]
		var q: Vector3 = ring[(i + 1) % sides]
		BlastFx._face(st, [p, q, b], (p + q) * 0.5 - a, col.lightened(0.06 * (i % 2)) if col.a > 0.5 else col)

## A bone from the origin down to -Y * l becomes a transform that reaches from `a` to `b`.
static func along(a: Vector3, b: Vector3, front: Vector3) -> Transform3D:
	var y := (a - b).normalized()
	var x := y.cross(front).normalized() if absf(y.dot(front)) < 0.99 else Vector3.RIGHT
	return Transform3D(Basis(x, y, x.cross(y)), a)

## The knee of a leg from `h` to `f` with bones `l1` and `l2`, bent towards `out`.
static func knee(h: Vector3, f: Vector3, l1: float, l2: float, out: Vector3) -> Vector3:
	var d := f - h
	var l := clampf(d.length(), 0.5, l1 + l2 - 0.05)
	var n := d.normalized()
	var a := (l1 * l1 - l2 * l2 + l * l) / (2.0 * l)
	var o := (out - n * out.dot(n)).normalized()
	return h + n * a + o * sqrt(maxf(l1 * l1 - a * a, 0.0))

# ---------------------------------------------------------------- what they do to the town

## Hits whatever stands at `at`.
func smash(at: Vector3, r: float, power := 1.0) -> bool:
	var any := false
	scene.buildings.ensure(at, r * 0.5)
	for s: Structure in scene.towers.duplicate():
		if is_instance_valid(s) and s.reach(at) < r:
			s.explode(at, 520.0 * r * power, r * 1.5)
			any = true
	scene.trample(Vector3(at.x, City.height(at.x, at.z), at.z), r)
	scene.railway.blast(at, r * 0.8, scene.terrain.solid_at)
	if any:
		scene.sfx.play("concrete_break", at, 2.0, 0.8, 0.12)
		scene.fx.puff(at, 1.8, 10)
		if randf() < 0.12:
			scene._set_alight(at, r)
	return any

## The ground under one point: a foot goes into a hole, but not to the bottom of a deep one.
func ground(x: float, z: float) -> float:
	var y := City.height(x, z)
	for k in 7:
		if scene.terrain.solid_at(Vector3(x, y - k - 0.5, z)):
			return y - k
	return y - 7.0

## The next victim: a tall building that still stands, not too far and roughly ahead.
func prey(from: Vector3, ahead: Vector3, far: float, tried := []) -> City.Building:
	var best: City.Building
	var most_of := 0.0
	for b in City.buildings_near(from, far):
		if b.size().y < 9.0 or b.works >= Works.PIER or scene.buildings.site.has(b) or b in tried:
			continue
		if scene.buildings.real.has(b):
			var s: Structure = scene.buildings.real[b]
			if s.broken_count > s.links.size() * 0.3:
				continue
		var to := b.pos - from
		var v := b.size().y / (25.0 + to.length()) * (1.0 + 0.6 * ahead.dot(to.normalized()))
		if v > most_of:
			most_of = v
			best = b
	return best
