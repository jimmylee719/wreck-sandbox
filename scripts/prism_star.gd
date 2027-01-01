class_name PrismStar
extends Flier
## The Prism Star: it came as a meteor. An eye in a ring of floating crystals, without arms or legs. It cuts along the fronts
## with a violet ray and throws its own crystals, which come back to it. Nobody knows what it wants. It goes home as a star.

const SHARDS := 9
var cuts := 0
var _shards: Array = []          # [body, state: 0 circling 1 flying 2 coming back, goal, seconds]
var _iris: Node3D
var _beam: Beam
var _blowing := 0.0
var _again := 4.0
var _throw := 2.0
var _aim := Vector3.ZERO
var _spin := 0.0
var _grow := 0.0

func _init() -> void:
	super()
	name_key = "Prism Star"
	omen = "An object from space is heading straight for the city"
	came = "Crystals rise out of the crater at %s, and an eye opens between them!"
	cry = "alien_screech"
	tone = 0.55
	most = 2300.0
	health = most
	skin = Color(0.36, 0.24, 0.58)
	glow = Color(0.85, 0.40, 1.0, 0.0)

static func crystal(st: SurfaceTool, l: float, w: float, c: Color, g: Color) -> void:
	loft(st, [[Vector3(0, -l * 0.5, 0), 0.05, 0.05, c], [Vector3(0, -l * 0.16, 0), w, w * 0.8, c], [Vector3(0, l * 0.2, 0), w * 0.9, w * 0.72, c.lightened(0.12)], [Vector3(0, l * 0.5, 0), 0.05, 0.05, c]], 6)
	loft(st, [[Vector3(0, -l * 0.3, w * 0.5), 0.05, 0.05, g], [Vector3(0, 0, w * 0.86), w * 0.22, w * 0.22, g], [Vector3(0, l * 0.34, w * 0.4), 0.05, 0.05, g]], 5)

func build() -> void:
	var c := skin
	var g := glow
	chest = piece(root, Vector3.ZERO, mesh_of("core", func(st: SurfaceTool):
		boulder(st, Transform3D(), Vector3.ONE * 11.0, c, 5, 9)
		for k in 16:
			var y := 1.0 - (k + 0.5) / 8.0
			var r := sqrt(1.0 - y * y)
			var d := Vector3(cos(k * 2.4) * r, y, sin(k * 2.4) * r)
			if d.z < -0.55: continue
			spike(st, d * 3.6, d * (9.0 + 3.5 * sin(k * 2.0)), 3.2, c.lightened(0.07 * (k % 4)), 6)
			if k % 2: spike(st, d * 4.0, d * 8.6 + Vector3(0.9, 0.4, 0.5), 1.4, g, 5)
		loft(st, [[Vector3(0, 0, -3.5), 5.2, 5.2, c.darkened(0.3)], [Vector3(0, 0, -6.2), 4.4, 4.4, c.darkened(0.3)]], 12)), [[Vector3(12, 12, 12), Vector3.ZERO]], 7.5)
	_iris = Node3D.new()
	chest.add_child(_iris)
	limb(mesh_of("iris", func(st: SurfaceTool): Titan.eye(st, Vector3(0, 0, -4.4), Vector3(0, 0, -1), 3.6, g)), _iris)
	for i in SHARDS:
		var b := part(mesh_of("shard%d" % (i % 3), func(st: SurfaceTool): crystal(st, 15.0 + 3.0 * (i % 3), 2.3 + 0.3 * (i % 3), c.lightened(0.10 * (i % 3)), g)), [[Vector3(3.6, 13, 3.2), Vector3.ZERO]], 3.5)
		_shards.append([b, 0, Vector3.ZERO, 0.0])
	var l := OmniLight3D.new()
	l.light_color = Color(g, 1.0)
	l.light_energy = 4.0
	l.omni_range = 45.0
	chest.add_child(l)

func live(dt: float) -> void:
	_spin += dt * (0.9 if state != LEAVING else 0.9 + age * 2.0)
	match state:
		WAKING:
			visible = false
			if age <= dt * 1.5:
				var q := scene.arsenal.surface(home) as Vector3
				home = q
				scene.events._rock(q, 4.2, Color(0.22, 0.15, 0.36), Color(0.85, 0.40, 1.0, 0.0), func(): scene.detonate(q, 7.0))
			if age > 4.0:
				state = RISING
				age = 0.0
				visible = true
				pos = home + Vector3(0, -6, 0)
				_tell(home)
				roar()
			return
		RISING:
			_grow = smoothstep(0.0, 3.5, age)
			pos = home + Vector3(0, lerpf(-6.0, 46.0, smoothstep(0.0, 4.0, age)), 0)
			if age > 4.2:
				state = HUNT
				_met = true
		HUNT: _hunt(dt)
		DIZZY:
			vel = Vector3.ZERO
			pos.y += sin(age * 4.0) * 4.0 * dt - dt * 1.5
			_bank = 0.35 * sin(age * 3.0)
			stars(pos + Vector3(0, 15, 0), 8.0)
			if age > 5.0:
				stars(Vector3.INF)
				state = LEAVING
				age = 0.0
				_bank = 0.0
				scene.response.say(Lang.f("The Prism Star has seen enough of %s: it flies home and is a star again", [Lang.place(pos)]), "", 0.0)
				scene.sfx.play("sparkle", pos, 4.0, 0.7, 0.1)
		LEAVING:
			pos.y += (4.0 + age * age * 14.0) * dt
			_grow = maxf(1.0 - age / 5.0, 0.05)
			if age > 5.0:
				scene.sfx.play("sparkle", scene.cam.global_position + Vector3(0, 30, 0), 0.0, 1.5, 0.1)
				gone()
				return
	_pose(dt)

## Wide open, for its picture in the menu.
func portrait() -> void:
	pos = Vector3.ZERO
	_grow = 1.0
	_spin = 0.3
	_pose(0.0)

func _hunt(dt: float) -> void:
	_fright(dt)
	if _goal == null or scene.buildings.site.has(_goal) or scene.buildings.real.has(_goal) and Brute._ruined(scene.buildings.real[_goal]) or cuts % 3 == 2 and _blowing <= 0.0 and _again > 5.5:
		if Engine.get_physics_frames() % 20 == 0: _next()
	var want := Vector3.ZERO
	if _goal:
		var top := _goal.size().y
		var off := (pos - _goal.pos) * Vector3(1, 0, 1)
		off = off.normalized() if off.length() > 1.0 else Vector3.RIGHT
		var spot := Vector3(_goal.pos.x, 0, _goal.pos.z) + off.rotated(Vector3.UP, 0.35) * 38.0 + Vector3(0, clampf(top * 0.7 + 14.0, 30.0, 85.0), 0)
		want = (spot - pos).limit_length(1.0) * minf((spot - pos).length() * 0.6, 15.0)
		var to := _goal.pos - pos
		yaw = lerp_angle(yaw, atan2(-to.x, -to.z), 1.0 - exp(-2.0 * dt))
		_again -= dt
		if _blowing > 0.0: want *= 0.2
		elif _again < 0.0 and (pos * Vector3(1, 0, 1)).distance_to(_goal.pos * Vector3(1, 0, 1)) < 75.0:
			_again = randf_range(6.0, 9.0)
			_blowing = 3.2
			_aim = _goal.pos + Vector3(0, top * randf_range(0.35, 0.7), 0)
			scene.buildings.prepare(_aim, 6.0)
			cuts += 1
			roar(1.2)
		_throw -= dt
		if _throw < 0.0 and _blowing <= 0.0:
			_throw = randf_range(1.0, 2.2)
			for q in _shards:
				if q[1] == 0:
					q[1] = 1
					q[2] = _goal.pos + Vector3(randf_range(-5, 5), top * randf_range(0.2, 0.9), randf_range(-5, 5))
					q[3] = 0.0
					scene.sfx.play("rocket", q[0].global_position, -4.0, 1.9, 0.1)
					break
	vel = vel.lerp(want, 1.0 - exp(-1.5 * dt))
	pos += vel * dt
	pos.y += sin(age * 1.3) * 0.8 * dt
	_bank = lerpf(_bank, clampf(-vel.dot(root.global_basis.x) * 0.02, -0.3, 0.3), 1.0 - exp(-3.0 * dt))

func flinch(at_: Vector3, power: float) -> void:
	vel += (pos - at_).normalized() * minf(power * 0.06, 10.0)

func fall() -> void:
	_blowing = 0.0
	if _beam: _beam.stop()

func _pose(dt: float) -> void:
	_set_root()
	chest.scale = Vector3.ONE * maxf(_grow, 0.05)
	_iris.rotation = Vector3(0.20 * sin(age * 0.9), 0.35 * sin(age * 0.7), 0.0)
	for i in _shards.size():
		var q: Array = _shards[i]
		var b: AnimatableBody3D = q[0]
		q[3] += dt
		var a := _spin + i * TAU / SHARDS
		var tilt := Basis(Vector3.BACK, 0.35 * sin(age * 0.5)) * Basis(Vector3.RIGHT, 0.3)
		var d := tilt * Vector3(cos(a), 0.28 * sin(a * 2.0 + i), sin(a))
		var rest := Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.BACK, -0.35), pos + d * 16.5 * _grow)
		match int(q[1]):
			0: b.global_transform = rest
			1:
				var from := b.global_position
				var to: Vector3 = q[2] - from
				var go := 55.0 * dt * minf(0.3 + q[3] * 2.0, 1.0)
				b.global_position = from.move_toward(q[2], go)
				if to.length() > 1.0: b.global_basis = b.global_basis.orthonormalized().slerp(along(to, Vector3.ZERO, Vector3.UP if absf(to.normalized().y) < 0.9 else Vector3.RIGHT).basis.orthonormalized(), 1.0 - exp(-9.0 * dt))
				if to.length() <= go + 0.5 or q[3] > 4.0:
					smash(q[2], 4.0, 0.8)
					q[1] = 2
					q[3] = 0.0
			2:
				var u := 1.0 - exp(-2.5 * dt * (1.0 + q[3]))
				b.global_transform = Transform3D(b.global_basis.orthonormalized().slerp(rest.basis, u), b.global_position.lerp(rest.origin, u))
				if b.global_position.distance_to(rest.origin) < 1.0: q[1] = 0
		b.scale = Vector3.ONE * maxf(_grow, 0.05)
	if _blowing > 0.0:
		_blowing -= dt
		if _blowing < 2.4:
			if _beam == null:
				_beam = Beam.new()
				_beam.scene = scene
				_beam.kind = "prism"
				_beam.own = bodies
				add_child(_beam)
			var side := (_aim - pos).cross(Vector3.UP).normalized()
			_beam.blow(chest.global_transform * Vector3(0, 0, -8.5), _aim + side * (sin(_blowing * 2.6) * 10.0) + Vector3(0, 3.0 * sin(_blowing * 4.0), 0), dt)
		if _blowing <= 0.0: _beam.stop()
