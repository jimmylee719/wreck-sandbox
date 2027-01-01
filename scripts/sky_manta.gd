class_name SkyManta
extends Flier
## The Sky Manta: it leaps out of the sea and simply goes on flying. It sweeps low over the roofs, and the wind of its wings
## blows hats, bins and bicycles down the street. When it has had enough it dives back into the sea.

const CRUISE := 34.0
var passes := 0
var _wings: Array = []           # [[body, side, place in the wing]]
var _tail: Array = []
var _way: Array[Vector3] = []
var _beat := 0.0
var _hit := 0.0
var _rain := 5.0
var _to := Vector3.ZERO

func _init() -> void:
	super()
	name_key = "Sky Manta"
	omen = "Something as wide as a football field is swimming towards the island"
	came = "A giant manta leaps out of the sea at %s and flies!"
	cry = "elephant"
	tone = 1.25
	most = 1900.0
	health = most
	skin = Color(0.16, 0.26, 0.48)
	glow = Color(0.45, 0.95, 1.0, 0.0)

func place(p: Vector3) -> void:
	super(p)
	home = Titan.offshore(p, 90.0) + Vector3(0, -12, 0)

func build() -> void:
	var c := skin
	var pale := Color(0.93, 0.95, 0.98)
	chest = piece(root, Vector3.ZERO, mesh_of("body", func(st: SurfaceTool):
		loft(st, [[Vector3(0, 0, -11.5), 4.6, 1.2, c], [Vector3(0, 0.3, -8), 6.4, 2.6, c], [Vector3(0, 0.6, 0), 7.6, 3.6, c], [Vector3(0, 0.3, 9), 5.2, 2.5, c], [Vector3(0, 0, 15), 2.0, 1.0, c]], 12, pale)
		loft(st, [[Vector3(0, -0.5, -11.0), 3.9, 0.8, Color(0.10, 0.08, 0.14)], [Vector3(0, -0.5, -11.9), 3.7, 0.7, Color(0.10, 0.08, 0.14)]], 10)
		for s: float in [-1.0, 1.0]:
			loft(st, [[Vector3(s * 4.6, 0, -9.5), 1.5, 1.1, c], [Vector3(s * 6.0, -0.5, -14.5), 1.2, 0.8, c.lightened(0.05)], [Vector3(s * 4.6, -1.2, -17.5), 0.5, 0.3, c.lightened(0.1)]], 8)      # the horns by its mouth
			Titan.eye(st, Vector3(s * 6.6, 1.0, -8.6), Vector3(s, 0.25, -0.5), 1.15, Color(1.0, 0.85, 0.3))
			for k in 5: loft(st, [[Vector3(s * 2.2, -2.9 + k * 0.1, -4.0 + k * 2.0), 0.2, 0.2, c.darkened(0.2)], [Vector3(s * 5.2, -2.2 + k * 0.1, -4.6 + k * 2.0), 0.25, 0.25, c.darkened(0.2)]], 4)      # gills
			for k in 9: boulder(st, Transform3D(Basis(), Vector3(s * (1.6 + (k % 3) * 1.5), 3.9 - (k % 3) * 0.45, -5.0 + k * 1.7)), Vector3(1.1, 0.5, 1.1), glow, k, 7)
		spike(st, Vector3(0, 2.0, 10), Vector3(0, 6.0, 14.5), 2.6, c.lightened(0.05), 5)), [[Vector3(14, 6, 24), Vector3(0, 0, 0)]], 8.0)
	for s: float in [-1.0, 1.0]:
		var under: Node3D = chest
		for k in 3:
			var at_ := Vector3(s * 5.5, 0.3, 0) if k == 0 else Vector3(s * 9.0, 0, 1.4)
			var w := piece(under, at_, mesh_of("wing%d_%d" % [int(s), k], func(st: SurfaceTool):
				var deep := [9.6, 7.0, 4.0]
				var thick := [2.0, 1.3, 0.8]
				var d1: float = [7.0, 4.0, 0.5][k]
				var t1: float = [1.3, 0.8, 0.15][k]
				loft(st, [[Vector3(-s * 0.6, 0, 0), deep[k], thick[k], c.lightened(0.03 * k)], [Vector3(s * 4.5, 0.05, 0.7), (deep[k] + d1) * 0.5, (thick[k] + t1) * 0.5, c.lightened(0.03 * k)], [Vector3(s * 9.2, 0, 1.4 if k < 2 else 4.5), d1, t1, c.lightened(0.03 * k + 0.03)]], 10, pale)
				for j in 4: boulder(st, Transform3D(Basis(), Vector3(s * (1.5 + j * 2.1), thick[k] * 0.9 - j * 0.12, -2.0 + (j % 2) * 3.0)), Vector3(1.4 - k * 0.3, 0.5, 1.4 - k * 0.3), glow if (j + k) % 2 else c.lightened(0.3), j, 7)), [[Vector3(9.0, 2.2, [16.0, 11.0, 6.0][k]), Vector3(s * 4.5, 0, 0.7)]], 6.0)
			_wings.append([w, s, k])
			under = w
	for i in 8:
		_tail.append(limb(mesh_of("tail%d" % i, func(st: SurfaceTool):
			var w := lerpf(1.3, 0.25, i / 7.0)
			loft(st, [[Vector3(0, 0, -2.2), w, w, c], [Vector3(0, 0, 2.2), w * 0.85, w * 0.85, c]], 8)
			if i == 7: spike(st, Vector3(0, 0, 1), Vector3(0, 0, 7), 1.6, glow, 5)), self))

func live(dt: float) -> void:
	_beat += dt * (2.6 if vel.y > 2.0 or state == RISING else 1.7)
	match state:
		WAKING:
			visible = false
			if Engine.get_physics_frames() % 9 == 0: scene._sea_splash(Vector3(home.x + randf_range(-20, 20), City.SEA_Y, home.z + randf_range(-20, 20)), 2.0)
			if age > 2.5:
				state = RISING
				age = 0.0
				visible = true
				pos = home
				var to := (ask - pos) * Vector3(1, 0, 1)
				yaw = atan2(-to.x, -to.z)
				vel = to.normalized() * 24.0 + Vector3(0, 34, 0)
				_tell(Titan.offshore(ask, -20.0))
				for i in 10: scene._sea_splash(Vector3(home.x + cos(i) * 14.0, City.SEA_Y, home.z + sin(i) * 14.0), 3.0)
				roar()
			return
		RISING:
			vel.y -= 7.0 * dt
			if age > 3.2 or vel.y < 6.0: state = HUNT
			pos += vel * dt
		HUNT: _hunt(dt)
		DIZZY: _reel(dt)
		LEAVING: _dive(dt)
	_pose(dt)

## On the wing, for its picture in the menu.
func portrait() -> void:
	pos = Vector3.ZERO
	vel = Vector3(0, 0, -20)
	_beat = 2.6
	for i in 30: _pose(0.1)

func _plan() -> void:
	_next()
	_way.clear()
	if _goal == null:
		_way.append(Vector3(randf_range(-150, 150), 70, randf_range(-150, 150)))
		return
	var b := Vector3(_goal.pos.x, maxf(_goal.size().y - 3.0, 16.0), _goal.pos.z)
	var side := (b - pos) * Vector3(1, 0, 1)
	side = side.normalized() if side.length() > 1.0 else Vector3.RIGHT
	scene.buildings.prepare(b, 8.0)
	_way.append(b - side * 75.0 + Vector3(0, 34, 0))
	_way.append(b)
	_way.append(b + side * 90.0 + Vector3(0, 46, 0))

func _hunt(dt: float) -> void:
	_fright(dt)
	if _way.is_empty(): _plan()
	var to := _way[0] - pos
	if to.length() < 15.0 or to.length() < 45.0 and to.dot(vel) < 0.0:
		_way.pop_front()
		if _way.size() == 1:
			passes += 1
			_met = true
			roar(1.0)
		if _way.is_empty(): _plan()
		to = _way[0] - pos
	_steer(to, CRUISE * (1.35 if _way.size() == 2 else 1.0), dt)
	pos.y = maxf(pos.y, City.height(pos.x, pos.z) + 11.0)
	_hit -= dt
	if _hit < 0.0:
		_hit = 0.14
		for s: float in [-1.0, 0.0, 1.0]:      # its belly and the tips of its wings
			var p := root.global_transform * Vector3(s * 17.0, -2.0, -4.0)
			if City.buildings_near(p, 5.0).any(func(b): return b.pos.y + b.size().y > p.y - 3.0):
				if smash(p, 5.5, 0.9): scene.add_trauma(0.12 * near())
		if pos.y < 50.0: scene.trifles.gust(pos * Vector3(1, 0, 1), vel * Vector3(1, 0, 1), 24.0, 10.0)
	_rain -= dt
	if _rain < 0.0 and _way.size() == 3:      # the water it still carries
		_rain = randf_range(6.0, 9.0)
		for i in 5:
			get_tree().create_timer(i * 0.25, false, true).timeout.connect(func():
				if alive(): scene.trifles.water(pos * Vector3(1, 0, 1) + vel * Vector3(1, 0, 1) * 1.2, pos.y - 6.0))

func _steer(to: Vector3, fast: float, dt: float) -> void:
	var was := atan2(-vel.x, -vel.z)
	var want := to.normalized() * fast
	vel = vel.lerp(want, 1.0 - exp(-1.5 * dt))
	vel = vel.normalized() * lerpf(vel.length(), fast, 1.0 - exp(-2.0 * dt))
	pos += vel * dt
	var now := atan2(-vel.x, -vel.z)
	var turn := wrapf(now - was, -PI, PI) / maxf(dt, 0.001)
	_bank = lerpf(_bank, clampf(turn * 0.9, -0.95, 0.95), 1.0 - exp(-3.0 * dt))

func flinch(at_: Vector3, power: float) -> void:
	vel += (pos - at_).normalized() * minf(power * 0.05, 9.0)

func fall() -> void:
	_way.clear()

## Giddy: round and round, with stars.
func _reel(dt: float) -> void:
	var a := age * 1.9
	_steer(Vector3(cos(a), (48.0 - pos.y) * 0.03, sin(a)), 20.0, dt)
	stars(pos + Vector3(0, 8, 0), 8.0)
	if age > 5.0:
		stars(Vector3.INF)
		state = LEAVING
		age = 0.0
		_to = Titan.offshore(pos * Vector3(1, 0, 1), 110.0)
		scene.response.say(Lang.f("The manta has had enough: it glides from %s back into the sea", [Lang.place(pos)]), "", 0.0)
		roar(1.3)

func _dive(dt: float) -> void:
	var to := _to - pos
	var flat := Vector2(to.x, to.z).length()
	if flat > 90.0: to.y = 60.0 - pos.y
	_steer(to, 42.0, dt)
	if pos.y < City.SEA_Y or age > 40.0:
		for i in 10: scene._sea_splash(Vector3(pos.x + cos(i) * 13.0, City.SEA_Y, pos.z + sin(i) * 13.0), 3.0)
		scene.sfx.play("water_splash", pos, 6.0, 0.5, 0.05)
		gone()

func _pose(dt: float) -> void:
	if vel.length() > 1.0 and Vector2(vel.x, vel.z).length() > 0.5: yaw = atan2(-vel.x, -vel.z)
	_pitch = lerpf(_pitch, clampf(asin(clampf(vel.normalized().y, -1, 1)), -1.1, 1.1), 1.0 - exp(-5.0 * dt))
	_set_root()
	chest.position.y = -sin(_beat * 2.0) * 1.2
	for w in _wings:             # a wave that runs out to the tips
		w[0].rotation.z = w[1] * (0.10 + 0.42 * sin(_beat * 2.0 - w[2] * 0.9)) * (0.8 if w[2] == 0 else 0.75)
	var last := root.global_transform * Vector3(0, 0, 15.0)
	var back := root.global_basis.z
	for i in _tail.size():
		var d := (back + root.global_basis.x * sin(_beat * 1.6 - i * 0.5) * 0.10 * i + Vector3(0, -0.02 * i, 0)).normalized()
		var p := last + d * 4.2
		_tail[i].global_transform = Transform3D(Basis.looking_at(last - p, Vector3.UP if absf(d.y) < 0.95 else root.global_basis.y), (last + p) * 0.5)
		last = p
