class_name Beast
extends Node3D
## What sleeps under the city (C30): the part all of them share. They wake when somebody digs down to them, come up and wreck
## the town until bombs or the army have had enough of them. Then they lie there until the cleaners have cut them up (war.gd).
## The two kinds are Brute (four legs) and Worm.

enum { ASLEEP, WAKING, RISING, HUNT, DYING, DEAD }
const DARK := Color(0.20, 0.20, 0.24)
const GLOW := Color(1.0, 0.45, 0.10, 0.0)      # alpha 0: it shines

signal died(b: Beast)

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
	scene.sfx.play("beast_roar", home, 4.0, 0.7 * tone, 1.0)
	scene.response.say(Lang.t("Seismographs go wild: something is moving under the city"), "beast", 4.0)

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
		state = DYING
		age = 0.0
		roar(0.6)
		fall()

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
	scene.sfx.play("beast_roar", middle(), 6.0, pitch * tone, 0.5)
	scene.add_trauma(0.25 * near())

## How close the player's eye is: 1 right there, 0.1 far off.
func near() -> float:
	return clampf(150.0 / maxf(middle().distance_to(scene.cam.global_position), 1.0), 0.1, 1.0)

## What lies there afterwards, piece by piece.
func parts() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for b in bodies:
		if is_instance_valid(b):
			out.append(b)
	return out

func _physics_process(dt: float) -> void:
	if state == ASLEEP:
		return
	age += dt
	live(dt)

func live(_dt: float) -> void:
	pass

func dead() -> void:
	state = DEAD
	age = 0.0
	died.emit(self)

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
	mi.material_override = MeshUtil.indoor_material()
	under.add_child(mi)
	return mi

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
func prey(from: Vector3, ahead: Vector3, far: float) -> City.Building:
	var best: City.Building
	var most_of := 0.0
	for b in City.buildings_near(from, far):
		if b.size().y < 9.0 or b.works >= Works.PIER or scene.buildings.site.has(b):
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
