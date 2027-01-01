class_name BasaltBear
extends Titan
## The Basalt Bear: it sleeps in the volcano. Its fur is made of six-sided columns of stone, and between them it glows.
## The mountain hurls it into the town; it throws burning rocks, and when it is tired it jumps back into its hot bath.

func _init() -> void:
	super()
	name_key = "Basalt Bear"
	arrives = "volcano"
	leaves = "volcano"
	omen = "The ground trembles all over the island"
	came = "The volcano throws a giant bear of stone at %s!"
	tone = 0.62
	most = 2900.0
	health = most
	skin = Color(0.25, 0.24, 0.28)
	glow = Color(1.0, 0.40, 0.06, 0.0)
	hip = 13.0
	bone = [7.6, 7.8]
	hips = [Vector3(-6.0, -0.5, 0.5), Vector3(6.0, -0.5, 0.5)]
	feet = [Vector3(-7.6, 0, 0), Vector3(7.6, 0, 0)]
	step = 0.6
	pace = 7.5
	lift = 3.4
	slack = 4.2
	nimble = 0.5
	waddle = 0.085
	tread = 5.4

## A six-sided column.
static func column(st: SurfaceTool, a: Vector3, b: Vector3, r: float, c: Color) -> void:
	loft(st, [[a, r, r, c], [b, r, r, c.lightened(0.03)]], 6)

func _fur(st: SurfaceTool, n: int, rx: float, rz: float, y0: float, y1: float, lean: float, seed: int, front := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for k in n:
		var a := rng.randf_range(0.0, PI) if not front else rng.randf_range(0.0, TAU)
		var u := rng.randf()
		var d := Vector3(cos(a), 0, sin(a))
		var p := Vector3(d.x * rx, lerpf(y0, y1, u), d.z * rz)
		var h := rng.randf_range(3.0, 6.5)
		var way := (d * lean + Vector3.UP).normalized()
		column(st, p - way * 2.0, p + way * h, rng.randf_range(1.0, 1.6), skin.lightened(rng.randf_range(0.0, 0.16)))

func build() -> void:
	var c := skin
	var g := glow
	var low := piece(root, Vector3.ZERO, mesh_of("hips", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -6.0, 1), 5.0, 4.8, g], [Vector3(0, -2, 1), 9.0, 7.6, g], [Vector3(0, 5, 0), 10.2, 8.4, g], [Vector3(0, 9, -0.5), 9.6, 7.8, g]], 12)
		for k in 22:             # big slabs with fire in the cracks between them
			var a := k * 2.4
			var y := -3.0 + 11.0 * (k / 22.0)
			boulder(st, Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 8.6, y, sin(a) * 7.2)), Vector3(4.2, 5.2, 6.0), c.lightened(0.04 * (k % 4)), 40 + k, 6)
		_fur(st, 16, 8.5, 7.0, -1.0, 6.0, 0.6, 5)), [[Vector3(18, 14, 15), Vector3(0, 2, 0)]], 8.0)
	chest = piece(low, Vector3(0, 9.0, -0.5), mesh_of("chest", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -1, 0), 9.6, 7.8, g], [Vector3(0, 5, -1), 11.0, 8.4, g], [Vector3(0, 10, -1.5), 10.0, 7.2, g], [Vector3(0, 14, -2), 5.5, 4.6, g]], 12)
		for k in 26:
			var a := k * 2.4
			var y := 0.0 + 12.0 * (k / 26.0)
			var w := 1.0 if y < 8.0 else 0.86
			boulder(st, Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 9.8 * w, y, -1.0 + sin(a) * 7.4 * w)), Vector3(4.0, 5.2, 6.2), c.lightened(0.04 * (k % 4)), 70 + k, 6)
		_fur(st, 30, 8.0, 6.5, 3.0, 12.0, 0.75, 9)), [[Vector3(20, 15, 15), Vector3(0, 6, -1)]], 9.0)
	for k in 7:                  # the tallest columns of its mane
		var m := limb(mesh_of("mane%d" % k, func(st: SurfaceTool): for j in 4: column(st, Vector3((j % 2) * 1.9 - 1.0, -2, (j / 2) * 1.7), Vector3((j % 2) * 1.9 - 1.0, 7.0 + 2.5 * sin(k * 2.0 + j), (j / 2) * 1.7 + 2.0), 1.15, c.lightened(0.05 + 0.05 * j))), chest)
		m.position = Vector3((k - 3) * 2.6, 11.0 - absf(k - 3) * 0.9, 2.5 - absf(k - 3) * 0.5)
		m.rotation = Vector3(0.35, 0, -(k - 3) * 0.16)
		_spikes.append(m)
	head = piece(chest, Vector3(0, 15.5, -6.5), mesh_of("head", func(st: SurfaceTool):
		boulder(st, Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(12.5, 10.5, 11.0), c.lightened(0.05), 91, 10)
		boulder(st, Transform3D(Basis(), Vector3(0, -1.6, -5.4)), Vector3(6.6, 4.4, 6.5), c.lightened(0.17), 92, 9)      # snout
		boulder(st, Transform3D(Basis(), Vector3(0, -0.2, -8.3)), Vector3(3.0, 2.0, 1.6), Color(0.08, 0.07, 0.09), 93, 8)
		loft(st, [[Vector3(0, -3.1, -2.5), 2.6, 0.9, g], [Vector3(0, -3.1, -7.4), 2.1, 0.7, g]], 8)
		for s: float in [-1.0, 1.0]:
			boulder(st, Transform3D(Basis(Vector3.BACK, -s * 0.3), Vector3(s * 5.0, 5.0, 0.8)), Vector3(4.2, 4.4, 2.6), c.lightened(0.02), 94, 8)
			boulder(st, Transform3D(Basis(Vector3.BACK, -s * 0.3), Vector3(s * 4.9, 4.9, -0.3)), Vector3(2.4, 2.6, 1.4), g, 95, 7)
			eye(st, Vector3(s * 3.1, 1.3, -4.9), Vector3(s * 0.25, 0.0, -1), 1.15, g)
			boulder(st, Transform3D(Basis(Vector3.BACK, s * 0.35), Vector3(s * 3.1, 2.9, -4.9)), Vector3(3.6, 1.2, 2.2), c.darkened(0.2), 96, 6)
			for k in 3: spike(st, Vector3(s * (1.0 + k * 0.45), -2.9, -7.6 + k * 1.1), Vector3(s * (1.0 + k * 0.45), -4.3, -7.6 + k * 1.1), 0.8, Color(0.95, 0.92, 0.84), 4)), [[Vector3(12, 10, 13), Vector3(0, 0, -1.5)]], 6.0)
	_jaw = limb(mesh_of("jaw", func(st: SurfaceTool):
		boulder(st, Transform3D(Basis(), Vector3(0, -0.9, -3.4)), Vector3(5.6, 1.9, 6.6), c.lightened(0.12), 97, 8)
		loft(st, [[Vector3(0, 0.1, -1), 1.9, 0.4, g], [Vector3(0, 0.1, -5.6), 1.6, 0.4, g]], 8)), head)
	_jaw.position = Vector3(0, -3.3, -1.2)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.5, 0.2)
	_lamp.omni_range = 32.0
	_lamp.light_energy = 3.0
	_lamp.position = Vector3(0, -4, -9)
	head.add_child(_lamp)
	for s: float in [-1.0, 1.0]:
		arm(chest, Vector3(s * 11.5, 9.0, -1), mesh_of("upper", func(st: SurfaceTool):
			loft(st, [[Vector3(0, 1, 0), 3.0, 3.0, g], [Vector3(0, -11, 0), 2.6, 2.6, g]], 8)
			for k in 10: boulder(st, Transform3D(Basis(Vector3.UP, k * 2.4), Vector3(cos(k * 2.4) * 2.5, 1.5 - k * 1.25, -sin(k * 2.4) * 2.5)), Vector3(4.0, 4.4, 4.2), c.lightened(0.03 * (k % 4)), 120 + k, 6)),
			mesh_of("fore", func(st: SurfaceTool):
				loft(st, [[Vector3(0, 0, 0), 2.7, 2.7, g], [Vector3(0, -10, 0), 3.2, 3.2, g]], 8)
				for k in 9: boulder(st, Transform3D(Basis(Vector3.UP, k * 2.4), Vector3(cos(k * 2.4) * 2.9, -0.6 - k * 1.1, -sin(k * 2.4) * 2.9)), Vector3(4.2, 4.2, 4.4), c.lightened(0.03 * (k % 4)), 130 + k, 6)
				boulder(st, Transform3D(Basis(), Vector3(0, -11.8, -0.4)), Vector3(8.4, 5.4, 8.4), c.lightened(0.10), 140, 9)
				for k in 4: spike(st, Vector3((k - 1.5) * 1.9, -12.6, -3.2), Vector3((k - 1.5) * 2.3, -14.6, -6.4), 1.6, Color(0.92, 0.88, 0.78), 5)),
			Vector3(s * 16.0, -6.5, -5.0), 11.0, 12.0)
		leg(mesh_of("thigh", func(st: SurfaceTool):
			loft(st, [[Vector3(0, 1, 0), 4.0, 4.2, g], [Vector3(0, -7.8, 0), 3.2, 3.4, g]], 8)
			for k in 8: boulder(st, Transform3D(Basis(Vector3.UP, k * 2.4), Vector3(cos(k * 2.4) * 3.2, 1.0 - k * 1.1, -sin(k * 2.4) * 3.4)), Vector3(4.6, 4.6, 5.0), c.lightened(0.03 * (k % 4)), 150 + k, 6)),
			mesh_of("shin", func(st: SurfaceTool):
				loft(st, [[Vector3(0, 0.5, 0), 3.2, 3.2, g], [Vector3(0, -7, 0), 3.4, 3.4, g]], 8)
				for k in 6: boulder(st, Transform3D(Basis(Vector3.UP, k * 2.4), Vector3(cos(k * 2.4) * 2.8, -0.5 - k * 1.1, -sin(k * 2.4) * 2.8)), Vector3(4.4, 4.0, 4.6), c.lightened(0.03 * (k % 4)), 160 + k, 6)
				boulder(st, Transform3D(Basis(), Vector3(0, -7.0, -1.4)), Vector3(8.0, 3.4, 10.0), c.lightened(0.10), 170, 9)
				for k in 4: spike(st, Vector3((k - 1.5) * 1.8, -7.4, -5.4), Vector3((k - 1.5) * 2.1, -8.0, -8.0), 1.4, Color(0.92, 0.88, 0.78), 5)))

func move(dt: float) -> void:
	chest.rotation = Vector3(-0.16 + 0.03 * sin(age * 1.5), gait() * 0.18, -_tilt.y * 0.7)
	head.rotation = head.rotation.lerp(Vector3(0.14, clampf(-_look * 0.8, -0.8, 0.8), 0.06 * sin(age * 1.1)), 1.0 - exp(-4.0 * dt))
	_jaw.rotation.x = -_gape * 0.7
	if state == HUNT and Engine.get_physics_frames() % 50 == 0:
		scene.fx.puff(chest.global_transform * Vector3(0, 15, 4), 1.6, 4)      # it smokes

func mouth() -> Vector3:
	return head.global_transform * Vector3(0, -3.0, -8.0)
