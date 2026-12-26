class_name Fleet
## What the vehicles of Squad look like: built from boxes, front towards -Z.

const GLASS := Color(0.12, 0.17, 0.22)
const TYRE := Color(0.09, 0.09, 0.10)
const WHITE := Color(0.94, 0.95, 0.95)
const RED := Color(0.80, 0.14, 0.11)
const ARMY := Color(0.36, 0.42, 0.26)
const ORANGE := Color(0.95, 0.60, 0.13)

static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY) -> void:
	MeshUtil.add_box(st, c, s, col, b)

static func _wheels(st: SurfaceTool, zs: Array, r := 0.46, x := 0.98) -> void:
	for z: float in zs:
		for s: float in [-x, x]:
			for k in 4:
				_box(st, Vector3(s, r, z), Vector3(0.28, r * 0.77, r * 1.95), TYRE, Basis(Vector3.RIGHT, k * PI * 0.25))
			_box(st, Vector3(s * 1.13, r, z), Vector3(0.05, r * 0.8, r * 0.8), Color(0.62, 0.64, 0.66))

static func _lamps(st: SurfaceTool, front: float, back: float, w := 0.8, y := 0.85) -> void:
	for x: float in [-w, w]:
		_box(st, Vector3(x, y, front - 0.02), Vector3(0.34, 0.22, 0.08), Color(1.0, 0.97, 0.85, 0.0))
		_box(st, Vector3(x, y, back + 0.02), Vector3(0.26, 0.26, 0.08), Color(0.75, 0.08, 0.06))

## A lorry's cab from z0 (front) to z1.
static func _cab(st: SurfaceTool, z0: float, z1: float, top: float, col: Color) -> void:
	var m := (z0 + z1) * 0.5
	var l := z1 - z0
	_box(st, Vector3(0, 0.55 + (top - 0.55) * 0.5, m), Vector3(2.2, top - 0.55, l), col)
	_box(st, Vector3(0, top - 0.68, z0 - 0.01), Vector3(1.96, 0.80, 0.08), GLASS)
	for x: float in [-1.105, 1.105]:
		_box(st, Vector3(x, top - 0.68, m - 0.05), Vector3(0.05, 0.74, l * 0.62), GLASS)
	_box(st, Vector3(0, 0.62, z0 - 0.06), Vector3(2.24, 0.32, 0.22), Color(0.86, 0.87, 0.88))

static func mesh(kind: String) -> ArrayMesh:
	return MeshUtil.cached("unit_" + kind, func(st: SurfaceTool):
		match kind:
			"fire", "ladder":
				var h := 4.0 if kind == "fire" else 4.5
				_cab(st, -h, -h + 2.5, 2.75, RED)
				_box(st, Vector3(0, 0.62, 0.6), Vector3(2.0, 0.3, h * 2.0 - 1.4), Color(0.18, 0.19, 0.20))
				_box(st, Vector3(0, 1.55 if kind == "fire" else 1.25, 1.35), Vector3(2.2, 1.75 if kind == "fire" else 1.1, h * 2.0 - 2.9), RED)
				_box(st, Vector3(0, 1.15, 0.0), Vector3(2.24, 0.24, h * 2.0 - 0.1), WHITE)
				for x: float in [-1.12, 1.12]:
					for k in 3:      # roller shutters
						_box(st, Vector3(x, 1.72 if kind == "fire" else 1.5, -0.35 + k * 1.55), Vector3(0.05, 0.95 if kind == "fire" else 0.42, 1.35), Color(0.74, 0.76, 0.78))
				if kind == "fire":
					for x: float in [-0.45, 0.45]:
						_box(st, Vector3(x, 2.55, 1.2), Vector3(0.09, 0.09, 4.6), Color(0.82, 0.84, 0.86))
					for k in 9:
						_box(st, Vector3(0, 2.55, -0.9 + k * 0.52), Vector3(0.9, 0.07, 0.07), Color(0.82, 0.84, 0.86))
				_wheels(st, [-h + 1.35, h - 2.6, h - 1.4] if kind == "ladder" else [-h + 1.35, h - 1.7], 0.5)
				_lamps(st, -h, h)
			"ambulance":
				_cab(st, -2.9, -1.2, 2.05, WHITE)
				_box(st, Vector3(0, 1.62, 0.85), Vector3(2.2, 2.1, 4.1), WHITE)
				_box(st, Vector3(0, 1.25, -0.0), Vector3(2.24, 0.34, 5.7), Color(0.16, 0.56, 0.44))
				for x: float in [-1.12, 1.12]:
					_box(st, Vector3(x, 2.05, 0.9), Vector3(0.05, 0.86, 0.28), Color(0.16, 0.56, 0.44))
					_box(st, Vector3(x, 2.05, 0.9), Vector3(0.05, 0.28, 0.86), Color(0.16, 0.56, 0.44))
				_box(st, Vector3(0, 1.62, 2.91), Vector3(1.8, 1.8, 0.05), Color(0.82, 0.85, 0.86))
				_box(st, Vector3(0, 1.62, 2.94), Vector3(0.05, 1.8, 0.04), Color(0.35, 0.38, 0.40))
				_wheels(st, [-1.9, 1.7], 0.42)
				_lamps(st, -2.95, 2.95, 0.85)
			"police":
				_box(st, Vector3(0, 0.68, 0), Vector3(1.84, 0.62, 4.4), WHITE)
				_box(st, Vector3(0, 0.72, 0), Vector3(1.88, 0.26, 4.42), Color(0.13, 0.26, 0.55))
				_box(st, Vector3(0, 1.22, 0.25), Vector3(1.6, 0.52, 2.2), GLASS)
				_box(st, Vector3(0, 1.52, 0.3), Vector3(1.5, 0.1, 1.9), WHITE)
				_wheels(st, [-1.4, 1.4], 0.35, 0.84)
				_lamps(st, -2.2, 2.2, 0.62, 0.78)
			"truck":
				_cab(st, -3.5, -1.6, 2.4, ARMY)
				_box(st, Vector3(0, 0.75, 0.9), Vector3(2.1, 0.3, 5.0), ARMY.darkened(0.35))
				_box(st, Vector3(0, 1.3, 0.95), Vector3(2.2, 0.8, 5.0), ARMY)
				_box(st, Vector3(0, 2.15, 0.95), Vector3(2.1, 1.1, 4.9), ARMY.lerp(Color(0.62, 0.58, 0.42), 0.45))
				_box(st, Vector3(0, 2.75, 0.95), Vector3(1.6, 0.25, 4.9), ARMY.lerp(Color(0.62, 0.58, 0.42), 0.55))
				_wheels(st, [-2.4, 1.1, 2.4], 0.52)
				_lamps(st, -3.55, 3.5)
			"flak":
				_box(st, Vector3(0, 1.15, 0), Vector3(2.0, 0.85, 6.4), ARMY)
				_box(st, Vector3(0, 1.45, -2.7), Vector3(1.9, 0.5, 1.0), ARMY.lightened(0.08), Basis(Vector3.RIGHT, 0.5))
				for x: float in [-1.0, 1.0]:
					_box(st, Vector3(x, 0.55, 0), Vector3(0.52, 0.95, 6.0), TYRE)
					for k in 6:
						_box(st, Vector3(x * 1.27, 0.5, -2.4 + k * 0.96), Vector3(0.06, 0.6, 0.6), ARMY.darkened(0.3))
				_lamps(st, -3.25, 3.2, 0.7, 1.2)
			"press", "van":
				var c := WHITE if kind == "press" else ORANGE
				_cab(st, -2.8, -1.2, 2.1, c)
				_box(st, Vector3(0, 1.45, 0.8), Vector3(2.1, 1.8, 4.0), c)
				_box(st, Vector3(0, 1.0, 0.0), Vector3(2.24, 0.3, 5.5), Color(0.14, 0.42, 0.72) if kind == "press" else Color(0.30, 0.32, 0.36))
				_wheels(st, [-1.9, 1.6], 0.42)
				_lamps(st, -2.85, 2.85, 0.85)
			"dumper":
				_cab(st, -3.7, -1.9, 2.55, ORANGE)
				_box(st, Vector3(0, 0.8, 0.8), Vector3(1.7, 0.35, 5.6), Color(0.25, 0.26, 0.28))
				_wheels(st, [-2.6, 1.3, 2.6], 0.55)
				_lamps(st, -3.75, 3.7)
			"digger":
				for x: float in [-0.95, 0.95]:
					_box(st, Vector3(x, 0.45, 0.4), Vector3(0.55, 0.85, 3.7), TYRE)
				_box(st, Vector3(0, 0.6, 0.4), Vector3(1.5, 0.4, 2.4), Color(0.28, 0.29, 0.31))
	)

## The lamps on the roof that flash in turn (k: 0 or 1).
static func beacon(kind: String, k: int) -> ArrayMesh:
	var at := {"fire": Vector3(0, 2.86, -3.3), "ladder": Vector3(0, 2.86, -3.8), "ambulance": Vector3(0, 2.16, -1.9), "police": Vector3(0, 1.64, 0.1), "truck": Vector3.ZERO,
		"dumper": Vector3(0, 2.66, -3.0), "van": Vector3(0, 2.2, -2.0), "digger": Vector3(0, 3.0, 1.0)}
	var p: Vector3 = at.get(kind, Vector3.ZERO)
	if p == Vector3.ZERO:
		return null
	if kind in ["dumper", "van", "digger"]:
		return MeshUtil.cached("beacon_%s" % kind, func(st: SurfaceTool): _box(st, p, Vector3(0.24, 0.2, 0.24), ORANGE)) if k == 0 else null
	return MeshUtil.cached("beacon_%s_%d" % [kind, k], func(st: SurfaceTool):
		_box(st, p + Vector3((k - 0.5) * 0.9, 0, 0), Vector3(0.8, 0.2, 0.3), Color.WHITE))

## What moves on it.
static func fit(u: Squad.Unit) -> void:
	var node := func(name: String, build: Callable, at: Vector3, on: Node3D) -> MeshInstance3D:
		var m := MeshInstance3D.new()
		m.mesh = MeshUtil.cached(name, build)
		on.add_child(m)
		m.position = at
		return m
	match u.kind:
		"ladder":                # turns and rises; its top is 14 m out
			u.turret = node.call("unit_turntable", func(st: SurfaceTool): _box(st, Vector3(0, 0.2, 0), Vector3(1.6, 0.4, 1.6), Color(0.72, 0.74, 0.76)), Vector3(0, 1.8, 2.6), u.body)
			node.call("unit_ladder", func(st: SurfaceTool):
				for part in 2:
					var w := 0.42 - part * 0.08
					for x: float in [-w, w]:
						_box(st, Vector3(x, part * 0.16, -3.3 - part * 0.3), Vector3(0.08, 0.16, 6.6), Color(0.88, 0.89, 0.90))
					for k in 11:
						_box(st, Vector3(0, part * 0.16, -0.4 - k * 0.6), Vector3(w * 2.0, 0.06, 0.06), Color(0.88, 0.89, 0.90))
				_box(st, Vector3(0, 0.25, -7.0), Vector3(1.0, 0.7, 0.8), RED), Vector3(0, 0.55, 0), u.turret)
		"press":                 # the dish
			u.turret = node.call("unit_dish", func(st: SurfaceTool):
				_box(st, Vector3(0, 0.5, 0), Vector3(0.14, 1.0, 0.14), Color(0.6, 0.62, 0.64))
				for k in 8:
					var a := k * TAU / 8.0
					_box(st, Vector3(cos(a) * 0.45, 1.15 + sin(a) * 0.45, 0.10), Vector3(0.44, 0.44, 0.06), WHITE, Basis(Vector3(-sin(a), cos(a), 0), 0.4))
				_box(st, Vector3(0, 1.15, 0.24), Vector3(0.5, 0.5, 0.06), WHITE)
				_box(st, Vector3(0, 1.15, -0.25), Vector3(0.07, 0.07, 0.6), Color(0.4, 0.42, 0.44)), Vector3(0, 2.35, 1.4), u.body)
			u.turret.rotation.x = 0.5
		"flak":                  # two pairs of barrels
			u.turret = node.call("unit_turret", func(st: SurfaceTool):
				_box(st, Vector3(0, 0.45, 0.2), Vector3(1.7, 0.9, 2.2), ARMY.lightened(0.05))
				_box(st, Vector3(0, 1.25, 0.9), Vector3(1.1, 0.7, 0.12), ARMY.darkened(0.25)), Vector3(0, 1.6, 0.3), u.body)
			node.call("unit_guns", func(st: SurfaceTool):
				for x: float in [-1.0, 1.0]:
					for y: float in [-0.12, 0.12]:
						_box(st, Vector3(x, y, -1.6), Vector3(0.11, 0.11, 3.0), Color(0.16, 0.17, 0.16))
					_box(st, Vector3(x, 0, 0.1), Vector3(0.36, 0.55, 1.1), ARMY.darkened(0.15)), Vector3(0, 0.55, 0), u.turret)
		"dumper":                # the body tips backwards; [0] is what lies in it
			u.turret = Node3D.new()
			u.body.add_child(u.turret)
			u.turret.position = Vector3(0, 1.0, 3.5)
			node.call("unit_tip", func(st: SurfaceTool):
				_box(st, Vector3(0, 0.12, -2.5), Vector3(2.2, 0.16, 5.1), ORANGE.darkened(0.1))
				for x: float in [-1.06, 1.06]:
					_box(st, Vector3(x, 0.65, -2.5), Vector3(0.12, 1.1, 5.1), ORANGE)
				_box(st, Vector3(0, 0.75, -5.0), Vector3(2.2, 1.3, 0.12), ORANGE), Vector3.ZERO, u.turret)
			var heap: MeshInstance3D = node.call("unit_heap", func(st: SurfaceTool):
				for k in 14:
					_box(st, Vector3(sin(k * 2.3) * 0.6, 0.45 + 0.25 * cos(k * 1.7), -0.6 - k * 0.3), Vector3.ONE * (0.7 + 0.2 * sin(k * 3.1)), [Color(0.45, 0.44, 0.43), Color(0.62, 0.60, 0.56), Color(0.42, 0.30, 0.21)][k % 3], Basis.from_euler(Vector3(k, k * 1.7, k * 0.6))), Vector3.ZERO, u.turret)
			heap.scale.y = 0.02
			heap.visible = false
		"digger":                # cab that turns; then boom, stick, bucket
			u.turret = node.call("unit_digger_top", func(st: SurfaceTool):
				_box(st, Vector3(0, 0.55, 0.9), Vector3(2.1, 0.95, 2.6), ORANGE)
				_box(st, Vector3(-0.6, 1.25, -0.2), Vector3(0.95, 1.6, 1.3), ORANGE)
				_box(st, Vector3(-0.6, 1.45, -0.25), Vector3(1.0, 0.9, 1.1), GLASS)
				_box(st, Vector3(0, 0.75, 2.2), Vector3(2.1, 0.8, 0.3), Color(0.28, 0.29, 0.31)), Vector3(0, 0.95, 0.4), u.body)
			var boom: MeshInstance3D = node.call("unit_boom", func(st: SurfaceTool): _box(st, Vector3(0, 0, -1.8), Vector3(0.34, 0.5, 3.8), ORANGE), Vector3(0.35, 0.7, -0.5), u.turret)
			var stick: MeshInstance3D = node.call("unit_stick", func(st: SurfaceTool): _box(st, Vector3(0, 0, -1.4), Vector3(0.28, 0.36, 3.0), ORANGE), Vector3(0, 0, -3.6), boom)
			node.call("unit_bucket", func(st: SurfaceTool):
				_box(st, Vector3(0, -0.35, -0.3), Vector3(1.1, 0.12, 0.9), Color(0.24, 0.25, 0.27))
				_box(st, Vector3(0, 0.0, 0.1), Vector3(1.1, 0.8, 0.12), Color(0.24, 0.25, 0.27))
				for x: float in [-0.52, 0.52]:
					_box(st, Vector3(x, -0.1, -0.25), Vector3(0.08, 0.6, 0.8), Color(0.24, 0.25, 0.27)), Vector3(0, 0, -2.8), stick)
			arm(u, 0.0, 6.0, 1.5)

## Points the arm of a digger: turned by `yaw`, with its bucket `far` metres out at height `y`.
static func arm(u: Squad.Unit, yaw: float, far: float, y: float) -> void:
	const A := 3.6
	const B := 2.8
	u.turret.rotation.y = yaw
	var boom: Node3D = u.turret.get_child(0)
	var x := clampf(far - 0.5, 1.6, 6.2)
	var h := y - 1.65
	var d := clampf(Vector2(x, h).length(), 1.0, A + B - 0.05)
	var up := atan2(h, x) + acos(clampf((A * A + d * d - B * B) / (2.0 * A * d), -1.0, 1.0))
	boom.rotation.x = up
	boom.get_child(0).rotation.x = -(PI - acos(clampf((A * A + B * B - d * d) / (2.0 * A * B), -1.0, 1.0)))
	boom.get_child(0).get_child(0).rotation.x = -(up + boom.get_child(0).rotation.x) - 0.3

static func heli() -> ArrayMesh:
	return MeshUtil.cached("unit_heli", func(st: SurfaceTool):
		var c := Color(0.14, 0.42, 0.72)
		_box(st, Vector3(0, 0, 0), Vector3(1.7, 1.6, 3.2), c)
		_box(st, Vector3(0, 0.1, -1.6), Vector3(1.5, 1.1, 0.9), GLASS)
		_box(st, Vector3(0, -0.5, -1.7), Vector3(1.4, 0.5, 0.9), WHITE)
		_box(st, Vector3(0, 0.0, 0.1), Vector3(1.76, 0.4, 3.24), WHITE)
		_box(st, Vector3(0, 0.3, 3.4), Vector3(0.42, 0.5, 4.2), c)
		_box(st, Vector3(0, 0.95, 5.3), Vector3(0.14, 1.5, 0.8), WHITE)
		_box(st, Vector3(0, 0.95, 0.1), Vector3(0.5, 0.5, 0.9), Color(0.3, 0.32, 0.34))
		for x: float in [-0.85, 0.85]:
			_box(st, Vector3(x, -1.15, -0.1), Vector3(0.1, 0.1, 3.4), Color(0.25, 0.27, 0.30))
			for z: float in [-0.9, 0.8]:
				_box(st, Vector3(x * 0.92, -0.9, z), Vector3(0.08, 0.5, 0.08), Color(0.25, 0.27, 0.30))
		_box(st, Vector3(0.5, -0.95, -1.5), Vector3(0.4, 0.4, 0.4), Color(0.10, 0.10, 0.12)))

static func rotor() -> ArrayMesh:
	return MeshUtil.cached("unit_rotor", func(st: SurfaceTool):
		for k in 2:
			_box(st, Vector3.ZERO, Vector3(9.0, 0.05, 0.3), Color(0.16, 0.17, 0.19), Basis(Vector3.UP, k * PI * 0.5)))

static func stretcher() -> ArrayMesh:
	return MeshUtil.cached("unit_stretcher", func(st: SurfaceTool):
		_box(st, Vector3(0, 0, 0), Vector3(0.6, 0.06, 1.9), Color(0.95, 0.55, 0.15))
		for x: float in [-0.32, 0.32]:
			_box(st, Vector3(x, 0, 0), Vector3(0.05, 0.05, 2.5), Color(0.75, 0.77, 0.79)))

static func barrier() -> ArrayMesh:
	return MeshUtil.cached("unit_barrier", func(st: SurfaceTool):
		for y: float in [0.55, 0.95]:
			for k in 6:
				_box(st, Vector3((k - 2.5) * 0.42, y, 0), Vector3(0.42, 0.24, 0.06), WHITE if k % 2 else Color(0.88, 0.22, 0.14))
		for x: float in [-1.1, 1.1]:
			_box(st, Vector3(x, 0.55, 0), Vector3(0.08, 1.1, 0.08), Color(0.5, 0.52, 0.54))
			_box(st, Vector3(x, 0.05, 0), Vector3(0.12, 0.1, 0.7), Color(0.5, 0.52, 0.54)))

static func cone() -> ArrayMesh:
	return MeshUtil.cached("unit_cone", func(st: SurfaceTool):
		_box(st, Vector3(0, 0.03, 0), Vector3(0.42, 0.06, 0.42), Color(0.95, 0.42, 0.10))
		for k in 4:
			_box(st, Vector3(0, 0.15 + k * 0.16, 0), Vector3.ONE * (0.27 - k * 0.055) + Vector3(0, 0.04, 0), WHITE if k == 2 else Color(0.95, 0.42, 0.10)))
