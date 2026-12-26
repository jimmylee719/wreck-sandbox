class_name Repair
extends Node3D
## After the disaster (C24): diggers load the rubble on lorries, new pipes and cables go into the ground, the hole is filled up
## layer by layer and paved, lamps and trees are put back, and what fell down is built again, storey by storey, inside its
## scaffolding. All of it goes as fast as the clock runs.

enum { COME, CLEAR, PIPES, FILL, PLANT, OPEN }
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
	var jib: Node3D

var response: Response
var scene: Node3D
var sites: Array[Site] = []
var done := 0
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
	_jobs[n] = {"load": 0.0, "layer": 0, "swing": 0.0, "aim": null, "held": [], "tip": 0.0, "junk": -1}
	n.mouths = n.mouths.filter(func(m): return m.done)

## Bombed again.
func stop(n: Response.Incident) -> void:
	if _jobs.has(n):
		for b in _jobs[n].held:
			if is_instance_valid(b):
				b.queue_free()
		_jobs.erase(n)

func _pace() -> float:
	return maxf(scene.city.speed, 1.0)

func _unit(n: Response.Incident, kind: String) -> Squad.Unit:
	for u in n.units:
		if u.kind == kind and u.state == Squad.STAND:
			return u
	return null

## Loose things lying about.
func _junk(n: Response.Incident) -> Array:
	var out := []
	for l in [scene.blast_fx.chunks, scene._loose, scene._things, scene.traffic.wrecks, scene.railway.loose, scene.props]:
		for b in l:
			if is_instance_valid(b) and not b.freeze and not b.is_queued_for_deletion() and not b.has_meta("driven") and not b.has_meta("person") and Vector2(b.global_position.x - n.at.x, b.global_position.z - n.at.z).length() < RADIUS:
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
			_clear(n, j, k)
		PIPES:
			_crew(n)
			if n.wait > 5.0:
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
			_fill(n, j, k)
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
		OPEN:
			var u := _unit(n, "digger")
			if u and not u.trail.is_empty() and n.wait < 200.0:
				return
			for b: City.Building in n.buildings:
				_start(b)
			response.say(Lang.f("%s is open again", [n.name]), "open", 5.0)
			_jobs.erase(n)
			done += 1
			response.finish(n)

func _next(n: Response.Incident) -> void:
	n.step += 1
	n.wait = 0.0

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
	for i in 14:
		var p: Vector3 = c + out.rotated(Vector3.UP, (i % 7 - 3) * 0.22) * (h[1] * 1.1 + 1.6 + 0.8 * (i / 7))
		if not scene.terrain.solid_at(p + Vector3(0, -1, 0)) or City.building_at(p.x, p.z, 0.8) != null:
			continue
		var b: RigidBody3D = scene._body(1.2, false)
		var s := randf_range(0.7, 1.1)
		scene._solid(b, Vector3(s, s * 0.7, s), Vector3.ZERO)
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
		if n.step == CLEAR:
			var u := _unit(n, "digger")
			if u:
				_dig(n, j, u, k)
		elif n.step > CLEAR:
			var u := _unit(n, "digger")
			if u and not u.trail.is_empty():
				_return(u, k)
		var d := _unit(n, "dumper")
		if d:                    # tips its load into the hole while that is filled up
			var tip: bool = n.step == FILL
			d.turret.rotation.x = move_toward(d.turret.rotation.x, 0.85 if tip else 0.0, k * 0.5)
			var heap: Node3D = d.turret.get_child(1)
			heap.scale.y = move_toward(heap.scale.y, 0.02 if n.step > FILL else clampf(j.load, 0.02, 1.0), k * 0.4)
			heap.visible = heap.scale.y > 0.05
	for i in range(sites.size() - 1, -1, -1):
		_build(sites[i], k)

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
		var a := maxf(absf(off.dot(o.dir)) - o.half, 0.0)
		var b := maxf(absf(off.dot(Squad.right(o.dir))) - 1.15, 0.0)
		if Vector2(a, b).length() < 3.4 and off.length() < (u.pos - o.pos).length():      # away from it is always allowed
			return false
	return true

## Crawls back the way it came, to its place at the kerb.
func _return(u: Squad.Unit, k: float) -> void:
	Fleet.arm(u, lerp_angle(u.turret.rotation.y, 0.0, minf(k * 2.0, 1.0)), 5.0, 2.2)
	var to: Vector3 = u.trail[-1] - u.pos
	if to.length() < 0.4 and u.trail.size() > 1:
		u.trail.pop_back()
		return
	if to.length() > 0.05:       # backwards, if that is where it lies
		u.pos += to.normalized() * minf(4.0 * k, to.length())
		var d := to.normalized() * (1.0 if to.dot(u.dir) > 0.0 else -1.0)
		if to.length() > 0.5:
			u.dir = _turn(u.dir, d, k * 1.8)
	else:
		u.dir = _turn(u.dir, u.slot.d, k * 1.5) if u.slot.has("d") else u.dir
		if not u.slot.has("d") or u.dir.dot(u.slot.d) > 0.999:
			u.trail.clear()
	response.squad._move(u)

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
			var d := to.normalized()
			var q := u.pos + d * (u.half + 0.8)
			var free: bool = _firm(u.pos + u.dir * 0.5) and _alone(u, u.pos + d * 0.6) and scene.terrain.solid_at(q + Vector3(0, -1, 0)) and City.building_at(q.x, q.z, 1.3) == null and not Railway.blocked(q.x, q.z, 1.2)
			if free and j.swing < 14.0:
				if u.trail.is_empty() or u.trail[-1].distance_to(u.pos) > 1.5:
					u.trail.append(u.pos)
				u.dir = _turn(u.dir, d, k * 1.6)
				if u.dir.dot(d) > 0.5:
					u.pos += u.dir * minf(3.2 * k, to.length() - 5.4)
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
	if n.wait < 2.6 or scene.terrain.busy():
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

func _start(b: City.Building) -> void:
	if sites.any(func(s): return s.b == b) or scene.buildings.site.has(b) or not scene.buildings.real.has(b) or b.works >= Works.PIER:
		return
	var old: Structure = scene.buildings.real[b]
	if Buildings.unhurt(old):
		return
	var s := Site.new()
	s.b = b
	s.new = old.broken_count > old.links.size() * BIG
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
		_crane(s, size)
	sites.append(s)

func _build(s: Site, k: float) -> void:
	s.time += k
	if s.jib:
		s.jib.rotation.y = atan2(-s.b.out.x, -s.b.out.z) + sin(s.time * 0.35) * 0.75      # over the street: nothing stands there
	if not s.new:
		if s.time > 9.0:
			_finish(s)
		return
	s.f = minf(s.f + k * PACE, s.b.floors)
	var whole := floorf(s.f)
	if whole != scene.buildings.site.get(s.b, -1.0):      # a storey is finished
		scene.buildings.raise(s.b, whole)
		if randf() < 0.5:
			scene.sfx.play("jackhammer", s.b.pos + Vector3(0, whole * s.b.storey, 0), -14.0, 1.1, 1.5)
	for i in s.levels.size():
		s.levels[i].visible = i <= whole and (s.f < s.b.floors or true)
	if s.f >= s.b.floors and s.time > s.b.floors / PACE + 4.0:
		_finish(s)

func _finish(s: Site) -> void:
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

func _crane(s: Site, size: Vector3) -> void:
	var high := size.y + 9.0
	var mast := MeshInstance3D.new()
	mast.mesh = MeshUtil.cached("crane_mast_%.0f" % high, func(st: SurfaceTool):
		for x: float in [-0.6, 0.6]:
			for z: float in [-0.6, 0.6]:
				MeshUtil.add_box(st, Vector3(x, high * 0.5, z), Vector3(0.16, high, 0.16), CRANE)
		for i in int(high / 1.5):
			for f in 4:
				var t := Basis(Vector3.UP, f * PI * 0.5)
				MeshUtil.add_box(st, t * Vector3(0, i * 1.5 + 0.75, 0.6), Vector3(0.08, 1.9, 0.08), CRANE, t * Basis(Vector3.BACK, 0.68 if i % 2 else -0.68)))
	s.node.add_child(mast)
	s.jib = Node3D.new()
	s.jib.position.y = high
	s.node.add_child(s.jib)
	var j := MeshInstance3D.new()
	j.mesh = MeshUtil.cached("crane_jib", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.3, 0), Vector3(1.6, 0.6, 1.6), CRANE.darkened(0.2))
		MeshUtil.add_box(st, Vector3(0.9, 1.0, -0.9), Vector3(1.1, 1.5, 1.2), Color(0.86, 0.88, 0.90))
		MeshUtil.add_box(st, Vector3(0, 1.9, 0), Vector3(0.2, 3.8, 0.2), CRANE)
		for x: float in [-0.45, 0.45]:
			MeshUtil.add_box(st, Vector3(x, 0.8, -7.5), Vector3(0.12, 0.12, 18.0), CRANE)
		MeshUtil.add_box(st, Vector3(0, 1.5, -7.0), Vector3(0.12, 0.12, 17.0), CRANE)
		for i in 14:
			MeshUtil.add_box(st, Vector3(0, 1.15, -1.0 - i * 1.15), Vector3(0.9, 0.07, 0.07), CRANE, Basis(Vector3.UP, 0.6 if i % 2 else -0.6))
		MeshUtil.add_box(st, Vector3(0, 0.6, 5.2), Vector3(1.4, 1.3, 1.6), Color(0.55, 0.55, 0.54))
		MeshUtil.add_box(st, Vector3(0, 0.9, 3.0), Vector3(0.7, 0.2, 5.0), CRANE)
		MeshUtil.add_box(st, Vector3(0, -2.6, -10.0), Vector3(0.05, 6.6, 0.05), Color(0.2, 0.2, 0.22))
		MeshUtil.add_box(st, Vector3(0, -6.2, -10.0), Vector3(2.4, 0.3, 1.0), Color(0.70, 0.69, 0.66)))
	s.jib.add_child(j)
