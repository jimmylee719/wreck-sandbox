class_name DrillMole
extends Titan
## The Drill Mole: a digger by trade, with a hard hat, goggles and a drill for a nose. It comes up through the street, dives
## under a house and comes up again right through it.

var _nose: MeshInstance3D
var _dive := -1.0
var _hole := Vector3.ZERO
var _out := Vector3.ZERO
var _spun := 0.0
var dives := 0

func _init() -> void:
	super()
	name_key = "Drill Mole"
	arrives = "ground"
	leaves = "ground"
	tone = 1.35
	most = 2100.0
	health = most
	skin = Color(0.40, 0.29, 0.24)
	glow = Color(1.0, 0.92, 0.55, 0.0)
	hip = 9.0
	bone = [5.8, 6.0]
	hips = [Vector3(-5.8, 0, -7.0), Vector3(5.8, 0, -7.0), Vector3(-5.4, 0, 7.5), Vector3(5.4, 0, 7.5)]
	feet = [Vector3(-8.8, 0, -8.5), Vector3(8.8, 0, -8.5), Vector3(-7.6, 0, 7.5), Vector3(7.6, 0, 7.5)]
	step = 0.42
	pace = 10.0
	lift = 2.8
	slack = 3.4
	reach = 16.0
	nimble = 0.8
	rears = 0.28
	swims = false
	tread = 4.0

func build() -> void:
	var c := skin
	var belly := Color(0.72, 0.56, 0.46)
	chest = piece(root, Vector3.ZERO, mesh_of("body", func(st: SurfaceTool):
		loft(st, [[Vector3(0, 0.8, 13), 2.6, 2.4, c], [Vector3(0, 1.4, 10), 6.6, 5.8, c], [Vector3(0, 2.2, 4), 8.8, 7.6, c], [Vector3(0, 2.2, -3), 8.9, 7.4, c], [Vector3(0, 1.8, -9), 7.4, 6.2, c], [Vector3(0, 1.2, -13), 5.2, 4.6, c]], 13, belly)
		for k in 9:              # a saddle with tools
			if k < 2: MeshUtil.add_box(st, Vector3(0, 2.4, 1.0 + k * 4.0), Vector3(17.9, 15.2, 1.1), Color(0.32, 0.22, 0.16))
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 8.9, 3.6, 3.0), Vector3(2.0, 4.2, 5.2), Color(0.62, 0.42, 0.24))
			MeshUtil.add_box(st, Vector3(s * 9.9, 4.9, 3.0), Vector3(0.3, 1.8, 5.3), Color(0.50, 0.33, 0.19))), [[Vector3(16, 13, 24), Vector3(0, 2, 0)]], 8.5)
	for k in 6:                  # bristles
		var m := limb(mesh_of("tuft%d" % (k % 3), func(st: SurfaceTool): for j in 5: spike(st, Vector3((j - 2) * 0.9, -0.8, 0), Vector3((j - 2) * 1.5, 3.2 + (j * 7 + k) % 3, 2.6), 1.2, c.lightened(0.05 * (j % 3)))), chest)
		m.position = Vector3((k % 2) * 3.0 - 1.5, 9.0 - absf(k - 2.5) * 0.4, -4.0 + k * 2.6)
		_spikes.append(m)
	head = piece(root, Vector3(0, 2.0, -14.5), mesh_of("head", func(st: SurfaceTool):
		loft(st, [[Vector3(0, 0, 4), 5.0, 4.6, c], [Vector3(0, 0.3, 0), 5.8, 5.2, c], [Vector3(0, -0.4, -4.5), 4.2, 3.7, c.lightened(0.05)], [Vector3(0, -0.8, -7), 2.9, 2.7, Color(0.93, 0.60, 0.60)]], 12, belly)
		# hard hat
		loft(st, [[Vector3(0, 3.0, 0.2), 7.0, 7.4, Color(1.0, 0.76, 0.12)], [Vector3(0, 3.7, 0.2), 6.9, 7.2, Color(1.0, 0.76, 0.12)]], 14)
		loft(st, [[Vector3(0, 3.6, 0.4), 5.6, 5.8, Color(1.0, 0.80, 0.16)], [Vector3(0, 6.0, 0.6), 5.0, 5.2, Color(1.0, 0.80, 0.16)], [Vector3(0, 7.8, 0.8), 2.6, 2.8, Color(1.0, 0.84, 0.22)]], 14)
		MeshUtil.add_box(st, Vector3(0, 7.2, 0.8), Vector3(1.3, 2.0, 8.6), Color(0.95, 0.68, 0.08))
		loft(st, [[Vector3(0, 5.2, -4.4), 1.6, 1.6, Color(0.3, 0.3, 0.34)], [Vector3(0, 5.2, -6.2), 1.9, 1.9, Color(0.3, 0.3, 0.34)]], 10)
		loft(st, [[Vector3(0, 5.2, -6.1), 1.5, 1.5, glow], [Vector3(0, 5.2, -6.5), 1.4, 1.4, glow]], 10)
		for s: float in [-1.0, 1.0]:      # goggles
			loft(st, [[Vector3(s * 2.9, 1.4, -2.6), 1.9, 1.9, Color(0.28, 0.20, 0.16)], [Vector3(s * 3.1, 1.4, -4.6), 1.9, 1.9, Color(0.28, 0.20, 0.16)]], 10)
			eye(st, Vector3(s * 3.1, 1.4, -3.9), Vector3(s * 0.15, 0, -1), 1.35, Color(0.30, 0.80, 1.0))
			for k in 3: spike(st, Vector3(s * 2.6, -1.6 + k * 0.5, -5.6), Vector3(s * 8.0, -3.2 + k * 1.7, -6.6), 0.35, Color(0.2, 0.16, 0.14), 3)
			spike(st, Vector3(s * 0.8, -3.2, -5.0), Vector3(s * 0.8, -5.6, -5.3), 1.5, Color(0.97, 0.95, 0.88), 4)), [[Vector3(10, 9, 12), Vector3(0, 0.5, -1)]], 5.0)
	_nose = limb(mesh_of("drill", func(st: SurfaceTool):
		var steel := Color(0.72, 0.75, 0.80)
		loft(st, [[Vector3(0, 0, 0.6), 3.4, 3.4, steel.darkened(0.25)], [Vector3(0, 0, -0.8), 3.5, 3.5, steel.darkened(0.25)]], 12)
		loft(st, [[Vector3(0, 0, -0.6), 2.9, 2.9, steel], [Vector3(0, 0, -10.5), 0.15, 0.15, steel]], 10)
		for k in 34:             # the thread winds to the tip
			var u := k / 34.0
			var a := k * 0.62
			var r := lerpf(2.9, 0.3, u)
			MeshUtil.add_box(st, Vector3(cos(a) * r, sin(a) * r, -0.8 - u * 9.4), Vector3(1.2 * (1.1 - u), 2.1 * (1.1 - u), 0.55), [steel.lightened(0.25), Color(1.0, 0.76, 0.12)][k / 4 % 2], Basis(Vector3.BACK, a))), head)
	_nose.position = Vector3(0, -0.8, -6.6)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.95, 0.75)
	_lamp.omni_range = 36.0
	_lamp.light_energy = 3.0
	_lamp.position = Vector3(0, 5.2, -9)
	head.add_child(_lamp)
	for i in 4:
		var big := 1.3 if i < 2 else 0.95
		leg(mesh_of("thigh%d" % (i / 2), func(st: SurfaceTool): loft(st, [[Vector3(0, 1.5, 0), 3.4 * big, 3.6 * big, c], [Vector3(0, -2.5, 0), 3.2 * big, 3.4 * big, c], [Vector3(0, -6, 0), 2.2 * big, 2.3 * big, c]], 9)),
			mesh_of("shin%d" % (i / 2), func(st: SurfaceTool):
				var pink := Color(0.93, 0.62, 0.58)
				loft(st, [[Vector3(0, 0.5, 0), 2.2 * big, 2.3 * big, c], [Vector3(0, -4, 0), 1.9 * big, 2.0 * big, c]], 9)
				loft(st, [[Vector3(0, -3.4, 0.6), 2.2 * big, 2.0, pink], [Vector3(0, -5.0, -1.0), 3.9 * big, 2.6, pink], [Vector3(0, -5.9, -1.4), 4.1 * big, 3.0, pink]], 9)
				for k in 5: spike(st, Vector3((k - 2) * 1.6 * big, -5.2, -3.2), Vector3((k - 2) * 2.1 * big, -6.3, -3.4 - 4.4 * big), 1.5 * big, Color(0.95, 0.92, 0.84), 5)))
	tail(root, Vector3(0, 0.8, 12.5), 4, 2.6, 2.4, 1.0, func(st: SurfaceTool, _i: int, w: float): loft(st, [[Vector3(0, 0, -1.6), w * 0.5, w * 0.5, Color(0.93, 0.62, 0.58)], [Vector3(0, 0, 1.6), w * 0.4, w * 0.4, Color(0.93, 0.62, 0.58)]], 8))

func move(dt: float) -> void:
	_spun += dt * (22.0 if _strike >= 0.0 or loose or state in [RISING, LEAVING] else 3.0)
	_nose.rotation.z = _spun
	head.rotation = head.rotation.lerp(Vector3(0.05 * sin(age * 3.0), clampf(-_look * 0.6, -0.6, 0.6), 0.06 * sin(age * 2.1)), 1.0 - exp(-5.0 * dt))

func crown() -> Vector3:
	return head.global_position + Vector3(0, 11.0, 0)

func seen() -> bool:
	return super() and not (loose and _y < -4.0)

func hit(p: Vector3, r: float, power: float) -> void:
	if not (loose and _y < -4.0): super(p, r, power)

func busy() -> bool:
	return _dive >= 0.0

func fall() -> void:
	super()
	_done = 0

func special(to: Vector3) -> void:
	_dive = 0.0
	loose = true
	_hole = at + _fwd() * 11.0
	_out = _goal.pos if _goal else to
	if absf(_out.x) < 24.0: _out.x = 27.0 * (1.0 if _out.x > 0.0 else -1.0)      # clear of the walls of the metro
	_done = 0
	scene.buildings.prepare(_out, 8.0)

func live(dt: float) -> void:
	if state == HUNT and _dive >= 0.0: _burrow(dt)
	else:
		if loose:
			loose = false
			_dive = -1.0
		super(dt)

## Down here, along under the street, and up there.
func _burrow(dt: float) -> void:
	_dive += dt
	var far := _hole.distance_to(_out)
	var run := clampf(far / 30.0, 0.8, 4.0)
	if _dive < 1.5:
		var u := _dive / 1.5
		at = at.lerp(Vector3(_hole.x, 0, _hole.z), 1.0 - exp(-3.0 * dt))
		_y = lerpf(hip, -22.0, smoothstep(0.2, 1.0, u))
		_tilt = Vector2(lerpf(0.15, -1.3, smoothstep(0.0, 0.5, u)), 0.1 * sin(age * 14.0))
		if _done == 0 and u > 0.35:
			_done = 1
			_burst(_hole)
	elif _dive < 1.5 + run:
		var u := (_dive - 1.5) / run
		var p := _hole.lerp(_out, smoothstep(0.0, 1.0, u))
		at = Vector3(p.x, 0, p.z)
		_y = -22.0
		_tilt = Vector2.ZERO
		yaw = atan2(-(_out.x - _hole.x), -(_out.z - _hole.z))
		if Engine.get_physics_frames() % 6 == 0:
			scene.fx.puff(Vector3(p.x, City.height(p.x, p.z) + 0.3, p.z), 1.8, 7)
			scene.sfx.play("debris_fall", p, -2.0, 0.8, 0.3)
			scene.add_trauma(0.05 * near())
	else:
		var u := (_dive - 1.5 - run) / 1.9
		at = Vector3(_out.x, 0, _out.z)
		_y = lerpf(-22.0, hip, smoothstep(0.0, 0.55, u)) + 15.0 * sin(clampf(u, 0.0, 1.0) * PI)
		_tilt = Vector2(lerpf(1.35, 0.0, smoothstep(0.5, 1.0, u)), 0.0)
		if _done == 1 and u > 0.15:
			_done = 2
			_burst(_out)
			for y: float in [4.0, 12.0, 20.0]: smash(Vector3(_out.x, y, _out.z), 9.0, 1.4)
			roar()
		if u >= 1.0:
			_dive = -1.0
			loose = false
			_sag = 0.0
			_goal = null
			_done = 0
			dives += 1
			scene.trample(at, 7.0)
			scene.add_trauma(0.5 * near())
			for l in _legs:
				l[2].y = ground(l[2].x, l[2].z)
				l[5] = -1.0
			return
	_pose(dt)
	_under(0.0, 2.5)

func _burst(p: Vector3) -> void:
	p.y = City.height(p.x, p.z)
	scene.buildings.prepare(p, 7.0)
	scene.terrain.carve(p + Vector3(0, 1, 0), 7.0, true)
	scene.blast_fx.ground_blast(p, 7.0)
	scene.sfx.play("collapse_rumble", p, 4.0, 0.9, 0.1)
	scene.people.flee(p, 70.0)
	scene.response.trouble(p, 7.0, 3.0)
