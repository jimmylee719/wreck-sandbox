class_name ReefKing
extends Titan
## The Reef King: a whale that learned to walk. A whole coral reef grows on its back and it carries its own lamp.
## It wades ashore, spouts water that sweeps the streets clean and puts out fires, and jumps back into the sea.

const PINK := Color(0.95, 0.42, 0.50)
const GOLD := Color(0.98, 0.70, 0.28)
var _bulb: Node3D

func _init() -> void:
	super()
	name_key = "Reef King"
	arrives = "sea"
	leaves = "sea"
	omen = "The sea is boiling off the coast: something huge is coming up"
	came = "The Reef King wades ashore at %s!"
	breath = "water"
	tone = 0.75
	most = 2600.0
	health = most
	skin = Color(0.12, 0.42, 0.50)
	glow = Color(0.35, 1.0, 0.85, 0.0)
	hip = 17.0
	bone = [10.0, 10.2]
	hips = [Vector3(-4.8, -0.5, 0), Vector3(4.8, -0.5, 0)]
	feet = [Vector3(-6.4, 0, -0.5), Vector3(6.4, 0, -0.5)]
	step = 0.66
	pace = 8.5
	lift = 4.0
	slack = 5.0
	nimble = 0.55
	waddle = 0.06

func build() -> void:
	var c := skin
	var pale := Color(0.84, 0.90, 0.82)
	var hipsy := piece(root, Vector3.ZERO, mesh_of("hips", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -6, 1.5), 4.0, 4.2, c], [Vector3(0, -2.5, 1), 7.4, 6.6, c], [Vector3(0, 3, 0.5), 8.2, 7.2, c], [Vector3(0, 9, 0), 7.6, 6.6, c]], 12, pale, Vector3.FORWARD)
		for k in 5: coral(st, Vector3(sin(k * 2.2) * 3.6, 0.5 + k * 1.6, 5.8), Vector3(sin(k * 2.2) * 0.5, 0.8, 1.0), 4.2 + k % 3, [PINK, GOLD, Color(0.72, 0.45, 0.90)][k % 3], 50 + k)), [[Vector3(13, 13, 11), Vector3(0, 1, 0)]], 7.0)
	chest = piece(hipsy, Vector3(0, 8.0, 0), mesh_of("chest", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -1, 0), 7.5, 6.5, c], [Vector3(0, 4, -0.5), 9.2, 7.0, c], [Vector3(0, 9, -1), 9.8, 6.6, c], [Vector3(0, 13, -1.5), 7.4, 5.6, c], [Vector3(0, 16.5, -2), 5.0, 4.6, c]], 12, pale, Vector3.FORWARD)
		for k in 4: loft(st, [[Vector3(-5.5, 1.0 + k * 2.6, -6.6), 0.1, 0.1, pale.darkened(0.18)], [Vector3(0, 0.6 + k * 2.6, -7.9), 0.28, 0.28, pale.darkened(0.18)], [Vector3(5.5, 1.0 + k * 2.6, -6.6), 0.1, 0.1, pale.darkened(0.18)]], 4)      # the folds of a whale's throat
		for s: float in [-1.0, 1.0]:
			boulder(st, Transform3D(Basis(), Vector3(s * 9.4, 10.8, -1)), Vector3(7.5, 7.0, 7.5), c.lightened(0.05), 8, 9)
			for k in 3: boulder(st, Transform3D(Basis(), Vector3(s * (9.0 + k * 1.3), 13.4 - k * 1.2, 1.0 - k * 1.6)), Vector3.ONE * (2.0 - k * 0.3), Color(0.88, 0.86, 0.78), 20 + k, 6)      # barnacles
		), [[Vector3(17, 15, 12), Vector3(0, 7, -1)]], 8.0)
	for k in 9:                  # the reef: pieces of it break off when it is hit
		var q := Vector3([0.0, -4.2, 4.2][k % 3], 2.0 + (k / 3) * 4.6, 5.6 - (k / 3) * 0.7)
		var m := limb(mesh_of("reef%d" % k, func(st: SurfaceTool): coral(st, Vector3.ZERO, Vector3(q.x * 0.07, 0.9, 0.9), 8.5 - (k / 3) * 1.1 + (2.0 if k % 3 == 0 else 0.0), [PINK, GOLD, Color(0.70, 0.42, 0.90), Color(0.98, 0.52, 0.30)][k % 4], 70 + k)), chest)
		m.position = q
		_spikes.append(m)
	head = piece(chest, Vector3(0, 18.5, -4), mesh_of("head", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -1.5, 4.5), 4.6, 4.4, c], [Vector3(0, 0.4, 1.5), 6.6, 5.2, c], [Vector3(0, 0.9, -3), 7.2, 4.6, c], [Vector3(0, 0.6, -7.5), 6.0, 3.3, c], [Vector3(0, 0.1, -10.5), 3.6, 1.9, c.lightened(0.06)]], 12)
		for s: float in [-1.0, 1.0]:
			eye(st, Vector3(s * 6.1, 1.6, -4.2), Vector3(s * 0.75, 0.1, -0.7), 1.45, glow)
			loft(st, [[Vector3(s * 6.4, 2.6, -1.8), 0.5, 0.5, c.darkened(0.25)], [Vector3(s * 6.6, 3.3, -4.0), 1.0, 0.7, c.darkened(0.25)], [Vector3(s * 5.6, 2.6, -6.4), 0.4, 0.4, c.darkened(0.25)]], 6)      # brows
			coral(st, Vector3(s * 4.6, 3.6, 1.0), Vector3(s * 0.9, 1.0, 0.3), 5.5, PINK, 90 + int(s))
			for k in 6: spike(st, Vector3(s * (5.4 - k * 0.55), -1.9 + k * 0.05, -4.2 - k * 1.1), Vector3(s * (5.3 - k * 0.55), -3.3, -4.3 - k * 1.1), 0.9, Color(0.95, 0.93, 0.86), 4)
		loft(st, [[Vector3(0, 4.6, 0), 0.55, 0.55, c], [Vector3(0, 9.0, -3), 0.4, 0.4, c], [Vector3(0, 10.5, -8), 0.3, 0.3, c], [Vector3(0, 8.6, -12), 0.25, 0.25, c]], 6)
		boulder(st, Transform3D(Basis(), Vector3(0, 7.7, -12.6)), Vector3.ONE * 2.8, glow, 33, 9)), [[Vector3(12, 8, 15), Vector3(0, 0.5, -3)]], 6.0)
	_jaw = limb(mesh_of("jaw", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -0.6, 1.5), 4.8, 1.8, pale], [Vector3(0, -0.9, -3.5), 6.2, 1.9, pale], [Vector3(0, -0.7, -8.0), 5.0, 1.5, pale], [Vector3(0, -0.2, -10.2), 3.0, 0.9, pale]], 12)
		loft(st, [[Vector3(0, 0.5, 0), 3.6, 0.9, Color(0.80, 0.36, 0.42)], [Vector3(0, 0.6, -7), 3.4, 0.8, Color(0.86, 0.42, 0.48)]], 8)
		for s: float in [-1.0, 1.0]:
			for k in 5: spike(st, Vector3(s * (5.2 - k * 0.5), 0.5, -3.6 - k * 1.2), Vector3(s * (5.0 - k * 0.5), 1.9, -3.7 - k * 1.2), 0.8, Color(0.95, 0.93, 0.86), 4)), head)
	_jaw.position = Vector3(0, -2.4, 0)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(0.5, 1.0, 0.9)
	_lamp.omni_range = 34.0
	_lamp.light_energy = 2.5
	_lamp.position = Vector3(0, 7.7, -13.5)
	head.add_child(_lamp)
	for s: float in [-1.0, 1.0]:
		arm(chest, Vector3(s * 10.5, 10.6, -1), mesh_of("upper", func(st: SurfaceTool): loft(st, [[Vector3(0, 1, 0), 2.8, 2.8, c], [Vector3(0, -3.5, 0), 3.2, 3.2, c], [Vector3(0, -8.8, 0), 2.2, 2.2, c]], 9)),
			mesh_of("fore", func(st: SurfaceTool):
				loft(st, [[Vector3(0, 0.6, 0), 2.3, 2.3, c], [Vector3(0, -4, 0), 2.9, 2.6, c], [Vector3(0, -8, 0), 2.0, 1.6, c], [Vector3(0, -10.4, -0.5), 2.8, 1.2, c.lightened(0.05)]], 9)
				loft(st, [[Vector3(0, -1, 2.0), 0.3, 0.3, GOLD], [Vector3(0, -5, 4.6), 0.3, 2.2, GOLD], [Vector3(0, -8.5, 2.2), 0.2, 0.3, GOLD]], 6)      # a fin at the elbow
				for k in 4: spike(st, Vector3((k - 1.5) * 1.4, -10.4, -0.6), Vector3((k - 1.5) * 2.1, -13.6, -2.0), 1.3, Color(0.93, 0.90, 0.80), 5)),
			Vector3(s * 14.0, -3.5, -5.5), 8.8, 10.2)
		leg(mesh_of("thigh", func(st: SurfaceTool): loft(st, [[Vector3(0, 2.0, 0), 4.2, 4.6, c], [Vector3(0, -3.5, 0), 4.6, 5.0, c], [Vector3(0, -10.2, 0), 2.9, 3.0, c]], 10)),
			mesh_of("shin", func(st: SurfaceTool):
				loft(st, [[Vector3(0, 0.8, 0), 3.0, 3.2, c], [Vector3(0, -5, 0.3), 3.3, 3.5, c], [Vector3(0, -8.6, 0), 2.8, 3.0, c], [Vector3(0, -10.3, -0.5), 3.8, 4.6, c.lightened(0.04)]], 10)
				for k in 3: loft(st, [[Vector3((k - 1) * 1.8, -9.3, -2.5), 1.3, 1.1, c.lightened(0.08)], [Vector3((k - 1) * 2.7, -9.9, -6.6), 1.0, 0.7, c.lightened(0.08)]], 7)
				for k in 3: spike(st, Vector3((k - 1) * 2.7, -9.9, -6.4), Vector3((k - 1) * 2.9, -10.3, -8.6), 1.1, Color(0.93, 0.90, 0.80), 5)))
	tail(hipsy, Vector3(0, -1.5, 5.5), 8, 4.6, 8.0, 2.4, func(st: SurfaceTool, i: int, w: float):
		loft(st, [[Vector3(0, 0, -2.9), w * 0.5, w * 0.5, c], [Vector3(0, 0, 2.9), w * 0.44, w * 0.44, c]], 10, pale)
		if i < 7: coral(st, Vector3(0, w * 0.42, 0), Vector3(0, 1, 0.6), 1.4 + w * 0.34, [PINK, GOLD][i % 2], 110 + i)
		else:
			for s: float in [-1.0, 1.0]: loft(st, [[Vector3(0, 0, 1.5), 1.6, 0.7, c], [Vector3(s * 5.0, 0.3, 5.5), 2.4, 0.5, c.lightened(0.06)], [Vector3(s * 9.5, 0.9, 8.5), 0.5, 0.2, c.lightened(0.12)]], 7))

func move(dt: float) -> void:
	var g := gait()
	chest.rotation = Vector3(-0.10 + 0.04 * sin(age * 1.4) + (0.16 if _blowing > 2.6 else (-0.14 if _blowing > 0.0 else 0.0)), g * 0.13, -_tilt.y * 0.6)
	head.rotation = head.rotation.lerp(Vector3(0.06 - _gape * 0.1, clampf(-_look * 0.8, -0.8, 0.8), 0.05 * sin(age * 0.9)), 1.0 - exp(-4.0 * dt))
	_jaw.rotation.x = -maxf(_gape, 0.9 if _blowing > 0.0 and _blowing < 2.6 else 0.0) * 0.55

func mouth() -> Vector3:
	return head.global_transform * Vector3(0, -2.6, -10.0)
