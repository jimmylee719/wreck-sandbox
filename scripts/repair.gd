class_name Repair
extends Node3D
## After the disaster (C24): diggers load the rubble on lorries, new pipes and cables go into the ground, the hole is filled up
## layer by layer and paved, lamps and trees are put back, and what fell down is built again, storey by storey, inside its
## scaffolding. All of it goes as fast as the clock runs.

enum { COME, CLEAR, PIPES, FILL, PAVE, PLANT, BUILD, OPEN }
const RADIUS := 60.0
const LAYERS := 6
const PACE := 0.16              # storeys a second
const BIG := 0.03                # with more than this share of its joints broken a building is pulled down and built again
const STEEL := Color(0.62, 0.65, 0.68)
const PLANK := Color(0.78, 0.60, 0.36)
const CRANE := Color(0.95, 0.74, 0.16)

class Site:                      # a building behind scaffolding
	var b: City.Building
	var f := 0.0                 # storeys built
	var new := true              # from the ground up; otherwise only repaired
	var time := 0.0
	var node: Node3D
	var levels: Array[MeshInstance3D] = []
	var asm: Assembly
	var off := 0.0               # the scaffolding comes down again

var response: Response
var scene: Node3D
var sites: Array[Site] = []
var done := 0
var roads: Roadworks
var _jobs := {}                  # Incident -> what is going on there

func begin(n: Response.Incident) -> void:
	n.last_age = n.age
	n.step = COME
	for u in n.units:
		u.trail.clear()
	n.wait = 0.0
	n.sent["van"] = 0
	n.sent["digger"] = 0
	n.sent["dumper"] = 0
	for kind: String in Plant.KINDS:
		n.sent[kind] = 0
	if roads == null:
		roads = Roadworks.new()
		roads.repair = self
		add_child(roads)
	_jobs[n] = {"load": 0.0, "layer": 0, "swing": 0.0, "aim": null, "held": [], "tip": 0.0, "junk": -1, "ask": 0.0, "real": 0.0, "patch": null}
	n.mouths = n.mouths.filter(func(m): return m.done)

## Bombed again.
func stop(n: Response.Incident) -> void:
	if _jobs.has(n):
		for b in _jobs[n].held:
			if is_instance_valid(b):
				b.queue_free()
		if _jobs[n].patch:
			roads.close(_jobs[n].patch)
		_jobs.erase(n)

func _pace() -> float:
	return maxf(scene.city.speed, 1.0)

func _unit(n: Response.Incident, kind: String) -> Squad.Unit:
	for u in n.units:
		if u.kind == kind and u.state == Squad.STAND:
			return u
	return null

## Loose things lying about. Not what the child drives or has parked: they towed the digger away from under it.
func _junk(n: Response.Incident) -> Array:
	var out := []
	for l in [scene.blast_fx.chunks, scene._loose, scene._things, scene.traffic.wrecks, scene.railway.loose, scene.props]:
		for b in l:
			if is_instance_valid(b) and not b.freeze and not b.is_queued_for_deletion() and not b.has_meta("driven") and not b.has_meta("person") and not b.has_meta("ours") and Vector2(b.global_position.x - n.at.x, b.global_position.z - n.at.z).length() < RADIUS:
				out.append(b)
	for s: Structure in scene.towers:
		if is_instance_valid(s) and Vector2(s.position.x - n.at.x, s.position.z - n.at.z).length() < RADIUS + 20.0:
			for p in s.dynamic:
				if is_instance_valid(p) and (p.visible or p.baled) and (p.sleeping or p.rested) and City.ground_kind(p.global_position) < 2:
					out.append(p)
	return out

## Ten ticks of work, `dt` seconds.
func work(n: Response.Incident, dt: float) -> void:
	if not _jobs.has(n):
		begin(n)
	var j: Dictionary = _jobs[n]
	var k := dt * _pace()
	n.wait += k
	j.real += dt                 # vehicles drive no faster when the clock does
	match n.step:
		COME:
			for kind: String in ["van", "digger", "dumper"]:
				if n.sent[kind] == 0:
					if n.age - n.last_age > 45.0:
						n.sent[kind] = 1      # nobody gets through
					elif response._t - n.last > 1.0:
						n.last = response._t
						response.dispatch(n, kind)
					return
			var there: Array = n.units.filter(func(u): return u.kind in ["van", "digger", "dumper"])
			if there.all(func(u): return u.state == Squad.STAND) or n.age - n.last_age > 95.0:
				response.say(Lang.f("Works crews start repairs at %s", [n.name]), "works", 20.0)
				_next(n)
		CLEAR:
			_send(n, j, k, ["dozer", "roller"])
			_clear(n, j, k)
		PIPES:
			_crew(n)
			_send(n, j, k, ["dozer", "roller"])
			if n.wait > 5.0 and _there(n, ["dozer", "roller"], j.real > 75.0):
				var r := _wide(n)
				scene.utilities.mend(n.at, r)
				scene.grid.mend(n.at, r)
				var wet := false
				for w: WaterMain in scene.waters:
					wet = w.mend(n.at, r) or wet
				if scene.waters.all(func(w): return w.jets.is_empty()) and scene._jet_sound:
					scene._jet_sound.volume_db = -60.0
				scene._show_lamps()
				response.say(Lang.f("Power is back at %s", [n.name]), "power", 20.0)
				_next(n)
		FILL:
			_crew(n)
			_send(n, j, k, ["paver", "marker"])
			_fill(n, j, k)
		PAVE:
			_aside(n, j)
			_send(n, j, k, ["paver", "marker"])
			if j.patch == null and n.wait > 1.0:
				_sweep(n)
				j.patch = roads.open(n.holes)
				if j.patch == null:      # no street here
					_next(n)
					return
				n.wait = 1.1
			if j.get("ready", false):
				return
			var gone := not n.units.any(func(u): return u.kind in ["digger", "dozer"])
			j.ready = (gone or j.real > 30.0) and _there(n, ["paver", "marker", "roller"], j.real > 60.0)
		PLANT:
			_crew(n)
			if n.wait > 3.0:
				var r := _wide(n)
				scene.scenery.mend(n.at, r + 30.0)
				scene._show_lamps()
				for s in scene.traffic.signals:
					s.shown = -9
				if scene.railway.hurt_near(n.at, r + 20.0):
					scene.railway.mend(n.at, r + 20.0)
					if not scene.railway.broken:
						response.say(Lang.t("Trains are running again"), "trains", 10.0)
				for sq: Vector2i in scene.traffic.mess.keys():
					if Vector2((sq.x + 0.5) * Traffic.MESS - n.at.x, (sq.y + 0.5) * Traffic.MESS - n.at.z).length() < r + 10.0:
						scene.traffic.mess.erase(sq)
				scene.country.closed.clear()
				response.squad.forget_roads()
				_next(n)
		BUILD:                   # the houses, while their machines have the street to themselves
			if not j.has("built"):
				j.built = n.buildings.filter(func(b): return _start(b))
			var mine := sites.filter(func(q): return q.b in j.built and q.asm)
			if mine.is_empty() or n.wait > 400.0:
				_next(n)
				return
			_send(n, j, k, ["forklift", "mixer", "pump"])
			var arm := _unit(n, "pump")
			for q: Site in mine:
				q.asm.pump = arm if q == mine[0] else null
		OPEN:
			if not j.has("swept"):
				j.swept = true
				_sweep(n)
			if n.units.any(func(q): return q.state == Squad.STAND and not q.trail.is_empty()) and n.wait < 200.0:
				return
			response.say(Lang.f("%s is open again", [n.name]), "open", 5.0)
			_jobs.erase(n)
			done += 1
			response.finish(n)

func _next(n: Response.Incident) -> void:
	n.step += 1
	_jobs[n].real = 0.0
	n.wait = 0.0

## Heavy machines are sent for when they are needed, one after another.
func _send(n: Response.Incident, j: Dictionary, k: float, kinds: Array) -> void:
	j.ask -= k / _pace()
	if j.ask > 0.0 or n.outside:
		return
	for kind: String in kinds:
		if n.sent.get(kind, 0) == 0:
			j.ask = 1.2
			j["tries_" + kind] = j.get("tries_" + kind, 0) + 1
			if response.dispatch(n, kind) == null and j["tries_" + kind] > 25:
				n.sent[kind] = 1
			return

## The last look round before the street belongs to the cars again.
func _sweep(n: Response.Incident) -> void:
	for b in _junk(n):
		if is_instance_valid(b) and not b.is_queued_for_deletion():
			_away(b)

## Have they come? `late`: whoever is not here by now is not waited for.
func _there(n: Response.Incident, kinds: Array, late: bool) -> bool:
	if late or n.outside:
		return true
	return kinds.all(func(q): return _unit(n, q) != null or n.sent.get(q, 0) > 0 and not n.units.any(func(u): return u.kind == q))

## While machines run over the street the workers stand on the pavement.
func _aside(n: Response.Incident, j: Dictionary) -> void:
	var u := _unit(n, "van")
	if u == null or j.patch == null:
		return
	var q: Roadworks.Patch = j.patch
	for i in u.crew.size():
		var p: People.Person = u.crew[i]
		if p.act != "work" or p.time > 14.0:
			p.time = 0.0
			p.act = "work"
			p.run = false
			var side := -1.6 if i % 2 else q.lo.size() * Roadworks.WIDE + 1.6
			p.goal = response._spot(p.pos, q.from + q.axis * lerpf(q.a, q.b, 0.2 + 0.3 * i) + q.side * side, 60.0, 0.6)
		p.look = q.from + q.axis * (q.a + q.b) * 0.5 + q.side * q.lo.size() * 1.5

func _wide(n: Response.Incident) -> float:
	var r := 30.0
	for h in n.holes:
		r = maxf(r, Vector2(h[0].x - n.at.x, h[0].z - n.at.z).length() + h[1] * 2.6)
	return r

## The workers stand round the hole.
func _crew(n: Response.Incident) -> void:
	var u := _unit(n, "van")
	if u == null or n.holes.is_empty():
		return
	for i in u.crew.size():
		var p: People.Person = u.crew[i]
		var h: Array = n.holes[i % n.holes.size()]
		if p.act != "work" or p.time > 25.0:
			p.time = 0.0
			p.goal = response._spot(p.pos, Vector3(h[0].x, 0, h[0].z), 60.0, h[1] * 0.5)
			p.act = "work"
			p.run = false
		p.look = h[0]

# ---------------------------------------------------------------- rubble

func _clear(n: Response.Incident, j: Dictionary, k: float) -> void:
	_crew(n)
	var junk := _junk(n)
	if j.junk < 0:
		j.junk = junk.size()
		var d := _unit(n, "digger")
		if d and not n.holes.is_empty() and junk.size() < 8:      # nothing but earth: what came loose at the edge has to go first
			_clods(n, d)
			return
	if junk.is_empty() and j.held.is_empty() or n.wait > 110.0:
		for b in junk:
			_away(b)
		_next(n)
		return
	var u := _unit(n, "digger")
	j.swing += k
	if u == null:                # no digger got through: everything by hand
		if j.swing > 0.8:
			j.swing = 0.0
			for b in junk.slice(0, 3):
				_away(b)
		return

## Loose earth on the rim of the hole, on the side of the digger.
func _clods(n: Response.Incident, u: Squad.Unit) -> void:
	var h: Array = n.holes[0]
	for q in n.holes:
		if q[0].distance_to(u.pos) < h[0].distance_to(u.pos):
			h = q
	var c := Vector3(h[0].x, 0, h[0].z)
	var out := (u.pos - c).normalized()
	var spots := []
	for way: Vector3 in [out, Vector3(signf(out.x), 0, 0), Vector3(0, 0, signf(out.z)), Vector3(-signf(out.x), 0, 0), Vector3(0, 0, -signf(out.z))]:
		spots.clear()            # on the street, where the digger can come
		for i in 14:
			var p: Vector3 = c + way.rotated(Vector3.UP, (i % 7 - 3) * 0.22) * (h[1] * 1.1 + 1.6 + 0.8 * (i / 7))
			if scene.terrain.solid_at(p + Vector3(0, -1, 0)) and City.building_at(p.x, p.z, 1.6) == null and City.ground_kind(p) == 0:
				spots.append(p)
		if spots.size() >= 6:
			break
	for i in spots.size():
		var p: Vector3 = spots[i]
		var b: RigidBody3D = scene._body(1.2, false)
		var s := randf_range(0.7, 1.1)
		scene._solid(b, Vector3(s, s * 0.7, s), Vector3.ZERO)
		Matter.make(b, "earth")
		var m := MeshInstance3D.new()
		m.mesh = MeshUtil.cached("clod_%d" % (i % 3), func(st: SurfaceTool): Beast.boulder(st, Transform3D(), Vector3(1.1, 0.8, 1.1), Color(0.47, 0.32, 0.21).lightened(0.05 * (i % 3)), 40 + i % 3, 7))
		m.scale = Vector3.ONE * s
		b.add_child(m)
		b.position = p + Vector3(0, 0.9 + 0.1 * (i % 3), 0)
		b.reset_physics_interpolation()

## What the digger does between two calls of work(): smooth, every tick.
func _physics_process(dt: float) -> void:
	var k := dt * _pace()
	for n: Response.Incident in _jobs:
		var j: Dictionary = _jobs[n]
		if roads:
			for u in n.units:
				if u.give > 0.0 and u.state == Squad.STAND:
					if u.trail.is_empty() or u.kind == "dozer" and n.step == FILL: u.give = 0.0      # at its place, or in the middle of its work
					else: roads.step_aside(u, k)
		if n.step == CLEAR:
			var u := _unit(n, "digger")
			if u:
				_dig(n, j, u, k)
		elif n.step > CLEAR:
			for u: Squad.Unit in n.units.duplicate():
				if u.plant and u.state == Squad.STAND and u.trail.is_empty() and n.step >= PAVE and n.step < OPEN:
					if u.kind in ["digger", "dozer"] or n.step > PAVE and u.kind in ["roller", "paver", "marker"]:
						response.recall(u)       # done here: out of the way of the others
				elif u.plant and u.state == Squad.STAND and not u.trail.is_empty() and not (u.kind == "forklift" and n.step == BUILD):
					if u.kind == "digger" or n.step > PAVE or n.step == PAVE and u.kind == "dozer":
						_return(u, k)
		if n.step == BUILD:
			_carry(n, j, k)
		if n.step == FILL and not n.holes.is_empty():
			var z := _unit(n, "dozer")
			if z:
				roads.push(z, n.holes[-1 - int(j.layer) / 3 % n.holes.size()], j, k)
		if n.step == PAVE and j.patch and j.get("ready", false):
			if roads.pave(j.patch, _unit(n, "roller"), _unit(n, "paver"), _unit(n, "marker"), k):
				roads.close(j.patch)
				j.patch = null
				_next(n)
		for u in n.units:
			if u.plant and u.state == Squad.STAND:
				u.plant.paddle(k)
		var d := _unit(n, "dumper")
		if d:                    # tips its load into the hole while that is filled up
			var tip: bool = n.step == FILL
			d.turret.rotation.x = move_toward(d.turret.rotation.x, 0.85 if tip else 0.0, k * 0.5)
			var heap: Node3D = d.turret.get_child(1)
			heap.scale.y = move_toward(heap.scale.y, 0.02 if n.step > FILL else clampf(j.load, 0.02, 1.0), k * 0.4)
			heap.visible = heap.scale.y > 0.05
	for i in range(sites.size() - 1, -1, -1):
		_build(sites[i], k)

## The fork lift brings bricks from the kerb to the house, over and over.
func _carry(n: Response.Incident, j: Dictionary, k: float) -> void:
	var arm := _unit(n, "pump")
	if arm:
		j.arm = move_toward(j.get("arm", 0.0), 1.0, k * 0.4)
		if j.arm < 1.0 or not sites.any(func(q): return q.asm and q.asm.pump == arm and q.asm.i < q.asm.lifts.size() and q.asm.lifts[q.asm.i].pour):
			arm.plant.fold(minf(j.arm, 1.0))
	var u := _unit(n, "forklift")
	var mine := sites.filter(func(q): return q.asm and j.has("built") and q.b in j.built)
	if u == null or mine.is_empty():
		return
	if not j.has("lift"):
		j.lift = 0
		j.up = 0.0
		j.kerb = u.pos
	var a: Assembly = mine[0].asm
	var house := a._pile + (a._pile - a.b.pos).normalized() * 2.0 + a.b.out.cross(Vector3.UP) * -3.4
	house.y = 0.0
	var pal: Node3D = u.plant.parts.pallet
	match j.lift:
		0:                       # picks one up
			pal.visible = j.up > 0.02 or j.lift == 0
			j.up = move_toward(j.up, 0.35, k * 0.5)
			if j.up >= 0.35:
				j.lift = 1
		1:
			if roads.drive(u, house, k, 3.0, Vector3.ZERO, 3.0):
				j.lift = 2
		2:                       # up, and there it stays
			j.up = move_toward(j.up, 2.2, k * 1.1)
			if j.up >= 2.2:
				pal.visible = false
				j.lift = 3
		3:
			j.up = move_toward(j.up, 0.0, k * 1.4)
			if j.up <= 0.0 and roads.drive(u, j.kerb, k, 3.0, Vector3.ZERO, 3.0):
				j.lift = 0
	u.plant.lift(j.up)

## Room for a digger here? Not at the edge of a hole.
func _firm(p: Vector3) -> bool:
	for i in 8:
		var a := i * TAU / 8.0
		if not scene.terrain.solid_at(p + Vector3(cos(a) * 2.6, -1.0, sin(a) * 2.6)):
			return false
	return true

## Does it keep clear of the other lorries there, however it turns?
func _alone(u: Squad.Unit, p: Vector3) -> bool:
	for o in response.squad.units:
		if o == u:
			continue
		var off := p - o.pos
		if off.length() < 14.0 and Squad._into(u, p, u.dir, Vector2(1.2, u.half + 0.1), o.pos, o.dir, Vector2(1.2, o.half + 0.1)):
			return false
		var a := maxf(absf(off.dot(o.dir)) - o.half, 0.0)
		var b := maxf(absf(off.dot(Squad.right(o.dir))) - 1.15, 0.0)
		if Vector2(a, b).length() < 1.6 and off.length() < (u.pos - o.pos).length():      # away from it is always allowed
			return false
	return true

## Crawls back the way it came, to its place at the kerb.
func _return(u: Squad.Unit, k: float) -> void:
	if u.kind == "digger":
		Fleet.arm(u, lerp_angle(u.turret.rotation.y, 0.0, minf(k * 2.0, 1.0)), 5.0, 2.2)
	elif u.kind == "dozer":
		u.plant.blade(1.0)
		u.plant.parts.heap.visible = false
	if u.detour.size():
		if u.goal_was != u.trail[0]: u.detour.clear()
		elif u.pos.distance_to(u.detour[0]) < 0.5: u.detour.pop_front()
	var to: Vector3 = (u.detour[0] if u.detour.size() else u.trail[-1]) - u.pos
	if to.length() < 0.4 and u.trail.size() > 1:
		u.trail.pop_back()
		return
	if u.give > 0.0:
		return
	if to.length() > 0.4:
		u.goal_was = u.trail[0]
		var d := roads.way(u, to.normalized(), k, u.trail[0])
		if u.detour.size(): u.trail.resize(1)      # not back the way it came, but round whoever stands there now
		if u.stuck > 30.0:           # no way back: it goes home from here
			u.trail.clear()
			u.stuck = 0.0
			return
		if d == Vector3.ZERO:
			return
		to = d * to.length()
	if to.length() > 0.05:       # backwards, if that is where it lies
		u.pos += to.normalized() * minf(4.0 * k, to.length())
		var d := to.normalized() * (1.0 if to.dot(u.dir) > 0.0 else -1.0)
		if to.length() > 0.5:
			veer(u, d, k * 1.8)
	else:
		if u.slot.has("d"): veer(u, u.slot.d, k * 1.5)
		if not u.slot.has("d") or u.dir.dot(u.slot.d) > 0.999:
			u.trail.clear()
	response.squad._move(u)

## Turns on the spot or on its way, unless its tail would sweep into somebody.
func veer(u: Squad.Unit, to: Vector3, a: float) -> void:
	var d := _turn(u.dir, to, a)
	d.y = 0.0
	for o in response.squad.units:
		if o != u and o.pos.distance_squared_to(u.pos) < 200.0:
			for more: float in [0.0, 0.1, 0.2]:      # as wide as when it drives; and if it is that close already, no closer
				var it := Vector2(1.0 + more, o.half + more * 0.5)
				var me := Vector2(1.0 + more, u.half + more * 0.5)
				if Traffic._boxes(u.pos, d, me, o.pos, o.dir, it) and not Traffic._boxes(u.pos, u.dir, me, o.pos, o.dir, it):
					return
	u.dir = d.normalized()

static func _turn(d: Vector3, to: Vector3, a: float) -> Vector3:
	return d.rotated(Vector3.UP, clampf(d.signed_angle_to(to, Vector3.UP), -a, a)).normalized()

func _dig(n: Response.Incident, j: Dictionary, u: Squad.Unit, k: float) -> void:
	j.swing += k
	var top := u.pos + Vector3(0, 0.95, 0)
	if j.aim == null or not is_instance_valid(j.aim) or j.aim.is_queued_for_deletion():
		if j.swing < 0.15:
			return
		j.aim = null
		var best := INF
		for b in _junk(n):
			var d: float = Vector2(b.global_position.x - u.pos.x, b.global_position.z - u.pos.z).length()
			if d < best:
				best = d
				j.aim = b
		if j.aim == null:
			return
		j.swing = 0.0
		j.phase = 0
	var to: Vector3 = j.aim.global_position - u.pos
	to.y = 0.0
	if j.phase == 0:             # drives up to it
		if to.length() > 5.6:
			var goal := Vector3(u.pos.x + to.x, 0, u.pos.z + to.z)
			var here := Vector3(u.pos.x, 0, u.pos.z)
			var via := roads._round(here, goal)      # by the street, when a house stands between
			var left := here.distance_to(via) - (5.4 if via == goal else 0.0)
			var d := (via - here).normalized()
			var q := u.pos + d * minf(u.half + 0.8, maxf(left, 0.6))
			var free: bool = _firm(u.pos + u.dir * 0.5) and _alone(u, u.pos + d * 0.6) and _alone(u, u.pos + u.dir * 0.4) and scene.terrain.solid_at(q + Vector3(0, -1, 0)) and City.building_at(q.x, q.z, 1.3) == null and not Railway.blocked(q.x, q.z, 1.2)
			if free and j.swing < 26.0:
				if u.trail.is_empty() or u.trail[-1].distance_to(u.pos) > 1.5:
					u.trail.append(u.pos)
				veer(u, d, k * 1.6)
				if u.dir.dot(d) > 0.5:
					u.pos += u.dir * minf(3.2 * k, left)
				u.dir.y = 0.0
				response.squad._move(u)
				Fleet.arm(u, lerp_angle(u.turret.rotation.y, 0.0, minf(k * 2.0, 1.0)), 4.6, 2.6)
				return
			for b in _junk(n):       # out of reach: the workers fetch that by hand
				if b.global_position.distance_to(j.aim.global_position) < 5.0:
					_away(b)
			j.aim = null
			j.swing = 0.0
			return
		j.phase = 1
		j.swing = 0.0
	var turn := Vector3(to.x, 0, to.z).signed_angle_to(u.dir, Vector3.UP) * -1.0
	if j.phase == 1:             # bucket down to it
		var w := clampf(j.swing / 0.7, 0.0, 1.0)
		Fleet.arm(u, lerp_angle(u.turret.rotation.y, turn, minf(k * 7.0, 1.0)), clampf(to.length(), 2.6, 6.0), lerpf(2.6, maxf(j.aim.global_position.y + 0.3, -1.2), w))
		if w >= 1.0:
			j.phase = 2
			j.swing = 0.0
			var bucket := _bucket(u)
			var some := 0
			for b in _junk(n):
				if some < 7 and b.global_position.distance_to(j.aim.global_position) < 3.4:
					some += 1
					b.freeze = true
					b.collision_layer = 0
					b.collision_mask = 0
					j.held.append(b)
			for s: Structure in scene.towers:
				if is_instance_valid(s) and some > 0:
					s.loosen(j.aim.global_position, 5.0)
			for b in j.held:
				if b is Piece:
					b.structure.unbale()
				b.set_meta("from", bucket.global_transform.affine_inverse() * b.global_transform)
			scene.sfx.play("debris_fall", u.pos, -8.0, 0.9, 0.3)
		return
	# up, round to the lorry and open
	var lorry := _unit(n, "dumper")
	var over := (lorry.place(Vector3(0, 0, 1.0)) if lorry else u.place(Vector3(4, 0, 3))) - u.pos
	var home := Vector3(over.x, 0, over.z).signed_angle_to(u.dir, Vector3.UP) * -1.0
	var w := clampf(j.swing / 1.1, 0.0, 1.0)
	Fleet.arm(u, lerp_angle(u.turret.rotation.y, home, minf(k * 5.0, 1.0)), lerpf(4.0, 5.4, w), lerpf(0.5, 3.6, smoothstep(0.0, 0.5, w)))
	var bucket := _bucket(u)
	for b in j.held:
		if is_instance_valid(b):
			var from: Transform3D = b.get_meta("from")
			var f := smoothstep(0.0, 0.4, w)
			from.origin = from.origin.lerp(Vector3(0, -0.1, -0.2) + from.origin.limit_length(0.5), f)
			var s := lerpf(1.0, 0.45, f)
			b.global_transform = bucket.global_transform * Transform3D(from.basis.orthonormalized().scaled(Vector3.ONE * s), from.origin)
	if w >= 1.0:
		for b in j.held:
			if is_instance_valid(b):
				_forget(b)
		j.held.clear()
		j.load = minf(j.load + 0.12, 1.0)
		if j.load >= 1.0:
			j.load = 0.3         # the next lorry
		scene.fx.puff(top + over.limit_length(5.0) + Vector3(0, 1.5, 0), 0.8, 5)
		scene.sfx.play("debris_fall", u.pos + over, -6.0, 0.8, 0.3)
		j.aim = null
		j.swing = 0.0

func _bucket(u: Squad.Unit) -> Node3D:
	return u.turret.get_child(0).get_child(0).get_child(0)

func _away(b: RigidBody3D) -> void:
	scene.fx.puff(b.global_position, 0.6, 3)
	_forget(b)

func _forget(b: RigidBody3D) -> void:
	if b is Piece:               # links and lists still point at it
		b.structure.unbale()
		b.freeze = true
		b.visible = false
		b.collision_layer = 0
		b.collision_mask = 0
		(b as Piece).structure.dynamic.erase(b)
		return
	for l in [scene.blast_fx.chunks, scene._loose, scene._things, scene.traffic.wrecks, scene.railway.loose, scene.props]:
		l.erase(b)
	b.queue_free()

# ---------------------------------------------------------------- the ground

func _fill(n: Response.Incident, j: Dictionary, k: float) -> void:
	if n.wait < 3.6 or scene.terrain.busy():
		return
	if _unit(n, "dozer") and j.get("tips", 0) <= j.layer and n.wait < (14.0 if j.get("tips", 0) > 0 or j.layer > 0 else 45.0):      # each layer is what the dozer has pushed in
		return
	n.wait = 0.0
	if j.layer > LAYERS:
		for h in n.holes:
			scene.terrain.scrub(h[0], h[1] * 1.5 + 6.0)
		_next(n)
		return
	for h in n.holes:
		var deep: float = h[1] * DigTerrain.DEPTH - h[0].y
		var level: float = -deep * (1.0 - float(j.layer) / LAYERS)
		scene.terrain.fill(h[0], h[1] * 2.6 + 6.0, level if j.layer < LAYERS else 0.0)
		scene.fx.puff(Vector3(h[0].x, maxf(level, -6.0), h[0].z), minf(h[1] * 0.35, 2.4), 10)
	scene.sfx.play("jackhammer" if j.layer == LAYERS else "debris_fall", n.at, -6.0, 1.0, 0.5)
	j.layer += 1

# ---------------------------------------------------------------- buildings

## True when there is something to build.
func _start(b: City.Building) -> bool:
	if sites.any(func(s): return s.b == b) or scene.buildings.site.has(b) or not scene.buildings.real.has(b) or b.works >= Works.PIER:
		return false
	var old: Structure = scene.buildings.real[b]
	if Buildings.unhurt(old):
		return false
	var s := Site.new()
	s.b = b
	s.new = old.broken_count > old.links.size() * BIG or old.has_meta("half")
	s.node = Node3D.new()
	add_child(s.node)
	s.node.position = b.pos
	var size := b.size()
	for i in b.floors:
		var m := MeshInstance3D.new()
		m.mesh = _scaffold(size, b.storey)
		m.position.y = i * b.storey
		m.visible = not s.new or i == 0
		s.node.add_child(m)
		s.levels.append(m)
	if s.new:
		response.say(Lang.f("A building is being rebuilt at %s", [Lang.place(b.pos)]), "rebuild", 12.0)
		scene.buildings.clear_away(b)
		scene.fx.puff(b.pos + Vector3(0, 1.5, 0), 3.0, 16, true)
		s.asm = Assembly.new()
		s.node.get_parent().add_child(s.asm)
		s.asm.start(scene, b)
	sites.append(s)
	return true

## [building, how many lifts are done]: the crane goes on where it was.
func resume(q: Array) -> void:
	var b := City.buildings[int(q[0]) - 1]
	scene.buildings.promote(b).set_meta("half", true)
	if not _start(b):
		return
	var a := sites.back().asm as Assembly
	a.skip(int(q[1]))

func _build(s: Site, k: float) -> void:
	s.time += k
	if not s.new:
		if s.time > 9.0:
			_finish(s)
		return
	s.asm.work(k)
	s.f = s.asm.share() * s.b.floors
	scene.buildings.site[s.b] = s.f
	if s.asm.done:               # from the top down
		s.off += k * maxf(s.levels.size() / 6.0, 1.0)
	for i in s.levels.size():
		s.levels[i].visible = i <= int(s.asm.high / s.b.storey) and i < s.levels.size() - int(s.off)
	if s.asm.done and s.off > s.levels.size() + 0.5:
		_finish(s)

## Something went off beside a building that is only half there.
func struck(b: City.Building) -> void:
	for s: Site in sites.duplicate():
		if s.b != b:
			continue
		sites.erase(s)
		if s.asm:
			s.asm.struck()
			s.asm.queue_free()
			response.say(Lang.f("A half-built house was hit at %s: the builders start again", [Lang.place(b.pos)]), "half", 8.0)
		else:
			scene.buildings.site.erase(b)
		s.node.queue_free()

func _finish(s: Site) -> void:
	if s.asm:
		s.asm.finish()
		s.asm.queue_free()
	else:
		scene.buildings.complete(s.b)
	s.node.queue_free()
	sites.erase(s)
	done += 1

static func _scaffold(size: Vector3, storey: float) -> ArrayMesh:
	return MeshUtil.cached("scaffold_%.1f_%.1f_%.1f" % [size.x, size.z, storey], func(st: SurfaceTool):
		for face in 4:
			var along := size.x if face < 2 else size.z
			var deep := size.z if face < 2 else size.x
			var turn := Basis(Vector3.UP, [0.0, PI, PI * 0.5, -PI * 0.5][face])
			var n := maxi(roundi(along / 2.6), 2)
			for i in n + 1:
				for o: float in [0.25, 1.05]:
					MeshUtil.add_box(st, turn * Vector3((float(i) / n - 0.5) * along, storey * 0.5, deep * 0.5 + o), Vector3(0.09, storey, 0.09), STEEL)
			MeshUtil.add_box(st, turn * Vector3(0, storey - 0.06, deep * 0.5 + 0.65), Vector3(along + 0.4, 0.08, 0.8), PLANK, turn)
			for y: float in [0.5, 1.0]:
				MeshUtil.add_box(st, turn * Vector3(0, y, deep * 0.5 + 1.05), Vector3(along + 0.4, 0.06, 0.06), STEEL, turn)
			for i in range(0, n, 2):      # braces
				var w := along / n
				MeshUtil.add_box(st, turn * Vector3((i + 0.5) * w - along * 0.5, storey * 0.5, deep * 0.5 + 1.08), Vector3(0.06, Vector2(w, storey).length(), 0.05), STEEL, turn * Basis(Vector3.BACK, atan2(w, storey)))
	)
