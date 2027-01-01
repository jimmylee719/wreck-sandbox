class_name Trifles
extends Node3D
## Things to throw that do next to no harm: a pebble, a water balloon, a pie, snow, soap bubbles... People get wet, laugh or are
## carried a little way; the town stays as it is. Giants use some of it too (ink, hail, the wind of their wings).

const BALLS := 90
const SPLATS := 26

var scene: Node3D
var used := {}                   # what was thrown, for tests
var lifted := 0
var _down: Array = []            # what falls: [node, speed, where to, what then, turns]
var _balls: Array = []           # [body, seconds, seconds it may stay]
var _splats: Array = []          # [decal, seconds]
var _bubbles: Array = []         # [node, velocity, seconds, who is in it]
var _fans: Array = []            # [node, blades, where, which way, seconds]
var _hammers: Array = []         # [pivot, seconds, where, has it hit?]
var _flakes: Array = []          # [particles, seconds, where]
var _pops: Array = []            # fire crackers: [when, where, node]
static var _blot: ImageTexture
static var _soap: ShaderMaterial

func _node(mesh: Mesh, at: Vector3, shiny := false) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = Beast.coat() if shiny else MeshUtil.material()
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(n)
	n.position = at
	return n

func _drop(mesh: Mesh, at: Vector3, high: float, size: float, turns: Vector3, then: Callable) -> void:
	var n := _node(mesh, at + Vector3(0, high, 0))
	n.scale = Vector3.ONE * size
	_down.append([n, 0.0, at, then, turns])
	scene.sfx.play("heavy_whoosh", at, -10.0, 1.6, 0.1)

func _crowd(at: Vector3, r: float) -> Array:
	return scene.pranks._crowd(at, r)

# ---------------------------------------------------------------- what they look like

static func pebble_mesh() -> ArrayMesh:
	return MeshUtil.cached("pebble", func(st: SurfaceTool): Beast.boulder(st, Transform3D(), Vector3(1.0, 0.7, 0.85), Color(0.62, 0.62, 0.64), 5, 8))

static func water_mesh() -> ArrayMesh:
	return MeshUtil.cached("water_bomb", func(st: SurfaceTool):
		var c := Color(0.20, 0.60, 0.98)
		Beast.loft(st, [[Vector3(0, -1.2, 0), 0.3, 0.3, c], [Vector3(0, -0.95, 0), 0.85, 0.85, c], [Vector3(0, -0.3, 0), 1.18, 1.18, c.lightened(0.06)], [Vector3(0, 0.4, 0), 1.0, 1.0, c.lightened(0.12)], [Vector3(0, 1.0, 0), 0.45, 0.45, c.lightened(0.18)], [Vector3(0, 1.3, 0), 0.14, 0.14, c]], 14)
		Beast.loft(st, [[Vector3(0, 1.25, 0), 0.12, 0.12, c.darkened(0.15)], [Vector3(0, 1.5, 0), 0.34, 0.34, c.darkened(0.1)]], 10)
		MeshUtil.add_box(st, Vector3(-0.55, 0.45, -0.82), Vector3(0.22, 0.42, 0.06), Color(0.85, 0.95, 1.0), Basis(Vector3.UP, 0.6)))

static func pie_mesh() -> ArrayMesh:
	return MeshUtil.cached("cream_pie", func(st: SurfaceTool):
		var crust := Color(0.87, 0.62, 0.32)
		Beast.loft(st, [[Vector3(0, -0.35, 0), 1.45, 1.45, Color(0.82, 0.84, 0.88)], [Vector3(0, 0.12, 0), 1.85, 1.85, crust]], 18)
		for k in 18: Beast.boulder(st, Transform3D(Basis(), Vector3(cos(k * TAU / 18) * 1.78, 0.14, sin(k * TAU / 18) * 1.78)), Vector3(0.56, 0.34, 0.56), crust.lightened(0.06 * (k % 2)), k, 6)
		var w := Color(1.0, 0.98, 0.93)
		Beast.boulder(st, Transform3D(Basis(), Vector3(0, 0.34, 0)), Vector3(3.3, 0.9, 3.3), w, 2, 14)
		for k in 9: Beast.spike(st, Vector3(cos(k * 0.698) * 1.05, 0.45, sin(k * 0.698) * 1.05), Vector3(cos(k * 0.698) * 0.95, 1.1, sin(k * 0.698) * 0.95), 0.62, w, 8)
		Beast.boulder(st, Transform3D(Basis(), Vector3(0, 1.0, 0)), Vector3.ONE * 0.72, Color(0.90, 0.12, 0.18), 3, 9)
		Beast.spike(st, Vector3(0, 1.3, 0), Vector3(0.25, 1.9, 0), 0.08, Color(0.3, 0.5, 0.2), 4))

static func snowball_mesh() -> ArrayMesh:
	return MeshUtil.cached("snowball", func(st: SurfaceTool):
		Beast.boulder(st, Transform3D(), Vector3.ONE * 2.2, Color(0.96, 0.98, 1.0), 4, 11)
		for k in 7: Beast.boulder(st, Transform3D(Basis(), Vector3(cos(k * 2.4), sin(k * 1.7) * 0.8, sin(k * 2.4)) * 0.85), Vector3.ONE * 0.7, Color(0.90, 0.95, 1.0), 5 + k, 7))

static func snowman_mesh() -> ArrayMesh:
	return MeshUtil.cached("snowman", func(st: SurfaceTool):
		var w := Color(0.97, 0.98, 1.0)
		for q in [[0.95, 2.3], [2.5, 1.7], [3.7, 1.25]]: Beast.boulder(st, Transform3D(Basis(), Vector3(0, q[0], 0)), Vector3.ONE * q[1], w, 6, 11)
		for s: float in [-1.0, 1.0]:
			Beast.boulder(st, Transform3D(Basis(), Vector3(s * 0.22, 3.9, -0.56)), Vector3.ONE * 0.18, Color(0.1, 0.1, 0.12), 1, 6)
			Beast.loft(st, [[Vector3(s * 0.7, 2.7, 0), 0.07, 0.07, Color(0.42, 0.29, 0.20)], [Vector3(s * 1.9, 3.3, -0.1), 0.05, 0.05, Color(0.42, 0.29, 0.20)]], 5)
		for k in 3: Beast.boulder(st, Transform3D(Basis(), Vector3(0, 2.1 + k * 0.4, -0.84 + absf(k - 1) * 0.06)), Vector3.ONE * 0.17, Color(0.1, 0.1, 0.12), 1, 6)
		Beast.spike(st, Vector3(0, 3.68, -0.55), Vector3(0, 3.62, -1.35), 0.26, Color(1.0, 0.52, 0.12), 7)
		Beast.loft(st, [[Vector3(0, 3.12, 0), 0.62, 0.62, Color(0.86, 0.20, 0.22)], [Vector3(0, 3.34, 0), 0.62, 0.62, Color(0.86, 0.20, 0.22)]], 12)
		Beast.loft(st, [[Vector3(0, 4.22, 0), 0.75, 0.75, Color(0.14, 0.15, 0.20)], [Vector3(0, 4.30, 0), 0.75, 0.75, Color(0.14, 0.15, 0.20)]], 12)
		Beast.loft(st, [[Vector3(0, 4.3, 0), 0.48, 0.48, Color(0.14, 0.15, 0.20)], [Vector3(0, 5.05, 0), 0.50, 0.50, Color(0.14, 0.15, 0.20)]], 12))

static func cracker_mesh() -> ArrayMesh:
	return MeshUtil.cached("crackers", func(st: SurfaceTool):
		for k in 12:
			var p := Vector3((k % 2) * 0.5 - 0.25, 0.28, k * 0.32 - 1.8)
			var b := Basis(Vector3.UP, 1.2 if k % 2 else -1.2)
			Beast.loft(st, [[p - b.z * 0.42, 0.15, 0.15, Color(0.92, 0.16, 0.14)], [p + b.z * 0.42, 0.15, 0.15, Color(0.92, 0.16, 0.14)]], 8)
			Beast.loft(st, [[p + b.z * 0.40, 0.155, 0.155, Color(1.0, 0.82, 0.25)], [p + b.z * 0.50, 0.155, 0.155, Color(1.0, 0.82, 0.25)]], 8)
		Beast.loft(st, [[Vector3(0, 0.36, -2.0), 0.05, 0.05, Color(0.85, 0.75, 0.5)], [Vector3(0, 0.36, 2.0), 0.05, 0.05, Color(0.85, 0.75, 0.5)], [Vector3(0.3, 0.7, 2.6), 0.05, 0.05, Color(0.85, 0.75, 0.5)]], 5))

static func ball_mesh(k: int) -> ArrayMesh:
	return MeshUtil.cached("bouncy%d" % k, func(st: SurfaceTool):
		var c: Color = Toys.PAPER[k]
		for j in 6:
			var a := -1.0 + j / 3.0
			var b := a + 1.0 / 3.0
			Beast.loft(st, [[Vector3(0, a, 0), sqrt(maxf(1.0 - a * a, 0.0)) + 0.01, sqrt(maxf(1.0 - a * a, 0.0)) + 0.01, c if j % 2 else Color(0.98, 0.97, 0.94)], [Vector3(0, b, 0), sqrt(maxf(1.0 - b * b, 0.0)) + 0.01, sqrt(maxf(1.0 - b * b, 0.0)) + 0.01, c]], 14))

static func pudding_mesh() -> ArrayMesh:
	return MeshUtil.cached("pudding", func(st: SurfaceTool):
		var y := Color(1.0, 0.86, 0.46)
		var b := Color(0.58, 0.28, 0.10)
		Beast.loft(st, [[Vector3(0, -2.0, 0), 3.2, 3.2, y], [Vector3(0, -0.4, 0), 2.9, 2.9, y.lightened(0.05)], [Vector3(0, 1.2, 0), 2.45, 2.45, b], [Vector3(0, 1.75, 0), 2.2, 2.2, b], [Vector3(0, 2.0, 0), 1.7, 1.7, b.lightened(0.05)]], 18)
		for k in 7: Beast.loft(st, [[Vector3(cos(k * 0.9) * 2.35, 1.3, sin(k * 0.9) * 2.35), 0.5, 0.4, b], [Vector3(cos(k * 0.9) * 2.72, 0.3 - 0.5 * (k % 3), sin(k * 0.9) * 2.72), 0.32, 0.26, b]], 7)
		for k in 6: Beast.boulder(st, Transform3D(Basis(), Vector3(cos(k * 1.047) * 0.6, 2.2, sin(k * 1.047) * 0.6)), Vector3.ONE * 0.95, Color(1.0, 0.98, 0.94), k, 8)
		Beast.boulder(st, Transform3D(Basis(), Vector3(0, 2.9, 0)), Vector3.ONE * 1.0, Color(0.90, 0.12, 0.18), 3, 10)
		for s: float in [-1.0, 1.0]:
			Beast.boulder(st, Transform3D(Basis(), Vector3(s * 0.9, -0.3, -2.8)), Vector3(0.42, 0.56, 0.3), Color(0.12, 0.10, 0.10), 5, 8)
			Beast.boulder(st, Transform3D(Basis(), Vector3(s * 1.55, -0.85, -2.62)), Vector3(0.6, 0.3, 0.3), Color(1.0, 0.58, 0.50), 5, 8)
		Beast.loft(st, [[Vector3(-0.35, -0.8, -2.95), 0.08, 0.08, Color(0.12, 0.10, 0.10)], [Vector3(0, -0.95, -2.98), 0.1, 0.1, Color(0.12, 0.10, 0.10)], [Vector3(0.35, -0.8, -2.95), 0.08, 0.08, Color(0.12, 0.10, 0.10)]], 6))

## The head hangs at the end of its handle: the origin is where the hand would be.
static func hammer_mesh() -> ArrayMesh:
	return MeshUtil.cached("toy_hammer", func(st: SurfaceTool):
		var r := Color(0.95, 0.24, 0.26)
		var y := Color(1.0, 0.82, 0.16)
		Beast.loft(st, [[Vector3(0, 0, 1.0), 0.55, 0.55, y], [Vector3(0, 0, -12.0), 0.5, 0.5, y]], 10)
		Beast.loft(st, [[Vector3(0, 0, 1.6), 0.8, 0.8, r], [Vector3(0, 0, -1.4), 0.75, 0.75, r]], 10)
		for s: float in [-1.0, 1.0]:
			for k in 4:          # the bellows that squeak
				Beast.loft(st, [[Vector3(0, s * (1.6 + k * 0.55), -12), 1.9, 1.9, y], [Vector3(0, s * (1.87 + k * 0.55), -12), 2.35, 2.35, r], [Vector3(0, s * (2.15 + k * 0.55), -12), 1.9, 1.9, y]], 14)
			Beast.loft(st, [[Vector3(0, s * 3.8, -12), 2.5, 2.5, r], [Vector3(0, s * 4.7, -12), 2.5, 2.5, r]], 16)
		Beast.loft(st, [[Vector3(0, -1.7, -12), 1.9, 1.9, r], [Vector3(0, 1.7, -12), 1.9, 1.9, r]], 14)
		for k in 5: Beast.spike(st, Vector3(2.0, 0, -12), Vector3(2.0, sin(k * 1.257) * 1.5, -12 + cos(k * 1.257) * 1.5), 0.9, y, 4))

static func fan_mesh() -> ArrayMesh:
	return MeshUtil.cached("fan_body", func(st: SurfaceTool):
		var w := Color(0.93, 0.95, 0.97)
		var b := Color(0.28, 0.55, 0.88)
		Beast.loft(st, [[Vector3(0, 0, 0), 3.6, 3.0, b], [Vector3(0, 0.8, 0), 3.0, 2.4, b]], 16)
		Beast.loft(st, [[Vector3(0, 0.6, 0), 0.7, 0.7, w], [Vector3(0, 7.0, 0), 0.5, 0.5, w]], 10)
		Beast.loft(st, [[Vector3(0, 8.5, 2.2), 1.2, 1.2, b], [Vector3(0, 8.5, -0.6), 1.5, 1.5, b]], 14)
		for z: float in [0.3, -1.9]:
			for r: float in [2.0, 3.6, 5.2]:
				for k in 20:
					var u := Vector3(cos(k * TAU / 20), sin(k * TAU / 20), 0) * r
					var v := Vector3(cos((k + 1) * TAU / 20), sin((k + 1) * TAU / 20), 0) * r
					var t := 0.16 if r > 5.0 else 0.06
					Beast.loft(st, [[Vector3(0, 8.5, z) + u, t, t, w], [Vector3(0, 8.5, z) + v, t, t, w]], 4)
			for k in 12: Beast.loft(st, [[Vector3(0, 8.5, z), 0.05, 0.05, w], [Vector3(cos(k * TAU / 12) * 5.2, 8.5 + sin(k * TAU / 12) * 5.2, z), 0.05, 0.05, w]], 4)
		for k in 20: Beast.loft(st, [[Vector3(cos(k * TAU / 20) * 5.2, 8.5 + sin(k * TAU / 20) * 5.2, 0.3), 0.08, 0.08, w], [Vector3(cos(k * TAU / 20) * 5.2, 8.5 + sin(k * TAU / 20) * 5.2, -1.9), 0.08, 0.08, w]], 4))

static func blade_mesh() -> ArrayMesh:
	return MeshUtil.cached("fan_blades", func(st: SurfaceTool):
		for k in 4:
			var b := Basis(Vector3.BACK, k * PI * 0.5)
			MeshUtil.add_box(st, b * Vector3(2.5, 0, 0), Vector3(4.2, 2.1, 0.16), Color(0.30, 0.75, 0.95), b * Basis(Vector3.RIGHT, 0.5))
		Beast.loft(st, [[Vector3(0, 0, 0.5), 0.9, 0.9, Color(1.0, 0.82, 0.16)], [Vector3(0, 0, -0.7), 0.5, 0.5, Color(1.0, 0.82, 0.16)]], 12))

static func bubble_mesh() -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 20
	m.rings = 12
	if _soap == null:
		_soap = ShaderMaterial.new()
		_soap.shader = load("res://scripts/soap.gdshader")
	m.material = _soap
	return m

# ---------------------------------------------------------------- what they do

func throw_(w: int, at: Vector3, out: Vector3, along: Vector3) -> void:
	used[w] = int(used.get(w, 0)) + 1
	match w:
		Arsenal.PEBBLE: pebble(at, out, along)
		Arsenal.CRACKERS: crackers(at, along)
		Arsenal.WATER: water(at)
		Arsenal.BALLS: balls(at, 26, 42.0, 40.0)
		Arsenal.PIE: pie(at, out, along)
		Arsenal.SNOW: snow(at)
		Arsenal.PUDDING: scene.toys.pudding(at)
		Arsenal.HAMMER: hammer(at, along)
		Arsenal.FAN: fan(at, along)
		Arsenal.BUBBLES: bubbles(at)

## It knocks out one window or chips one tile. Nobody will ever find out who it was.
func pebble(at: Vector3, out: Vector3, along: Vector3) -> void:
	var n := _node(pebble_mesh(), at - along * 26.0 + Vector3(0, 9, 0))
	n.scale = Vector3.ONE * 0.7
	scene.buildings.ensure(at, 0.3)
	var tw := n.create_tween()
	tw.tween_property(n, "position", at, 0.38)
	tw.parallel().tween_property(n, "rotation", Vector3(9, 5, 0), 0.38)
	tw.tween_callback(func():
		scene.fx.chips(at, out, 7, 4.0)
		scene.sfx.play("ball_hit_concrete", at, -8.0, 1.9, 0.02)
		for s: Structure in scene.towers.duplicate():
			if is_instance_valid(s) and s.reach(at) < 1.0:
				s.hit(at, 60.0, 0.4)      # enough for a pane of glass, not for a wall
				break
		for p in _crowd(at, 7.0): scene.pranks.tease(p, "hop", 1.2))
	tw.tween_property(n, "position", at + out * 2.0 + Vector3(randf_range(-2, 2), 1.5, randf_range(-2, 2)), 0.22)
	tw.tween_property(n, "position", at + out * 2.5 + Vector3(randf_range(-2, 2), -0.4, randf_range(-2, 2)), 0.25)
	tw.tween_interval(3.0)
	tw.tween_callback(n.queue_free)

func water(at: Vector3, high := 45.0) -> void:
	_drop(water_mesh(), at, high, 1.9, Vector3(0.6, 1.5, 0), func():
		for k in 3: scene.waters[0].splash(at + Vector3(randf_range(-2, 2), 0.3, randf_range(-2, 2)), 2.2)
		scene.sfx.play("balloon_pop", at, 2.0, 0.7, 0.02)
		scene.sfx.play("water_splash", at, 3.0, 0.8, 0.02)
		scene.fires.douse(at, 12.0, 20.0)
		for p in _crowd(at, 8.0): scene.pranks.tease(p, "wet", randf_range(2.4, 4.0))
		_shove(at, Vector3.ZERO, 7.0, 4.0))

func pie(at: Vector3, out: Vector3, along: Vector3) -> void:
	var n := _node(pie_mesh(), at - along * 40.0 + Vector3(0, 15, 0))
	n.scale = Vector3.ONE * 2.4
	scene.sfx.play("heavy_whoosh", at, -8.0, 1.3, 0.1)
	var face := Basis(Quaternion(Vector3.UP, -along.normalized() if out.y < 0.7 else Vector3.DOWN))      # the cream goes first
	n.basis = face.scaled(Vector3.ONE * 2.4)
	var tw := n.create_tween()
	tw.tween_property(n, "position", at + out * 0.6, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		splat(at, 6.0, Color(1.0, 0.98, 0.93), out)
		scene.sfx.play("raspberry", at, -2.0, 0.8, 0.05)
		scene.fx.puff(at, 2.0, 10, true)
		for p in _crowd(at, 7.0): scene.pranks.tease(p, "wet", randf_range(3.0, 4.5)))
	tw.tween_interval(0.5)
	tw.tween_property(n, "position", at + out * 1.0 - Vector3(0, minf(at.y, 30.0), 0), 0.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(n, "scale", Vector3.ONE * 0.02, 0.4)
	tw.tween_callback(n.queue_free)

## A blot on whatever is there, ground or wall. It fades.
func splat(at: Vector3, r: float, c: Color, out := Vector3.UP) -> void:
	if _blot == null:
		var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var v := Vector2(x - 63.5, y - 63.5) / 63.5
				var a := v.angle()
				var edge := 0.66 + 0.12 * sin(a * 5.0 + 1.0) + 0.09 * sin(a * 9.0) + 0.07 * sin(a * 14.0 + 2.0)
				img.set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(edge - 0.05, edge + 0.01, v.length())))
		img.generate_mipmaps()
		_blot = ImageTexture.create_from_image(img)
	var d := Decal.new()
	d.texture_albedo = _blot
	d.modulate = c
	d.size = Vector3(r * 2.0, 6.0, r * 2.0)
	d.normal_fade = 0.1
	add_child(d)
	var up := out.normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.8 else Vector3.RIGHT).normalized()
	d.global_transform = Transform3D(Basis(x, up, x.cross(up)).rotated(up, randf() * TAU), at)
	_splats.append([d, 0.0])
	while _splats.size() > SPLATS: _splats.pop_front()[0].queue_free()

func snow(at: Vector3) -> void:
	_drop(snowball_mesh(), at, 50.0, 2.6, Vector3(2, 1, 0), func():
		scene.fx.puff(at, 3.5, 16, true)
		scene.sfx.play("ball_drop_ground", at, -2.0, 1.5, 0.05)
		for k in 7: splat(Vector3(at.x, City.height(at.x, at.z), at.z) + Vector3(cos(k * 1.05), 0, sin(k * 1.05)) * (8.5 if k else 0.0), 7.5, Color(0.97, 0.99, 1.0))
		scene.fires.douse(at, 18.0, 20.0)
		for p in _crowd(at, 16.0): scene.pranks.tease(p, "dance" if randf() < 0.5 else "hop", randf_range(3.0, 7.0))
		if out_of_doors(at):
			var b: RigidBody3D = scene._body(0.3, false)
			scene._solid(b, Vector3(1.6, 4.6, 1.6), Vector3(0, 2.3, 0))
			var m := MeshInstance3D.new()
			m.mesh = snowman_mesh()
			b.add_child(m)
			b.global_position = at + Vector3(0, 0.1, 0)
			b.rotation.y = randf() * TAU
			b.reset_physics_interpolation()
			_balls.append([b, 0.0, 70.0])
		var p := CPUParticles3D.new()
		p.amount = 260
		p.lifetime = 5.0
		var q := BoxMesh.new()
		q.size = Vector3.ONE * 0.16
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1, 1, 1)
		q.material = mat
		p.mesh = q
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(17, 1, 17)
		p.direction = Vector3.DOWN
		p.spread = 12.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 5.0
		p.gravity = Vector3(0.3, -0.2, 0.1)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		p.position = Vector3(at.x, at.y + 22.0, at.z)
		_flakes.append([p, 0.0]))

func out_of_doors(at: Vector3) -> bool:
	return at.y < City.height(at.x, at.z) + 1.0 and at.y > City.SEA_Y

func balls(at: Vector3, n: int, high: float, long: float, size := 1.0, ice := false) -> void:
	scene.buildings.prepare(at, 3.0)
	for i in n:
		while _balls.size() >= BALLS: _away(_balls.pop_front()[0])
		var b: RigidBody3D = scene._body(0.05, false)
		var r := randf_range(0.5, 1.05) * size
		var cs := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = r
		cs.shape = s
		b.add_child(cs)
		var m := MeshInstance3D.new()
		m.mesh = MeshUtil.cached("hailstone", func(st: SurfaceTool): Beast.boulder(st, Transform3D(), Vector3.ONE * 2.0, Color(0.85, 0.95, 1.0), 4, 8)) if ice else ball_mesh(i % 6)
		m.material_override = MeshUtil.material()
		m.scale = Vector3.ONE * r
		b.add_child(m)
		Matter.make(b, "rubber", 0.06 * r)
		b.physics_material_override = b.physics_material_override.duplicate()
		b.physics_material_override.bounce = 0.35 if ice else 0.82
		b.continuous_cd = true
		var a := i * 2.4
		b.global_position = at + Vector3(cos(a), 0, sin(a)) * 1.5 * sqrt(i) + Vector3(0, high + i * 0.7, 0)
		b.linear_velocity = Vector3(randf_range(-3, 3), -6.0, randf_range(-3, 3))
		b.reset_physics_interpolation()
		_balls.append([b, 0.0, long + randf() * 6.0])
	scene.sfx.play("boing", at, -4.0, 1.5, 0.05)
	for p in _crowd(at, 12.0): scene.pranks.tease(p, "hop", 1.6)

func hail(at: Vector3, n: int) -> void:
	balls(at, n, 30.0, 9.0, 0.7, true)

func _away(b) -> void:
	if not is_instance_valid(b): return
	scene.fx.puff(b.global_position, 0.6, 3)
	scene.props.erase(b)
	b.queue_free()

func crackers(at: Vector3, along: Vector3) -> void:
	var n := _node(cracker_mesh(), at)
	n.basis = Basis.looking_at(-along if along.length() > 0.1 else Vector3.FORWARD).scaled(Vector3.ONE * 1.3)
	scene.sfx.play("fuse_burning", at, -2.0, 1.3, 0.05)
	for k in 26: _pops.append([scene.t + 1.1 + k * 0.11 + randf() * 0.06, at + n.basis.z * (1.9 - k * 0.15) * 1.0, n if k == 25 else null])

func _snap(at: Vector3) -> void:
	scene.sfx.play("balloon_pop", at, 2.0, randf_range(1.1, 1.7), 0.02)
	var m := _node(MeshUtil.cached("snap", func(st: SurfaceTool): for k in 9: Beast.spike(st, Vector3.ZERO, Vector3(cos(k * 2.4), 0.5 + sin(k * 1.9) * 0.6, sin(k * 2.4)) * 1.5, 0.5, Color(1.0, 0.85, 0.35, 0.0), 4)), at + Vector3(randf_range(-0.6, 0.6), 0.7, randf_range(-0.6, 0.6)), true)
	m.rotation.y = randf() * TAU
	m.create_tween().tween_property(m, "scale", Vector3.ONE * 0.05, 0.16)
	get_tree().create_timer(0.17, false, true).timeout.connect(m.queue_free)
	if randf() < 0.3: scene.fx.puff(at, 0.6, 3)
	for p in _crowd(at, 11.0):
		if p.joke <= 0.0: scene.pranks.tease(p, "hop", randf_range(0.9, 1.6))

func hammer(at: Vector3, along: Vector3) -> void:
	along = along.normalized() if along.length() > 0.1 else Vector3.FORWARD
	var n := _node(hammer_mesh(), at - along * 12.0 + Vector3(0, 4.7, 0))
	n.basis = Basis.looking_at(along)
	_hammers.append([n, 0.0, at, false, n.basis])
	scene.buildings.prepare(at, 3.0)

func _squeak(at: Vector3) -> void:
	scene.sfx.play("boing", at, 4.0, 1.9, 0.02)
	scene.sfx.play("raspberry", at, -6.0, 2.2, 0.02)
	scene.fx.puff(at, 2.0, 12, true)
	scene.add_trauma(0.12)
	scene.sfx.play("sparkle", at, -6.0, 1.3, 0.05)
	for p in _crowd(at, 9.0): scene.pranks.tease(p, "hop", randf_range(1.4, 2.4))
	_shove(at, Vector3.ZERO, 9.0, 5.0)
	for u in scene.traffic.cars.duplicate():      # the cars jump, and that is all
		if u.body and u.pos.distance_to(at) < 7.0 and u.body.freeze: scene.forces.loosen(u.body, Vector3(0, 4.5, 0))

func fan(at: Vector3, along: Vector3) -> void:
	along = along.normalized() if along.length() > 0.1 else Vector3.FORWARD
	var p := at - along * 9.0
	p.y = at.y
	var n := _node(fan_mesh(), p)
	n.basis = Basis.looking_at(along)
	var b := _node(blade_mesh(), p)
	b.reparent(n)
	b.transform = Transform3D(Basis(), Vector3(0, 8.5, -1.0))
	n.scale = Vector3.ONE * 0.05
	n.create_tween().tween_property(n, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fans.append([n, b, at, along, 0.0])
	scene.sfx.play("jet_pass", at, -8.0, 1.6, 0.05)

## Wind: takes along what is light, and hats.
func gust(at: Vector3, dir: Vector3, r: float, speed: float) -> void:
	dir = dir.normalized()
	_shove(at, dir, r, speed)
	for p in _crowd(at, r * 0.55):
		if randf() < 0.05 and speed > 9.0:
			p.fear = at
			scene.people._throw(p, dir * speed * 0.5 + Vector3(0, 3.0, 0))
			p.harm = false
		elif randf() < 0.1: scene.pranks.tease(p, "hop", 1.0)

## Everything loose and light round `at`: along `dir`, or outwards.
func _shove(at: Vector3, dir: Vector3, r: float, speed: float) -> void:
	scene.scenery.ensure(at, r)
	for l in [scene.props, scene.blast_fx.chunks, scene._loose, scene._things]:
		for b in l:
			if not is_instance_valid(b) or b.freeze or b.mass > 3.0: continue
			var off: Vector3 = b.global_position - at
			if off.length() > r or b.linear_velocity.length() > speed * 1.2: continue
			var d := dir if dir != Vector3.ZERO else (off * Vector3(1, 0, 1)).normalized()
			Matter.push(b, d + Vector3(0, 0.35, 0), speed * (1.0 - off.length() / r) * 0.6, 0.6)

func bubbles(at: Vector3) -> void:
	scene.sfx.play("sparkle", at, -2.0, 1.5, 0.05)
	var who := _crowd(at, 16.0)
	who.shuffle()
	for i in 44:
		var a := i * 2.4
		var r := randf_range(0.35, 1.3)
		_bubble(at + Vector3(cos(a), 0, sin(a)) * 2.0 * sqrt(i) + Vector3(0, 0.6 + randf() * 2.0, 0), r, null)
	for p in who.slice(0, 7):    # some of them go for a ride
		p.fear = at
		scene.people._throw(p, Vector3(0, 1.5, 0))
		p.harm = false
		p.body.angular_velocity = Vector3.ZERO
		_bubble(p.body.global_position, 1.7, p)
		lifted += 1

func _bubble(at: Vector3, r: float, who) -> void:
	var n := MeshInstance3D.new()
	n.mesh = bubble_mesh()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(n)
	n.position = at
	n.scale = Vector3.ONE * r
	_bubbles.append([n, Vector3(randf_range(-1, 1), randf_range(1.5, 4.0), randf_range(-1, 1)), -randf() * 3.0, who, r])

# ----------------------------------------------------------------

func _physics_process(dt: float) -> void:
	for i in range(_down.size() - 1, -1, -1):
		var q: Array = _down[i]
		q[1] += Matter.G * 2.0 * dt
		q[0].position.y -= q[1] * dt
		q[0].rotation += (q[4] as Vector3) * dt
		if q[0].position.y <= q[2].y:
			_down.remove_at(i)
			q[0].queue_free()
			q[3].call()
	for i in range(_balls.size() - 1, -1, -1):
		var q: Array = _balls[i]
		q[1] += dt
		if not is_instance_valid(q[0]) or q[0].is_queued_for_deletion(): _balls.remove_at(i)
		elif q[1] > q[2] or q[0].global_position.y < -60.0:
			_away(q[0])
			_balls.remove_at(i)
		elif q[1] < 12.0 and i % 4 == Engine.get_physics_frames() % 4 and q[0].get_contact_count() > 0 and q[0].linear_velocity.length() > 4.0:
			scene.sfx.play("boing", q[0].global_position, -14.0, 2.0, 0.15)
	for i in range(_splats.size() - 1, -1, -1):
		var q: Array = _splats[i]
		q[1] += dt
		if q[1] > 45.0: q[0].modulate.a = 1.0 - (q[1] - 45.0) / 15.0
		if q[1] > 60.0:
			q[0].queue_free()
			_splats.remove_at(i)
	for i in range(_flakes.size() - 1, -1, -1):
		var q: Array = _flakes[i]
		q[1] += dt
		if q[1] > 14.0: q[0].emitting = false
		if q[1] > 20.0:
			q[0].queue_free()
			_flakes.remove_at(i)
	for q in _pops.duplicate():
		if scene.t >= q[0]:
			_pops.erase(q)
			_snap(q[1])
			if q[2]: q[2].queue_free()
	for i in range(_hammers.size() - 1, -1, -1):
		var h: Array = _hammers[i]
		h[1] += dt
		var t: float = h[1]
		var up := 1.5 * smoothstep(0.0, 0.5, t) * (1.0 - pow(smoothstep(0.55, 0.78, t), 2.0))
		if t > 0.78: up = 0.28 * absf(sin((t - 0.78) * 9.0)) * exp(-(t - 0.78) * 4.0)
		h[0].basis = (h[4] as Basis) * Basis(Vector3.RIGHT, up)
		if t > 0.78 and not h[3]:
			h[3] = true
			_squeak(h[2])
		if t > 0.78 and t < 1.1: h[0].scale = Vector3(1.0 + 0.1 * sin((t - 0.78) * 30.0) * exp(-(t - 0.78) * 9.0), 1.0, 1.0)
		if t > 2.2: h[0].scale = Vector3.ONE * maxf(1.0 - (t - 2.2) / 0.3, 0.02)
		if t > 2.5:
			h[0].queue_free()
			_hammers.remove_at(i)
	for i in range(_fans.size() - 1, -1, -1):
		var f: Array = _fans[i]
		f[4] += dt
		f[1].rotation.z += dt * 26.0 * smoothstep(0.2, 1.0, f[4]) * (1.0 - smoothstep(5.0, 6.5, f[4]))
		if f[4] > 0.6 and f[4] < 5.2 and Engine.get_physics_frames() % 6 == 0:
			for s: float in [4.0, 16.0, 29.0, 43.0]: gust((f[2] as Vector3) - f[3] * 9.0 + f[3] * s, f[3], 8.0 + s * 0.12, 13.0 - s * 0.12)
			_streak(f[2], f[3])
		if f[4] > 6.6: f[0].scale = Vector3.ONE * maxf(1.0 - (f[4] - 6.6) / 0.4, 0.02)
		if f[4] > 7.0:
			f[0].queue_free()
			_fans.remove_at(i)
	_float(dt)

## Leaves and streaks that show the wind.
func _streak(at: Vector3, dir: Vector3) -> void:
	var side := dir.cross(Vector3.UP)
	var n := _node(MeshUtil.box_mesh(Vector3(0.1, 0.1, 5.0), Color(0.95, 0.98, 1.0)) if randf() < 0.6 else MeshUtil.box_mesh(Vector3(0.5, 0.05, 0.7), Color(0.55, 0.75, 0.30)), at - dir * 6.0 + side * randf_range(-5, 5) + Vector3(0, randf_range(1.0, 12.0), 0))
	n.basis = Basis.looking_at(dir)
	var tw := n.create_tween()
	tw.tween_property(n, "position", n.position + dir * 52.0 + Vector3(0, randf_range(-1, 3), 0), 1.3)
	tw.tween_callback(n.queue_free)

func _float(dt: float) -> void:
	for i in range(_bubbles.size() - 1, -1, -1):
		var q: Array = _bubbles[i]
		q[2] += dt
		var n: MeshInstance3D = q[0]
		var t: float = q[2]
		var gone := false
		if q[3] != null:         # somebody is in it: up, along, and down again as softly
			var b: RigidBody3D = q[3].body
			if b == null or not is_instance_valid(b): gone = true
			else:
				var up := 2.6 if t < 1.5 else (-2.2 if t > 3.5 else 0.3)
				b.linear_velocity = Vector3(sin(t * 0.9 + i) * 1.2, up, cos(t * 0.7 + i) * 1.2)
				b.angular_velocity = Vector3(0, 0.6, 0)
				n.position = b.global_position
				var low := City.height(b.global_position.x, b.global_position.z)
				if t > 3.5 and (b.global_position.y < low + 1.6 or b.get_contact_count() > 0 or t > 12.0) or t > 14.0: gone = true
		else:
			q[1] = (q[1] as Vector3).lerp(Vector3(sin(t * 1.3 + i) * 1.1 + 0.8, 1.7, cos(t * 1.1 + i * 2.0) * 1.1), 1.0 - exp(-0.8 * dt))
			n.position += q[1] * dt
			gone = t > 7.0 + (i % 5)
		var w := 0.07 * sin(t * 5.0 + i)
		n.scale = Vector3(1.0 + w, 1.0 - w, 1.0 + w) * float(q[4])
		if gone:
			scene.sfx.play("balloon_pop", n.position, -12.0, 2.0, 0.06)
			n.queue_free()
			_bubbles.remove_at(i)
