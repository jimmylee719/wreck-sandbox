class_name Swarm
extends Node3D
## A hundred rats, or a hundred things from another world (C31); more can be let loose on top of them, wave after wave. Each of them looks where it goes, keeps off the others and
## decides for itself: rats run along walls, in at doors and out at others; aliens go for people, climb the towers and jump down.
## All of them are one MultiMesh; each thinks a few times a second and moves in between.

enum { RATS, ALIENS }
enum { OUT, RUN, CLIMB, ROOF, FALL, INSIDE, LEAVE, GONE }
const CELL := 3.0
const THINK := 12                # ticks between two thoughts
const WAVE := 100
const ROOM := 1000               # more than ten waves at a time do not fit into the streets

signal over(s: Swarm)

var scene: Node3D
var kind := RATS
var many := 0                    # places taken, those who have gone home too
var at := Vector3.ZERO           # where they come from
var name_key := ""
var most := 0.0
var health := 0.0             # how many are left
var lead := Vector3.INF          # the piper: rats go where he goes
var caught := 0
var age := 0.0
var bumped := 0                  # people knocked over
var _from := PackedVector3Array()
var _tough := PackedByteArray()          # bullets it takes before it has had enough
var _pos := PackedVector3Array()
var _dir := PackedVector3Array()
var _up := PackedVector3Array()
var _speed := PackedFloat32Array()
var _time := PackedFloat32Array()        # until something changes
var _fall := PackedFloat32Array()
var _state := PackedByteArray()
var _house: Array = []           # the building it is on or in
var _goal := PackedVector3Array()
var _after := PackedByteArray()  # 1: it runs after somebody, and does not climb the next wall on the way
var _how := PackedByteArray()    # how it leaves: 0 home (a hole, a bubble), 1 swims
var _mm: MultiMesh
var _aid: MultiMesh              # bubbles for the aliens, rubber rings for the rats
var _cells := {}
var _packs: Array = []           # [middle, how many, one of them]
var _tick := 0
var _breaks := 0.0
var _loop: Node

func start() -> void:
	name_key = "Rats" if kind == RATS else "Alien swarm"
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = rat_mesh() if kind == RATS else alien_mesh()
	_mm.instance_count = ROOM
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.custom_aabb = AABB(Vector3(-1200, -70, -1200), Vector3(2400, 300, 2400))
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if kind == RATS:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_aid = MultiMesh.new()
	_aid.transform_format = MultiMesh.TRANSFORM_3D
	_aid.mesh = _ring() if kind == RATS else _bubble()
	_aid.instance_count = ROOM
	_aid.visible_instance_count = 0
	var ai := MultiMeshInstance3D.new()
	ai.multimesh = _aid
	ai.custom_aabb = mi.custom_aabb
	ai.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ai.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ai)
	if scene.sfx.has("rats_loop") and kind == RATS:
		_loop = Node3D.new()
		add_child(_loop)
		scene.sfx.make_loop("rats_loop", _loop, -6.0)

## Another wave comes out at `p`. Returns how many there was room for.
func pour(p: Vector3, n := WAVE) -> int:
	at = p
	var got := 0
	var i := 0
	while got < n:
		while i < many and _state[i] != GONE: i += 1
		if i >= ROOM: break
		if i == many:
			many += 1
			for l in [_from, _pos, _dir, _up, _goal]: l.append(Vector3.ZERO)
			for l in [_speed, _time, _fall]: l.append(0.0)
			for l in [_state, _how, _tough, _after]: l.append(0)
			_house.append(null)
		var a := randf() * TAU
		_from[i] = p
		_pos[i] = p + Vector3(0, -1.0, 0)
		_dir[i] = Vector3(cos(a), 0, sin(a))
		_up[i] = Vector3.UP
		_speed[i] = randf_range(4.2, 6.2) if kind == RATS else randf_range(5.0, 7.5)
		_time[i] = got * (3.0 if kind == RATS else 2.5) / n
		_fall[i] = 0.0
		_state[i] = OUT
		_how[i] = 0
		_after[i] = 0
		_tough[i] = 1 if kind == RATS else 3
		_house[i] = null
		_goal[i] = Vector3.INF
		_mm.set_instance_transform(i, NOWHERE)
		_mm.set_instance_custom_data(i, Color(randf() * TAU, 1, 0, 0))
		_aid.set_instance_transform(i, NOWHERE)
		got += 1
	_mm.visible_instance_count = many
	_aid.visible_instance_count = many
	health += got
	most = maxf(health, most if health > got else 0.0)
	return got

const NOWHERE := Transform3D(Vector3(0.001, 0, 0), Vector3(0, 0.001, 0), Vector3(0, 0, 0.001), Vector3(0, -90, 0))

static func _bubble() -> Mesh:
	var m := SphereMesh.new()
	m.radius = 1.15
	m.height = 2.3
	m.radial_segments = 14
	m.rings = 7
	var c := StandardMaterial3D.new()
	c.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	c.albedo_color = Color(0.55, 0.95, 1.0, 0.26)
	c.roughness = 0.05
	c.rim_enabled = true
	c.rim = 1.0
	c.emission_enabled = true
	c.emission = Color(0.20, 0.55, 0.65)
	c.emission_energy_multiplier = 0.5
	m.material = c
	return m

static func _ring() -> Mesh:
	var m := TorusMesh.new()
	m.inner_radius = 0.20
	m.outer_radius = 0.42
	m.rings = 12
	m.ring_segments = 6
	var c := StandardMaterial3D.new()
	c.albedo_color = Color(1.0, 0.45, 0.35)
	m.material = c
	return m

static func _material(leg: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/swarm.gdshader")
	m.set_shader_parameter("leg", leg)
	return m

static func _mesh(leg: float, f: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	f.call(st, func(limb: float, phase: float, c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY):
		st.set_uv(Vector2(limb, phase))
		MeshUtil.add_box(st, c, s, col, b))
	st.set_material(_material(leg))
	return st.commit()

static func rat_mesh() -> ArrayMesh:
	return _mesh(0.9, func(_st, box: Callable):
		var c := Color(0.36, 0.31, 0.29)
		var pink := Color(0.86, 0.60, 0.58)
		box.call(0.0, 0.0, Vector3(0, 0.22, 0.10), Vector3(0.28, 0.27, 0.42), c)
		box.call(0.0, 0.0, Vector3(0, 0.20, -0.18), Vector3(0.23, 0.22, 0.28), c.lightened(0.05))
		box.call(0.0, 0.0, Vector3(0, 0.21, -0.41), Vector3(0.16, 0.16, 0.24), c.lightened(0.09))
		box.call(0.0, 0.0, Vector3(0, 0.18, -0.55), Vector3(0.07, 0.06, 0.05), pink)
		box.call(0.0, 0.0, Vector3(0, 0.11, 0.05), Vector3(0.20, 0.06, 0.50), Color(0.62, 0.57, 0.53))
		for s: float in [-1.0, 1.0]:
			box.call(0.0, 0.0, Vector3(s * 0.09, 0.34, -0.31), Vector3(0.10, 0.11, 0.04), pink)
			box.call(0.0, 0.0, Vector3(s * 0.085, 0.25, -0.46), Vector3(0.03, 0.04, 0.04), Color(0.04, 0.04, 0.05))
			for z: float in [-0.18, 0.20]:
				box.call(s * 0.3, (0.0 if s * z > 0.0 else PI), Vector3(s * 0.11, 0.05, z), Vector3(0.07, 0.12, 0.10), pink)
		box.call(0.0, 0.0, Vector3(0, 0.16, 0.46), Vector3(0.05, 0.05, 0.36), pink, Basis(Vector3.RIGHT, 0.25))
		box.call(0.0, 0.0, Vector3(0, 0.10, 0.78), Vector3(0.035, 0.035, 0.34), pink, Basis(Vector3.RIGHT, 0.08)))

static func alien_mesh() -> ArrayMesh:
	return _mesh(1.0, func(st, box: Callable):
		var c := Color(0.13, 0.14, 0.19)
		var t := Color(0.10, 0.85, 0.72, 0.0)
		box.call(0.0, 0.0, Vector3(0, 0.72, 0.46), Vector3(0.62, 0.52, 0.86), c, Basis(Vector3.RIGHT, 0.22))
		box.call(0.0, 0.0, Vector3(0, 0.90, 0.95), Vector3(0.40, 0.36, 0.5), c.lightened(0.06), Basis(Vector3.RIGHT, 0.5))
		box.call(0.0, 0.0, Vector3(0, 0.70, -0.22), Vector3(0.48, 0.42, 0.62), c.lightened(0.05))
		box.call(0.0, 0.0, Vector3(0, 0.86, -0.72), Vector3(0.40, 0.34, 0.74), c.lightened(0.10), Basis(Vector3.RIGHT, 0.15))
		box.call(0.0, 0.0, Vector3(0, 1.02, -0.36), Vector3(0.30, 0.22, 0.9), c, Basis(Vector3.RIGHT, -0.30))
		box.call(0.0, 0.0, Vector3(0, 0.68, -0.92), Vector3(0.26, 0.10, 0.44), Color(0.85, 0.86, 0.80))
		for z: float in [0.12, 0.46, 0.80]:
			box.call(0.0, 0.0, Vector3(0, 0.97 + z * 0.12, z), Vector3(0.16, 0.12, 0.18), t)
		for s: float in [-1.0, 1.0]:
			box.call(0.0, 0.0, Vector3(s * 0.19, 0.93, -0.92), Vector3(0.07, 0.09, 0.24), t)
			for k in 3:
				var z := -0.32 + k * 0.40
				var ph := (0.0 if (k % 2 == 0) == (s > 0.0) else PI)
				st.set_uv(Vector2(s, ph))
				box.call(s * 0.6, ph, Vector3(s * 0.56, 0.86, z), Vector3(0.66, 0.11, 0.13), c.lightened(0.05), Basis(Vector3.BACK, s * 0.42))
				box.call(s, ph, Vector3(s * 0.92, 0.48, z - 0.05), Vector3(0.10, 1.02, 0.11), c.lightened(0.12), Basis(Vector3.BACK, s * 0.16))
			box.call(0.0, 0.0, Vector3(s * 0.20, 0.55, -0.72), Vector3(0.10, 0.10, 0.62), c.lightened(0.14), Basis(Vector3.UP, s * 0.2)))

# ---------------------------------------------------------------- for those who fight them

func alive() -> bool:
	return health > 0.0

func middle() -> Vector3:
	return _packs[0][0] if not _packs.is_empty() else at

## The best place to shoot at from here: many of them, not far.
func aim(from: Vector3) -> Vector3:
	var best := Vector3.INF
	var most_of := 0.0
	for p in _packs:
		var v: float = p[1] / (30.0 + (p[0] as Vector3).distance_to(from))
		if v > most_of:
			most_of = v
			best = _pos[p[2]] + Vector3(0, 0.6, 0)
	return best

## The nearest one within `r`, or -1.
func nearest(p: Vector3, r: float) -> int:
	var best := -1
	var d := r * r
	for i in range(randi() % 3, many, 3):
		if _state[i] < INSIDE and _state[i] != OUT and _pos[i].distance_squared_to(p) < d:
			d = _pos[i].distance_squared_to(p)
			best = i
	return best

func hit(p: Vector3, r: float, power: float) -> void:
	var some := 1 if power < 5.0 else many      # a bullet stops in the first
	var reach := r * 1.25 if power >= 5.0 else r
	for i in many:
		if _state[i] < INSIDE and _state[i] != OUT and _pos[i].distance_squared_to(p) < reach * reach:
			some -= 1
			if power < 5.0 and _tough[i] > 1:
				_tough[i] -= 1
				_dir[i] = -_dir[i] if _state[i] == RUN else _dir[i]
			else:
				_send(i, (_pos[i] - p).normalized() * minf(power * 0.25, 9.0) if power >= 5.0 else Vector3.ZERO)
			if some <= 0:
				return

## It has had enough. Rats dive into a hole, aliens float home in a bubble; `swims`: out to sea on a rubber ring.
func _send(i: int, push := Vector3.ZERO, swims := false) -> void:
	if _state[i] >= LEAVE:
		return
	_state[i] = LEAVE
	_how[i] = 1 if swims else 0
	_time[i] = randf_range(7.0, 9.0) if swims else (randf_range(2.0, 2.8) if kind == RATS else randf_range(6.5, 8.0))
	_fall[i] = push.y + 3.0 if push != Vector3.ZERO else 3.0      # a jump, at least
	_dir[i] = Vector3(push.x, 0, push.z)
	if swims:
		_dir[i] = Vector3(_pos[i].x, 0, _pos[i].z).normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5)) * 5.0
	health -= 1.0
	if health <= 0.0:
		over.emit(self)

func _go_home(i: int, h: float) -> void:
	var t := _time[i]
	if _how[i] == 1:             # paddles away; at the end it is too far off to be seen
		_pos[i] += _dir[i] * h
		_pos[i].y = City.SEA_Y + 0.05 + 0.06 * sin(t * 4.0 + i) - maxf(1.0 - t, 0.0) * 1.2
		_aid.set_instance_transform(i, Transform3D(Basis(), _pos[i] + Vector3(0, 0.12, 0)))
	elif kind == ALIENS and t < 5.4:
		_fall[i] = move_toward(maxf(_fall[i], 0.0), 9.0, 3.5 * h)
		_pos[i] += Vector3(sin(t * 1.7 + i), _fall[i], cos(t * 1.4 + i)) * h
		var s := smoothstep(5.4, 4.9, t)
		_aid.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(1.0 + 0.06 * sin(t * 6.0), 1.0 - 0.06 * sin(t * 6.0), 1.0) * s), _pos[i] + Vector3(0, 0.6, 0)))
	elif kind == RATS and t < 0.7:      # head first into the ground
		if t + h >= 0.7 and i % 5 == 0:
			scene.fx.puff(_pos[i], 0.5, 4)
		_dir[i] = Vector3.ZERO
		_pos[i].y -= 1.1 * h
	else:
		_fall[i] -= Matter.G * h
		_pos[i] += _dir[i] * h + Vector3(0, _fall[i] * h, 0)
		var low := _floor(_pos[i])
		if _pos[i].y < low:
			_pos[i].y = low
			_fall[i] = 0.0
			_dir[i] *= 0.6
	if t <= 0.0:
		if kind == ALIENS and i % 6 == 0:
			scene.fx.puff(_pos[i], 0.6, 4)
		_state[i] = GONE
		_mm.set_instance_transform(i, NOWHERE)
		_aid.set_instance_transform(i, NOWHERE)

# ---------------------------------------------------------------- every tick

func _physics_process(dt: float) -> void:
	age += dt
	_tick += 1
	if _tick % 10 == 1:
		_sort()
	if health <= 0.0 and age > 5.0 and _state.count(LEAVE) == 0:
		queue_free()
		return
	var by := 1 if health < 450.0 else 2      # a really big crowd: every other one, in turn
	var h := dt * by
	for i in range(_tick % by, many, by):
		var s := _state[i]
		if s == GONE:
			continue
		_time[i] -= h
		if (_tick / by + i / by) % (THINK / by) == 0 and s >= RUN and s <= ROOF:
			_think(i)
			s = _state[i]
		match s:
			OUT:
				if _time[i] <= 0.0:
					_state[i] = RUN
					_pos[i] = _from[i] + _dir[i] * randf_range(0.2, 1.6)
					_time[i] = randf_range(2, 5)
				continue
			RUN, ROOF:
				_pos[i] += _dir[i] * _speed[i] * h
			CLIMB:
				_pos[i].y += _speed[i] * 0.7 * h
				if _pos[i].y > _house[i].size().y + _house[i].pos.y:      # over the edge
					_state[i] = ROOF
					_pos[i] -= _up[i] * 1.0
					_dir[i] = -_up[i]
					_up[i] = Vector3.UP
					_time[i] = randf_range(4, 14)
			FALL:
				_fall[i] -= Matter.G * h
				_pos[i] += _dir[i] * _speed[i] * 0.6 * h + Vector3(0, _fall[i] * h, 0)
				_land(i)
			INSIDE:
				if _time[i] <= 0.0:
					_come_out(i)
				else:
					continue
			LEAVE:
				_go_home(i, h)
				if _state[i] == GONE:
					continue
		_draw(i, h)
	if _tick % 6 == 0:
		_people()
	if _tick % 15 == 0:
		_cars()
	if _loop and not _packs.is_empty():
		_loop.global_position = _packs[0][0]

func _draw(i: int, h: float) -> void:
	var s := _state[i]
	var c := _mm.get_instance_custom_data(i)
	var f := _dir[i]
	var u := _up[i]
	if s == CLIMB:
		f = Vector3.UP
	if s == LEAVE:               # legs going like mad
		c.r += 11.0 * h
		var a := _time[i] * (1.3 if kind == ALIENS else 7.0) + i
		f = Vector3(sin(a), 0, cos(a))
		if _how[i] == 1:
			f = _dir[i].normalized()
		elif kind == RATS and _time[i] < 0.7:
			u = f
			f = Vector3.DOWN
		elif absf(_fall[i]) > 0.5:      # head over heels
			var b := Basis(f.cross(Vector3.UP), a * 0.8)
			f = b * f
			u = b * Vector3.UP
	elif f.length_squared() < 0.01:
		f = Vector3.FORWARD
	else:
		c.r += _speed[i] * h * (9.0 if kind == RATS else 4.2)
	var x := f.cross(u).normalized()
	var k := 1.25 if kind == RATS else 1.2
	_mm.set_instance_custom_data(i, c)
	_mm.set_instance_transform(i, Transform3D(Basis(x * k, u * k, -f * k), _pos[i]))

func _key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

## Who is where, and where most of them are.
func _sort() -> void:
	_cells.clear()
	var big := {}
	for i in many:
		if _state[i] == OUT or _state[i] >= INSIDE:
			continue
		var k := _key(_pos[i])
		if _cells.has(k):
			_cells[k].append(i)
		else:
			_cells[k] = [i]
		var b := Vector2i(floori(_pos[i].x / 14.0), floori(_pos[i].z / 14.0))
		if big.has(b):
			big[b][0] += _pos[i]
			big[b][1] += 1
			if randi() % big[b][1] == 0:
				big[b][2] = i
		else:
			big[b] = [_pos[i], 1, i]
	_packs = big.values().map(func(q): return [q[0] / q[1], q[1], q[2]])
	_packs.sort_custom(func(a, b): return a[1] > b[1])

func _floor(p: Vector3) -> float:
	var y := City.height(p.x, p.z)
	if not scene.terrain.dug_at(p):
		return y
	for k in 62:
		if scene.terrain.solid_at(Vector3(p.x, y - k - 0.5, p.z)):
			return y - k
	return y - 60.0

func _land(i: int) -> void:
	var p := _pos[i]
	var low := _floor(p)
	if p.y < low:
		_pos[i].y = low
		_fall[i] = 0.0
		_state[i] = RUN
		_house[i] = null
		if City.building_at(p.x, p.z, 0.3) != null:
			_pos[i] += _dir[i] * 2.0

func _ruin(b: City.Building) -> bool:
	return scene.buildings.site.has(b) or scene.buildings.real.has(b) and (scene.buildings.real[b] as Structure).broken_count > 25

func _think(i: int) -> void:
	var p := _pos[i]
	if _state[i] == CLIMB:
		if _ruin(_house[i]):
			_state[i] = FALL
			_dir[i] = _up[i]
			_up[i] = Vector3.UP
		elif randf() < 0.004:
			_break(p - _up[i] * 0.5)
		return
	if _state[i] == ROOF:
		var r: Rect2 = _house[i].rect(-0.6)
		if _time[i] < 0.0 or _ruin(_house[i]):      # down again: a jump
			if not r.has_point(Vector2(p.x, p.z)) or _ruin(_house[i]):
				_state[i] = FALL
				_fall[i] = 3.0
			return
		if not r.has_point(Vector2(p.x + _dir[i].x, p.z + _dir[i].z)):
			_dir[i] = Vector3(_house[i].pos.x - p.x, 0, _house[i].pos.z - p.z).normalized().rotated(Vector3.UP, randf_range(-0.9, 0.9))
		return
	var low := _floor(p)
	if low < p.y - 1.2:
		_state[i] = FALL
		return
	_pos[i].y = low
	var shore := Land.shore(p.x, p.z)
	if shore > 1.5:
		if lead != Vector3.INF and shore > 4.0:      # the piper has done it
			_send(i, Vector3.ZERO, true)
			caught += 1
			return
	var want := _dir[i]
	if lead != Vector3.INF and p.distance_to(lead) < 210.0:
		want = (lead - p).normalized() * 1.2 + _dir[i] * 0.3
	elif _goal[i] != Vector3.INF:
		want = _dir[i] * 0.5 + (_goal[i] - p).normalized()
		if p.distance_squared_to(_goal[i]) < (1.0 if kind == ALIENS else 9.0) or _time[i] < 0.0:
			_goal[i] = Vector3.INF
			_time[i] = 0.0 if _after[i] else randf_range(1.0, 5.0)      # looks again at once where he has gone
	elif _time[i] < 0.0:
		_choose(i)
	if shore > -8.0 and lead == Vector3.INF:
		want = -p.normalized()
		_goal[i] = Vector3.INF
	# keep off the next one
	var k := _key(p)
	if _cells.has(k):
		var c: Array = _cells[k]
		for n in mini(4, c.size()):
			var o: int = c[randi() % c.size()]
			var d := p - _pos[o]
			var l := d.length_squared()
			if o != i and l < 1.6 and l > 0.0001:
				want += d / l * 0.35
	want.y = 0.0
	want = want.normalized().rotated(Vector3.UP, randf_range(-0.25, 0.25))
	# a wall
	var next := p + want * 1.6
	var b := City.building_at(next.x, next.z, 0.25)
	if b != null and not _ruin(b):
		var r := b.rect(0.12 if kind == RATS else 0.05)
		var l := p.x - r.position.x
		var side := Vector3.LEFT
		if r.end.x - p.x < l:
			l = r.end.x - p.x
			side = Vector3.RIGHT
		if p.z - r.position.y < l:
			l = p.z - r.position.y
			side = Vector3.FORWARD
		if r.end.y - p.z < l:
			side = Vector3.BACK
		if kind == ALIENS and randf() < (0.03 if _after[i] else 0.30) and b.works < Works.PIER:
			_state[i] = CLIMB
			_house[i] = b
			_up[i] = side
			_dir[i] = -side
			if side.x != 0.0:
				_pos[i].x = r.end.x if side.x > 0.0 else r.position.x
			else:
				_pos[i].z = r.end.y if side.z > 0.0 else r.position.y
			return
		if kind == RATS and b.out != Vector3.ZERO and p.distance_to(b.door) < 4.0 and randf() < 0.5:
			_state[i] = INSIDE
			_house[i] = b
			_time[i] = randf_range(6, 25)
			_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), at))
			return
		want -= side * want.dot(side)      # along the wall
		want = (want + side * 0.15).normalized() if want.length() > 0.1 else Vector3(side.z, 0, side.x) * (1.0 if i % 2 else -1.0)
	_dir[i] = want

## Somebody on foot not far away. Looks at a few of them only.
func _prey(from: Vector3) -> Vector3:
	var list: Array = scene.people.list
	var best := Vector3.INF
	var near := 90.0 * 90.0      # they have all run by the time it gets there
	for n in mini(list.size(), 60):
		var p: People.Person = list[randi() % list.size()]
		var d := p.pos.distance_squared_to(from)
		if d < near and p.node.visible and p.floor_y > -2.0 and p.state in [People.WALK, People.WAIT, People.LANE, People.WATCH, People.REACT, People.RUN, People.PLAY]:
			near = d
			best = p.pos
	return best

## Where to next?
func _choose(i: int) -> void:
	_after[i] = 0
	if kind == ALIENS and randf() < 0.6:      # after somebody: a hundred of them are not many in a whole town
		var q := _prey(_pos[i])
		if q != Vector3.INF:
			_goal[i] = q
			_time[i] = 2.0
			_after[i] = 1
			return
	_time[i] = randf_range(4, 12)
	var p := _pos[i]
	if kind == ALIENS:
		if randf() < 0.65:
			for k in 6:
				var q: People.Person = scene.people.list[randi() % scene.people.list.size()]
				if q.node.visible and q.floor_y > -2.0 and q.pos.distance_to(p) < 80.0:
					_goal[i] = q.pos
					return
		var b := City.buildings_near(p, 40.0)
		if not b.is_empty():
			_goal[i] = b.pick_random().pos
			return
	elif randf() < 0.45:         # something to eat behind that door
		var b := City.buildings_near(p, 45.0).filter(func(q): return q.out != Vector3.ZERO)
		if not b.is_empty():
			_goal[i] = b.pick_random().door
			return
	var a := randf() * TAU
	_goal[i] = p + Vector3(cos(a), 0, sin(a)) * randf_range(20, 60)

func _come_out(i: int) -> void:
	var near := City.buildings_near(_house[i].pos, 50.0).filter(func(q): return q.out != Vector3.ZERO and not _ruin(q))
	if near.is_empty():
		_time[i] = 5.0
		return
	var b: City.Building = near.pick_random()
	_pos[i] = b.door + b.out * 0.8
	_dir[i] = b.out
	_state[i] = RUN
	_time[i] = randf_range(2, 6)

func _break(p: Vector3) -> void:
	if scene.t < _breaks:
		return
	_breaks = scene.t + 0.7
	scene.buildings.ensure(p, 0.4)
	for s: Structure in scene.towers:
		if is_instance_valid(s) and s.reach(p) < 1.0:
			s.explode(p, 700.0, 2.2)
			scene.sfx.play("glass_shatter", p, -6.0, 1.1, 0.3)
			break
	scene.sfx.play("alien_screech", p, -4.0, 1.0, 1.2, 0.2)

## People run; whoever is reached goes down.
func _people() -> void:
	for p in scene.people.list:
		if not p.node.visible or p.state in [People.FLY, People.RISE, People.HURT, People.CARRIED, People.ABOARD, People.AWAY, People.IDLE] or p.floor_y < -2.0:
			continue
		if _cells.has(_key(p.pos)):
			var o := -1
			for n: int in _cells[_key(p.pos)]:      # not the one that sits on the wall above him
				if absf(_pos[n].y - p.floor_y) < 2.0:
					o = n
					break
			if o < 0:
				continue
			p.fear = _pos[o]
			if kind == ALIENS and randf() < 0.30:
				bumped += 1
				scene.people._throw(p, Vector3(randf_range(-2, 2), 3.0, randf_range(-2, 2)))
				p.harm = not p.duty
				scene.people.scream.emit(p.pos)
				continue
		if (scene.people.clock - p.speed) * 10.0 - floorf((scene.people.clock - p.speed) * 10.0) > 0.35:
			continue
		for d: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i.ZERO]:
			if _cells.has(_key(p.pos) + d) and p.state in [People.WALK, People.WAIT, People.LANE, People.WATCH, People.REACT, People.RUN, People.PLAY]:
				p.fear = _pos[_cells[_key(p.pos) + d][0]]
				p.fear.y = 0.0
				if p.state != People.RUN:
					p.state = People.RUN
					if randf() < 0.3:
						scene.people.scream.emit(p.pos)
				p.time = 0.0
				p.crossing = false
				break

## Whoever is in the way of a car jumps for it.
func _cars() -> void:
	for c in scene.traffic.cars:
		if c.waiting or c.v < 2.0:
			continue
		var k := _key(c.pos + c.dir * 1.5)
		if _cells.has(k):
			for i: int in _cells[k]:
				if _state[i] == RUN and _pos[i].distance_to(c.pos + c.dir * 1.5) < 1.7:
					_send(i, c.dir * 4.0)
