class_name Icons
extends Node
## Pictures for the menu, taken of the very models the game uses: each is set up in a little studio, photographed once and kept.

const SIZE := Vector2i(300, 230)

static var shots := {}           # name -> ImageTexture

signal done(what: String)

var _todo: Array = []

## [mesh, place, turn (degrees), size, does it shine by day?]
static func scene_of(what: String) -> Array:
	var ground := func(c: Color) -> Array: return [_disc(c), Vector3(0, -0.06, 0), Vector3.ZERO, 1.0]
	match what:
		"w0": return [[Arsenal.bomb_mesh(), Vector3(0, 1.25, 0), Vector3(62, 25, 0), 0.75], [_crater(), Vector3.ZERO, Vector3.ZERO, 0.72]]
		"w1": return [[Arsenal.bomb_mesh(), Vector3(0, 1.45, 0), Vector3(58, 28, 0), 1.12], [_crater(), Vector3.ZERO, Vector3.ZERO, 1.05]]
		"w2": return [[Arsenal.buster_mesh(), Vector3(0.1, 1.5, 0), Vector3(82, 0, 0), 1.0], [_layers(), Vector3(0, -0.1, 0), Vector3.ZERO, 1.0]]
		"w3": return [[Arsenal.bomb_mesh(), Vector3(-0.2, 2.2, 0), Vector3(55, 30, 0), 0.8]] + range(7).map(func(k): return [Arsenal.bomb_mesh(), Vector3(-1.5 + k * 0.55, 0.75 - absf(k - 3) * 0.16 + (k % 2) * 0.35, 0.6 + (k % 3) * 0.4), Vector3(80, k * 30, 0), 0.34])
		"w4": return [[Arsenal.bomber_mesh(), Vector3(0, 1.9, 0), Vector3(18, 145, 0), 0.17]] + range(4).map(func(k): return [Arsenal.bomb_mesh(), Vector3(-1.2 + k * 0.72, 0.55 - k * 0.1, 0.5), Vector3(70, 25, 0), 0.32])
		"w5": return [[Arsenal.firebomb_mesh(), Vector3(0, 1.2, 0.2), Vector3(52, 28, 0), 0.95], [_flames(), Vector3(0, -0.1, -0.1), Vector3.ZERO, 1.25, true]]
		"w6": return [[Arsenal.missile_mesh(), Vector3(0, 1.3, 0), Vector3(16, 58, 0), 0.92, true], [_smoke(), Vector3(-1.35, 0.72, -0.9), Vector3.ZERO, 0.9]]
		"w7": return [[Arsenal.dynamite_mesh(), Vector3(0, 0.75, 0), Vector3(18, 32, 0), 2.0]]
		"w8": return [[Toys.ball_mesh(), Vector3(0, 1.15, 0), Vector3(60, 20, 0), 1.0]] + range(16).map(func(k): return [MeshUtil.box_mesh(Vector3(0.30, 0.04, 0.18), Toys.PAPER[k % 6]), Vector3(cos(k * 2.4) * (1.35 + 0.12 * (k % 5)), 0.25 + (k % 7) * 0.33, sin(k * 2.4) * 0.8 - 0.2), Vector3(k * 40, k * 70, k * 25), 1.0])
		"w9": return [[Toys.duck_mesh(), Vector3(0, 1.05, 0), Vector3(0, 215, 0), 0.52]]
		"w10": return [[Arsenal.bowling_mesh(), Vector3(0, 1.3, 0), Vector3(20, 25, 0), 1.3], [_disc(Color(0.80, 0.58, 0.34)), Vector3(0, -0.06, 0), Vector3.ZERO, 1.0]] + [[_pin(), Vector3(-1.9, 0, -1.2), Vector3(0, 0, 18), 1.0], [_pin(), Vector3(1.9, 0, -1.2), Vector3(0, 0, -24), 1.0]]
		"w11": return [[_ray(), Vector3(0, 0, 0), Vector3.ZERO, 1.0, true], [_crater(), Vector3.ZERO, Vector3.ZERO, 0.8]]
		"w12": return [[Arsenal.hole_mesh(), Vector3(0, 1.25, 0), Vector3(24, 0, 14), 0.78, true]] + range(7).map(func(k): return [MeshUtil.box_mesh(Vector3(0.34, 0.26, 0.3), [Color(0.7, 0.68, 0.64), Color(0.8, 0.35, 0.25), Color(0.4, 0.45, 0.5)][k % 3]), Vector3(cos(k * 0.9) * 2.0, 1.2 + sin(k * 2.0) * 0.8, sin(k * 0.9) * 1.2), Vector3(k * 40, k * 30, 0), 1.0])
		"w13": return [[Trifles.pebble_mesh(), Vector3(0, 1.0, 0), Vector3(20, 30, 10), 2.3]]
		"w14": return [[Trifles.cracker_mesh(), Vector3(0, 0.7, 0), Vector3(20, 62, 0), 1.0]]
		"w15": return [[Trifles.water_mesh(), Vector3(0, 1.25, 0), Vector3(0, 10, 14), 1.05]]
		"w16": return range(6).map(func(k): return [Trifles.ball_mesh(k), Vector3([-1.2, 0.1, 1.3, -0.6, 0.8, 0.0][k], [0.6, 0.5, 0.65, 1.7, 1.75, 2.7][k], [0.2, 0.7, 0.1, -0.3, -0.4, -0.7][k]), Vector3(k * 50, k * 30, 20), 0.62])
		"w17": return [[Trifles.pie_mesh(), Vector3(0, 1.0, 0), Vector3(28, 0, 8), 1.05]]
		"w18": return [[Trifles.snowman_mesh(), Vector3(0.25, -0.05, -0.3), Vector3(0, 195, 0), 0.52], [Trifles.snowball_mesh(), Vector3(-1.35, 0.5, 0.5), Vector3.ZERO, 0.45], [_disc(Color(0.93, 0.96, 1.0)), Vector3(0, -0.06, 0), Vector3.ZERO, 1.0]]
		"w19": return [[Trifles.pudding_mesh(), Vector3(0, 0.95, 0), Vector3(0, 195, 0), 0.48]]
		"w20": return [[Trifles.hammer_mesh(), Vector3(-1.8, 0.2, 0.6), Vector3(38, -62, 0), 0.22]]
		"w21": return [[Trifles.fan_mesh(), Vector3(0, -0.2, 0), Vector3(0, 205, 0), 0.19], [Trifles.blade_mesh(), Vector3(-0.06, 1.42, 0.16), Vector3(0, 205, 20), 0.19]]
		"w22": return range(5).map(func(k): return [Trifles.bubble_mesh(), Vector3([-1.1, 0.5, 1.5, -0.3, -1.7][k], [0.8, 1.2, 2.2, 2.4, 2.1][k], 0), Vector3.ZERO, [0.75, 1.05, 0.5, 0.45, 0.35][k]])
		"e5": return [[_cone(), Vector3(0, 0, 0), Vector3.ZERO, 1.0, true]]
		"e0": return range(5).map(func(k): return [Swarm.rat_mesh(), Vector3([0.0, -0.95, 0.95, -0.4, 0.75][k], [0.25, 0.45, 0.42, 1.0, 1.05][k], [0.9, 0.2, 0.0, -0.9, -1.0][k]), Vector3(0, [205, 170, 225, 190, 215][k], 0), [2.0, 1.7, 1.7, 1.4, 1.4][k]]) + [ground.call(Color(0.30, 0.32, 0.37))]
		"e1": return [[Swarm.alien_mesh(), Vector3(0.05, 0.1, 0.4), Vector3(0, 212, 0), 1.35], [Swarm.alien_mesh(), Vector3(-1.1, 0.5, -1.2), Vector3(0, 170, 0), 0.95], [Swarm.alien_mesh(), Vector3(1.25, 0.5, -1.1), Vector3(0, 230, 0), 0.95], ground.call(Color(0.20, 0.24, 0.36))]
		"e2": return [[_money(), Vector3(0, 0, 0), Vector3(0, 28, 0), 1.0]]
		"e3": return [[_spark(Color(1.0, 0.36, 0.40, 0.0)), Vector3(-0.7, 1.9, -0.4), Vector3.ZERO, 1.0, true], [_spark(Color(0.35, 0.75, 1.0, 0.0)), Vector3(0.95, 1.35, 0), Vector3(20, 30, 0), 0.8, true], [_spark(Color(1.0, 0.85, 0.35, 0.0)), Vector3(-0.1, 0.65, 0.5), Vector3(10, 60, 40), 0.62, true]]
		"e4": return [[_meteor(), Vector3(-0.35, 0.95, 0.3), Vector3(20, 30, 10), 1.7, true], [_trail(), Vector3(-0.35, 0.95, 0.3), Vector3.ZERO, 1.0, true]]
	return []

static func _pin() -> ArrayMesh:
	return MeshUtil.cached("icon_pin", func(st: SurfaceTool):
		var w := Color(0.97, 0.97, 0.95)
		Beast.loft(st, [[Vector3(0, 0, 0), 0.22, 0.22, w], [Vector3(0, 0.5, 0), 0.38, 0.38, w], [Vector3(0, 1.1, 0), 0.20, 0.20, Color(0.85, 0.2, 0.2)], [Vector3(0, 1.25, 0), 0.18, 0.18, w], [Vector3(0, 1.55, 0), 0.25, 0.25, w], [Vector3(0, 1.8, 0), 0.08, 0.08, w]], 12))

static func _ray() -> ArrayMesh:
	return MeshUtil.cached("icon_ray", func(st: SurfaceTool):
		Beast.loft(st, [[Vector3(0, 0, 0), 0.5, 0.5, Color(1.0, 0.80, 0.30, 0.0)], [Vector3(0.9, 4.2, -1.0), 0.28, 0.28, Color(1.0, 0.80, 0.30, 0.0)]], 12)
		for k in 9: Beast.spike(st, Vector3(0, 0.1, 0), Vector3(cos(k * 0.7) * 1.7, 0.5 + 0.5 * (k % 3), sin(k * 0.7) * 1.7), 0.35, Color(1.0, 0.55, 0.15, 0.0), 5))

static func _cone() -> ArrayMesh:
	return MeshUtil.cached("icon_volcano", func(st: SurfaceTool):
		var c := Color(0.40, 0.33, 0.32)
		Beast.loft(st, [[Vector3(0, -0.1, 0), 2.5, 2.3, Color(0.38, 0.52, 0.30)], [Vector3(0, 0.7, 0), 1.6, 1.5, c], [Vector3(0, 1.5, 0), 0.75, 0.72, c]], 12)
		for k in 4: Beast.loft(st, [[Vector3(cos(k * 1.4 + 0.9) * 0.6, 1.5, sin(k * 1.4 + 0.9) * 0.6), 0.14, 0.12, Color(1.0, 0.40, 0.05, 0.0)], [Vector3(cos(k * 1.4 + 0.9) * 1.5, 0.75, sin(k * 1.4 + 0.9) * 1.4), 0.16, 0.12, Color(1.0, 0.40, 0.05, 0.0)], [Vector3(cos(k * 1.4 + 0.9) * 2.1, 0.25, sin(k * 1.4 + 0.9) * 1.9), 0.10, 0.10, Color(1.0, 0.40, 0.05, 0.0)]], 6)
		for k in 7: Beast.spike(st, Vector3(0, 1.3, 0), Vector3(cos(k * 0.9) * 0.8, 2.5 + 0.3 * (k % 3), sin(k * 0.9) * 0.6), 0.5, Color(1.0, 0.55 if k % 2 else 0.35, 0.10, 0.0), 5)
		for k in 6: Beast.boulder(st, Transform3D(Basis(), Vector3(sin(k * 2.0) * 0.7 + k * 0.15, 2.7 + k * 0.16, -0.5)), Vector3.ONE * (0.9 + 0.1 * k), Color(0.45, 0.43, 0.46), k, 8))

static func _disc(c: Color) -> ArrayMesh:
	return MeshUtil.cached("icon_disc%s" % c.to_html(), func(st: SurfaceTool): _ring(st, 2.3, 0.0, -0.18, c))

static func _ring(st: SurfaceTool, r: float, y0: float, y1: float, c: Color, rough := 0.0) -> void:
	var ring := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 16:
		ring.append(Vector2(cos(i * TAU / 16), sin(i * TAU / 16)) * r * (1.0 + rng.randf_range(-rough, rough)))
	BlastFx._prism(st, ring, y0, y1, c, 1.0)

static func _crater() -> ArrayMesh:
	return MeshUtil.cached("icon_crater", func(st: SurfaceTool):
		_ring(st, 2.1, 0.0, -0.25, Color(0.27, 0.29, 0.33), 0.05)
		_ring(st, 1.35, 0.06, 0.0, Color(0.42, 0.28, 0.19), 0.12)
		_ring(st, 0.9, 0.10, 0.0, Color(0.20, 0.13, 0.10), 0.12)
		for k in 9:
			var a := k * 0.7
			Beast.boulder(st, Transform3D(Basis(), Vector3(cos(a) * 1.45, 0.14, sin(a) * 1.45)), Vector3.ONE * (0.32 + 0.14 * (k % 3)), Color(0.36, 0.37, 0.41) if k % 2 else Color(0.55, 0.37, 0.24), k, 5))

static func _layers() -> ArrayMesh:
	return MeshUtil.cached("icon_layers", func(st: SurfaceTool):
		var y := 0.5
		for q in [[0.18, Color(0.27, 0.29, 0.33)], [0.24, Color(0.62, 0.59, 0.54)], [0.42, Color(0.52, 0.34, 0.21)], [0.42, Color(0.70, 0.45, 0.27)], [0.45, Color(0.55, 0.55, 0.57)]]:
			for s: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(s * 1.35, y - q[0] * 0.5, 0), Vector3(1.6, q[0] * 0.98, 1.5), q[1])
			MeshUtil.add_box(st, Vector3(0, y - q[0] * 0.5, -0.6), Vector3(1.2, q[0] * 0.98, 0.3), q[1].darkened(0.3))
			y -= q[0])

static func _flames() -> ArrayMesh:
	return MeshUtil.cached("icon_flames", func(st: SurfaceTool):
		for k in 9:
			var a := k * 0.698
			var r := 0.95 if k % 2 else 0.65
			var h := 1.5 + 0.7 * sin(k * 2.3)
			Beast.spike(st, Vector3(cos(a) * r, 0, sin(a) * r), Vector3(cos(a) * r * 0.9, h, sin(a) * r * 0.8), 0.72, Color(1.0, 0.36, 0.08, 0.0) if k % 3 else Color(1.0, 0.62, 0.12, 0.0), 5)
			Beast.spike(st, Vector3(cos(a) * r * 1.1, 0, sin(a) * r * 1.1 + 0.12), Vector3(cos(a) * r, h * 0.55, sin(a) * r + 0.12), 0.4, Color(1.0, 0.86, 0.35, 0.0), 5))

static func _smoke() -> ArrayMesh:
	return MeshUtil.cached("icon_smoke", func(st: SurfaceTool):
		for k in 6:
			Beast.boulder(st, Transform3D(Basis(), Vector3(-k * 0.42, -k * 0.13 + 0.1 * (k % 2), -k * 0.28)), Vector3.ONE * (0.42 + k * 0.12), Color(0.86, 0.87, 0.90), k + 3, 7))

static func _money() -> ArrayMesh:
	return MeshUtil.cached("icon_money", func(st: SurfaceTool):
		var g := Color(0.42, 0.72, 0.46)
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		for q in [[Vector3(-0.75, 0, 0.35), 5], [Vector3(0.8, 0, 0.2), 4], [Vector3(0.05, 0, -0.8), 8]]:
			for k in q[1]:
				var at: Vector3 = q[0] + Vector3(rng.randf_range(-0.04, 0.04), 0.13 + k * 0.23, rng.randf_range(-0.04, 0.04))
				MeshUtil.add_box(st, at, Vector3(1.35, 0.2, 0.72), g.lightened(0.05 * (k % 2)))
				MeshUtil.add_box(st, at, Vector3(0.30, 0.215, 0.735), Color(0.96, 0.95, 0.86))
				if k == q[1] - 1:
					MeshUtil.add_box(st, at + Vector3(0, 0.10, 0), Vector3(1.15, 0.02, 0.56), g.lightened(0.28))
					MeshUtil.add_box(st, at + Vector3(0, 0.115, 0), Vector3(0.34, 0.02, 0.34), Color(0.96, 0.95, 0.86), Basis(Vector3.UP, PI * 0.25))
		for k in 5:
			MeshUtil.add_box(st, Vector3(-1.5 + k * 0.75, 2.0 + 0.35 * sin(k * 2.0), 0.3 - k * 0.1), Vector3(0.62, 0.03, 0.32), g.lightened(0.15), Basis.from_euler(Vector3(0.6 * sin(k * 3.0), k, 0.5 * cos(k * 2.0)))))

static func _spark(c: Color) -> ArrayMesh:
	return MeshUtil.cached("icon_spark%s" % c.to_html(), func(st: SurfaceTool):
		for k in 26:
			var y := 1.0 - (k + 0.5) / 13.0
			var r := sqrt(1.0 - y * y)
			var d := Vector3(cos(k * 2.4) * r, y, sin(k * 2.4) * r)
			Beast.spike(st, d * 0.95, d * 0.25, 0.10, c, 4)
			MeshUtil.add_box(st, d * 1.02, Vector3.ONE * 0.13, c.lightened(0.5) if false else Color(c.r * 0.5 + 0.5, c.g * 0.5 + 0.5, c.b * 0.5 + 0.5, 0.0)))

static func _meteor() -> ArrayMesh:
	return MeshUtil.cached("icon_meteor", func(st: SurfaceTool):
		Beast.boulder(st, Transform3D(), Vector3.ONE * 1.0, Color(1.0, 0.5, 0.14, 0.0), 3, 7)
		for k in 7:
			var d := Vector3(cos(k * 0.9), sin(k * 2.1) * 0.7, sin(k * 0.9)).normalized()
			Beast.boulder(st, Transform3D(Basis(), d * 0.26), Vector3.ONE * 0.62, Color(0.32, 0.28, 0.27), 10 + k, 6))

static func _trail() -> ArrayMesh:
	return MeshUtil.cached("icon_trail", func(st: SurfaceTool):
		for k in 7:
			var o := Vector3(cos(k * 0.9), sin(k * 0.9), 0) * (0.5 if k else 0.0)
			Beast.spike(st, o * 0.9 + Vector3(0.2, 0.25, -0.5), Vector3(2.2, 1.75, -1.6) + o * 0.5, 0.8 if k else 1.2, [Color(1.0, 0.32, 0.08, 0.0), Color(1.0, 0.62, 0.14, 0.0), Color(1.0, 0.86, 0.4, 0.0)][k % 3], 5))

## Takes the pictures that are asked for, one a frame. `then` gets the texture.
func want(what: String, then: Callable) -> void:
	if shots.has(what):
		then.call(shots[what])
	elif DisplayServer.get_name() != "headless":
		_todo.append([what, then])
		if _todo.size() == 1:
			_work()

func _work() -> void:
	while not _todo.is_empty():
		var job: Array = _todo[0]
		var v := SubViewport.new()
		v.size = SIZE
		v.own_world_3d = true
		v.transparent_bg = true
		v.msaa_3d = Viewport.MSAA_4X
		v.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(v)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.72, 0.80, 0.95)
		env.environment.ambient_light_energy = 0.75
		env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		v.add_child(env)
		for q in [[Vector3(-48, 35, 0), 1.5, Color(1.0, 0.96, 0.88), true], [Vector3(-10, -140, 0), 0.7, Color(0.55, 0.75, 1.0), false]]:
			var l := DirectionalLight3D.new()
			l.rotation_degrees = q[0]
			l.light_energy = q[1]
			l.light_color = q[2]
			l.shadow_enabled = q[3]
			v.add_child(l)
		var cam := Camera3D.new()
		cam.fov = 30.0
		v.add_child(cam)
		cam.look_at_from_position(Vector3(0, 3.1, 7.6), Vector3(0, 1.12, 0))
		if job[0][0] == "m":     # a giant stands for its portrait
			var b := Bestiary.make(int(job[0].substr(1)))
			b.process_mode = Node.PROCESS_MODE_DISABLED
			v.add_child(b)
			b.build()
			b.portrait()
			var box := AABB()
			for n in b.find_children("*", "MeshInstance3D", true, false):
				if n.mesh is ArrayMesh:
					var q: AABB = n.global_transform * n.get_aabb()
					box = box.merge(q) if box.size != Vector3.ZERO else q
			var mid := box.get_center() + Vector3(0, box.size.y * 0.04, 0)
			var far := maxf(box.size.y * 1.15, box.size.x * 0.82) * 1.95 * (0.8 if b is Worm else 1.0)
			cam.far = 900.0
			cam.look_at_from_position(mid + Vector3(-0.42, 0.20, -0.88).normalized() * far, mid)
		for m in scene_of(job[0]):
			var mi := MeshInstance3D.new()
			mi.mesh = m[0]
			mi.transform = Transform3D(Basis.from_euler(m[2] * PI / 180.0).scaled(Vector3.ONE * m[3]), m[1])
			if m.size() > 4:
				mi.material_override = Beast.coat() if job[0] in ["w11", "w12", "e5"] else MeshUtil.indoor_material()
			v.add_child(mi)
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		var img := v.get_texture().get_image()
		img.generate_mipmaps()
		shots[job[0]] = ImageTexture.create_from_image(img)
		job[1].call(shots[job[0]])
		v.queue_free()
		_todo.pop_front()
