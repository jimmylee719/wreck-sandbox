class_name Parachutes
extends Node3D
## Whoever sat in something that falls out of the sky has jumped (C34): coloured parachutes drift down, and those who hang on
## them walk away. Over the sea they swim ashore.

const MOST := 90
const COLS := [Color(0.95, 0.32, 0.28), Color(0.98, 0.76, 0.22), Color(0.30, 0.68, 0.92), Color(0.44, 0.80, 0.42), Color(0.92, 0.50, 0.80)]

var scene: Node3D
var landed := 0
var _mm: MultiMesh
var _all: Array = []             # [place, velocity, phase, seconds before it opens, colour, seconds since it landed or -1]

static func mesh() -> ArrayMesh:
	return MeshUtil.cached("parachute", func(st: SurfaceTool):
		var white := Color(1, 1, 1)
		for k in 8:              # the canopy: two rings of gores
			var a := k * TAU / 8.0
			var b := (k + 1) * TAU / 8.0
			var c := white if k % 2 else Color(0.80, 0.80, 0.80)
			var o0 := Vector3(cos(a) * 2.4, 5.0, sin(a) * 2.4)
			var o1 := Vector3(cos(b) * 2.4, 5.0, sin(b) * 2.4)
			var i0 := Vector3(cos(a) * 1.5, 6.1, sin(a) * 1.5)
			var i1 := Vector3(cos(b) * 1.5, 6.1, sin(b) * 1.5)
			var top := Vector3(0, 6.6, 0)
			var out := (o0 + o1).normalized()
			for f in [[o0, o1, i1], [o0, i1, i0], [i0, i1, top]]:
				BlastFx._face(st, f, out, c)
				BlastFx._face(st, [f[0], f[2], f[1]], -out, c.darkened(0.1))
			if k % 2 == 0:
				var low := Vector3(signf(o0.x) * 0.22, 1.5, 0)
				var d := o0 - low
				var y := d.normalized()
				var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
				MeshUtil.add_box(st, (o0 + low) * 0.5, Vector3(0.04, d.length(), 0.04), Color(0.9, 0.9, 0.9), Basis(x, y, x.cross(y)))
		MeshUtil.add_box(st, Vector3(0, 1.08, 0), Vector3(0.44, 0.6, 0.26), white)
		MeshUtil.add_box(st, Vector3(0, 1.55, 0), Vector3(0.28, 0.32, 0.28), Color(0.30, 0.24, 0.20))
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 0.12, 0.45, 0.05), Vector3(0.17, 0.75, 0.19), Color(0.22, 0.25, 0.36))
			MeshUtil.add_box(st, Vector3(s * 0.28, 1.5, 0), Vector3(0.12, 0.62, 0.14), white))

func setup() -> void:
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = mesh()
	_mm.instance_count = MOST
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = MeshUtil.material()
	mi.custom_aabb = AABB(Vector3(-1300, -70, -1300), Vector3(2600, 500, 2600))
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)

## `n` people jump out at `at`; whatever they sat in flies with `v`.
func drop(at: Vector3, n: int, v := Vector3.ZERO) -> void:
	for i in n:
		if _all.size() >= MOST:
			return
		_all.append([at + Vector3(randf_range(-2, 2), randf_range(0, 2), randf_range(-2, 2)), v * randf_range(0.3, 0.6) + Vector3(randf_range(-5, 5), randf_range(5, 11), randf_range(-5, 5)), randf() * TAU, 0.3 + i * 0.16, COLS.pick_random(), -1.0])

func _physics_process(dt: float) -> void:
	if _all.is_empty():
		if _mm.visible_instance_count > 0:
			_mm.visible_instance_count = 0
		return
	for i in range(_all.size() - 1, -1, -1):
		var c: Array = _all[i]
		c[2] += dt
		if c[5] >= 0.0:          # down: the canopy folds up
			c[5] += dt
			if c[5] > 1.2:
				_all.remove_at(i)
			continue
		c[3] -= dt
		var p: Vector3 = c[0]
		var ground := maxf(City.height(p.x, p.z), City.SEA_Y)
		var b := City.building_at(p.x, p.z, 3.0)
		var near := p.y - (maxf(ground, b.pos.y + b.size().y) if b else ground) < 24.0      # opens in time, above a roof as well
		if c[3] > 0.0 and not near:
			c[1] += Vector3(0, -9.8, 0) * dt
		else:
			c[3] = 0.0
			var want := Vector3(sin(c[2] * 0.5) * 1.5, -5.2, cos(c[2] * 0.4) * 1.5)
			if b and p.y < b.pos.y + b.size().y + 6.0:      # keeps off the walls and roofs
				var off := Vector3(p.x - b.pos.x, 0, p.z - b.pos.z)
				want += (off.normalized() if off.length() > 0.5 else Vector3.RIGHT) * 9.0
				if p.y < b.pos.y + b.size().y + 1.5 and City.building_at(p.x, p.z, 0.4) != null:
					want.y = 0.6
			c[1] = (c[1] as Vector3).lerp(want, 1.0 - exp(-3.0 * dt))
		c[0] = p + c[1] * dt
		var wall := City.building_at(c[0].x, c[0].z, 0.4)
		if wall and c[0].y < wall.pos.y + wall.size().y:      # two houses side by side push it to and fro: never into either of them
			if p.y >= wall.pos.y + wall.size().y - 0.1:
				c[0].y = wall.pos.y + wall.size().y
				c[1].y = 0.0
			elif City.building_at(p.x, p.z, 0.4) == null:
				c[0] = Vector3(p.x, c[0].y, p.z)
				c[1] *= Vector3(0, 1, 0)
		if c[0].y <= ground:
			c[0].y = ground
			c[5] = 0.0
			landed += 1
			_walk_away(c[0], ground <= City.SEA_Y)
	_mm.visible_instance_count = _all.size()
	for i in _all.size():
		var c: Array = _all[i]
		var open: float = 1.0 if c[3] <= 0.0 else 0.25
		var high: float = 1.0 if c[5] < 0.0 else maxf(1.0 - c[5] / 1.2, 0.02)
		var b := Basis.from_euler(Vector3(sin(c[2] * 1.3) * 0.14, c[2] * 0.2, cos(c[2] * 1.1) * 0.14))
		_mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3(open, high, open)), c[0]))
		_mm.set_instance_color(i, c[4])

func _walk_away(at: Vector3, sea: bool) -> void:
	var people: People = scene.people
	if at.distance_to(people.focus) > 130.0:
		return
	for p in people.list:
		if p.state != People.AWAY or p.duty:
			continue
		p.st = null
		p.aim = ""
		p.time = 0.0
		p.crossing = false
		p.fear = at + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
		people._be_at(p, at)
		p.state = People.SWIM if sea else People.RUN
		if sea:
			p.floor_y = City.SEA_Y - 1.25
			people.splash.emit(at)
		return
