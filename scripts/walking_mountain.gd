class_name WalkingMountain
extends Titan
## The Walking Mountain: everybody thought it was a hill, and somebody even built a little temple on it. It is slow, it is the
## tallest of them all, and when it stamps its foot the whole street jumps. It lies down somewhere and is a hill again.

const GRASS := Color(0.38, 0.62, 0.28)
var _stomp := -1.0

func _init() -> void:
	super()
	name_key = "Walking Mountain"
	arrives = "hill"
	leaves = "hill"
	omen = "A hill at the edge of town has just moved"
	came = "The hill at %s gets to its feet: it was a giant all along!"
	tone = 0.5
	most = 3400.0
	health = most
	skin = Color(0.50, 0.46, 0.42)
	glow = Color(1.0, 0.78, 0.35, 0.0)
	hip = 21.0
	bone = [12.2, 12.4]
	hips = [Vector3(-7.0, -1.0, 0), Vector3(7.0, -1.0, 0)]
	feet = [Vector3(-8.4, 0, 0), Vector3(8.4, 0, 0)]
	step = 0.95
	pace = 7.5
	lift = 5.0
	slack = 6.4
	reach = 18.0
	nimble = 0.36
	waddle = 0.05
	tread = 7.0

## Rock in layers, greener the higher it looks.
func _rocks(st: SurfaceTool, n: int, rx: float, rz: float, y0: float, y1: float, size: float, seed: int, off := Vector3.ZERO) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for k in n:
		var a := k * 2.4
		var y := lerpf(y0, y1, (k + 0.5) / n)
		var c := [skin, skin.darkened(0.12), skin.lightened(0.10), Color(0.56, 0.47, 0.38)][k % 4] as Color
		boulder(st, Transform3D(Basis(Vector3.UP, a), off + Vector3(cos(a) * rx, y, sin(a) * rz)), Vector3(1.1, 0.8, 1.1) * size * rng.randf_range(0.8, 1.25), c, seed + k, 7)

func build() -> void:
	var c := skin
	var low := piece(root, Vector3.ZERO, mesh_of("hips", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -7, 0), 6.5, 6.0, c], [Vector3(0, -2, 0), 10.5, 9.0, c.darkened(0.05)], [Vector3(0, 5, 0), 11.5, 9.6, c], [Vector3(0, 10, 0), 11.0, 9.0, c.darkened(0.08)]], 11)
		_rocks(st, 18, 9.6, 8.0, -4.0, 9.0, 7.0, 10)
		for k in 7: boulder(st, Transform3D(Basis(), Vector3(cos(k * 1.1 + 0.4) * 10.5, 2.0 + k % 3 * 2.4, sin(k * 1.1 + 0.4) * 9.0)), Vector3(5.5, 2.2, 5.5), GRASS.darkened(0.06 * (k % 3)), 30 + k, 7)), [[Vector3(21, 16, 17), Vector3(0, 1, 0)]], 9.0)
	chest = piece(low, Vector3(0, 10.0, 0), mesh_of("chest", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -1, 0), 11.0, 9.0, c], [Vector3(0, 5, -0.5), 12.5, 9.8, c.lightened(0.04)], [Vector3(0, 11, -1), 13.0, 9.4, c], [Vector3(0, 15, -1), 9.5, 7.4, GRASS]], 11)
		_rocks(st, 22, 11.0, 8.4, 0.0, 12.0, 7.4, 50)
		for s: float in [-1.0, 1.0]:      # meadows on its shoulders
			boulder(st, Transform3D(Basis(), Vector3(s * 11.5, 12.6, -1)), Vector3(13, 9.0, 13), c.lightened(0.03), 80, 9)
			boulder(st, Transform3D(Basis(), Vector3(s * 11.5, 15.6, -1)), Vector3(12.4, 4.0, 12.4), GRASS, 81, 10)
			for k in 7: pine(st, Vector3(s * (8.0 + (k % 3) * 3.2), 16.6 - (k % 3) * 0.4, -4.5 + k * 1.25), 5.0 + (k * 5 % 3) * 1.3, Color(0.16, 0.40, 0.26))
		boulder(st, Transform3D(Basis(), Vector3(0, 15.0, 3.5)), Vector3(18, 5.0, 11), GRASS.darkened(0.05), 82, 10)
		loft(st, [[Vector3(4.4, 13.6, 8.4), 1.1, 0.5, Color(0.72, 0.90, 1.0)], [Vector3(4.6, 6.0, 10.9), 1.3, 0.5, Color(0.80, 0.94, 1.0)], [Vector3(4.2, -4.0, 11.2), 1.9, 0.6, Color(0.90, 0.97, 1.0)]], 6)      # a waterfall down its back
		), [[Vector3(25, 17, 18), Vector3(0, 7, -1)]], 10.0)
	for k in 8:                  # the wood on its back
		var m := limb(mesh_of("tree%d" % k, func(st: SurfaceTool): pine(st, Vector3.ZERO, 7.0 + (k * 3 % 4) * 1.5, Color(0.18, 0.42, 0.26).lightened(0.03 * (k % 3)))), chest)
		m.position = Vector3(-7.0 + (k % 4) * 4.6, 16.0 - (k / 4) * 2.6, 3.0 + (k / 4) * 4.0)
		_spikes.append(m)
	head = piece(chest, Vector3(0, 18.5, -6.0), mesh_of("head", func(st: SurfaceTool):
		boulder(st, Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(13.5, 12.0, 11.5), c.lightened(0.05), 91, 9)
		boulder(st, Transform3D(Basis(), Vector3(0, 2.2, -4.8)), Vector3(11.0, 2.8, 4.4), c.darkened(0.10), 92, 8)      # one long brow
		boulder(st, Transform3D(Basis(), Vector3(0, -0.8, -6.2)), Vector3(3.2, 4.4, 3.2), c.lightened(0.12), 93, 7)
		for s: float in [-1.0, 1.0]:
			boulder(st, Transform3D(Basis(), Vector3(s * 3.1, 0.2, -5.0)), Vector3(3.2, 2.3, 1.8), Color(0.10, 0.08, 0.08), 94, 8)
			boulder(st, Transform3D(Basis(), Vector3(s * 3.1, 0.2, -5.7)), Vector3(1.7, 1.5, 1.0), glow, 95, 8)      # somebody has left the light on in there
		for k in 9:              # a beard of moss
			spike(st, Vector3((k - 4) * 1.25, -3.2, -5.0 + absf(k - 4) * 0.35), Vector3((k - 4) * 1.1, -8.0 + absf(k - 4) * 0.7, -6.4), 2.0, GRASS.darkened(0.06 * (k % 3)), 5)
		boulder(st, Transform3D(Basis(), Vector3(0, 5.2, 0.4)), Vector3(12.6, 3.6, 11.4), GRASS, 96, 10)
		# the temple
		var red := Color(0.78, 0.22, 0.16)
		MeshUtil.add_box(st, Vector3(0, 7.2, 0.5), Vector3(5.4, 0.5, 4.6), Color(0.72, 0.70, 0.66))
		MeshUtil.add_box(st, Vector3(0, 8.6, 0.7), Vector3(3.4, 2.4, 2.8), Color(0.94, 0.90, 0.80))
		MeshUtil.add_box(st, Vector3(0, 8.3, -0.75), Vector3(1.0, 1.7, 0.2), Color(1.0, 0.75, 0.35, 0.0))
		for x: float in [-2.2, 2.2]:
			for z: float in [-1.3, 2.4]: MeshUtil.add_box(st, Vector3(x, 8.6, z), Vector3(0.35, 2.6, 0.35), red)
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 1.55, 10.6, 0.6), Vector3(3.8, 0.4, 5.6), Color(0.28, 0.45, 0.42), Basis(Vector3.BACK, -s * 0.45))
			spike(st, Vector3(s * 3.0, 9.9, -2.0), Vector3(s * 4.1, 10.8, -2.5), 0.5, Color(0.28, 0.45, 0.42), 4)
		for s: float in [-1.0, 1.0]: pine(st, Vector3(s * 4.6, 6.2, 1.4), 4.4, Color(0.18, 0.42, 0.26))), [[Vector3(13, 13, 12), Vector3(0, 0, 0)]], 6.5)
	for s: float in [-1.0, 1.0]:
		arm(chest, Vector3(s * 14.0, 10.5, -1), mesh_of("upper", func(st: SurfaceTool):
			loft(st, [[Vector3(0, 1, 0), 3.8, 3.8, c], [Vector3(0, -13, 0), 3.2, 3.2, c.darkened(0.08)]], 8)
			_rocks(st, 9, 2.6, 2.6, 0.0, -12.0, 5.6, 120)),
			mesh_of("fore", func(st: SurfaceTool):
				loft(st, [[Vector3(0, 0, 0), 3.2, 3.2, c], [Vector3(0, -12, 0), 4.0, 4.0, c]], 8)
				_rocks(st, 8, 2.8, 2.8, 0.0, -10.0, 5.8, 130)
				boulder(st, Transform3D(Basis(), Vector3(0, -4.5, 2.6)), Vector3(5.5, 7.0, 3.0), GRASS, 139, 7)
				boulder(st, Transform3D(Basis(), Vector3(0, -14.2, -0.4)), Vector3(10.5, 8.0, 10.0), c.lightened(0.08), 140, 9)
				for k in 4: boulder(st, Transform3D(Basis(), Vector3((k - 1.5) * 2.4, -16.6, -3.4)), Vector3(2.5, 4.2, 3.4), c.lightened(0.14), 141 + k, 6)),
			Vector3(s * 18.0, -9.0, -5.0), 13.0, 14.0)
		leg(mesh_of("thigh", func(st: SurfaceTool):
			loft(st, [[Vector3(0, 2, 0), 5.0, 5.2, c], [Vector3(0, -12.4, 0), 4.2, 4.4, c.darkened(0.06)]], 9)
			_rocks(st, 9, 3.6, 3.8, 1.0, -11.0, 6.2, 150)),
			mesh_of("shin", func(st: SurfaceTool):
				loft(st, [[Vector3(0, 0.8, 0), 4.2, 4.2, c], [Vector3(0, -11, 0), 5.0, 5.0, c]], 9)
				_rocks(st, 8, 3.8, 3.8, 0.0, -9.5, 6.2, 160)
				boulder(st, Transform3D(Basis(), Vector3(0, -11.0, -1.6)), Vector3(12.0, 4.6, 14.0), c.lightened(0.05), 170, 10)
				boulder(st, Transform3D(Basis(), Vector3(0, -3.0, 3.6)), Vector3(6.0, 6.0, 3.0), GRASS, 171, 7)
				for k in 4: boulder(st, Transform3D(Basis(), Vector3((k - 1.5) * 2.7, -11.5, -8.0)), Vector3(2.9, 2.8, 4.0), c.lightened(0.14), 172 + k, 6)))

func move(dt: float) -> void:
	chest.rotation = Vector3(-0.08 + 0.02 * sin(age * 1.0), gait() * 0.12, -_tilt.y * 0.6)
	head.rotation = head.rotation.lerp(Vector3(0.02, clampf(-_look * 0.8, -0.8, 0.8), 0.04 * sin(age * 0.7)), 1.0 - exp(-3.0 * dt))
	if _stomp >= 0.0:
		var was := _stomp
		_stomp += dt
		if was < 1.0 and _stomp >= 1.0: _quake()
		if _stomp > 2.2 or state != HUNT: _stomp = -1.0

func special(_to: Vector3) -> void:
	_stomp = 0.0
	roar(0.9)

func busy() -> bool:
	return _stomp >= 0.0

func _draw_leg(i: int, x: Transform3D) -> void:
	if _stomp >= 0.0 and i == 0:      # up with the left foot, and down
		var l: Array = _legs[i]
		var keep: Vector3 = l[2]
		l[2] = keep + Vector3(0, 11.0, 0) * (smoothstep(0.0, 0.75, _stomp) - smoothstep(0.88, 1.0, _stomp)) + _fwd() * 3.0 * smoothstep(0.0, 0.8, _stomp) * (1.0 - smoothstep(1.4, 2.0, _stomp))
		super(i, x)
		l[2] = keep
		return
	super(i, x)

## The street jumps, ring after ring.
func _quake() -> void:
	var p: Vector3 = _legs[0][2] + _fwd() * 3.0
	scene.might.slam(p, 60.0, 9.0, [self] + bodies)
	scene.add_trauma(0.7 * near())
	for k in 4:
		get_tree().create_timer(0.16 * k, false, true).timeout.connect(func():
			var r := 12.0 + k * 11.0
			for i in 9:
				var a := i * TAU / 9.0 + k * 0.3
				var q := p + Vector3(cos(a), 0, sin(a)) * r
				scene.fx.puff(Vector3(q.x, City.height(q.x, q.z) + 0.4, q.z), 1.5, 4)
			for s: Structure in scene.towers.duplicate():
				if is_instance_valid(s) and absf(s.reach(p) - r) < 6.0: s.explode(Vector3(p.x, 3.0, p.z).lerp(s.global_position, 0.8), 1500.0 / (1.0 + k * 0.6), 5.0))

func _bloom() -> void:
	var m := MultiMeshInstance3D.new()
	m.multimesh = MultiMesh.new()
	m.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	m.multimesh.use_colors = true
	m.multimesh.mesh = MeshUtil.cached("bloom", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.35, 0), Vector3(0.08, 0.7, 0.08), Color(0.35, 0.6, 0.3))
		for k in 5: boulder(st, Transform3D(Basis(), Vector3(cos(k * 1.257) * 0.22, 0.75, sin(k * 1.257) * 0.22)), Vector3(0.3, 0.16, 0.3), Color.WHITE, k, 5))
	m.multimesh.instance_count = 150
	for i in 150:
		var a := i * 2.4
		var p := at + Vector3(cos(a), 0, sin(a)) * 1.25 * sqrt(i)
		m.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * 1.7), Vector3(p.x, ground(p.x, p.z), p.z)))
		m.multimesh.set_instance_color(i, [Color(1.0, 0.45, 0.55), Color(1.0, 0.86, 0.3), Color(0.75, 0.55, 1.0), Color(1, 1, 1)][i % 4])
	m.material_override = MeshUtil.material()
	scene.add_child(m)
	scene.sfx.play("sparkle", at, 0.0, 0.8, 0.1)
	scene.get_tree().create_timer(90.0, false).timeout.connect(m.queue_free)
