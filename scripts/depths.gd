class_name Depths
extends Node3D
## What nobody in the city knows (C30): beasts asleep far below the streets. The birds know. Gulls and pigeons wander from place
## to place, but over a lair a flock of crows circles all day long, always over the same spot.

const LAIRS := 3
const SLEEP := -45.0             # the roof of a lair is a few metres above this
const FLOCK := 13                # crows over a lair
const STRAY := 54                # other birds, in flocks of nine

class Lair:
	var at := Vector3.ZERO
	var beast: Beast
	var fled := 0.0              # the crows are frightened off
	var heard := false

signal woken(b: Beast)

var scene: Node3D
var lairs: Array[Lair] = []
var beasts: Array[Beast] = []    # those that are awake or dead
var rng := RandomNumberGenerator.new()
var _birds: MultiMesh
var _p: Array[Vector3] = []
var _v: Array[Vector3] = []
var _goals: Array[Vector3] = []  # of the stray flocks
var _t := 0.0

func setup(seed := 0) -> void:
	if seed > 0:
		rng.seed = seed
	else:
		rng.randomize()
	var kinds := [0, 1, 0]
	for i in LAIRS:
		var l := Lair.new()
		for k in 60:             # under a street or a yard, away from the metro and from each other
			var q := Vector3(rng.randf_range(-250, 250), 0, rng.randf_range(-250, 250))
			if absf(q.x) < 34.0 or lairs.any(func(o): return o.at.distance_to(q) < 150.0) or City.building_at(q.x, q.z, 2.0) != null or Railway.blocked(q.x, q.z, 8.0):
				continue
			l.at = q
			break
		if l.at == Vector3.ZERO:
			continue
		l.beast = Worm.new() if kinds[i] == 1 else Brute.new()
		if i == 2:
			l.beast.name_key = "Crystal-back titan"
			l.beast.skin = Color(0.26, 0.34, 0.42)
			l.beast.glow = Color(0.30, 0.85, 1.0, 0.0)
			l.beast.tone = 0.88
		l.beast.scene = scene
		l.beast.home = Vector3(l.at.x, City.height(l.at.x, l.at.z) + SLEEP, l.at.z)
		lairs.append(l)
	_flock()

## So many birds: crows first, a flock to a lair, then the others.
func _flock() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshUtil.add_box(st, Vector3(0, 0, 0), Vector3(0.16, 0.18, 0.62), Color.WHITE)
	MeshUtil.add_box(st, Vector3(0, 0.05, -0.40), Vector3(0.13, 0.14, 0.22), Color.WHITE)
	MeshUtil.add_box(st, Vector3(0, 0, 0.42), Vector3(0.2, 0.03, 0.28), Color.WHITE)
	for s: float in [-1.0, 1.0]:
		MeshUtil.add_box(st, Vector3(s * 0.42, 0.04, -0.03), Vector3(0.66, 0.03, 0.36), Color.WHITE)
		MeshUtil.add_box(st, Vector3(s * 0.92, 0.04, 0.05), Vector3(0.36, 0.03, 0.24), Color.WHITE)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/birdflock.gdshader")
	st.set_material(m)
	_birds = MultiMesh.new()
	_birds.transform_format = MultiMesh.TRANSFORM_3D
	_birds.use_colors = true
	_birds.use_custom_data = true
	_birds.mesh = st.commit()
	_birds.instance_count = lairs.size() * FLOCK + STRAY
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _birds
	mi.custom_aabb = AABB(Vector3(-1200, -10, -1200), Vector3(2400, 300, 2400))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	for i in _birds.instance_count:
		var lair := i / FLOCK
		var crow := lair < lairs.size()
		var at := lairs[lair].at + Vector3(0, 75, 0) if crow else Vector3(rng.randf_range(-300, 300), 40, rng.randf_range(-300, 300))
		_p.append(at + Vector3(rng.randf_range(-20, 20), rng.randf_range(-6, 6), rng.randf_range(-20, 20)))
		_v.append(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * 9.0)
		_birds.set_instance_color(i, Color(0.09, 0.09, 0.12) if crow else [Color(0.93, 0.94, 0.95), Color(0.62, 0.66, 0.72)][(i / 9) % 2])
		_birds.set_instance_custom_data(i, Color(rng.randf() * TAU, 1.0, rng.randf(), 0))
	for i in STRAY / 9:
		_goals.append(Vector3(rng.randf_range(-300, 300), rng.randf_range(24, 55), rng.randf_range(-300, 300)))

func _process(dt: float) -> void:
	_t += dt
	dt = minf(dt, 0.05)
	var crows := lairs.size() * FLOCK
	for i in _p.size():
		var want: Vector3
		var p := _p[i]
		if i < crows:
			var l := lairs[i / FLOCK]
			var r := 15.0 + (i % FLOCK) * 1.5
			var off := Vector3(p.x - l.at.x, 0, p.z - l.at.z)
			var d := maxf(off.length(), 0.1)
			var n := off / d
			if l.fled > 0.0:     # up and away
				want = (n * 1.0 + Vector3(0, 0.25, 0)) * 17.0
				if d > 260.0:
					want = Vector3(-n.z, 0, n.x) * 10.0
			else:
				var high := 62.0 + 3.2 * (i % FLOCK) + sin(_t * 0.4 + i) * 4.0
				want = Vector3(-n.z, 0, n.x) * 9.5 + n * (r - d) * 0.6 + Vector3(0, (high - p.y) * 0.4, 0)
		else:
			var g := (i - crows) / 9
			var to := _goals[g] + Vector3(sin(i * 2.4) * 6.0, cos(i * 1.7) * 3.0, cos(i * 2.4) * 6.0) - p
			want = to.normalized() * 11.0
			if i % 9 == 0 and to.length() < 14.0:
				_goals[g] = Vector3(randf_range(-420, 420), randf_range(22, 60), randf_range(-420, 420))
		_v[i] = _v[i].lerp(want.limit_length(19.0), 1.0 - exp(-1.4 * dt))
		_p[i] = p + _v[i] * dt
		var v := _v[i]
		if v.length_squared() > 0.1:
			_birds.set_instance_transform(i, Transform3D(Basis.looking_at(v).scaled(Vector3.ONE * 1.7), _p[i]))
	for l in lairs:
		l.fled = maxf(l.fled - dt, 0.0) if l.beast.state == Beast.ASLEEP else 1.0

## A new hole. Close to a lair but not close enough: something growls. Close enough: it wakes.
func dug(c: Vector3, r: float) -> void:
	for l in lairs:
		if l.beast.state != Beast.ASLEEP:
			continue
		var flat := Vector2(c.x - l.at.x, c.z - l.at.z).length()
		if flat < 90.0:
			l.fled = maxf(l.fled, 14.0)      # the bang drives the crows off; they come back
		var deep := c.y - r * DigTerrain.DEPTH - (l.beast.home.y + 9.0)
		if flat < r + 13.0 and deep < 3.0:
			_wake(l)
		elif flat < 45.0 and deep < 32.0 and not l.heard:
			l.heard = true
			scene.sfx.play("beast_roar", Vector3(l.at.x, -10, l.at.z), -5.0, 0.55 * l.beast.tone, 2.0)
			scene.add_trauma(0.35)
			scene.response.say(Lang.f("People at %s report a growl from deep below", [Lang.place(l.at)]), "growl", 10.0)

func _wake(l: Lair) -> void:
	add_child(l.beast)
	l.beast.visible = false
	l.beast.build()
	beasts.append(l.beast)
	l.beast.wake()
	woken.emit(l.beast)

## For tests and pictures.
func wake_one(i: int, at := Vector3.INF) -> Beast:
	var l := lairs[i]
	if at != Vector3.INF:
		l.at = at
		l.beast.home = Vector3(at.x, City.height(at.x, at.z) + SLEEP, at.z)
	if l.beast.state == Beast.ASLEEP:
		_wake(l)
	return l.beast
