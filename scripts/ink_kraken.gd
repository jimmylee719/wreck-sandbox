class_name InkKraken
extends Titan
## The Ink Kraken: eight arms, and it walks on all of them. One of them goes up now and then and comes down on a house. It
## squirts ink over everybody, which washes off. Home it goes the way it came: one big squirt, over the roofs and into the sea.

const BITS := 11
const REACH := 27.0
var _arms_of: Array = []         # the bits of each of the eight
var inked := 0

func _init() -> void:
	super()
	name_key = "Ink Kraken"
	arrives = "sea"
	leaves = "sea"
	omen = "Ships report arms in the water. Very long ones"
	came = "A giant kraken heaves itself ashore at %s!"
	tone = 0.9
	most = 2300.0
	health = most
	skin = Color(0.56, 0.27, 0.62)
	glow = Color(0.40, 0.85, 1.0, 0.0)
	hip = 13.0
	bone = [REACH * 0.5, REACH * 0.5]
	var h := []
	var f := []
	for k in 4:
		for s: float in [-1.0, 1.0]:
			var a := 0.55 + k * 0.68
			h.append(Vector3(s * sin(a) * 6.0, -1.5, -cos(a) * 6.0))
			f.append(Vector3(s * sin(a) * 19.0, 0, -cos(a) * 19.0))
	hips = h
	feet = f
	step = 0.7
	pace = 8.0
	lift = 7.0
	slack = 6.0
	reach = 20.0
	rears = 0.06
	waddle = 0.012
	tread = 3.2

func build() -> void:
	var c := skin
	var pale := Color(0.94, 0.78, 0.82)
	chest = piece(root, Vector3(0, 2.0, 0), mesh_of("mantle", func(st: SurfaceTool):
		loft(st, [[Vector3(0, -5.5, 0), 9.5, 9.5, c.darkened(0.05)], [Vector3(0, -2.5, 0), 8.2, 8.2, c], [Vector3(0, 0.5, 0), 7.4, 7.2, c], [Vector3(0, 4.0, 0.3), 8.2, 7.8, c], [Vector3(0, 9.0, 2.0), 10.2, 10.0, c.lightened(0.04)], [Vector3(0, 15.0, 5.0), 10.4, 10.2, c.lightened(0.06)], [Vector3(0, 20.5, 8.6), 7.4, 7.2, c.lightened(0.08)], [Vector3(0, 24.0, 11.0), 2.4, 2.2, c.lightened(0.1)]], 14)
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		for k in 24:             # spots that shine
			var a := rng.randf() * TAU
			var u := rng.randf()
			var mid := Vector3(0, 7.0 + 14.0 * u, 1.5 + 8.0 * u)
			var r := 10.1 if u < 0.6 else lerpf(10.1, 7.4, (u - 0.6) / 0.4)
			boulder(st, Transform3D(Basis(), mid + Vector3(cos(a) * r, 0, sin(a) * r)), Vector3.ONE * rng.randf_range(1.2, 2.6), glow if k % 3 == 0 else c.lightened(0.24), 20 + k, 7)
		for s: float in [-1.0, 1.0]:
			loft(st, [[Vector3(s * 4.0, 2.4, -5.0), 3.0, 3.2, c.darkened(0.08)], [Vector3(s * 5.0, 2.6, -8.0), 2.7, 2.9, c.darkened(0.08)]], 10)
			eye(st, Vector3(s * 5.0, 2.7, -7.2), Vector3(s * 0.35, 0.05, -1), 2.35, Color(1.0, 0.80, 0.20))
			boulder(st, Transform3D(Basis(Vector3.BACK, s * 0.3), Vector3(s * 5.0, 5.5, -7.6)), Vector3(5.6, 1.5, 3.4), c.darkened(0.2), 50, 7)
			loft(st, [[Vector3(s * 7.5, 15, 6), 1.0, 2.0, c.lightened(0.1)], [Vector3(s * 13.5, 16.5, 9), 0.5, 3.4, c.lightened(0.14)], [Vector3(s * 16.5, 17.5, 12), 0.2, 0.8, c.lightened(0.2)]], 7)      # little wings
		loft(st, [[Vector3(0, -2.2, -7.0), 1.5, 1.5, pale.darkened(0.1)], [Vector3(0, -2.4, -11.0), 1.8, 1.8, pale.darkened(0.1)]], 10)
		loft(st, [[Vector3(0, -2.4, -10.9), 1.2, 1.2, Color(0.08, 0.06, 0.12)], [Vector3(0, -2.4, -11.2), 1.1, 1.1, Color(0.08, 0.06, 0.12)]], 10)), [[Vector3(15, 12, 15), Vector3(0, 1, 0)], [Vector3(18, 16, 18), Vector3(0, 13, 4)]], 10.0)
	head = pivot(chest, Vector3(0, 0, 0))
	for i in 8:
		var bits := []
		for k in BITS:
			var w := lerpf(3.1, 0.55, pow(k / float(BITS - 1), 0.85))
			bits.append(limb(mesh_of("bit%d" % k, func(st: SurfaceTool):
				var w1 := lerpf(3.1, 0.55, pow(minf(k + 1.0, BITS - 0.5) / float(BITS - 1), 0.85))
				loft(st, [[Vector3(0, 0, 2.4), w, w, c.lightened(0.04 * (k % 2))], [Vector3(0, 0, -2.4), w1, w1, c]], 9, pale)
				for s: float in [-1.0, 1.0]:
					for z: float in [-1.0, 1.0]: boulder(st, Transform3D(Basis(), Vector3(s * w * 0.42, -w * 0.9, z)), Vector3(0.9, 0.5, 0.9) * w * 0.52, Color(1.0, 0.90, 0.88), 60, 6)), self))
		_arms_of.append(bits)
		_legs.append([null, null, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, -1.0])

## Not a leg with a knee but a rope with a will of its own.
func _draw_leg(i: int, x: Transform3D) -> void:
	var l: Array = _legs[i]
	var h := x * (hips[i] as Vector3)
	var f: Vector3 = l[2] + Vector3(0, 0.9, 0)
	var out := _turned((feet[i] as Vector3).normalized())
	var high := 8.0
	var beyond := out * 7.0 + Vector3(0, 0.5 + 0.8 * sin(age * 2.0 + i), 0) + out.cross(Vector3.UP) * 4.0 * sin(age * 1.1 + i * 1.7)
	if _strike >= 0.0 and i == (0 if _side > 0.0 else 1):
		var k := _strike / 1.2
		var up := h + Vector3(0, 30.0, 0) + _fwd() * 4.0
		var down := at + _fwd() * 21.0 + Vector3(0, 4.0, 0)
		var w := smoothstep(0.0, 0.34, k) - smoothstep(0.75, 1.0, k)
		f = f.lerp(up.lerp(down, smoothstep(0.38, 0.55, k)), w)
		high = lerpf(8.0, 14.0, w)
		beyond = beyond.lerp(_fwd() * lerpf(-6.0, 7.0, smoothstep(0.38, 0.55, k)) + Vector3(0, 3.0, 0), w)
	elif state in [RISING, LEAVING]:
		beyond = out * 4.0 - x.basis.y * 5.0
		high = 3.0
	if f.distance_to(h) > REACH: f = h + (f - h).normalized() * REACH
	var b := h + out * 6.0 + Vector3(0, high * 0.75, 0)
	var c := f - out * 1.5 + Vector3(0, high * 0.9, 0)
	var bits: Array = _arms_of[i]
	var pts := []
	for k in BITS + 1:
		var u := k / 8.0
		if u <= 1.0: pts.append(h.bezier_interpolate(b, c, f, u))
		else:                    # the tip lies on the ground and curls
			var v := (k - 8) / float(BITS - 8)
			pts.append(f + beyond * v + Vector3(0, 1.6 * v * v, 0))
	for k in BITS:
		var p: Vector3 = pts[k]
		var q: Vector3 = pts[k + 1]
		var d := q - p
		var s := maxf(d.length(), 0.1)
		var basis_ := Basis.looking_at(d, Vector3.UP if absf(d.normalized().y) < 0.97 else out)
		bits[k].global_transform = Transform3D(Basis(basis_.x, basis_.y, basis_.z * s * 1.12 / 4.8), (p + q) * 0.5)

func move(_dt: float) -> void:
	var puff := 1.0 + 0.03 * sin(age * 2.2) + (0.10 if _blowing > 0.0 else 0.0)
	chest.rotation = Vector3(-0.05 + 0.05 * sin(age * 1.3), clampf(-_look * 0.7, -0.7, 0.7), 0.06 * sin(age * 0.9))
	chest.get_child(chest.get_child_count() - 2).scale = Vector3(puff, 2.0 - puff, puff)

func crown() -> Vector3:
	return chest.global_position + Vector3(0, 30.0, 4.0)

func mouth() -> Vector3:
	return chest.global_transform * Vector3(0, -2.4, -11.5)

func special(to: Vector3) -> void:
	roar(1.4)
	_blowing = 1.6
	for i in 4:
		get_tree().create_timer(0.35 + i * 0.22, false, true).timeout.connect(func():
			if not alive(): return
			var m := limb(MeshUtil.cached("ink", func(st: SurfaceTool): boulder(st, Transform3D(), Vector3.ONE * 3.2, Color(0.10, 0.08, 0.20), 7, 9)), self)
			m.global_position = mouth()
			var goal := to + Vector3(randf_range(-16, 16), 0, randf_range(-16, 16))
			var v := (goal - m.global_position) / 1.8 + Vector3(0, Matter.G * 0.9, 0)
			_drops.append([m, v]))

var _drops: Array = []

func _breathe(dt: float) -> void:
	_blowing = maxf(_blowing - dt, 0.0)

func live(dt: float) -> void:
	super(dt)
	for i in range(_drops.size() - 1, -1, -1):
		var d: Array = _drops[i]
		var from: Vector3 = d[0].global_position
		d[1].y -= Matter.G * dt
		var to: Vector3 = from + d[1] * dt
		d[0].global_position = to
		var s := 1.0 + 0.15 * sin(age * 20.0 + i)
		d[0].scale = Vector3(s, 2.0 - s, s)
		var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
		if h and not h.collider.has_meta("beast") or to.y < -8.0:
			_drops.remove_at(i)
			d[0].queue_free()
			_splat(h.position if h else to)

## Black, sticky, and quite harmless.
func _splat(p: Vector3) -> void:
	inked += 1
	scene.trifles.splat(p, 5.5, Color(0.07, 0.05, 0.14))
	scene.sfx.play("water_splash", p, 2.0, 0.6, 0.05)
	scene.fires.douse(p, 7.0, 6.0)
	for q in scene.pranks._crowd(p, 7.0): scene.pranks.tease(q, "wet", randf_range(3.0, 5.0))
