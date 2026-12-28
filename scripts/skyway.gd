class_name Skyway
extends Node3D
## Flying cars (C52): the "Skylark", four fans in the corners and a glass dome. They rise from pads on the roofs, follow the
## streets high above them, lean into the bends, keep their distance, and come down softly on another roof. One that is hit
## opens its big striped parachute and sails down.

enum { PAD, UP, FLY, DOWN, CHUTE, GONE }

class Lark:
	var body: RigidBody3D
	var fans: Array[Node3D] = []
	var chute: Node3D
	var state := PAD
	var pos := Vector3.ZERO
	var v := Vector3.ZERO
	var yaw := 0.0
	var lean := Vector2.ZERO
	var way: Array[Vector3] = []
	var from := 0
	var to := 0
	var time := 0.0
	var need := 0.0              # so high are the roofs just ahead
	var climb := 0.0             # something stands in its way: over it
	var col := Color.WHITE

class Pad:
	var b: City.Building
	var at := Vector3.ZERO
	var node: Node3D
	var who: Lark

const MANY := 9
const PACE := 17.0
const HIGH := [46.0, 54.0]       # those along x fly below those along z
const COLS := [Color(0.95, 0.96, 0.98), Color(0.98, 0.42, 0.22), Color(0.20, 0.70, 0.90), Color(0.98, 0.80, 0.20), Color(0.55, 0.40, 0.90), Color(0.25, 0.80, 0.50)]

var scene: Node3D
var pads: Array[Pad] = []
var larks: Array[Lark] = []
var trips := 0
var chutes := 0
var _tick := 0
var _ray := PhysicsRayQueryParameters3D.new()

func setup() -> void:
	var tanks: Array = scene.facades.extras.filter(func(e): return e.tank != Vector3.INF).map(func(e): return e.b)
	for b in City.buildings.slice(0, City.in_town_count):
		var s: Vector3 = b.size()
		if s.y < 12.0 or s.y > 40.0 or minf(s.x, s.z) < 8.5 or not b.works in [Works.RC, Works.STEEL] or b in tanks:
			continue
		var at := Vector3.INF    # a corner of the roof where nothing stands
		for q: Vector2 in [Vector2.ZERO, Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
			var c := Vector3(q.x * (s.x * 0.5 - 3.1), 0, q.y * (s.z * 0.5 - 3.1))
			if b.roof.all(func(r): return maxf(absf(r[0].x - c.x) - r[1].x * 0.5, absf(r[0].z - c.z) - r[1].z * 0.5) > 3.1):
				at = b.pos + c + Vector3(0, s.y + 0.75, 0)
				break
		if at == Vector3.INF:
			continue
		if pads.any(func(p): return p.at.distance_to(at) < 95.0):
			continue
		var p := Pad.new()
		p.b = b
		p.at = at
		var mi := MeshInstance3D.new()
		mi.mesh = MeshUtil.cached("sky_pad", _pad)
		mi.material_override = MeshUtil.material()
		mi.position = at
		mi.visibility_range_end = 500.0
		add_child(mi)
		p.node = mi
		pads.append(p)
	for i in mini(MANY, pads.size() - 2):
		var l := Lark.new()
		l.col = COLS[i % COLS.size()]
		larks.append(l)
		_new(l, i)
		l.time = -i * 5.0
	for i in larks.size():
		var l := larks[i]
		if i % 2 == 0:           # some are on their way already
			_go(l)
			if l.state == UP:
				l.pos.y = l.way[0].y
				l.state = FLY

static func _pad(st: SurfaceTool) -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(x * 2.4, -0.45, z * 2.4), Vector3(0.22, 0.75, 0.22), Color(0.35, 0.38, 0.42))
			MeshUtil.add_box(st, Vector3(x * 2.75, 0.10, z * 2.75), Vector3(0.18, 0.18, 0.18), Color(0.35, 1.0, 0.75, 0.0))
	MeshUtil.add_box(st, Vector3(0, -0.10, 0), Vector3(5.8, 0.18, 5.8), Color(0.24, 0.27, 0.33))
	for k in 12:
		var a := k * TAU / 12.0
		MeshUtil.add_box(st, Vector3(cos(a) * 2.2, 0.0, sin(a) * 2.2), Vector3(0.16, 0.04, 1.22), Color(0.98, 0.82, 0.22), Basis(Vector3.UP, -a))
	for s: float in [-1.0, 1.0]:      # two wings
		MeshUtil.add_box(st, Vector3(s * 0.55, 0.0, 0), Vector3(1.3, 0.04, 0.34), Color.WHITE, Basis(Vector3.UP, s * 0.5))

## Front towards -Z, on short legs at y = 0.
static func mesh(col: Color) -> ArrayMesh:
	return MeshUtil.cached("skylark_" + col.to_html(false), func(st: SurfaceTool):
		var dark := Color(0.14, 0.16, 0.20)
		MeshUtil.add_box(st, Vector3(0, 0.62, 0.1), Vector3(1.62, 0.44, 3.7), col)
		MeshUtil.add_box(st, Vector3(0, 0.58, -1.95), Vector3(1.40, 0.30, 0.70), col, Basis(Vector3.RIGHT, 0.18))
		MeshUtil.add_box(st, Vector3(0, 0.42, 0.0), Vector3(1.30, 0.16, 3.2), dark)
		MeshUtil.add_box(st, Vector3(0, 1.06, -0.05), Vector3(1.36, 0.50, 1.70), Color(0.16, 0.30, 0.42))
		MeshUtil.add_box(st, Vector3(0, 0.98, -1.00), Vector3(1.30, 0.42, 0.62), Color(0.20, 0.38, 0.52), Basis(Vector3.RIGHT, 0.75))
		MeshUtil.add_box(st, Vector3(0, 1.32, 0.05), Vector3(1.20, 0.06, 1.40), col)
		MeshUtil.add_box(st, Vector3(0, 0.98, 1.10), Vector3(1.26, 0.40, 0.75), col, Basis(Vector3.RIGHT, -0.45))
		MeshUtil.add_box(st, Vector3(0, 0.74, -2.27), Vector3(1.20, 0.07, 0.06), Color(0.85, 0.97, 1.0, 0.0))
		MeshUtil.add_box(st, Vector3(0, 0.74, 1.98), Vector3(1.40, 0.07, 0.06), Color(1.0, 0.22, 0.18, 0.0))
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 0.62, 1.25, 1.75), Vector3(0.07, 0.75, 0.55), col.darkened(0.12), Basis(Vector3.RIGHT, -0.35))
			MeshUtil.add_box(st, Vector3(s * 0.6, 0.18, 0.0), Vector3(0.10, 0.36, 0.10), dark)
			MeshUtil.add_box(st, Vector3(s * 0.6, 0.04, 0.0), Vector3(0.12, 0.08, 2.6), dark)
			for z: float in [-1.35, 1.35]:
				MeshUtil.add_box(st, Vector3(s * 0.95, 0.66, z), Vector3(0.5, 0.10, 0.22), dark)
				for k in 8:      # the ring round each fan
					var a := k * TAU / 8.0
					MeshUtil.add_box(st, Vector3(s * 1.55 + cos(a) * 0.62, 0.70, z + sin(a) * 0.62), Vector3(0.09, 0.22, 0.53), col.darkened(0.08), Basis(Vector3.UP, -a)))

static func dress(b: Node3D, col: Color) -> Array[Node3D]:
	var mi := MeshInstance3D.new()
	mi.name = "Look"
	mi.mesh = mesh(col)
	mi.material_override = MeshUtil.material()
	mi.visibility_range_end = 700.0
	b.add_child(mi)
	var out: Array[Node3D] = []
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.35, 1.35]:
			var f := MeshInstance3D.new()
			f.name = "Fan%d" % out.size()
			f.mesh = MeshUtil.cached("sky_fan", func(st: SurfaceTool):
				for k in 3:
					MeshUtil.add_box(st, Vector3.ZERO, Vector3(1.12, 0.03, 0.12), Color(0.20, 0.22, 0.26), Basis(Vector3.UP, k * PI / 3.0)))
			f.material_override = MeshUtil.material()
			f.position = Vector3(s * 1.55, 0.72, z)
			f.visibility_range_end = 160.0
			b.add_child(f)
			out.append(f)
	return out

static func solid(scene_: Node3D, b: Node3D) -> void:
	scene_._solid(b, Vector3(1.7, 0.95, 4.2), Vector3(0, 0.72, 0))
	scene_._solid(b, Vector3(4.2, 0.24, 3.9), Vector3(0, 0.70, 0))

func _new(l: Lark, pad: int) -> void:
	l.body = scene._body(1.3, false)
	solid(scene, l.body)
	Matter.make(l.body, "car", Matter.LOAD.flyer)
	l.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	l.body.freeze = true
	l.body.set_meta("driven", true)
	l.fans = dress(l.body, l.col)
	l.from = pad
	l.to = pad
	pads[pad].who = l
	l.pos = pads[pad].at + Vector3(0, 0.02, 0)
	l.v = Vector3.ZERO
	l.yaw = randf() * TAU
	l.lean = Vector2.ZERO
	l.state = PAD
	l.time = 0.0
	_move(l)
	l.body.reset_physics_interpolation()

func _sound(p: Pad) -> bool:
	var h: Buildings = scene.buildings
	return not h.site.has(p.b) and (not h.real.has(p.b) or is_instance_valid(h.real[p.b]) and Buildings.unhurt(h.real[p.b]))

## Another free roof, and the way there along the streets.
func _go(l: Lark) -> bool:
	var free := range(pads.size()).filter(func(i): return pads[i].who == null and _sound(pads[i]))
	if free.is_empty():
		return false
	l.to = free.pick_random()
	if pads[l.from].who == l:
		pads[l.from].who = null
	pads[l.to].who = l
	l.way = route(l.pos, pads[l.to].at)
	l.state = UP
	l.time = 0.0
	return true

static func _street(x: float) -> float:
	return clampf(roundf(x / City.BLOCK), -City.R, City.R) * City.BLOCK

static func route(a: Vector3, b: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var z0 := _street(a.z)
	var x1 := _street(b.x)
	var lane := 5.0 * (1.0 if x1 > a.x else -1.0)      # keep to the right up there too
	var side := -5.0 * (1.0 if b.z > z0 else -1.0)
	out.append(Vector3(a.x, HIGH[0], a.z))
	out.append(Vector3(a.x, HIGH[0], z0 + lane))
	out.append(Vector3(x1 + side, HIGH[0], z0 + lane))
	if absf(b.z - z0) > 20.0:
		out.append(Vector3(x1 + side, HIGH[1], z0 + lane + signf(b.z - z0) * 14.0))
		out.append(Vector3(x1 + side, HIGH[1], b.z))
	out.append(Vector3(b.x, maxf(b.y + 14.0, HIGH[0]), b.z))
	for i in out.size():         # off the streets it goes over the roofs
		var from := out[i - 1] if i > 0 else a
		var high := _roofs(from, out[i])
		if i > 0: out[i - 1].y = maxf(out[i - 1].y, high)
		out[i].y = maxf(out[i].y, high)
	return out

static func _roofs(a: Vector3, b: Vector3) -> float:
	var out := 0.0
	var n := ceili(Vector2(a.x - b.x, a.z - b.z).length() / 3.0) + 1
	for k in n + 1:
		var p := a.lerp(b, k / float(n))
		var h := City.building_at(p.x, p.z, 4.0)
		if h: out = maxf(out, h.size().y + 9.0)
	return out

func _move(l: Lark) -> void:
	l.body.global_transform = Transform3D(Basis(Vector3.UP, l.yaw) * Basis.from_euler(Vector3(l.lean.x, 0, l.lean.y)), l.pos)

func _physics_process(dt: float) -> void:
	_tick += 1
	for p in pads:
		if _tick % 30 == 0: p.node.visible = _sound(p)
	for i in larks.size():
		var l := larks[i]
		l.time += dt
		if l.state in [CHUTE, GONE]:
			_sail(l, dt)
			continue
		if not is_instance_valid(l.body):
			l.state = GONE
			continue
		var want := Vector3.ZERO
		match l.state:
			PAD:
				if not _sound(pads[l.from]):
					hit(l, Vector3.UP * 3.0)
					continue
				if l.time > 14.0 and (l.time - 14.0) * 1.0 > i % 4: _go(l)
			UP:
				want = Vector3(0, 6.0, 0)
				if _crosses(l, MANY): want.y = 0.0      # waits until the way up is free
				if l.pos.y > l.way[0].y - 1.5: l.state = FLY
			FLY:
				var to := l.way[0] + Vector3(0, l.climb, 0) - l.pos
				var flat := Vector3(to.x, 0, to.z)
				var last := l.way.size() == 1
				if flat.length() < (1.2 if last else 11.0):
					l.way.pop_front()
					if l.way.is_empty():
						l.state = DOWN
						l.climb = 0.0
						continue
				want = flat.normalized() * (minf(PACE, sqrt(flat.length() * 2.0 * 2.6) + 0.4) if last else PACE)
				want.y = clampf(to.y * 0.8, -5.0, 6.0)
				if (_tick + i * 3) % 12 == 0: _look_out(l, i)
				if (_tick + i) % 6 == 0:
					l.need = maxf(_need(l, flat.normalized()), _need(l, Vector3(l.v.x, 0, l.v.z).normalized()))
				if l.pos.y < l.need: want = Vector3(want.x * 0.15, 6.0, want.z * 0.15)      # first up, then across
				elif l.pos.y < l.need + 2.0: want.y = maxf(want.y, 0.0)
				if l.climb > 0.0: l.climb = maxf(l.climb - dt * 1.5, 0.0)
				var gap := _gap(l)
				if (_tick + i) % 6 == 0 and _crosses(l, i): l.climb = minf(l.climb + 4.0, 16.0)
				if gap < 26.0: want *= clampf((gap - 9.0) / 17.0, 0.0, 1.0)
			DOWN:
				var to := pads[l.to].at - l.pos
				if not _sound(pads[l.to]):      # not there any more: on to the next one
					if not _go(l): hit(l, Vector3.ZERO)
					continue
				want = Vector3(to.x, 0, to.z) * 1.2 + Vector3(0, clampf(to.y * 0.7, -5.0, -0.12) if Vector2(to.x, to.z).length() < 0.12 + absf(to.y) * 0.25 else 0.0, 0)
				if to.y > -0.03:
					l.pos = pads[l.to].at
					l.v = Vector3.ZERO
					l.from = l.to
					l.state = PAD
					l.time = 0.0
					trips += 1
		var pull := (want - l.v) * 1.4
		pull = pull.limit_length(6.0)
		l.v += pull * dt
		l.pos += l.v * dt
		var go := Vector3(l.v.x, 0, l.v.z)
		if go.length() > 1.5:
			l.yaw = lerp_angle(l.yaw, atan2(-go.x, -go.z), 1.0 - exp(-1.8 * dt))
		# it hangs from its fans: to speed up or to turn it has to lean that way
		var here := pull.rotated(Vector3.UP, -l.yaw)
		l.lean = l.lean.lerp(Vector2(clampf(here.z * 0.055 - go.length() * 0.003, -0.3, 0.3), clampf(-here.x * 0.075, -0.42, 0.42)), 1.0 - exp(-3.0 * dt))
		if l.state == PAD: l.lean = l.lean.lerp(Vector2.ZERO, 0.2)
		_move(l)
		if l.state != PAD or l.time < 3.0:
			for f in l.fans: f.rotate_y(dt * 31.0)

## The next one ahead at the same height.
func _gap(l: Lark) -> float:
	var out := INF
	var d := l.v.normalized() if l.v.length() > 0.5 else Vector3(-sin(l.yaw), 0, -cos(l.yaw))
	for o in larks:
		if o == l or o.state in [PAD, CHUTE, GONE] or not is_instance_valid(o.body): continue
		var rel := o.pos - l.pos
		if absf(rel.y) < 4.0 and rel.dot(d) > 0.0 and (rel - d * rel.dot(d)).length() < 4.5 and o.v.dot(d) > -2.0: out = minf(out, rel.dot(d))
	return out

## In the next seconds it would come too near to one that has the right of way (the lower number).
func _crosses(l: Lark, i: int) -> bool:
	for k in larks.size():
		var o := larks[k]
		if k >= i and i < MANY or o == l or not o.state in [UP, FLY, DOWN] or not is_instance_valid(o.body): continue
		var rel := o.pos - l.pos
		if rel.length() > 70.0: continue
		var v := o.v - (l.v if i < MANY else Vector3(0, 5, 0))
		var t := clampf(-rel.dot(v) / maxf(v.length_squared(), 0.1), 0.0, 3.0)
		var c := rel + v * t
		if Vector2(c.x, c.z).length() < 9.0 and absf(c.y) < 6.0: return true
	return false

func _need(l: Lark, d: Vector3) -> float:
	var out := 0.0
	for k in 7:
		var p := l.pos + d * k * 5.0
		var h := City.building_at(p.x, p.z, 3.5)
		if h: out = maxf(out, h.size().y + 6.0)
	return out

func _look_out(l: Lark, _i: int) -> void:
	var d := Vector3(l.v.x, 0, l.v.z)
	if d.length() < 2.0: return
	_ray.from = l.pos + Vector3(0, 0.6, 0) + d.normalized() * 3.0
	_ray.to = _ray.from + d.normalized() * 30.0
	_ray.exclude = [l.body.get_rid()]
	var h := get_world_3d().direct_space_state.intersect_ray(_ray)
	if h: l.climb = minf(l.climb + 9.0, 60.0)

## Something hits it: out comes the parachute.
func hit(l: Lark, push: Vector3) -> void:
	if l.state in [CHUTE, GONE] or not is_instance_valid(l.body): return
	for p in pads:
		if p.who == l: p.who = null
	l.body.remove_meta("driven")
	l.body.freeze = false
	l.body.sleeping = false
	l.body.linear_velocity = l.v + push.limit_length(16.0)
	l.body.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-2, 2), randf_range(-1, 1))
	l.state = CHUTE
	l.time = 0.0
	chutes += 1
	l.chute = MeshInstance3D.new()
	(l.chute as MeshInstance3D).mesh = MeshUtil.cached("sky_chute", func(st: SurfaceTool):
		for k in 12:
			var a := k * TAU / 12.0
			var c := Color(0.96, 0.30, 0.26) if k % 2 else Color(0.98, 0.97, 0.94)
			for q in [[1.0, 6.9, 0.10, 1.10], [2.3, 6.45, 0.42, 1.45], [3.2, 5.6, 0.95, 1.80]]:
				MeshUtil.add_box(st, Vector3(cos(a) * q[0], q[1], sin(a) * q[0]), Vector3(1.55, 0.07, q[3]), c, Basis(Vector3.UP, -a) * Basis(Vector3.BACK, -q[2]))
			if k % 3 == 0:
				var e := Vector3(cos(a) * 3.5, 5.1, sin(a) * 3.5)
				var f := Vector3(cos(a) * 0.6, 1.1, sin(a) * 0.9)
				MeshUtil.add_box(st, (e + f) * 0.5, Vector3(0.03, 0.03, e.distance_to(f)), Color(0.9, 0.9, 0.9), Basis.looking_at((e - f).normalized())))
	(l.chute as MeshInstance3D).material_override = MeshUtil.material()
	l.chute.scale = Vector3.ONE * 0.05
	add_child(l.chute)
	scene.sfx.play("heavy_whoosh", l.pos, -6.0, 1.5, 0.2)

func _sail(l: Lark, dt: float) -> void:
	if l.state == GONE:
		if l.time > 40.0:        # a new one comes out of the works
			var free := range(pads.size()).filter(func(i): return pads[i].who == null and _sound(pads[i]))
			if free.is_empty(): l.time = 20.0
			else: _new(l, free.pick_random())
		return
	if not is_instance_valid(l.body):
		if is_instance_valid(l.chute): l.chute.queue_free()
		l.state = GONE
		l.time = 0.0
		return
	var b := l.body
	var open := smoothstep(0.2, 1.1, l.time)
	l.chute.scale = Vector3.ONE * maxf(open, 0.05)
	l.chute.global_transform = Transform3D(Basis(Vector3.UP, l.time * 0.2) * Basis.from_euler(Vector3(sin(l.time * 1.3) * 0.12, 0, cos(l.time * 1.1) * 0.12)).scaled(Vector3.ONE * maxf(open, 0.05)), b.global_position)
	if b.linear_velocity.y < -4.0:
		b.apply_central_force(Vector3.UP * b.mass * (9.8 + (-4.0 - b.linear_velocity.y) * 3.0) * open)
	var spin := b.angular_velocity
	b.apply_torque((b.global_basis.y.cross(Vector3.UP) * 14.0 - spin * 4.0) * b.mass * open)
	b.linear_velocity.x *= 1.0 - dt * 0.5 * open
	b.linear_velocity.z *= 1.0 - dt * 0.5 * open
	if l.time > 1.5 and absf(b.linear_velocity.y) < 0.4 or l.time > 60.0:
		var c := l.chute
		var t := create_tween()
		t.tween_property(c, "scale", Vector3(1.2, 0.05, 1.2), 1.2)
		t.tween_callback(c.queue_free)
		l.chute = null
		scene.traffic.wrecks.append(b)      # towed away like any other
		l.body = null
		l.state = GONE
		l.time = 0.0

func blast(c: Vector3, r: float) -> void:
	for l in larks:
		if l.state in [CHUTE, GONE]: continue
		var d := l.pos.distance_to(c)
		if d < r * 2.2 + 2.0:
			hit(l, (l.pos - c).normalized() * (3.0 + r) * clampf(1.6 - d / (r * 2.0), 0.3, 1.2))
