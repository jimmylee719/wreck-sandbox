class_name Worm
extends Beast
## As long as a street block, with a mouth that opens like a flower. It swims through the ground: a trail of heaving asphalt,
## then it breaks out under something, arcs over the roofs and dives in again somewhere else. Every piece of it follows the way
## the head took.

const RINGS := 17
const GAP := 5.4                 # from ring to ring
const DEEP := -15.0              # it travels this far below the street
const FAST := 24.0
const G := 15.0

var _pos := Vector3.ZERO         # the head
var _vel := Vector3.ZERO
var _trail: Array[Vector3] = []  # where the head was, newest first, 0.9 m apart
var _rings: Array[AnimatableBody3D] = []
var _petals: Array[MeshInstance3D] = []
var _goal := Vector3.ZERO
var _under := true
var _wait := 0.0
var _dust := 0.0
var _open := 0.0
var _drop: Array[float] = []     # how fast each ring falls when it is dead
var _bitten := 0.0

func _init() -> void:
	name_key = "Street-swallower worm"
	most = 1900.0
	health = most
	tone = 1.25
	skin = Color(0.46, 0.24, 0.30)
	glow = Color(0.55, 1.0, 0.45, 0.0)

func build() -> void:
	for i in RINGS:
		var w := 8.4 if i < 9 else lerpf(8.4, 2.6, (i - 8) / float(RINGS - 9))
		var b := part(MeshUtil.cached("worm%d" % i, func(st: SurfaceTool):
			for k in 2:          # two folds to a ring, and the lights along its sides
				_hoop(st, -GAP * 0.25 + k * GAP * 0.5, w * (1.0 if k == 0 else 0.93), GAP * 0.62, skin.lightened(0.05 * k + 0.02 * (i % 3)))
			for a in 8:
				var n := Vector3(cos(a * TAU / 8.0 + 0.4), sin(a * TAU / 8.0 + 0.4), 0)
				if a % 2 == 0:
					spike(st, n * w * 0.44 + Vector3(0, 0, -0.8), n * w * 0.66 + Vector3(0, 0, 1.8), w * 0.13, Color(0.80, 0.74, 0.62))
				else:
					MeshUtil.add_box(st, n * w * 0.485, Vector3(w * 0.10, w * 0.10, 1.3), glow, Basis(Vector3.BACK, a * TAU / 8.0 + 0.4))
			), [[Vector3(w * 0.8, w * 0.8, GAP * 1.05), Vector3.ZERO]], w * 0.5)
		_rings.append(b)
		_drop.append(0.0)
	var head := _rings[0]
	limb(MeshUtil.cached("worm_mouth", func(st: SurfaceTool):
		boulder(st, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -2.4)), Vector3(8.8, 3.6, 8.8), skin.darkened(0.12), 5, 9)
		boulder(st, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -3.9)), Vector3(6.2, 1.8, 6.2), glow, 6, 9)
		for a in 14:
			var n := Vector3(cos(a * TAU / 14.0), sin(a * TAU / 14.0), 0)
			spike(st, n * 3.0 + Vector3(0, 0, -4.0), n * 1.7 + Vector3(0, 0, -6.2), 0.8, Color(0.92, 0.88, 0.78), 4)), head)
	for i in 5:
		var p := limb(MeshUtil.cached("worm_petal", func(st: SurfaceTool):
			boulder(st, Transform3D(Basis(), Vector3(0, 0.5, -3.4)), Vector3(4.6, 1.7, 8.0), skin.lightened(0.06), 15, 7)
			boulder(st, Transform3D(Basis(), Vector3(0, -0.3, -3.2)), Vector3(3.4, 0.9, 6.2), Color(0.86, 0.42, 0.44), 16, 7)
			for z in 4:
				for s: float in [-1.0, 1.0]:
					spike(st, Vector3(s * 1.2, -0.5, -1.4 - z * 1.4), Vector3(s * 0.9, -1.9, -1.2 - z * 1.4), 0.6, Color(0.92, 0.88, 0.78), 4)
			spike(st, Vector3(0, 0.4, -6.6), Vector3(0, -0.6, -9.2), 1.4, Color(0.80, 0.74, 0.62))), head)
		_petals.append(p)

static func _hoop(st: SurfaceTool, z: float, w: float, l: float, col: Color) -> void:
	const N := 10
	for i in N:
		var a := i * TAU / N
		var b := (i + 1) * TAU / N
		var n0 := Vector3(cos(a), sin(a), 0) * w * 0.5
		var n1 := Vector3(cos(b), sin(b), 0) * w * 0.5
		var mid := (n0 + n1) * 0.5
		var u := Vector3(0, 0, z - l * 0.5)
		var v := Vector3(0, 0, z + l * 0.5)
		var c := col if i % 2 == 0 else col.darkened(0.05)
		if (a + b) * 0.5 > PI:       # paler below
			c = c.lerp(Color(0.86, 0.70, 0.60), 0.45)
		BlastFx._face(st, [n0 * 0.86 + u, n1 * 0.86 + u, n1 + Vector3(0, 0, z)], mid, c)
		BlastFx._face(st, [n0 * 0.86 + u, n1 + Vector3(0, 0, z), n0 + Vector3(0, 0, z)], mid, c)
		BlastFx._face(st, [n0 + Vector3(0, 0, z), n1 + Vector3(0, 0, z), n1 * 0.86 + v], mid, c.darkened(0.08))
		BlastFx._face(st, [n0 + Vector3(0, 0, z), n1 * 0.86 + v, n0 * 0.86 + v], mid, c.darkened(0.08))
		BlastFx._face(st, [u, n0 * 0.86 + u, n1 * 0.86 + u], Vector3.FORWARD, c)
		BlastFx._face(st, [v, n0 * 0.86 + v, n1 * 0.86 + v], Vector3.BACK, c)

func middle() -> Vector3:
	var best := _pos
	for r in _rings:             # the highest part that shows
		if r.global_position.y > best.y:
			best = r.global_position
	return best if state != ASLEEP else home

func seen() -> bool:
	return state in [RISING, HUNT] and middle().y > 1.5

func _top(p: Vector3) -> float:
	return City.height(p.x, p.z)

func live(dt: float) -> void:
	match state:
		WAKING:
			visible = false
			scene.add_trauma(dt * 0.8 * near())
			if age > 3.5:
				state = RISING
				age = 0.0
				visible = true
				_pos = home
				_goal = Vector3(home.x, 0, home.z)
				_vel = Vector3(randf_range(-2, 2), 30.0, randf_range(-2, 2))
				for i in int(RINGS * GAP / 0.9) + 4:
					_trail.append(home + Vector3(0, -0.02 * i, 0))
				scene.response.say(Lang.f("A giant beast has come out of the ground at %s!", [Lang.place(home)]), "beast", 1.0)
		RISING, HUNT:
			_travel(dt)
			_string(dt)
		DYING:
			_sink(dt)

func _travel(dt: float) -> void:
	_bitten -= dt
	var top := _top(_pos)
	if _under and state == HUNT:
		var to := _goal - _pos
		to.y = 0.0
		var far := to.length()
		if _wait > 0.0:
			_wait -= dt
			if _wait <= 0.0:
				_pick()
		if far < 26.0 and _wait <= 0.0:      # up it comes
			var side := to / maxf(far, 0.1)
			_vel = side * 15.0 + Vector3(0, sqrt(2.0 * G * randf_range(34.0, 48.0)), 0)
			_under = false
			roar()
		else:
			var want := to.normalized() * FAST + Vector3(0, (top + DEEP - _pos.y) * 1.6, 0)
			_vel = _vel.lerp(want, 1.0 - exp(-2.2 * dt))
			_dust -= dt
			if _dust < 0.0:      # the street heaves above it
				_dust = 0.16
				scene.fx.puff(Vector3(_pos.x, top + 0.3, _pos.z), 1.7, 7)
				scene.add_trauma(0.05 * near())
				scene.sfx.play("debris_fall", _pos, -4.0, 0.7, 0.4)
				if randf() < 0.3:
					scene.trample(Vector3(_pos.x, top, _pos.z), 4.5)
	else:
		if _pos.y > top - 3.0 or _vel.y > 0.0 and state == HUNT:
			_vel.y -= G * dt
		elif state == HUNT and _vel.y < 0.0 and _pos.y < top - 11.0:      # under again
			_under = true
			_wait = randf_range(1.5, 3.5)
			_goal = _pos + _vel * 2.0
	var before := _pos
	_pos += _vel * dt
	var here := _top(_pos)
	if (before.y - top) * (_pos.y - here) <= 0.0 or before.y < top and _pos.y >= here:
		_through(Vector3(_pos.x, here, _pos.z), _vel.y > 0.0)
	if _pos.y > here + 1.0 and _bitten < 0.0 and not City.buildings_near(_pos, 5.0).is_empty():
		_bitten = 0.12
		if smash(_pos, 7.0, 1.1):
			scene.add_trauma(0.2 * near())
	_open = lerpf(_open, 1.0 if _pos.y > here - 4.0 and _vel.y > -4.0 else 0.15, 1.0 - exp(-4.0 * dt))
	if state == RISING and _pos.y > here:
		state = HUNT
		_under = false
		var away := prey(_pos, Vector3.ZERO, 120.0)
		var d := ((away.pos if away else Vector3.ZERO) - _pos).normalized()
		_vel = Vector3(d.x * 11.0, sqrt(2.0 * G * 44.0), d.z * 11.0)
		roar()

func _pick() -> void:
	var a := randf() * TAU
	var b := prey(_pos, Vector3(cos(a), 0, sin(a)), 190.0)
	_goal = b.pos if b else Vector3(randf_range(-180, 180), 0, randf_range(-180, 180))
	if absf(_goal.x) < 24.0:     # it keeps clear of the walls of the metro
		_goal.x = 30.0 * (1.0 if _goal.x > 0.0 else -1.0)

## In or out through the street.
func _through(p: Vector3, _up: bool) -> void:
	scene.buildings.prepare(p, 7.0)
	scene.terrain.carve(p, 6.6)
	scene.blast_fx.ground_blast(p, 7.0)
	scene.sfx.play("explosion", p, 2.0, 0.7, 0.1)
	scene.add_trauma(0.5 * near())
	scene.people.flee(p, 90.0)
	scene.response.trouble(p, 6.0, 5.0)

## Rings on the string: each sits where the head was a while ago.
func _string(_dt: float) -> void:
	if _trail.is_empty() or _trail[0].distance_to(_pos) > 0.9:
		var last := _trail[0] if not _trail.is_empty() else _pos
		while last.distance_to(_pos) > 0.9:      # exactly that far apart, however fast it is
			last = last.move_toward(_pos, 0.9)
			_trail.push_front(last)
		_trail.resize(int(RINGS * GAP / 0.9) + 6)
	var step := GAP / 0.9
	var head := _pos
	var ahead := _pos + (_vel.normalized() if _vel.length() > 0.1 else Vector3.UP) * GAP
	for i in RINGS:
		var u := i * step
		var k := int(u)
		var q := _trail[k].lerp(_trail[k + 1], u - k)
		if i == 0:
			q = head
		var d := ahead - q
		if d.length() > 0.05:
			_rings[i].global_transform = Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT), q)
		_rings[i].visible = q.y > _top(q) - 13.0
		ahead = q
	for i in 5:
		var a := i * TAU / 5.0
		_petals[i].transform = Transform3D(Basis(Vector3.BACK, a), Vector3(0, 0, -3.2) + Vector3(-sin(a), cos(a), 0) * 3.4) * Transform3D(Basis(Vector3.RIGHT, _open * 1.0 - 0.42), Vector3.ZERO)

func flinch(_at: Vector3, _power: float) -> void:
	if not _under and _vel.y > 0.0:
		_vel *= 0.8

func fall() -> void:
	if _under:                   # it comes up once more to die
		_vel = Vector3(4.0, 26.0, 0.0)
		_under = false

func _sink(dt: float) -> void:
	if age < 1.4:                # it rears up, goes stiff...
		_vel.y -= G * dt
		var was := _pos.y
		_pos += _vel * dt
		if was < _top(_pos) and _pos.y >= _top(_pos):
			_through(Vector3(_pos.x, _top(_pos), _pos.z), true)
		_string(dt)
		return
	var still := true            # ...and comes down along the street
	var dir := Vector3(1, 0, 0) if absf(_vel.x) > absf(_vel.z) else Vector3(0, 0, 1)
	for i in RINGS:
		var b := _rings[i]
		var low := ground(b.global_position.x, b.global_position.z) + 3.4 * float(b.get_meta("r")) / 4.2
		var want := _pos - dir * GAP * 0.96 * i + Vector3(0, 0, sin(i * 0.7) * 3.0) if dir.x > 0.0 else _pos - dir * GAP * 0.96 * i + Vector3(sin(i * 0.7) * 3.0, 0, 0)
		low = maxf(low, City.height(want.x, want.z) - 4.0)
		b.visible = true
		_drop[i] -= G * 1.4 * dt
		var p := b.global_position
		var flat := Vector3(want.x, p.y, want.z)
		p = p.lerp(flat, 1.0 - exp(-3.0 * dt))
		p.y = maxf(p.y + _drop[i] * dt, low) if p.y > low else lerpf(p.y, low, 1.0 - exp(-5.0 * dt))
		if p.y > low + 0.2 or p.distance_to(Vector3(want.x, p.y, want.z)) > 0.6:
			still = false
		var x := b.global_transform.interpolate_with(Transform3D(Basis.looking_at(dir), p), 1.0 - exp(-4.0 * dt))
		x.origin = p
		b.global_transform = x
	_open = lerpf(_open, 0.5, dt)
	if still or age > 5.0:
		for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			m.material_override = MeshUtil.dark_material()
		scene.add_trauma(0.9 * near())
		scene.sfx.play("beast_step", _pos, 8.0, 0.6, 0.0)
		for i in range(0, RINGS, 2):
			scene.trample(_rings[i].global_position, 6.0)
			scene.fx.puff(_rings[i].global_position, 2.6, 9, true)
			if i % 4 == 0:
				smash(_rings[i].global_position, 5.0, 0.5)
		dead()
