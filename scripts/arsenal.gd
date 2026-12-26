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
	["Dynamite", "Place as many as you like, then press F."]]
enum { SMALL, BIG, BUNKER, CLUSTER, RAID, FIRE, MISSILE, DYNAMITE }
const BOMBLET := 2.6
const STICK := 5.5               # one bomb of an air raid
const NAPALM := 3.0
const ROCKET := 6.0
const CHARGE := 5.0
const MAX_CHARGES := 20
const OLIVE := Color(0.22, 0.26, 0.24)
const YELLOW := Color(0.92, 0.72, 0.16)

signal placed(n: int)            # so many charges wait for F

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
	match w:
		SMALL, BIG, BUNKER:
			scene.drop(at, w)
		CLUSTER:
			_cluster(at)
		RAID:
			_raid(at, along)
		FIRE:
			fall(at, 0.9, NAPALM, func(): scene.burn(at, 15.0, 9))
		MISSILE:
			_missile(at, out, along)
		DYNAMITE:
			_charge(at, out)

static func bomb_mesh() -> ArrayMesh:
	return MeshUtil.cached("bomb", func(st: SurfaceTool):
		_shell(st, [Vector2(-1.0, -0.35), Vector2(0.7, -0.35), Vector2(1.2, 0.0), Vector2(0.7, 0.35), Vector2(-1.0, 0.35)], 0.35, OLIVE)
		MeshUtil.add_box(st, Vector3(0, 0, 0.3), Vector3(0.74, 0.74, 0.22), YELLOW)
		for a: float in [0.0, PI * 0.5]:
			MeshUtil.add_box(st, Vector3(0, 0, -1.2), Vector3(1.1, 0.06, 0.6), OLIVE, Basis(Vector3.BACK, a)))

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
func fall(at: Vector3, size: float, r: float, then := Callable(), from := 60.0, whoosh := true) -> void:
	scene.buildings.prepare(at, r)      # while it falls
	var b := MeshInstance3D.new()
	b.mesh = bomb_mesh()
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
		scene.detonate(at, r)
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
			get_tree().create_timer(0.03 + i * 0.09, false, true).timeout.connect(func(): fall(surface(p), 0.5, BOMBLET, Callable(), 28.0, false)))

func _raid(at: Vector3, along: Vector3) -> void:
	var plane := MeshInstance3D.new()
	plane.mesh = MeshUtil.cached("bomber", func(st: SurfaceTool):
		var g := Color(0.42, 0.47, 0.44)
		_shell(st, [Vector2(-9.0, 0.3), Vector2(-8.0, -0.6), Vector2(6.0, -1.0), Vector2(9.0, -0.3), Vector2(8.0, 0.8), Vector2(4.5, 1.2), Vector2(-8.0, 0.9)], 0.95, g)
		MeshUtil.add_box(st, Vector3(0, 0.95, 5.6), Vector3(1.5, 0.7, 2.0), Color(0.12, 0.17, 0.22))
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 6.2, 0.3, -0.6), Vector3(11.5, 0.3, 3.0), g.darkened(0.08), Basis(Vector3.UP, s * 0.28))
			MeshUtil.add_box(st, Vector3(s * 2.4, 0.3, -7.9), Vector3(4.4, 0.2, 1.6), g.darkened(0.08), Basis(Vector3.UP, s * 0.3))
			for x: float in [3.6, 7.0]:
				MeshUtil.add_box(st, Vector3(s * x, -0.35, 0.4 - x * 0.25), Vector3(0.9, 0.9, 2.8), Color(0.30, 0.33, 0.32))
			MeshUtil.add_box(st, Vector3(s * 9.6, 0.5, -2.6), Vector3(1.5, 0.06, 1.5), YELLOW)
		MeshUtil.add_box(st, Vector3(0, 2.2, -8.0), Vector3(0.25, 3.0, 1.9), g.darkened(0.15)))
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
				fall(surface(p), 1.2, STICK, Callable(), HIGH - 4.0, k == 0)
		return age * V > 640.0, 0.0])

func _missile(at: Vector3, out: Vector3, along: Vector3) -> void:
	scene.buildings.prepare(at, ROCKET)
	var m := MeshInstance3D.new()
	m.mesh = MeshUtil.cached("missile", func(st: SurfaceTool):
		_shell(st, [Vector2(-1.6, -0.2), Vector2(1.2, -0.2), Vector2(1.9, 0.0), Vector2(1.2, 0.2), Vector2(-1.6, 0.2)], 0.2, Color(0.90, 0.90, 0.88))
		MeshUtil.add_box(st, Vector3(0, 0, 0.7), Vector3(0.44, 0.44, 0.2), Color(0.85, 0.2, 0.15))
		for a: float in [0.0, PI * 0.5]:
			MeshUtil.add_box(st, Vector3(0, 0, -1.3), Vector3(1.2, 0.05, 0.5), Color(0.4, 0.42, 0.44), Basis(Vector3.BACK, a))
		MeshUtil.add_box(st, Vector3(0, 0, -1.9), Vector3(0.3, 0.3, 0.7), Color(1.0, 0.72, 0.25, 0.0)))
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
			scene.detonate(at - out * 0.6, ROCKET)
			return true
		return false, 0.0])

func _charge(at: Vector3, out: Vector3) -> void:
	if charges.size() >= MAX_CHARGES:
		return
	var n := MeshInstance3D.new()
	n.mesh = MeshUtil.cached("dynamite", func(st: SurfaceTool):
		for k in 5:
			MeshUtil.add_box(st, Vector3((k - 2) * 0.24, 0.14 + 0.2 * (k % 2), 0), Vector3(0.22, 0.22, 1.1), Color(0.80, 0.16, 0.13))
		MeshUtil.add_box(st, Vector3(0, 0.25, 0), Vector3(1.24, 0.5, 0.14), Color(0.14, 0.14, 0.15))
		MeshUtil.add_box(st, Vector3(0, 0.56, 0), Vector3(0.5, 0.2, 0.4), Color(0.2, 0.22, 0.24)))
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
			scene.detonate(p, CHARGE))

func _physics_process(dt: float) -> void:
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
