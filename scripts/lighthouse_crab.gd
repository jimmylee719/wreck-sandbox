class_name LighthouseCrab
extends Titan
## The Lighthouse Crab: a hermit that moved into a rock with a lighthouse on it. The light still turns. It goes sideways, snips
## at houses with a claw as big as a bus, and spins home over the roofs like a top.

const RED := Color(0.88, 0.32, 0.22)
var _lightn: Node3D
var _pincers: Array = []         # [finger, side]
var _out := Vector3.ZERO

func _init() -> void:
	super()
	name_key = "Lighthouse Crab"
	arrives = "sea"
	leaves = "sea"
	omen = "The lighthouse off the coast is moving. Lighthouses do not move"
	came = "A crab with a lighthouse on its back climbs ashore at %s!"
	breath = "water"
	tone = 1.5
	most = 2500.0
	health = most
	skin = RED
	glow = Color(1.0, 0.90, 0.50, 0.0)
	hip = 11.5
	bone = [13.0, 14.5]
	hips = [Vector3(-9.5, 0, -6.5), Vector3(9.5, 0, -6.5), Vector3(-10.5, 0, 0), Vector3(10.5, 0, 0), Vector3(-9.0, 0, 6.5), Vector3(9.0, 0, 6.5)]
	feet = [Vector3(-20, 0, -10.5), Vector3(20, 0, -10.5), Vector3(-23, 0, 1), Vector3(23, 0, 1), Vector3(-19, 0, 12.0), Vector3(19, 0, 12.0)]
	step = 0.36
	pace = 11.0
	lift = 3.6
	slack = 4.4
	reach = 19.0
	nimble = 0.7
	rears = 0.16
	waddle = 0.02
	tread = 2.6

func knees(i: int) -> Vector3:
	return Vector3(signf(hips[i].x) * 0.5, 1.3, 0)

func build() -> void:
	var c := skin
	var cream := Color(0.96, 0.86, 0.70)
	chest = piece(root, Vector3.ZERO, mesh_of("body", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -2.5, 0), 7.0, 6.0, cream], [Vector3(0, -0.8, 0), 11.4, 9.2, cream], [Vector3(0, 0.8, 0), 13.4, 10.4, c], [Vector3(0, 3.0, 0.4), 12.0, 9.2, c.lightened(0.05)], [Vector3(0, 5.2, 1.2), 8.0, 6.4, c]], 14)
		for k in 9: spike(st, Vector3((k - 4) * 2.7, 1.2, -9.6 + absf(k - 4) * 0.9), Vector3((k - 4) * 3.1, 1.9, -12.2 + absf(k - 4) * 1.1), 1.5, c.lightened(0.18), 5)
		for s: float in [-1.0, 1.0]:
			for k in 3: loft(st, [[Vector3(s * (1.0 + k * 1.3), -0.2, -9.4), 0.7, 0.9, cream.darkened(0.1)], [Vector3(s * (0.6 + k * 1.0), -2.6, -10.8), 0.5, 0.6, cream.darkened(0.2)]], 6)      # feelers about the mouth
			loft(st, [[Vector3(s * 2.6, 2.6, -8.6), 0.8, 0.8, c], [Vector3(s * 3.3, 6.4, -10.4), 0.65, 0.65, c.lightened(0.1)]], 7)
			eye(st, Vector3(s * 3.4, 7.7, -10.8), Vector3(s * 0.12, 0.05, -1), 1.75, Color(0.30, 0.75, 0.95))
			loft(st, [[Vector3(s * 1.2, 1.8, -9.6), 0.25, 0.25, c.darkened(0.2)], [Vector3(s * 5.0, 6.0, -15.5), 0.18, 0.18, c.darkened(0.2)], [Vector3(s * 9.5, 5.0, -18.5), 0.08, 0.08, c.darkened(0.2)]], 5)
		), [[Vector3(24, 7, 19), Vector3(0, 1, 0)]], 9.0)
	var rock := piece(chest, Vector3(0, 5.0, 3.5), mesh_of("rock", func(st: SurfaceTool):
		var g := Color(0.52, 0.53, 0.56)
		boulder(st, Transform3D(Basis(), Vector3(0, 2.5, 0)), Vector3(21, 12, 18), g, 11, 11)
		for k in 9: boulder(st, Transform3D(Basis(), Vector3(cos(k * 0.7) * 8.6, 0.5 + k % 3 * 2.2, sin(k * 0.7) * 7.2)), Vector3(6.5, 5.5, 6.5), g.lightened(0.05 * (k % 4) - 0.06), 12 + k, 7)
		for k in 8: boulder(st, Transform3D(Basis(), Vector3(cos(k * 0.8 + 0.3) * 9.6, 2.0 + k % 2 * 3.0, sin(k * 0.8 + 0.3) * 8.0)), Vector3.ONE * (1.6 + k % 3 * 0.5), cream, 30 + k, 6)      # barnacles
		boulder(st, Transform3D(Basis(), Vector3(0, 8.0, 0)), Vector3(15, 3.0, 13), Color(0.42, 0.62, 0.32), 25, 10)
		MeshUtil.add_box(st, Vector3(-5.2, 10.6, 1.2), Vector3(4.0, 3.0, 4.6), Color(0.96, 0.94, 0.90))      # where the keeper lives
		for s: float in [-1.0, 1.0]: MeshUtil.add_box(st, Vector3(-5.2 + s * 1.15, 12.7, 1.2), Vector3(3.0, 0.35, 5.4), Color(0.30, 0.42, 0.55), Basis(Vector3.BACK, -s * 0.65))
		MeshUtil.add_box(st, Vector3(-5.2, 10.7, -1.15), Vector3(0.9, 1.0, 0.1), glow)
		for k in 7: MeshUtil.add_box(st, Vector3(-7.0 + k * 1.7, 10.0, -5.4), Vector3(0.2, 1.6, 0.2), Color(0.95, 0.95, 0.95))
		MeshUtil.add_box(st, Vector3(-1.9, 10.5, -5.4), Vector3(10.4, 0.18, 0.14), Color(0.95, 0.95, 0.95))), [[Vector3(18, 11, 15), Vector3(0, 3, 0)]], 9.0)
	var tower := piece(rock, Vector3(1.8, 9.0, 0.6), mesh_of("tower", func(st: SurfaceTool):
		for k in 6:
			var w := lerpf(3.3, 2.2, k / 6.0)
			loft(st, [[Vector3(0, k * 3.0, 0), w, w, Color(0.95, 0.94, 0.92) if k % 2 else RED.darkened(0.05)], [Vector3(0, k * 3.0 + 3.0, 0), w - 0.19, w - 0.19, RED]], 12)
		for k in 3: MeshUtil.add_box(st, Vector3(0, 4.5 + k * 5.0, -2.9 + k * 0.32), Vector3(0.9, 1.4, 0.3), Color(0.25, 0.32, 0.42))
		loft(st, [[Vector3(0, 18.0, 0), 3.1, 3.1, Color(0.25, 0.27, 0.32)], [Vector3(0, 18.5, 0), 3.1, 3.1, Color(0.25, 0.27, 0.32)]], 12)
		for k in 10: MeshUtil.add_box(st, Vector3(cos(k * 0.628) * 2.9, 19.1, sin(k * 0.628) * 2.9), Vector3(0.12, 1.2, 0.12), Color(0.9, 0.9, 0.9))
		loft(st, [[Vector3(0, 18.4, 0), 1.5, 1.5, glow], [Vector3(0, 21.0, 0), 1.5, 1.5, glow]], 10)
		for k in 6: MeshUtil.add_box(st, Vector3(cos(k * 1.047) * 1.65, 19.7, sin(k * 1.047) * 1.65), Vector3(0.14, 2.6, 0.14), Color(0.25, 0.27, 0.32))
		loft(st, [[Vector3(0, 20.9, 0), 2.1, 2.1, RED], [Vector3(0, 23.2, 0), 0.3, 0.3, RED]], 12)
		boulder(st, Transform3D(Basis(), Vector3(0, 23.6, 0)), Vector3.ONE * 0.8, Color(0.95, 0.8, 0.3), 3, 7)), [[Vector3(5, 23, 5), Vector3(0, 11.5, 0)]], 4.0)
	_lightn = pivot(tower, Vector3(0, 19.7, 0))
	var ray := StandardMaterial3D.new()
	ray.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ray.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ray.albedo_color = Color(1.0, 0.93, 0.62, 0.20)
	ray.cull_mode = BaseMaterial3D.CULL_DISABLED
	for s: float in [0.0, PI]:
		var m := MeshInstance3D.new()
		var q := CylinderMesh.new()
		q.height = 62.0
		q.bottom_radius = 7.0
		q.top_radius = 0.9
		q.radial_segments = 14
		q.cap_top = false
		q.cap_bottom = false
		m.mesh = q
		m.material_override = ray
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lightn.add_child(m)
		m.transform = Transform3D(Basis(Vector3.UP, s) * Basis(Vector3.RIGHT, PI * 0.5), Basis(Vector3.UP, s) * Vector3(0, 0, -32.5))
	head = pivot(chest, Vector3(0, 3.0, -8.0))
	for s: float in [-1.0, 1.0]:
		var big := 1.25 if s > 0.0 else 0.85
		arm(chest, Vector3(s * 10.0, 1.0, -7.0), mesh_of("upper%d" % int(s), func(st: SurfaceTool): loft(st, [[Vector3(0, 0.6, 0), 1.9 * big, 1.9 * big, c], [Vector3(0, -5, 0), 2.5 * big, 2.3 * big, c], [Vector3(0, -9.4, 0), 1.9 * big, 1.9 * big, c.lightened(0.08)]], 9)),
			mesh_of("claw%d" % int(s), func(st: SurfaceTool):
				loft(st, [[Vector3(0, 0.6, 0), 1.9 * big, 1.9 * big, c], [Vector3(0, -3.5, 0), 3.4 * big, 2.5 * big, c], [Vector3(0, -7.5, 0), 4.3 * big, 2.9 * big, c.lightened(0.05)], [Vector3(0, -10.0, 0), 3.4 * big, 2.4 * big, c.lightened(0.05)]], 10)
				loft(st, [[Vector3(1.8 * big, -9.0, 0), 2.0 * big, 1.9 * big, c.lightened(0.05)], [Vector3(2.9 * big, -13.5, 0), 1.5 * big, 1.5 * big, c.lightened(0.12)], [Vector3(1.0 * big, -17.0, 0), 0.3, 0.3, cream]], 8)
				for k in 4: spike(st, Vector3(1.5 * big, -10.0 - k * 1.5, 0), Vector3(0.3 * big, -10.3 - k * 1.5, 0), 1.0 * big, cream, 4)),
			Vector3(s * 12.5, 0.5, -20.0), 9.0, 12.0)
		var f := limb(mesh_of("finger%d" % int(s), func(st: SurfaceTool):
			loft(st, [[Vector3(0, 0.8, 0), 1.7 * big, 1.7 * big, c.lightened(0.05)], [Vector3(-1.5 * big, -4.0, 0), 1.3 * big, 1.3 * big, c.lightened(0.12)], [Vector3(0.9 * big, -8.0, 0), 0.25, 0.25, cream]], 8)
			for k in 3: spike(st, Vector3(-0.4 * big, -2.0 - k * 1.5, 0), Vector3(0.7 * big, -2.3 - k * 1.5, 0), 0.9 * big, cream, 4)), arms[-1][2])
		f.position = Vector3(-2.0 * big, -9.2, 0)
		_pincers.append([f, s])
	for i in 6:
		leg(mesh_of("thigh", func(st: SurfaceTool): loft(st, [[Vector3(0, 0.8, 0), 1.5, 1.7, c], [Vector3(0, -6, 0), 2.0, 2.4, c.lightened(0.04)], [Vector3(0, -13, 0), 1.3, 1.5, c]], 8)),
			mesh_of("shin", func(st: SurfaceTool): loft(st, [[Vector3(0, 0.8, 0), 1.3, 1.5, c.lightened(0.08)], [Vector3(0, -7, 0), 1.3, 1.5, c], [Vector3(0, -14.5, 0), 0.25, 0.3, cream]], 8)))

func move(dt: float) -> void:
	var sideways := PI * 0.5 if speed > 3.0 and _strike < 0.0 and not busy() and state == HUNT else 0.0
	slew = rotate_toward(slew, sideways, dt * 2.4)
	if _lightn: _lightn.rotation.y += dt * 1.3
	chest.position.y = 0.35 * sin(age * 2.1)
	for q in _pincers: q[0].rotation.z = -0.12 - 0.34 * absf(sin(age * 1.7 + q[1])) * (1.0 if _strike < 0.0 else 2.0) * (1.0 if _strike < 0.5 else 0.0)

func _leap(dt: float) -> void:
	if age > 0.8 and age < 6.5: slew += dt * 9.0      # like a top
	super(dt)

func mouth() -> Vector3:
	return head.global_transform * Vector3(0, -3.0, -4.0)

func crown() -> Vector3:
	return head.global_position + Vector3(0, 9.0, 0)
