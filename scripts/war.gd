class_name War
extends Node3D
## The army against what comes out of the ground (C30, C31). It goes the way it goes in the films: first nobody believes it, then
## tanks in the streets, gunships between the towers, jets, a warship off the coast, and in the end the big one with a countdown.
## When the beast is down, helicopters with long cables carry it off piece by piece while people in white suits cut it up.

const TANKS := 6
const SHELL := 9.0               # damage of one hit, see Beast.most
const PLAN := [                  # [seconds after it was first seen, what comes, headline]
	[9.0, "tanks", "Tanks are rolling into the city"],
	[26.0, "gunships", "Attack helicopters are in the air"],
	[48.0, "jets", "Fighter jets have been scrambled"],
	[78.0, "ship", "A destroyer opens fire from the sea"],
	[190.0, "last", "Last resort: heavy bomb in ten seconds. Take cover!"]]
const OLIVE := Color(0.33, 0.40, 0.25)

class Tank:
	var body: AnimatableBody3D
	var turret: Node3D
	var gun: Node3D
	var pos := Vector3.ZERO
	var dir := Vector3.FORWARD
	var way: Array[Vector3] = []
	var v := 0.0
	var load := 0.0
	var kick := 0.0

class Chopper:
	var node: Node3D
	var v := Vector3.ZERO
	var kind := "gunship"        # crane, carrier
	var load := 2.0
	var part: Node3D             # what hangs on the cable
	var cable: MeshInstance3D
	var step := 0
	var time := 0.0
	var turn := 0.0
	var goal := Vector3.ZERO

var scene: Node3D
var threats: Array = []          # beasts and swarms that are alive
var litter: Array = []        # [beast, plates of its shell that still lie there, seconds]
var tanks: Array[Tank] = []
var choppers: Array[Chopper] = []
var beaten := 0
var clock := 0.0                 # since the first threat
var suits: Array[People.Person] = []
var removed := 0                 # pieces flown away
var enabled := true
var _done := {}
var _jets: Array = []            # [node, from, along, age, fired, way up from the runway or null]
var _next_jet := 0.0
var _ship: Node3D
var _ship_goal := Vector3.ZERO
var _salvo := 6.0
var _shots: Array = []           # [from, to, age, seconds, target, power, radius, arc, node]
var _tracers: MultiMesh
var _siren: Node
var _countdown := -1.0
var _t := 0.0

func setup() -> void:
	var m := BoxMesh.new()
	m.size = Vector3(0.22, 0.22, 4.6)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.4)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.3)
	mat.emission_energy_multiplier = 3.0
	m.material = mat
	_tracers = scene.response._many(m, 90)
	suits = scene.people.hire(12)
	for p in suits:
		p.node.set_instance_shader_parameter("shirt", Color(0.95, 0.95, 0.90))
		p.node.set_instance_shader_parameter("trousers", Color(0.95, 0.95, 0.90))
		p.node.set_instance_shader_parameter("hair", Color(0.98, 0.84, 0.20))

func add(t: Node3D) -> void:
	threats.append(t)
	if threats.size() == 1:
		clock = 0.0
		_done = {}
		_next_jet = 0.0
		_countdown = -1.0
		if _siren == null and scene.sfx.has("alarm_loop"):
			_siren = scene.sfx.make_loop("alarm_loop", scene.cam, -20.0)
	if t is Beast:
		t.beaten.connect(_fallen)

func _fallen(b: Beast) -> void:
	threats.erase(b)
	beaten += 1
	scene.response.say(Lang.f("The beast gives up at %s!", [Lang.place(b.middle())]), "down", 1.0)
	litter.append([b, b.shell, 0.0])

## Living danger: how far is `p` from it?
func danger(p: Vector3) -> float:
	var d := INF
	for t in threats:
		if t.alive():
			var q: Vector3 = t.aim(p) if t.has_method("aim") else t.middle()
			if q != Vector3.INF:
				d = minf(d, Vector2(q.x - p.x, q.z - p.z).length())
	return d

func litter_near(p: Vector3, r: float) -> bool:
	return litter.any(func(c): return c[1].any(func(q): return is_instance_valid(q) and q.global_position.distance_to(p) < r))

## A bomb of the player's, or anything else that goes off.
func blast(at: Vector3, r: float) -> void:
	for t in threats.duplicate():
		t.hit(at, r, r * 36.0)
	for k in tanks.duplicate():
		if k.pos.distance_to(at) < r * 1.3:
			_lose_tank(k)
	for c in choppers.duplicate():
		if c.node.position.distance_to(at) < r * 1.4:
			_crash(c)
	for j in _jets.duplicate():
		if j[0].position.distance_to(at) < r * 1.4:
			_jets.erase(j)
			_wreck(j[0], j[2] * 60.0 if j[5] == null else Vector3(-40, 0, 0), 1.6)

## Something heavy treads on `at`.
func trample(at: Vector3, r: float) -> void:
	for k in tanks.duplicate():
		if k.pos.distance_to(at) < r + 1.0:
			_lose_tank(k)

func count() -> int:
	return tanks.size() + choppers.filter(func(c): return c.kind == "gunship").size() + _jets.size() + (1 if _ship else 0)

# ---------------------------------------------------------------- who aims at what

func _target(from: Vector3) -> Array:      # [threat, where]
	var best := []
	var d := INF
	for t in threats:
		if not t.alive() or t is Beast and not t.seen():
			continue
		var q: Vector3 = t.aim(from) if t.has_method("aim") else t.middle()
		if q != Vector3.INF and q.distance_to(from) < d:
			d = q.distance_to(from)
			best = [t, q]
	return best

func _shoot(from: Vector3, t: Array, power: float, r: float, seconds: float, arc := 0.0, node: Node3D = null) -> void:
	_shots.append([from, t[1], 0.0, maxf(seconds, 0.03), t[0], power, r, arc, node])

func _fly_shots(dt: float) -> void:
	for i in range(_shots.size() - 1, -1, -1):
		var s: Array = _shots[i]
		s[2] += dt
		if s[2] < s[3]:
			if s[8]:
				var p := _on_way(s, s[2] / s[3])
				var q := _on_way(s, minf(s[2] / s[3] + 0.02, 1.0))
				if p.distance_to(q) > 0.01:
					s[8].look_at_from_position(p, q, Vector3.UP if absf((q - p).normalized().y) < 0.98 else Vector3.RIGHT)
				if Engine.get_physics_frames() % 4 == 0:
					scene.fx.puff(p, 0.8, 3)
			continue
		_shots.remove_at(i)
		if s[8]:
			s[8].queue_free()
		var at: Vector3 = s[1]
		if is_instance_valid(s[4]) and s[4].alive():
			s[4].hit(at, s[6], s[5])
		if s[5] >= 40.0:
			scene.fx.explosion(at, s[6], scene.night, true)
			scene.sfx.play("explosion", at, 0.0, 1.1, 0.1)
			if at.y < City.height(at.x, at.z) + 2.0:      # it went wide
				scene.detonate(at, 3.6)
		elif s[5] >= SHELL:
			scene.fx.explosion(at, 1.8, scene.night, false)
			scene.sfx.play("explosion", at, -8.0, 1.6, 0.12)
			for b: Structure in scene.towers:      # shells that miss hit the town
				if is_instance_valid(b) and b.reach(at) < 0.8:
					b.explode(at, 900.0, 2.6)
					break
		elif randf() < 0.3:
			scene.fx.puff(at, 0.5, 3)

static func _on_way(s: Array, u: float) -> Vector3:
	return (s[0] as Vector3).lerp(s[1], u) + Vector3(0, s[7] * 4.0 * u * (1.0 - u), 0)

func _process(_dt: float) -> void:
	var n := 0
	for s in _shots:
		if s[8] == null and n < _tracers.instance_count:
			var p := _on_way(s, s[2] / s[3])
			var d: Vector3 = s[1] - s[0]
			if d.length() > 0.5:
				_tracers.set_instance_transform(n, Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT), p))
				n += 1
	_tracers.visible_instance_count = n

# ---------------------------------------------------------------- the campaign

func _physics_process(dt: float) -> void:
	_t += dt
	threats = threats.filter(func(t): return is_instance_valid(t) and t.alive())
	var on: bool = enabled and threats.any(func(t): return not t is Beast or t.seen() or t.state >= Beast.RISING)
	if on:
		clock += dt
		for p in PLAN:
			if clock > p[0] and not _done.has(p[1]):
				_done[p[1]] = true
				scene.response.say(Lang.t(p[2]), "", 0.0)
				_call(p[1])
		if _done.has("tanks") and tanks.size() < TANKS and int(_t * 2.0) != int((_t - dt) * 2.0) and randf() < 0.5:
			_new_tank()
		if _done.has("gunships") and choppers.filter(func(c): return c.kind == "gunship").size() < 3 and randf() < dt * 0.25:
			_new_chopper("gunship")
		if _done.has("jets"):
			_next_jet -= dt
			if _next_jet < 0.0:
				_next_jet = randf_range(12.0, 18.0)
				_new_jets(not _done.has("scrambled"))
				_done["scrambled"] = true
	if _siren and (not on or clock > 45.0):
		_siren.queue_free()
		_siren = null
	for k in tanks.duplicate():
		_drive(k, on, dt)
	for c in choppers.duplicate():
		match c.kind:
			"gunship": _hunt(c, on, dt)
			"crane": _lift(c, dt)
			"carrier": _bring(c, dt)
	_fly_jets(dt)
	if _ship:
		_sail(on, dt)
	if _countdown > 0.0:
		_countdown -= dt
		if _countdown <= 0.0:
			var t := _target(Vector3.ZERO)
			if not t.is_empty():
				scene.arsenal.fall(Vector3(t[1].x, City.height(t[1].x, t[1].z), t[1].z), 3.2, 11.0, func():
					if is_instance_valid(t[0]):
						t[0].hit(t[1], 24.0, 900.0), 160.0)
			_done.erase("last")
			clock = 120.0
	_fly_shots(dt)
	for c in litter.duplicate():
		_clean(c, dt)

func _call(what: String) -> void:
	match what:
		"tanks":
			_new_tank()
		"gunships":
			_new_chopper("gunship")
			_new_chopper("gunship")
		"ship":
			_new_ship()
		"last":
			_countdown = 10.0

# ---------------------------------------------------------------- tanks

static func tank_mesh() -> ArrayMesh:
	return MeshUtil.cached("tank_hull", func(st: SurfaceTool):
		var c := OLIVE
		MeshUtil.add_box(st, Vector3(0, 1.05, 0.1), Vector3(2.5, 0.75, 6.2), c)
		MeshUtil.add_box(st, Vector3(0, 1.25, -2.9), Vector3(2.5, 0.16, 1.5), c.lightened(0.07), Basis(Vector3.RIGHT, -0.32))
		MeshUtil.add_box(st, Vector3(0, 1.5, 2.2), Vector3(2.3, 0.2, 1.7), c.darkened(0.12))
		for x: float in [-1.55, 1.55]:
			MeshUtil.add_box(st, Vector3(x, 0.62, 0), Vector3(0.62, 0.95, 5.6), Color(0.15, 0.15, 0.15))
			MeshUtil.add_box(st, Vector3(x, 0.72, 0), Vector3(0.60, 0.55, 6.7), Color(0.15, 0.15, 0.15))
			MeshUtil.add_box(st, Vector3(x, 1.27, 0.1), Vector3(0.78, 0.16, 6.6), c.lightened(0.05))
			MeshUtil.add_box(st, Vector3(x * 1.17, 1.0, 0.1), Vector3(0.10, 0.44, 5.4), c.darkened(0.06))
			for k in 6:
				MeshUtil.add_box(st, Vector3(x * 1.2, 0.48, -2.3 + k * 0.92), Vector3(0.12, 0.6, 0.6), Color(0.28, 0.30, 0.25), Basis(Vector3.RIGHT, 0.785))
			for k in 9:
				MeshUtil.add_box(st, Vector3(x, 0.13, -2.4 + k * 0.6), Vector3(0.66, 0.08, 0.3), Color(0.24, 0.24, 0.23))
		for x: float in [-0.95, 0.95]:
			MeshUtil.add_box(st, Vector3(x, 1.28, -3.05), Vector3(0.3, 0.2, 0.12), Color(1.0, 0.95, 0.8, 0.0)))

static func turret_mesh() -> ArrayMesh:
	return MeshUtil.cached("tank_turret", func(st: SurfaceTool):
		var c := OLIVE.lightened(0.04)
		MeshUtil.add_box(st, Vector3(0, 0.38, 0.2), Vector3(2.1, 0.66, 2.7), c)
		MeshUtil.add_box(st, Vector3(-0.75, 0.36, -1.15), Vector3(0.9, 0.56, 0.9), c, Basis(Vector3.UP, -0.5))
		MeshUtil.add_box(st, Vector3(0.75, 0.36, -1.15), Vector3(0.9, 0.56, 0.9), c, Basis(Vector3.UP, 0.5))
		MeshUtil.add_box(st, Vector3(0, 0.42, 1.85), Vector3(1.8, 0.42, 0.9), c.darkened(0.12))
		MeshUtil.add_box(st, Vector3(0.45, 0.8, 0.3), Vector3(0.72, 0.18, 0.72), c.darkened(0.08))
		MeshUtil.add_box(st, Vector3(-0.5, 0.84, 0.1), Vector3(0.5, 0.26, 0.5), c.darkened(0.15))
		MeshUtil.add_box(st, Vector3(-0.5, 1.02, -0.35), Vector3(0.12, 0.12, 1.1), Color(0.12, 0.12, 0.12))
		MeshUtil.add_box(st, Vector3(0.9, 1.5, 1.5), Vector3(0.04, 2.0, 0.04), Color(0.1, 0.1, 0.1))
		MeshUtil.add_box(st, Vector3(0, 0.45, 0.6), Vector3(2.13, 0.16, 0.5), Color(0.92, 0.92, 0.88)))

func _new_tank() -> void:
	var t := _target(Vector3.ZERO)
	var goal: Vector3 = t[1] if not t.is_empty() else threats[0].middle()
	var best := Vector3.INF
	var score := INF
	for i in range(-City.R, City.R + 1):
		for k in range(-City.R, City.R + 1):
			if maxi(absi(i), absi(k)) != City.R:
				continue
			var q := Vector3(i, 0, k) * City.BLOCK
			var d := q.distance_to(goal)
			if d < 90.0 or q.distance_to(scene.target) < 110.0 or tanks.any(func(o): return o.pos.distance_to(q) < 12.0) or not scene.terrain.solid_at(q + Vector3(0, -1, 0)):
				continue
			d += randf() * 60.0
			if d < score:
				score = d
				best = q
	if best == Vector3.INF:
		return
	var k := Tank.new()
	k.pos = best
	k.dir = -best.normalized() if absf(best.x) != absf(best.z) else Vector3(-signf(best.x), 0, 0)
	k.dir = Vector3(signf(k.dir.x), 0, 0) if absf(k.dir.x) > absf(k.dir.z) else Vector3(0, 0, signf(k.dir.z))
	k.body = AnimatableBody3D.new()
	k.body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3.6, 1.7, 6.6)
	cs.shape = bs
	cs.position.y = 1.05
	k.body.add_child(cs)
	var hull := MeshInstance3D.new()
	hull.mesh = tank_mesh()
	k.body.add_child(hull)
	k.turret = Node3D.new()
	k.turret.position = Vector3(0, 1.55, -0.1)
	k.body.add_child(k.turret)
	var tm := MeshInstance3D.new()
	tm.mesh = turret_mesh()
	k.turret.add_child(tm)
	k.gun = Node3D.new()
	k.gun.position = Vector3(0, 0.42, -1.3)
	k.turret.add_child(k.gun)
	var g := MeshInstance3D.new()
	g.mesh = MeshUtil.cached("tank_gun", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0, -0.1), Vector3(0.6, 0.46, 0.7), OLIVE.darkened(0.1))
		MeshUtil.add_box(st, Vector3(0, 0, -2.2), Vector3(0.2, 0.2, 4.2), OLIVE.lightened(0.04))
		MeshUtil.add_box(st, Vector3(0, 0, -2.5), Vector3(0.3, 0.3, 0.8), OLIVE.darkened(0.08))
		MeshUtil.add_box(st, Vector3(0, 0, -4.4), Vector3(0.28, 0.28, 0.4), Color(0.14, 0.14, 0.14)))
	k.gun.add_child(g)
	k.load = randf_range(1.0, 3.0)
	add_child(k.body)
	tanks.append(k)
	k.body.global_transform = Transform3D(Basis.looking_at(k.dir), k.pos)
	k.body.reset_physics_interpolation()

func _drive(k: Tank, on: bool, dt: float) -> void:
	var t := _target(k.pos + Vector3(0, 2, 0)) if on else []
	var want := 0.0
	var far := INF
	var clear := false
	if not t.is_empty():
		far = Vector2(t[1].x - k.pos.x, t[1].z - k.pos.z).length()
		clear = far < 95.0 and _sees(k, t[1])
	var here := City.crossing_at(k.pos)
	if on and (far > 80.0 or not clear and far > 34.0) or not on:
		want = 9.0
	if on and far < 30.0:        # too close: back
		want = -5.0
	if k.way.is_empty() and want > 0.0:
		if not on and maxf(absf(k.pos.x), absf(k.pos.z)) >= City.EDGE - 1.0 and k.pos.distance_to(scene.target) > 60.0:
			tanks.erase(k)
			k.body.queue_free()
			return
		var goal: Vector3 = t[1] if not t.is_empty() else here * 9.0 + Vector3(1, 0, 0)
		var best := Vector3.ZERO
		var score := INF
		for d: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var q := here + d * City.BLOCK
			if not City.is_crossing(q) or not scene.terrain.solid_at(q + Vector3(0, -1, 0)) or not scene.terrain.solid_at(here.lerp(q, 0.5) + Vector3(0, -1, 0)):
				continue
			var s := q.distance_to(goal) + (40.0 if d == -k.dir else 0.0) + randf() * 12.0
			if s < score:
				score = s
				best = q
		if best != Vector3.ZERO or score < INF:
			k.way = [best] as Array[Vector3]
	if not k.way.is_empty() and want > 0.0:
		var d := (k.way[0] - here).normalized() if k.way[0].distance_to(here) > 1.0 else k.dir
		var lane: Vector3 = k.way[0] + Vector3(-d.z, 0, d.x) * 2.4
		var to := Vector3(lane.x - k.pos.x, 0, lane.z - k.pos.z)
		if to.length() < 3.5:
			k.way.clear()
		else:
			k.dir = k.dir.slerp(to.normalized(), 1.0 - exp(-1.8 * dt)).normalized() if k.dir.dot(to.normalized()) > -0.95 else k.dir.rotated(Vector3.UP, 0.05)
			want *= clampf(k.dir.dot(to.normalized()), 0.15, 1.0)
	else:
		want = minf(want, 0.0)
	var front := k.pos + k.dir * 5.5 * signf(want if want != 0.0 else 1.0)
	if want != 0.0 and (not scene.terrain.solid_at(front + Vector3(0, -1, 0)) or City.building_at(front.x, front.z, 0.6) != null or tanks.any(func(o): return o != k and o.pos.distance_to(front) < 5.0)):
		want = 0.0
		if randf() < dt * 0.4:
			k.way.clear()
	k.v = move_toward(k.v, want, 5.0 * dt)
	k.pos += k.dir * k.v * dt
	if absf(k.v) > 1.0 and Engine.get_physics_frames() % 10 == 0:      # cars in its way are flattened
		for i in range(scene.traffic.cars.size() - 1, -1, -1):
			if scene.traffic.cars[i].pos.distance_to(front) < 3.4 and not scene.traffic.cars[i].waiting:
				scene.traffic._wreck(i, k.dir * 2.0)
	k.kick = lerpf(k.kick, 0.0, 1.0 - exp(-7.0 * dt))
	k.body.global_transform = Transform3D(Basis.looking_at(k.dir) * Basis(Vector3.RIGHT, k.kick * 0.05), k.pos)
	if t.is_empty():
		k.turret.rotation.y = lerp_angle(k.turret.rotation.y, 0.0, dt)
		return
	var local: Vector3 = k.body.global_transform.affine_inverse() * t[1] - k.turret.position
	k.turret.rotation.y = rotate_toward(k.turret.rotation.y, atan2(-local.x, -local.z), 0.9 * dt)
	k.gun.rotation.x = rotate_toward(k.gun.rotation.x, clampf(atan2(local.y, Vector2(local.x, local.z).length()), -0.12, 0.6), 0.5 * dt)
	k.gun.position.z = -1.3 + k.kick * 0.5
	k.load -= dt
	if k.load < 0.0 and far < 130.0 and clear and absf(wrapf(k.turret.rotation.y - atan2(-local.x, -local.z), -PI, PI)) < 0.06:
		k.load = randf_range(2.6, 4.0)
		k.kick = 1.0
		var muzzle := k.gun.global_transform * Vector3(0, 0, -4.8)
		var spread := Vector3(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))
		_shoot(muzzle, [t[0], t[1] + spread], SHELL * 2.0, 3.0, muzzle.distance_to(t[1]) / 170.0)
		scene.fx.puff(muzzle, 0.9, 6)
		scene.sfx.play("tank_shot", muzzle, 0.0, 1.0, 0.1)

func _sees(k: Tank, to: Vector3) -> bool:
	if (Engine.get_physics_frames() + k.get_instance_id()) % 20 != 0:
		return k.body.get_meta("sees", false)
	var q := PhysicsRayQueryParameters3D.create(k.pos + Vector3(0, 2.6, 0), to)
	q.exclude = [k.body.get_rid()]
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	var ok: bool = h.is_empty() or h.collider.has_meta("beast") or h.position.distance_to(to) < 7.0
	k.body.set_meta("sees", ok)
	return ok

func _lose_tank(k: Tank) -> void:
	tanks.erase(k)
	scene.response._out_of(k.pos + Vector3(2.5, 0, 2.5), k.pos, 2)      # the crew has jumped out
	var b: RigidBody3D = scene._body(14.0, false)
	scene._solid(b, Vector3(3.4, 1.4, 6.2), Vector3(0, 0.9, 0))
	b.global_transform = k.body.global_transform
	for c in k.body.get_children():
		if not c is CollisionShape3D:
			c.reparent(b)
	k.body.queue_free()
	b.linear_velocity = Vector3(randf_range(-4, 4), 7.0, randf_range(-4, 4))
	b.angular_velocity = Vector3(randf_range(-2, 2), randf_range(-1, 1), randf_range(-2, 2))
	b.reset_physics_interpolation()
	scene._loose.append(b)
	scene.fx.explosion(k.pos + Vector3(0, 1.5, 0), 3.4, scene.night, false)
	scene.sfx.play("explosion", k.pos, 0.0, 1.2, 0.1)
	scene.fires.light(k.pos + Vector3(0, 1.4, 0), 1.0, 40.0, b)

# ---------------------------------------------------------------- helicopters

static func gunship_mesh() -> ArrayMesh:
	return MeshUtil.cached("gunship", func(st: SurfaceTool):
		var c := Color(0.27, 0.32, 0.27)
		var g := Color(0.12, 0.17, 0.22)
		BlastFx_shell(st, [Vector2(3.4, -0.5), Vector2(3.1, 0.1), Vector2(1.6, 0.95), Vector2(-1.6, 1.15), Vector2(-2.4, 0.5), Vector2(-1.8, -0.8), Vector2(2.2, -0.9)], 0.72, c)
		MeshUtil.add_box(st, Vector3(0, 0.52, -2.2), Vector3(1.1, 0.5, 1.3), g, Basis(Vector3.RIGHT, 0.42))
		MeshUtil.add_box(st, Vector3(0, 1.02, -0.9), Vector3(1.15, 0.6, 1.2), g, Basis(Vector3.RIGHT, 0.3))
		MeshUtil.add_box(st, Vector3(0, 1.35, 0.7), Vector3(1.0, 0.6, 2.2), c.darkened(0.1))
		MeshUtil.add_box(st, Vector3(0, 0.55, 4.6), Vector3(0.46, 0.56, 5.4), c)
		MeshUtil.add_box(st, Vector3(0, 1.3, 7.1), Vector3(0.16, 2.0, 1.0), c.darkened(0.08), Basis(Vector3.RIGHT, -0.35))
		MeshUtil.add_box(st, Vector3(0, 0.6, 6.5), Vector3(2.6, 0.1, 0.7), c)
		for x: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(x * 1.55, -0.1, 0.4), Vector3(1.9, 0.12, 0.9), c.darkened(0.05))
			MeshUtil.add_box(st, Vector3(x * 1.5, -0.42, 0.3), Vector3(0.5, 0.5, 1.7), Color(0.16, 0.17, 0.16))
			MeshUtil.add_box(st, Vector3(x * 2.3, -0.38, 0.3), Vector3(0.3, 0.36, 1.9), Color(0.85, 0.83, 0.75))
			MeshUtil.add_box(st, Vector3(x * 0.9, -1.25, -1.0), Vector3(0.14, 0.7, 0.14), c)
			MeshUtil.add_box(st, Vector3(x * 0.95, -1.55, -1.0), Vector3(0.2, 0.42, 0.42), Color(0.1, 0.1, 0.1))
		MeshUtil.add_box(st, Vector3(0, -1.05, -2.4), Vector3(0.34, 0.34, 0.5), Color(0.12, 0.12, 0.12))
		MeshUtil.add_box(st, Vector3(0, -1.08, -3.2), Vector3(0.12, 0.12, 1.4), Color(0.12, 0.12, 0.12)))

static func BlastFx_shell(st: SurfaceTool, pts: Array, w: float, col: Color) -> void:
	Arsenal._shell(st, pts, w, col)

## A crane that flies: cockpit, a bare spine, a rotor on it.
static func crane_mesh() -> ArrayMesh:
	return MeshUtil.cached("skycrane", func(st: SurfaceTool):
		var c := Color(0.96, 0.52, 0.14)
		var d := Color(0.24, 0.26, 0.30)
		MeshUtil.add_box(st, Vector3(0, -0.6, -6.0), Vector3(3.0, 2.8, 3.4), c)
		MeshUtil.add_box(st, Vector3(0, -0.2, -7.5), Vector3(2.7, 1.7, 0.7), Color(0.12, 0.17, 0.22))
		MeshUtil.add_box(st, Vector3(0, -1.6, -7.2), Vector3(2.5, 0.8, 1.2), Color(0.94, 0.94, 0.92))
		MeshUtil.add_box(st, Vector3(0, 0.8, 1.0), Vector3(1.6, 1.3, 13.0), c)
		MeshUtil.add_box(st, Vector3(0, 1.0, 9.8), Vector3(0.9, 0.9, 6.0), c.darkened(0.08))
		MeshUtil.add_box(st, Vector3(0, 2.6, 12.6), Vector3(0.3, 3.8, 1.6), c, Basis(Vector3.RIGHT, -0.25))
		MeshUtil.add_box(st, Vector3(0, 1.4, 12.0), Vector3(4.4, 0.16, 1.2), Color(0.94, 0.94, 0.92))
		for x: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(x * 1.25, 1.9, -1.0), Vector3(1.1, 1.1, 3.4), d)
			MeshUtil.add_box(st, Vector3(x * 2.4, -0.7, 1.6), Vector3(0.3, 2.9, 0.4), d, Basis(Vector3.BACK, x * 0.5))
			MeshUtil.add_box(st, Vector3(x * 3.2, -2.3, 1.6), Vector3(0.5, 1.1, 1.1), Color(0.1, 0.1, 0.1))
		MeshUtil.add_box(st, Vector3(0, -2.4, -6.0), Vector3(0.5, 0.9, 0.9), Color(0.1, 0.1, 0.1))
		MeshUtil.add_box(st, Vector3(0, -0.1, 1.0), Vector3(1.0, 0.7, 1.4), d))

func _new_chopper(kind: String) -> Chopper:
	var c := Chopper.new()
	c.kind = kind
	c.node = Node3D.new()
	c.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var m := MeshInstance3D.new()
	m.mesh = gunship_mesh() if kind == "gunship" else crane_mesh()
	c.node.add_child(m)
	var r := MeshInstance3D.new()
	r.name = "Rotor"
	r.mesh = Fleet.rotor()
	r.position.y = 2.0 if kind == "gunship" else 2.7
	r.scale = Vector3.ONE * (1.35 if kind == "gunship" else 2.5)
	c.node.add_child(r)
	add_child(c.node)
	var a := randf() * TAU
	c.node.position = Vector3(scene.target.x, 0, scene.target.z) + Vector3(cos(a) * 330.0, 95.0 + randf() * 20.0, sin(a) * 330.0)
	c.turn = randf() * TAU
	scene.sfx.make_loop("heli_loop", c.node, -10.0)
	choppers.append(c)
	return c

func _steer(c: Chopper, goal: Vector3, look: Vector3, fast: float, dt: float) -> void:
	c.node.get_node("Rotor").rotate_y(dt * 24.0)
	var want := (goal - c.node.position).limit_length(1.0) * minf(goal.distance_to(c.node.position) * 0.7, fast)
	c.v = c.v.move_toward(want, 13.0 * dt)
	c.node.position += c.v * dt
	look.y = 0.0
	if look.length() > 1.0:
		var side := c.v.cross(Vector3.UP).dot(look.normalized())
		var b := Basis.looking_at(look) * Basis.from_euler(Vector3(-c.v.dot(look.normalized()) * 0.012, 0, clampf(side * 0.012, -0.35, 0.35)))
		c.node.basis = c.node.basis.orthonormalized().slerp(b, 1.0 - exp(-2.0 * dt))

func _roofs(p: Vector3, r: float) -> float:
	var top := 0.0
	for b in City.buildings_near(p, r):
		top = maxf(top, b.size().y)
	return top

func _hunt(c: Chopper, on: bool, dt: float) -> void:
	var t := _target(c.node.position) if on else []
	if t.is_empty():
		if on:                   # it has gone under: wait above the roofs
			_steer(c, Vector3(c.node.position.x, 70.0, c.node.position.z), c.v, 10.0, dt)
			return
		_steer(c, c.node.position + Vector3(300, 40, -200), Vector3(300, 0, -200), 34.0, dt)
		if c.node.position.length() > 700.0 and c.node.position.distance_to(scene.target) > 420.0:
			_gone(c)
		return
	c.turn += dt * 0.22
	c.time -= dt
	if c.time < 0.0:
		c.time = 1.0
		c.goal.y = clampf(_roofs(c.node.position, 22.0) + 11.0, 26.0, 90.0)
	var a := c.turn + choppers.find(c) * 2.1
	var spot: Vector3 = Vector3(t[1].x, 0, t[1].z) + Vector3(cos(a) * 58.0, c.goal.y, sin(a) * 58.0)
	_steer(c, spot, t[1] - c.node.position, 30.0, dt)
	c.load -= dt
	var away: float = c.node.position.distance_to(t[1])
	if c.load < 0.0 and away < 120.0:
		c.step += 1
		var nose := c.node.global_transform * Vector3(0, -1.1, -4.0)
		if c.step % 4 == 0:      # two rockets
			c.load = 2.2
			for x: float in [-1.5, 1.5]:
				var r := MeshInstance3D.new()
				r.mesh = MeshUtil.cached("rocket_small", func(st: SurfaceTool):
					MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.24, 0.24, 1.6), Color(0.88, 0.88, 0.85))
					MeshUtil.add_box(st, Vector3(0, 0, 1.0), Vector3(0.3, 0.3, 0.6), Color(1.0, 0.7, 0.25, 0.0)))
				r.material_override = MeshUtil.indoor_material()
				add_child(r)
				var from := c.node.global_transform * Vector3(x, -0.4, -1.0)
				r.position = from
				_shoot(from, [t[0], t[1] + Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))], 26.0, 3.5, away / 75.0, 0.0, r)
			scene.sfx.play("rocket", c.node.position, -4.0, 1.3, 0.2)
		else:                    # a burst from the gun
			c.load = 1.1
			for i in 6:
				_shoot(nose + (nose - t[1]).normalized() * i * 6.0, [t[0], t[1] + Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))], 2.0, 2.0, (away + i * 6.0) / 150.0)
			scene.sfx.play("machine_gun", c.node.position, -4.0, 1.1, 0.2)
	if t[0] is Beast and away < 75.0 and randf() < dt * 0.010:      # it is swatted out of the sky
		t[0].roar()
		_crash(c)

func _gone(c: Chopper) -> void:
	choppers.erase(c)
	c.node.queue_free()

func _crash(c: Chopper) -> void:
	if c.part and is_instance_valid(c.part):
		c.part.queue_free()
	choppers.erase(c)
	scene.response.say(Lang.f("A helicopter is down near %s", [Lang.place(c.node.position)]), "heli", 5.0)
	_wreck(c.node, c.v, 1.0)

## A flying machine becomes a falling one, and goes off where it lands.
func _wreck(n: Node3D, v: Vector3, size: float) -> void:
	var b: RigidBody3D = scene._body(12.0, false)
	scene._solid(b, Vector3(1.8, 2.0, 7.0) * size, Vector3(0, 0.2, 1.0))
	b.global_transform = n.global_transform.orthonormalized()
	for m in n.get_children():
		if m is MeshInstance3D:
			m.reparent(b)
	n.queue_free()
	b.linear_velocity = v
	scene.parachutes.drop(b.global_position, 2 if size == 1.0 else 1, v)      # out in time
	b.angular_velocity = Vector3(0.6, 5.0, 0.8)
	b.reset_physics_interpolation()
	scene._loose.append(b)
	scene.fx.explosion(b.global_position, 2.6, scene.night, false)
	scene.fires.light(b.global_position, 1.2, 40.0, b)
	b.contact_monitor = true
	b.max_contacts_reported = 1
	b.body_entered.connect(func(_x): scene.detonate.call_deferred(b.global_position, 3.2), CONNECT_ONE_SHOT)

# ---------------------------------------------------------------- jets and the warship

static func jet_mesh() -> ArrayMesh:
	return MeshUtil.cached("fighter", func(st: SurfaceTool):
		var c := Color(0.56, 0.60, 0.66)
		Arsenal._shell(st, [Vector2(7.4, 0.0), Vector2(4.6, 0.55), Vector2(3.0, 1.15), Vector2(0.6, 0.95), Vector2(-5.6, 0.7), Vector2(-5.8, -0.5), Vector2(3.6, -0.6)], 0.62, c)
		MeshUtil.add_box(st, Vector3(0, 0.95, 2.6), Vector3(0.8, 0.5, 2.2), Color(0.12, 0.17, 0.22))
		for s: float in [-1.0, 1.0]:
			var y := Vector3(0, 0.12, 0)
			for tri in [[Vector3(s * 0.6, 0.1, 2.4), Vector3(s * 5.2, 0.1, -2.6), Vector3(s * 5.2, 0.1, -3.8)], [Vector3(s * 0.6, 0.1, 2.4), Vector3(s * 5.2, 0.1, -3.8), Vector3(s * 0.6, 0.1, -3.4)],
				[Vector3(s * 0.6, 0.1, -3.9), Vector3(s * 2.7, 0.1, -6.0), Vector3(s * 0.6, 0.1, -5.8)]]:
				BlastFx._face(st, tri.map(func(p): return p + y), Vector3.UP, c.lightened(0.06))
				BlastFx._face(st, tri, Vector3.DOWN, c.darkened(0.1))
			MeshUtil.add_box(st, Vector3(s * 0.95, 0.0, -1.2), Vector3(0.8, 0.95, 5.6), c.darkened(0.06))
			MeshUtil.add_box(st, Vector3(s * 0.95, 1.5, -4.6), Vector3(0.14, 2.1, 1.7), c.darkened(0.08), Basis(Vector3.BACK, s * -0.3) * Basis(Vector3.RIGHT, 0.35))
			MeshUtil.add_box(st, Vector3(s * 0.55, 0.1, -6.0), Vector3(0.6, 0.6, 0.5), Color(1.0, 0.6, 0.25, 0.0))
			MeshUtil.add_box(st, Vector3(s * 3.2, -0.2, -1.6), Vector3(0.24, 0.24, 2.6), Color(0.92, 0.92, 0.9)))

func _new_jets(scramble := false) -> void:
	var t := _target(scene.cam.global_position)
	if t.is_empty():
		_next_jet = 2.0
		return
	var a := randf() * TAU
	var along := Vector3(cos(a), 0, sin(a))
	var start: Vector3 = scene.airport.scramble_from()
	var aloft := start + Vector3(-730, 0, 0)
	var way := Vector3(t[1].x - aloft.x, 0, t[1].z - aloft.z)
	scramble = scramble and way.length() > 350.0 and scene.airport.lend_runway(10.0)      # else they come from the other island
	if scramble:
		along = way.normalized()
		scene.sfx.play("jet_pass", start + Vector3(-200, 10, 0), 4.0, 0.8, 0.05, 1.0)
	for i in 2:
		var n := MeshInstance3D.new()
		n.mesh = jet_mesh()
		n.material_override = MeshUtil.indoor_material()
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(n)
		var from: Vector3 = Vector3(t[1].x, 0, t[1].z) - along * (640.0 + i * 26.0) + Vector3(-along.z, 0, along.x) * (i * 22.0 - 11.0) + Vector3(0, 112.0 + i * 5.0, 0)
		n.basis = Basis.looking_at(-along)
		n.position = from
		var up: Curve3D = null
		var late := 0.0
		if scramble:             # down the runway side by side, up, and round to the pass
			late = maxf(640.0 - way.length() * 0.75, 0.0)
			var side := Vector3(-i * 26.0, 1.5, i * 18.0 - 9.0)
			up = Curve3D.new()
			up.add_point(start + side)
			up.add_point(start + side + Vector3(-440, 0, 0), Vector3.ZERO, Vector3(-90, 0, 0))
			up.add_point(aloft + side + Vector3(0, 62, 0), Vector3(-90, -26, 0), Vector3(-110, 26, 0))
			up.add_point(from + along * late, -along * minf(way.length() * 0.3, 220.0))
			n.position = start + side
			n.basis = Basis.looking_at(Vector3.RIGHT)
		_jets.append([n, from, along, late / 135.0, false, up, 0.0])
	scene.sfx.play("jet_pass", t[1] + Vector3(0, 60, 0), 4.0, 1.1, 0.05, 1.0)

func _fly_jets(dt: float) -> void:
	for j in _jets.duplicate():
		if j[5]:                 # still on its way up
			j[6] += dt
			var run: float = 11.0 * j[6] * j[6] if j[6] < 6.14 else 414.7 + (j[6] - 6.14) * 135.0
			var up: Curve3D = j[5]
			if run < up.get_baked_length():
				var q := up.sample_baked(run, true)
				var ahead := (up.sample_baked(run + 6.0, true) - up.sample_baked(maxf(run - 6.0, 0.0), true)).normalized()
				var next := (up.sample_baked(run + 40.0, true) - q).normalized() if run + 41.0 < up.get_baked_length() else ahead
				var lean := clampf(ahead.cross(next).y * 5.0, -1.1, 1.1)
				j[0].position = q
				j[0].basis = j[0].basis.orthonormalized().slerp(Basis.looking_at(-ahead) * Basis(Vector3.BACK, -lean), 1.0 - exp(-7.0 * dt))
				continue
			j[5] = null
			j[3] += (run - up.get_baked_length()) / 135.0 - dt
		j[3] += dt
		var s: float = j[3] * 135.0
		var climb := maxf(s - 760.0, 0.0)
		var p: Vector3 = j[1] + j[2] * s + Vector3(0, climb * climb * 0.0009, 0)
		j[0].position = p
		j[0].basis = Basis.looking_at(-j[2]) * Basis(Vector3.RIGHT, -minf(climb * 0.0018, 0.5)) * Basis(Vector3.BACK, minf(climb * 0.004, 0.9))
		if not j[4] and s > 400.0:
			j[4] = true
			var t := _target(p)
			if not t.is_empty():
				for k in 2:
					var m := MeshInstance3D.new()
					m.mesh = _missile_mesh()
					add_child(m)
					m.position = p
					var miss := Vector3(randf_range(-14, 14), 0, randf_range(-14, 14)) if randf() < 0.18 else Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))
					var goal: Vector3 = t[1] + miss
					if miss.length() > 6.0:
						goal.y = City.height(goal.x, goal.z)
					_shoot(p + Vector3(k * 3.0, -1.5, 0), [t[0], goal], 62.0, 5.0, 1.25 + k * 0.22, 6.0, m)
				scene.sfx.play("rocket", t[1], -2.0, 1.2, 0.2)
		if s > 1500.0:
			_jets.erase(j)
			j[0].queue_free()

static func _missile_mesh() -> ArrayMesh:
	return MeshUtil.cached("war_missile", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.44, 0.44, 3.4), Color(0.92, 0.92, 0.90))
		MeshUtil.add_box(st, Vector3(0, 0, -1.9), Vector3(0.3, 0.3, 0.5), Color(0.82, 0.2, 0.16))
		MeshUtil.add_box(st, Vector3(0, 0, 1.4), Vector3(1.5, 0.07, 0.6), Color(0.5, 0.52, 0.54))
		MeshUtil.add_box(st, Vector3(0, 0, 1.4), Vector3(0.07, 1.5, 0.6), Color(0.5, 0.52, 0.54))
		MeshUtil.add_box(st, Vector3(0, 0, 2.2), Vector3(0.4, 0.4, 1.1), Color(1.0, 0.72, 0.25, 0.0)))

static func ship_mesh() -> ArrayMesh:
	return MeshUtil.cached("destroyer", func(st: SurfaceTool):
		var c := Color(0.55, 0.60, 0.66)
		var deck := Color(0.40, 0.43, 0.47)
		var out := [Vector2(0, -46), Vector2(4.4, -34), Vector2(6.4, -16), Vector2(6.6, 24), Vector2(5.6, 40)]
		var ring := out.duplicate()
		for i in range(out.size() - 1, 0, -1):
			ring.append(Vector2(-out[i].x, out[i].y))
		BlastFx._prism(st, ring, 5.0, -2.0, c, 0.82)
		BlastFx._prism(st, ring, 0.6, -2.2, Color(0.50, 0.17, 0.15), 0.83, 0.9)
		MeshUtil.add_box(st, Vector3(0, 5.05, 2), Vector3(10.4, 0.2, 62), deck)
		for q in [[Vector3(0, 8.2, -10), Vector3(9, 6.2, 13)], [Vector3(0, 13.0, -9), Vector3(7, 3.6, 8)], [Vector3(0, 7.4, 13), Vector3(8, 4.6, 13)], [Vector3(0, 11.0, 8), Vector3(3.4, 5.0, 4)], [Vector3(0, 6.8, 27), Vector3(9, 3.4, 9)]]:
			MeshUtil.add_box(st, q[0], q[1], c.lightened(0.07))
		MeshUtil.add_box(st, Vector3(0, 13.3, -13.1), Vector3(6.4, 1.1, 0.3), Color(0.10, 0.15, 0.20))
		MeshUtil.add_box(st, Vector3(0, 19.5, -7), Vector3(0.7, 12, 0.7), c)
		for y: float in [17.0, 20.5]:
			MeshUtil.add_box(st, Vector3(0, y, -7), Vector3(5.4, 0.3, 0.5), c.darkened(0.1))
		MeshUtil.add_box(st, Vector3(0, 23.5, -7), Vector3(2.6, 1.6, 0.5), deck, Basis(Vector3.UP, 0.5))
		MeshUtil.add_box(st, Vector3(0, 6.4, -25), Vector3(4.2, 2.4, 5), c.lightened(0.1))
		MeshUtil.add_box(st, Vector3(0, 7.0, -30), Vector3(0.45, 0.45, 7), deck)
		for x in 4:
			for z in 3:
				MeshUtil.add_box(st, Vector3(-2.7 + x * 1.8, 5.3, -18.4 + z * 1.0), Vector3(1.3, 0.3, 0.75), deck.darkened(0.25))
		MeshUtil.add_box(st, Vector3(0, 5.2, 37), Vector3(7.6, 0.1, 6), Color(0.9, 0.9, 0.88))
		MeshUtil.add_box(st, Vector3(0, 5.25, 37), Vector3(6.4, 0.1, 5), deck)
		for z in 8:
			for s: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(s * 4.02, 8.6, -15 + z * 1.5), Vector3(0.1, 0.5, 0.6), Color(1.0, 0.9, 0.6, 0.0)))

func _new_ship() -> void:
	if _ship:
		return
	var from: Vector3 = threats[0].middle() if not threats.is_empty() else Vector3.ZERO
	var best := INF
	for i in 24:
		var d := Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0))
		var s := 60.0
		while s < best and s < 1150.0 and Land.shore(from.x + d.x * s, from.z + d.z * s) < 75.0:
			s += 20.0
		if s < best and s < 1150.0:
			best = s
			_ship_goal = from + d * s
	if best == INF:
		return
	_ship_goal.y = City.SEA_Y + 0.6
	var out := Vector3(_ship_goal.x - from.x, 0, _ship_goal.z - from.z).normalized()
	_ship = Node3D.new()
	var m := MeshInstance3D.new()
	m.mesh = ship_mesh()
	_ship.add_child(m)
	add_child(_ship)
	var side := Vector3(-out.z, 0, out.x)
	_ship.position = _ship_goal + side * 170.0 + out * 60.0
	_ship.basis = Basis.looking_at(-side)
	_salvo = 7.0

func _sail(on: bool, dt: float) -> void:
	var goal := _ship_goal if on else _ship_goal * 2.4 + Vector3(0, -1.4 * _ship_goal.y, 0)
	var to := goal - _ship.position
	to.y = 0.0
	if to.length() > 4.0:
		_ship.position += to.normalized() * minf(to.length() * 0.3, 15.0) * dt
		if to.length() > 25.0:
			_ship.basis = _ship.basis.slerp(Basis.looking_at(to), 1.0 - exp(-0.5 * dt)).orthonormalized()
	_ship.position.y = City.SEA_Y + 0.5 + sin(_t * 0.7) * 0.3
	if not on:
		if _ship.position.distance_to(_ship_goal) > 380.0:
			_ship.queue_free()
			_ship = null
		return
	_salvo -= dt
	if _salvo < 0.0:
		_salvo = randf_range(15.0, 21.0)
		for i in 4:
			get_tree().create_timer(i * 0.45, false, true).timeout.connect(func():
				if _ship == null:
					return
				var from := _ship.global_transform * Vector3(-2.7 + i * 1.8, 6.0, -17.4)
				var t := _target(from)
				if t.is_empty():
					return
				var m := MeshInstance3D.new()
				m.mesh = _missile_mesh()
				m.scale = Vector3.ONE * 1.3
				add_child(m)
				m.position = from
				_shoot(from, [t[0], t[1] + Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))], 48.0, 5.0, clampf(from.distance_to(t[1]) / 105.0, 2.0, 6.0), 70.0, m)
				scene.fx.puff(from, 2.2, 10, true)
				scene.sfx.play("rocket", from, 4.0, 0.9, 0.1))

# ---------------------------------------------------------------- the cleaners

## First a helicopter brings people in yellow hoods; they free the plates, and cranes with rotors fly them out to the museum.
func _clean(c: Array, dt: float) -> void:
	c[2] += dt
	c[1] = c[1].filter(func(p): return is_instance_valid(p))
	var mine := choppers.filter(func(h): return h.has_meta("job") and h.get_meta("job") == c)
	if c[1].is_empty():
		litter.erase(c)
		scene.response.say(Lang.t("The last piece of shell is on its way to the museum. The clean-up is complete"), "clean", 1.0)
		for p in suits:
			if p.state == People.DUTY:
				p.act = "off"
				p.goal = People.corner_of(p.pos)
				_leaving.append(p)
		return
	for q: RigidBody3D in c[1]:
		if c[2] > 9.0 and not q.freeze:      # they lie still
			q.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			q.freeze = true
	if c[2] > 12.0 and not c[0].has_meta("suits"):
		c[0].set_meta("suits", true)
		scene.response.say(Lang.f("Clean-up crews collect the cast-off shell at %s", [Lang.place(c[1][0].global_position)]), "hazmat", 1.0)
		var h := _new_chopper("carrier")
		h.set_meta("job", c)
		h.goal = _landing(c[1][0].global_position)
	if c[2] > 22.0 and mine.filter(func(h): return h.kind == "crane").size() < mini(5, c[1].size()) and int(c[2]) % 4 == 0 and int(c[2]) != int(c[2] - dt):
		var free: Array = c[1].filter(func(p): return not mine.any(func(h): return h.part == p))
		if not free.is_empty():
			free.sort_custom(func(a, b): return a.global_position.y > b.global_position.y)
			var h := _new_chopper("crane")
			h.set_meta("job", c)
			h.part = free[0]
	if Engine.get_physics_frames() % 90 == 0:      # they work their way round it
		for i in suits.size():
			var p := suits[i]
			if p.state == People.DUTY and p.act != "off" and not c[1].is_empty():
				var q: Node3D = c[1][(i + int(c[2] / 14.0)) % c[1].size()]
				var o := Vector3(p.pos.x - q.global_position.x, 0, p.pos.z - q.global_position.z)
				var g: Vector3 = q.global_position + (o.normalized() if o.length() > 0.5 else Vector3.RIGHT) * (float(q.get_meta("r", 4.0)) + 1.4)
				p.goal = Vector3(g.x, 0, g.z)
				p.look = Vector3(q.global_position.x, 0, q.global_position.z)
				p.act = "work" if i % 4 else "film"
				if p.pos.distance_to(p.goal) < 1.5 and randf() < 0.5:
					scene.fx.chips(Vector3(p.pos.x, p.floor_y + 1.1, p.pos.z) + (p.look - p.pos).normalized() * 0.8, Vector3.UP, 6, 4.0)
					scene.sfx.play("jackhammer", p.pos, -18.0, 1.5, 1.2)

var _leaving: Array[People.Person] = []

func _landing(p: Vector3) -> Vector3:
	var best := City.crossing_at(p)
	var score := INF
	for i in range(-2, 3):
		for k in range(-2, 3):
			var q := City.crossing_at(p) + Vector3(i, 0, k) * City.BLOCK * 0.5
			var d := q.distance_to(p)
			if d < 32.0 or litter_near(q, 18.0) or not scene.terrain.solid_at(q + Vector3(0, -1, 0)) or City.building_at(q.x, q.z, 5.0) != null or Railway.blocked(q.x, q.z, 7.0) or absf(fposmod(q.x + 34.0, 68.0) - 34.0) > 1.0 and absf(fposmod(q.z + 34.0, 68.0) - 34.0) > 1.0:
				continue
			if d < score:
				score = d
				best = q
	return best

func _bring(c: Chopper, dt: float) -> void:
	c.time += dt
	var over := Vector3(c.goal.x, 60.0, c.goal.z)
	match c.step:
		0:
			_steer(c, over, c.goal - c.node.position, 34.0, dt)
			if c.node.position.distance_to(over) < 6.0:
				c.step = 1
		1:
			_steer(c, c.goal + Vector3(0, 3.6, 0), Vector3.ZERO, 11.0, dt)
			if c.node.position.y < 5.0:
				c.step = 2
				c.time = 0.0
				scene.traffic.watch_out(c.goal, 12.0)
				for i in suits.size():
					var p := suits[i]
					if p.state != People.IDLE:
						continue
					var a := i * TAU / suits.size()
					p.state = People.DUTY
					p.act = "work"
					p.run = false
					p.floor_y = 0.0
					scene.people._be_at(p, c.goal + Vector3(cos(a) * 3.6, 0, sin(a) * 3.6))
					p.goal = p.pos + Vector3(cos(a), 0, sin(a)) * 5.0
					p.look = Vector3.INF
		2:
			_steer(c, c.goal + Vector3(0, 3.6, 0), Vector3.ZERO, 4.0, dt)
			if c.time > 5.0:
				c.step = 3
		3:
			_steer(c, c.node.position + Vector3(120, 80 if c.node.position.y < 70.0 else 20, 200), Vector3(120, 0, 200), 34.0, dt)
			if c.node.position.length() > 700.0 and c.node.position.distance_to(scene.target) > 420.0:
				_gone(c)

func _lift(c: Chopper, dt: float) -> void:
	c.time += dt
	if c.step < 3 and not is_instance_valid(c.part):
		c.step = 4
	match c.step:
		0:                       # over it
			var top := maxf(_roofs(c.part.global_position, 20.0), 14.0)
			var over := c.part.global_position + Vector3(0, top + 14.0, 0)
			_steer(c, over, c.part.global_position - c.node.position, 34.0, dt)
			if Vector2(over.x - c.node.position.x, over.z - c.node.position.z).length() < 1.6 and c.v.length() < 3.0:
				c.step = 1
				c.time = 0.0
				c.cable = MeshInstance3D.new()
				c.cable.mesh = MeshUtil.box_mesh(Vector3(0.16, 1.0, 0.16), Color(0.12, 0.12, 0.13))
				c.cable.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				add_child(c.cable)
		1:                       # the cable comes down, they hook it on
			_steer(c, Vector3(c.part.global_position.x, c.node.position.y, c.part.global_position.z), Vector3.ZERO, 3.0, dt)
			_rope(c, lerpf(c.node.position.y, c.part.global_position.y + 1.0, clampf(c.time / 3.0, 0.0, 1.0)))
			if c.time > 5.0:
				c.step = 2
				c.turn = c.node.position.y - c.part.global_position.y
				for s in c.part.find_children("*", "CollisionShape3D", true, false):
					s.set_deferred("disabled", true)
				scene.fx.puff(c.part.global_position, 2.2, 10)
				scene.sfx.play("cable_creak", c.part.global_position, 0.0, 0.8, 0.3)
		2:                       # and off it goes, swinging a little
			var high := c.time < 9.0
			var out := Vector3(c.node.position.x, 0, c.node.position.z)
			out = out.normalized() if out.length() > 20.0 else Vector3.RIGHT
			var goal := c.node.position + (Vector3(0, 40, 0) if high else out * 200.0 + Vector3(0, 10, 0))
			_steer(c, goal, Vector3.ZERO if high else out, 10.0 if high else 42.0, dt)
			var sway := Vector3(sin(c.time * 1.3), 0, cos(c.time * 1.1)) * 0.8 - Vector3(c.v.x, 0, c.v.z) * 0.12
			c.part.global_position = c.part.global_position.lerp(c.node.position - Vector3(0, c.turn, 0) + sway, 1.0 - exp(-4.0 * dt))
			c.part.rotation.y += dt * 0.15
			_rope(c, c.part.global_position.y + 1.0)
			if c.node.position.length() > 760.0:
				removed += 1
				c.part.queue_free()
				c.step = 4
		4:
			if c.cable:
				c.cable.queue_free()
			_gone(c)

func _rope(c: Chopper, low: float) -> void:
	var a := c.node.position + Vector3(0, -0.4, 0)
	var b := Vector3(a.x, low, a.z) if c.step < 2 else c.part.global_position + Vector3(0, 1.0, 0)
	var d := a - b
	if d.length() < 0.2:
		return
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD).normalized()
	c.cable.global_transform = Transform3D(Basis(x, y * d.length(), x.cross(y)), (a + b) * 0.5)
