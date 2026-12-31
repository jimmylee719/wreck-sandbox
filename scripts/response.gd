class_name Response
extends Node3D
## How the city copes (C24). Every blast or fire is reported as an incident; help is sent for as long as there is something to
## do: police close the streets, firefighters put out fires and get people out, ambulances fetch the hurt, the press comes to look, and
## when it gets too much the army moves in. Once it is quiet the works department repairs everything (repair.gd).

enum { RESCUE, REPAIR, DONE }
const MERGE := 58.0              # a new blast this close belongs to the same incident
const RADIUS := 62.0             # what lies this close to it is looked after
const REACH := 46.0              # how far a jet of water carries
const DRESS := {                 # shirt, trousers, helmet or cap
	"fire": [Color(0.86, 0.72, 0.42), Color(0.70, 0.56, 0.32), Color(0.98, 0.82, 0.12)],
	"ambulance": [Color(0.94, 0.95, 0.95), Color(0.14, 0.48, 0.40), Color(0.14, 0.48, 0.40)],
	"police": [Color(0.12, 0.20, 0.42), Color(0.09, 0.12, 0.24), Color(0.08, 0.10, 0.20)],
	"army": [Color(0.36, 0.42, 0.26), Color(0.32, 0.36, 0.23), Color(0.28, 0.33, 0.20)],
	"press": [Color(0.80, 0.22, 0.24), Color(0.18, 0.20, 0.28), Color(0.25, 0.16, 0.10)],
	"works": [Color(0.98, 0.50, 0.10), Color(0.20, 0.26, 0.42), Color(0.98, 0.96, 0.92)]}
const CREW := {"fire": 4, "ladder": 3, "ambulance": 2, "police": 2, "press": 2, "truck": 4, "flak": 0, "van": 3, "dumper": 0, "digger": 0, "dozer": 0, "roller": 0, "paver": 0, "marker": 0, "forklift": 0, "mixer": 0, "pump": 0}
const WEARS := {"ladder": "fire", "truck": "army", "van": "works"}

class Incident:
	var at := Vector3.ZERO
	var r := 4.0
	var holes: Array = []        # [where, radius]
	var age := 0.0
	var quiet := 0.0             # seconds since the last blast
	var phase := RESCUE
	var streets: Array[Vector3i] = []      # closed ones
	var mouths: Array = []       # where they are closed: {pos, d (into the closed street), done, things}
	var units: Array = []        # Squad.Unit
	var missing := 0
	var rescued := 0
	var buildings: Array = []    # City.Building that were damaged
	var name := ""
	var outside := false         # not in the streets of the city
	var there := false           # the first crew has arrived
	var sent := {}               # kind -> how many so far
	var last := -9.0             # when the last one was sent
	var step := 0                # of the repairs
	var wait := 0.0
	var last_age := 0.0          # its age when the repairs began
	var hopeless := 0.0

signal news(text: String)

var scene: Node3D
var squad: Squad
var fires: Fires
var people: People
var traffic: Traffic
var terrain: DigTerrain
var buildings: Buildings
var arsenal: Arsenal
var repair: Repair
var list: Array[Incident] = []
var heat := 0.0
var level := 0
var rescued := 0
var enabled := true
var heli: Node3D
var _heli_v := Vector3.ZERO
var _heli_sound: AudioStreamPlayer3D
var _heli_gone := 0.0
var _heli_spot: SpotLight3D
var _pool: Array[People.Person] = []
var airlift: Airlift
var ward: Array = []             # who is in hospital: [Person, seconds until they may go home, which hospital]
var healed := 0                  # and how many have gone home again
var _jets: Array = []            # [from, to, amount]
var _drops: MultiMesh
var _hoses: MultiMesh
var _tick := 0
var _t := 0.0
var _said := {}
var _shots := 0.0
var _tracers: MultiMesh
var _shot: Array = []            # [from, to, age]

func setup() -> void:
	squad = Squad.new()
	squad.traffic = traffic
	squad.people = people
	squad.terrain = terrain
	squad.sfx = scene.sfx
	squad.fires = fires
	add_child(squad)
	squad.arrived.connect(_arrived)
	squad.lost.connect(_lost)
	squad.blocked.connect(_blocked)
	_pool = people.hire(46)
	airlift = Airlift.new()
	airlift.scene = scene
	airlift.response = self
	airlift.people = people
	add_child(airlift)
	airlift.setup()
	people.saved.connect(func(p): count_rescued(p.pos); admit(p, {}))
	repair = Repair.new()
	repair.response = self
	repair.scene = scene
	buildings.struck = repair.struck
	add_child(repair)
	_drops = _many(MeshUtil.box_mesh(Vector3(0.16, 0.16, 0.75), Color(0.80, 0.92, 1.0)), 180)
	_hoses = _many(MeshUtil.box_mesh(Vector3(0.12, 0.10, 1.0), Color(0.86, 0.80, 0.62)), 96)
	var m := BoxMesh.new()
	m.size = Vector3(0.10, 0.10, 3.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.4)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.3)
	mat.emission_energy_multiplier = 3.0
	m.material = mat
	_tracers = _many(m, 24)
	fires.lit.connect(_on_fire)

func _many(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-1200, -70, -1200), Vector3(2400, 320, 2400))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm

func say(text: String, key := "", gap := 14.0) -> void:
	if key != "" and _t - float(_said.get(key, -99.0)) < gap:
		return
	_said[key] = _t
	news.emit(text)

# ---------------------------------------------------------------- reports

## Something goes on here that makes no hole.
func trouble(c: Vector3, r: float, much: float) -> Incident:
	var n := report(c, r, false)
	if n:
		heat += much
	return n

## Something heavy came down: nobody is hurt, but the works have a dent to fill.
func dent(c: Vector3, r: float) -> void:
	var n := report(c, r, false)
	if n:
		n.holes.append([c, r])

func report(c: Vector3, r: float, hole := true) -> Incident:
	if not enabled or Land.shore(c.x, c.z) > 25.0 and not Park.within(c.x, c.z):
		return null
	if hole:
		squad.blast(c, r)
		airlift.blast(c, r)
		heat += r * r / 30.0
	if hole and heli and heli.position.distance_to(c) < r * 2.0 + 4.0:
		_heli_down()
	var best: Incident
	for n in list:
		if n.phase != DONE and Vector2(n.at.x - c.x, n.at.z - c.z).length() < MERGE and (best == null or n.at.distance_to(c) < best.at.distance_to(c)):
			best = n
	if best == null:
		best = Incident.new()
		best.at = Vector3(c.x, 0, c.z)
		best.name = Lang.place(c)
		best.outside = not City.in_streets(c.x, c.z)
		list.append(best)
		if hole:
			say(Lang.f("Explosion near %s", [best.name]), "boom", 5.0)
	elif best.phase == REPAIR:   # it starts all over again
		repair.stop(best)
		best.phase = RESCUE
		best.sent = {}
	if hole:
		best.holes.append([c, r])
	best.r = maxf(best.r, r)
	best.quiet = 0.0
	best.hopeless = 0.0
	return best

## The works were still busy there when the city was saved: everybody has been brought out, now it is mended.
func resume(q: Array) -> void:
	if not enabled:
		return
	var n := Incident.new()
	n.at = q[0]
	n.r = q[1]
	n.holes = q[2]
	n.name = q[3]
	n.outside = q[4]
	n.buildings = q[5].map(func(i): return City.buildings[int(i) - 1])
	n.age = 30.0
	n.quiet = 30.0
	n.there = true
	n.phase = REPAIR
	list.append(n)
	_close(n)
	for m in n.mouths:
		_barrier(m)

## The sides of a deep hole slid in: it is wider now, the works have to fill all of it.
func widen(c: Vector3, r: float) -> void:
	for n in list:
		for h in n.holes:
			if n.phase != DONE and Vector2(h[0].x - c.x, h[0].z - c.z).length() < 4.0:
				h[1] = maxf(h[1], r * 0.8)
				n.r = maxf(n.r, h[1])

func _on_fire(f: Fires.Fire) -> void:
	if not enabled or list.any(func(n): return n.phase != DONE and Vector2(n.at.x - f.at.x, n.at.z - f.at.z).length() < RADIUS):
		return
	var n := Incident.new()
	n.at = Vector3(f.at.x, 0, f.at.z)
	n.name = Lang.place(f.at)
	n.outside = not City.in_streets(f.at.x, f.at.z)
	list.append(n)
	heat += 0.4

## Which buildings were hurt, and who may still be in there.
func _count_damage(n: Incident) -> void:
	for b in City.buildings_near(n.at, RADIUS):
		if b in n.buildings or buildings.site.has(b) or not buildings.real.has(b):
			continue
		var s: Structure = buildings.real[b]
		if Buildings.unhurt(s):
			continue
		n.buildings.append(b)
		var broken := clampf(s.broken_count / maxf(s.links.size(), 1.0) * 3.0, 0.0, 1.0)
		var inside := 0.0
		if b.works < Works.PIER and s.use >= 0:
			var night: float = scene.city.night()
			inside = lerpf(0.35, 1.0, night) if s.use == CityLife.HOME else lerpf(1.0, 0.05, night)
		var who := roundi(broken * inside * minf(b.floors, 8) * 1.6)
		n.missing = mini(n.missing + who, 24)

func hurt(n: Incident) -> Array:
	return people.list.filter(func(p): return p.state == People.HURT and p.pos.distance_to(n.at) < RADIUS + 15.0)

func _stuck(n: Incident) -> Array:
	return people.list.filter(func(p): return p.state == People.STUCK and p.pos.distance_to(n.at) < RADIUS)

# ---------------------------------------------------------------- closing the streets

func _close(n: Incident) -> void:
	if n.outside:
		return
	for h in n.holes:
		var c := City.crossing_at(h[0])
		for i in range(-1, 2):
			for k in range(-1, 2):
				var at := (c + Vector3(i, 0, k) * City.BLOCK).round()
				if not City.is_crossing(at):
					continue
				for d: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
					if not City.is_crossing(at + d * City.BLOCK):
						continue
					var q := Geometry3D.get_closest_point_to_segment(Vector3(h[0].x, 0, h[0].z), at, at + d * City.BLOCK)
					var s := City.street(at, d)
					if q.distance_to(Vector3(h[0].x, 0, h[0].z)) < h[1] * 1.2 + 9.0 and not traffic.closed.has(s):
						traffic.closed[s] = n
						n.streets.append(s)
	n.mouths = n.mouths.filter(func(m): return m.done)
	for s in n.streets:
		var mid := Vector3(s)
		var d := Vector3.RIGHT if absf(fposmod(absf(mid.x), City.BLOCK) - 34.0) < 2.0 else Vector3.BACK
		for e: float in [-1.0, 1.0]:
			var at := (mid + d * e * City.BLOCK * 0.5).round()
			var into := -d * e
			var open := false        # does an open street end there as well?
			for o: Vector3 in Squad.WAYS:
				open = open or City.is_crossing(at + o * City.BLOCK) and not traffic.closed.has(City.street(at, o))
			var pos := at + into * 14.5
			if not open or n.mouths.any(func(m): return m.pos.distance_to(pos) < 1.0):
				continue
			if n.holes.any(func(h): return Vector2(h[0].x - pos.x, h[0].z - pos.z).length() < h[1] * 1.3 + 3.0):
				continue
			n.mouths.append({"pos": pos, "d": into, "done": false, "who": null, "things": []})

func _barrier(m: Dictionary) -> void:
	m.done = true
	var r := Squad.right(m.d)
	for x: float in [-3.7, 3.7]:
		_thing(m, Fleet.barrier(), m.pos + r * x, m.d, Vector3(2.4, 1.1, 0.3))
	for x: float in [-4.6, 4.6]:
		_thing(m, Fleet.cone(), m.pos + r * x - m.d * 1.6, m.d, Vector3(0.4, 0.7, 0.4))

func _thing(m: Dictionary, mesh: Mesh, at: Vector3, d: Vector3, size: Vector3) -> void:
	var b: RigidBody3D = scene._body(0.9, true)
	scene._solid(b, size, Vector3(0, size.y * 0.5, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	b.add_child(mi)
	b.global_transform = Transform3D(Basis.looking_at(d), at)
	b.reset_physics_interpolation()
	m.things.append(b)

func reopen(n: Incident) -> void:
	for s in n.streets:
		if traffic.closed.get(s) == n:
			traffic.closed.erase(s)
	n.streets.clear()
	for m in n.mouths:
		for b in m.things:
			if is_instance_valid(b):
				scene.props.erase(b)
				b.queue_free()
	n.mouths.clear()

# ---------------------------------------------------------------- sending help

## A free place at the kerb near `n` for a unit this long. `toward`: as close as possible to this.
func slot_for(n: Incident, kind: String, toward: Vector3) -> Dictionary:
	var half: float = Squad.LONG[kind] * 0.5
	if n.outside:
		var o := _slot_outside(n, half)
		if not o.is_empty() or not Park.within(n.at.x, n.at.z):
			return o
	var best := {}
	var score := INF
	var c := City.crossing_at(n.at)
	for i in range(-2, 3):
		for k in range(-2, 3):
			var at := (c + Vector3(i, 0, k) * City.BLOCK).round()
			if not City.is_crossing(at):
				continue
			for d: Vector3 in Squad.WAYS:
				if not City.is_crossing(at + d * City.BLOCK):
					continue
				var u := 20.0
				while u < 49.0:
					var pos := at + d * u + Squad.right(d) * Squad.KERB
					var far := pos.distance_to(toward)
					var s := far + (0.0 if traffic.closed.has(City.street(at, d)) else 9.0)
					if s < score and far < 130.0 and _clear(n, pos, d, half) and squad.passable(at, d, 0.0, u + half):
						score = s
						best = {"at": at, "d": d, "u": u, "pos": pos}
					u += 3.0
	return best

func _clear(n: Incident, pos: Vector3, d: Vector3, half: float) -> bool:
	for h in n.holes:
		if Vector2(h[0].x - pos.x, h[0].z - pos.z).length() < h[1] * 1.25 + half + 4.0:
			return false
	for u in squad.units:
		var taken: Array = [u.pos] + u.trail      # where it stands, the way it will come back, and its own place
		if u.slot.has("pos"):
			taken.append(u.slot.pos)
		for p: Vector3 in taken:
			var o := p - pos
			if absf(o.dot(d)) < half + u.half + 1.4 and absf(o.dot(Squad.right(d))) < 3.0:
				return false
	for k: float in [-half, 0.0, half]:
		var q := pos + d * k
		if not terrain.solid_at(q + Vector3(0, -1, 0)) or Metro.blocked(q.x, q.z, 1.2) or Railway.blocked(q.x, q.z, 1.2):
			return false
	for st in City.stations:     # not in front of a garage
		if (st.at + st.out * 8.0 as Vector3).distance_to(pos) < half + 6.0:
			return false
	for l in [scene.props, traffic.wrecks]:
		for b in l:
			if is_instance_valid(b) and not b.freeze and b.global_position.distance_squared_to(pos) < (half + 1.0) * (half + 1.0) and not b.has_meta("driven"):
				return false
	return true

func _slot_outside(n: Incident, half: float) -> Dictionary:
	var country: Country = traffic.country
	var road: Land.Road
	var near := 170.0
	var s0 := 0.0
	for r in Land.roads:
		for i in range(0, r.pts.size(), 2):
			var d := r.pts[i].distance_to(Vector2(n.at.x, n.at.z))
			if d < near:
				near = d
				road = r
				s0 = r.len * i / (r.pts.size() - 1)
	if road == null:
		return {}
	var best := {}
	for g in country.gates:
		var legs := []
		var r: Land.Road = g.road
		var way: float = g.way
		var guard := 0
		var total := 0.0
		while r != road and guard < 24:
			legs.append([r, 12.0 if way > 0.0 else r.len - 12.0, r.len - 7.0 if way > 0.0 else 7.0])
			total += r.len
			var node := Country.key(r.ends[1 if way > 0.0 else 0])
			var w := country._next(node, road)
			if w.is_empty():
				break
			r = w[0]
			way = w[1]
			guard += 1
		if r != road:
			continue
		var stop := s0
		for k in 40:             # back from it until there is room
			var q := Country.lane(road, stop, way)
			var pos: Vector3 = q[0] + Country.side(q[1]) * 1.6
			var flat := Vector3(pos.x, 0, pos.z)
			if n.holes.all(func(h): return Vector2(h[0].x - pos.x, h[0].z - pos.z).length() > h[1] * 1.25 + half + 4.0) and \
				squad.units.all(func(u): return not u.slot.has("pos") or (u.slot.pos as Vector3).distance_to(pos) > half + u.half + 1.5) and terrain.solid_at(Vector3(flat.x, City.height(flat.x, flat.z) - 1.0, flat.z)):
				break
			stop -= way * 3.0
		if stop < 14.0 or stop > road.len - 14.0:
			continue
		total += absf(stop - (0.0 if way > 0.0 else road.len))
		if best.is_empty() or total < best.total:
			legs.append([road, 12.0 if way > 0.0 else road.len - 12.0, stop])
			var q := Country.lane(road, stop, way)
			best = {"road": road, "legs": legs, "gate": g, "total": total, "pos": q[0] + Country.side(q[1]) * 1.6}
	return best

const HOME := {"fire": "fire", "ladder": "fire", "ambulance": "hospital", "police": "police", "press": "press", "van": "works", "dumper": "works", "digger": "works", "dozer": "works", "roller": "works", "paver": "works", "marker": "works", "forklift": "works", "mixer": "works", "pump": "works"}

## Sends one more of a kind. False: nobody can come.
func dispatch(n: Incident, kind: String, toward := Vector3.INF) -> Squad.Unit:
	if squad.units.size() >= (17 if kind not in ["truck", "flak"] else 21):
		return null
	var slot := slot_for(n, kind, n.at if toward == Vector3.INF else toward)
	if slot.is_empty():
		return null
	var u: Squad.Unit
	if HOME.has(kind):
		var ours := City.stations.filter(func(st): return st.kind == HOME[kind] and squad.alive(st, buildings))
		var from := ours.filter(func(st): return squad.gate_free(st))
		if from.is_empty() and not ours.is_empty():
			return null          # somebody is just coming out of the garage
		from.sort_custom(func(a, b): return a.at.distance_to(n.at) < b.at.distance_to(n.at))
		for st in from:
			u = squad.make(kind, st)
			u.siren = Squad.SIREN.has(kind)
			if squad.send(u, slot):
				break
			squad.dismiss(u)
			u = null
	if u == null:                # none left in the city, or the army: from outside
		if slot.has("road"):
			return null
		var gates: Array = traffic.country.gates.duplicate()
		gates.sort_custom(func(a, b): return a.at.distance_to(n.at) < b.at.distance_to(n.at))
		for g in gates:
			if squad.units.any(func(o): return not City.in_streets(o.pos.x, o.pos.z) and o.pos.distance_to(g.at) < 175.0 and o.pos.distance_to(g.at) > 95.0):
				continue
			u = squad.from_outside(kind, g, minf(140.0, g.road.len - 20.0), slot)
			if u:
				u.siren = Squad.SIREN.has(kind) or kind in ["truck", "flak"]
				break
	if u:
		u.job = n
		n.units.append(u)
		n.sent[kind] = n.sent.get(kind, 0) + 1
		n.last = _t
	return u

func _of(n: Incident, kinds: Array) -> Array:
	return n.units.filter(func(u): return u.kind in kinds and u.state in [Squad.GO, Squad.STAND])

func _order(n: Incident) -> void:
	if _t - n.last < 1.3 or n.age < 2.0:
		return
	var burning := fires.near(n.at, RADIUS).size()
	var lying := hurt(n).size()
	var engines := _of(n, ["fire", "ladder"]).size()
	var want := clampi(1 + burning / 5 + n.missing / 8, 1, 3) if burning > 0 or n.missing > 0 or n.age < 12.0 or not _stuck(n).is_empty() else 0
	if engines < want and n.sent.get("fire", 0) + n.sent.get("ladder", 0) < 6:
		if dispatch(n, "ladder" if engines == 1 else "fire"):
			say(Lang.f("Fire crews are on their way to %s", [n.name]), "fire", 25.0)
			return
	if _of(n, ["police"]).size() < (2 if n.mouths.size() > 2 else 1) and n.sent.get("police", 0) < 5:
		var m := n.mouths.filter(func(q): return not q.done)
		if dispatch(n, "police", m[0].pos + m[0].d * 9.0 if not m.is_empty() else n.at):
			return
	if (lying > 0 or n.missing > 0) and _of(n, ["ambulance"]).size() < clampi(1 + lying / 3, 1, 3) and n.sent.get("ambulance", 0) < 9:
		if dispatch(n, "ambulance"):
			return
	if n.age > 7.0 and n.sent.get("press", 0) == 0 and level >= 2 and not list.any(func(o): return o != n and not _of(o, ["press"]).is_empty()):
		if dispatch(n, "press"):
			return
	if level >= 4 and n == list.back() and n.sent.get("flak", 0) < 1:
		if dispatch(n, "flak"):
			say(Lang.f("Army moves in at %s", [n.name]), "army", 40.0)
			return
		n.sent["flak"] = 1
	if level >= 4 and n == list.back() and n.sent.get("truck", 0) < 2:
		if not dispatch(n, "truck"):
			n.sent["truck"] = 2

## The street ahead is gone: another way, or stop here.
func _blocked(u: Squad.Unit) -> void:
	squad.forget_roads()
	if u.state == Squad.HOME or u.job == null:
		squad.go_home(u)
		return
	u.slot = {}
	var s := slot_for(u.job, u.kind, u.job.at)
	if s.is_empty() or s.has("road") or not squad.send(u, s):
		squad.halt(u)

func _lost(u: Squad.Unit) -> void:
	if u.job:
		u.job.units.erase(u)
		say(Lang.f("A rescue vehicle was hit at %s", [u.job.name]), "lost", 8.0)
	for p in u.crew:
		if p.state == People.IDLE or u.state != Squad.STAND:
			_release(p)
		else:
			p.goal = p.pos
	u.crew = u.crew.filter(func(p): return p.state != People.IDLE)
	for p in u.crew:             # on foot now; they go off duty where nobody sees it
		p.act = "off"
		p.claimed = false
	_walkers.append_array(u.crew)

var _walkers: Array = []

func _release(p: People.Person) -> void:
	if p.body:
		p.body.queue_free()
		p.body = null
	p.state = People.IDLE
	p.node.visible = false
	p.pos = Vector3(0, -80, 0)
	p.act = ""
	p.look = Vector3.INF

func _arrived(u: Squad.Unit) -> void:
	if u.job == null:
		return
	if not u.job.there:
		u.job.there = true
		say(Lang.f("First crews have reached %s", [u.job.name]), "there", 20.0)
	if not u.crew.is_empty():
		return
	var wear: Array = DRESS[WEARS.get(u.kind, u.kind)] if CREW[u.kind] > 0 else []
	for k in CREW[u.kind]:
		var free := _pool.filter(func(p): return p.state == People.IDLE)
		if free.is_empty():
			break
		var p: People.Person = free[0]
		var q := u.place(Vector3(1.9, 0, -u.half + 1.3 + k * 1.1))      # they get out on the side of the pavement
		p.pos = Vector3(q.x, 0, q.z)
		p.floor_y = City.height(q.x, q.z)
		p.goal = p.pos
		p.look = u.job.at
		p.dir = u.dir
		p.run = true
		p.act = ""
		p.claimed = false
		p.time = 0.0
		p.state = People.DUTY
		p.node.visible = true
		p.node.position = p.pos + Vector3(0, p.floor_y, 0)
		p.node.reset_physics_interpolation()
		p.node.set_instance_shader_parameter("shirt", wear[0])
		p.node.set_instance_shader_parameter("trousers", wear[1])
		p.node.set_instance_shader_parameter("hair", wear[2])
		u.crew.append(p)

## Everybody back on board, then home.
func recall(u: Squad.Unit) -> void:
	if u.job:
		u.job.units.erase(u)
	u.job = null

func _boarding(u: Squad.Unit) -> void:
	for p in u.crew.duplicate():
		if p.state != People.DUTY:
			if p.state == People.IDLE:
				u.crew.erase(p)
			continue
		p.goal = u.place(Vector3(1.8, 0, -u.half + 1.8))
		p.look = u.pos
		p.run = true
		p.act = ""
		if p.pos.distance_to(p.goal) < 1.3 or u.age > 60.0:
			_release(p)
			u.crew.erase(p)
	if u.crew.is_empty() and not (u.cut_off and u.age < 8.0):
		squad.forget_roads()
		squad.go_home(u)

# ---------------------------------------------------------------- at work

## A spot on firm ground from `from` towards `to`, at most `far` metres away and `keep` metres short of it.
func _spot(from: Vector3, to: Vector3, far: float, keep: float) -> Vector3:
	var d := Vector3(to.x - from.x, 0, to.z - from.z)
	var l := d.length()
	if l < 0.1:
		return from
	d /= l
	var best := from
	var k := 1.5
	while k < minf(far, l - keep):
		var q := from + d * k
		if City.building_at(q.x, q.z, 0.8) or not terrain.solid_at(Vector3(q.x, City.height(q.x, q.z) - 1.0, q.z)) or not terrain.solid_at(Vector3(q.x, City.height(q.x, q.z) - 1.0, q.z) + d * 1.5):
			break
		best = q
		k += 1.0
	return Vector3(best.x, 0, best.z)

func _nearest_fire(p: Vector3, skip := 0) -> Fires.Fire:
	var all := fires.list.filter(func(f): return f.at.distance_to(p) < REACH)
	all.sort_custom(func(a, b): return a.at.distance_squared_to(p) < b.at.distance_squared_to(p))
	return all[mini(skip, all.size() - 1)] if not all.is_empty() else null

func _fight(u: Squad.Unit, n: Incident) -> void:
	for k in mini(2, u.crew.size()):
		var p: People.Person = u.crew[k]
		if p.state != People.DUTY:
			continue
		var f := _nearest_fire(p.pos, k)
		if f == null:
			p.act = ""
			p.look = n.at
			if p.pos.distance_to(n.at) > 30.0:
				p.goal = _spot(u.pos + u.dir.cross(Vector3.UP) * (k * 3.0 - 1.5), n.at, 9.0, n.r + 5.0)
			continue
		if _tick % 30 == 0 or p.act != "hose":
			var from := u.place(Vector3(2.2 if (f.at - u.pos).dot(Squad.right(u.dir)) > 0.0 else -2.2, 0, 1.0 + k * 2.6))
			p.goal = _spot(from, f.at, 8.0, 8.0)
			p.act = "hose"
		p.look = f.at
		if p.pos.distance_to(p.goal) < 0.7:
			p.run = false
			var hand := p.pos + Vector3(0, p.floor_y + 1.35, 0) + p.dir * 0.6
			_jets.append([hand, f.at + Vector3(0, 0.5 * f.size, 0), u.place(Vector3(0, 0.6, u.half * 0.6)) + Vector3(0, 0.5, 0)])
			fires.douse(f.at, 3.0, 0.4 * 10.0 / 60.0)
		else:
			p.run = true
	if u.kind == "ladder" and u.turret:
		var high := fires.list.filter(func(f): return f.at.distance_to(u.pos) < REACH + 10.0)
		high.sort_custom(func(a, b): return a.at.y > b.at.y)
		var f: Fires.Fire = high[0] if not high.is_empty() else null
		var base := u.body.global_transform * u.turret.position
		var want := 0.0
		var up := 0.04
		if f:
			var to := u.body.global_transform.affine_inverse() * f.at - u.turret.position
			want = atan2(-to.x, -to.z)
			up = clampf(atan2(to.y + 3.0, Vector2(to.x, to.z).length()), 0.35, 1.2)
		var ladder: Node3D = u.turret.get_child(0)
		u.turret.rotation.y = rotate_toward(u.turret.rotation.y, want, 0.09)
		ladder.rotation.x = move_toward(ladder.rotation.x, up, 0.05)
		if f and absf(angle_difference(u.turret.rotation.y, want)) < 0.15 and absf(ladder.rotation.x - up) < 0.1:
			_jets.append([ladder.global_transform * Vector3(0, 0.3, -7.4), f.at, Vector3.INF])
			fires.douse(f.at, 3.5, 0.6 * 10.0 / 60.0)
		elif base == Vector3.ZERO:
			return
	# the others look for people
	for k in range(2, u.crew.size()):
		var p: People.Person = u.crew[k]
		if p.state != People.DUTY:
			continue
		var pit := _stuck(n).filter(func(q): return not q.claimed and (q.floor_y > Airlift.DEEP or airlift._covered(q)))      # the deep ones go by helicopter
		if not pit.is_empty():
			var q: People.Person = pit[k % pit.size()]
			p.goal = _spot(p.pos, q.pos, 60.0, 0.0)
			p.look = q.pos
			p.run = true
			p.act = "work"
			if p.pos.distance_to(p.goal) < 0.8 or p.pos.distance_to(q.pos) < 7.0:
				q.look = q.pos + Vector3(0, q.floor_y, 0)
				q.goal = p.pos + (p.pos - q.pos).normalized() * 1.5
				q.fear = q.pos
				q.time = 0.0
				q.state = People.CLIMB
				n.rescued += 1
				rescued += 1
			continue
		if n.missing > 0 and not n.buildings.is_empty():
			var b: City.Building = n.buildings[(k + n.missing) % n.buildings.size()] if p.act != "work" or p.time > 14.0 else null
			if b:
				p.goal = _edge_of(b, u.pos)
				p.look = b.pos
				p.act = "work"
				p.run = true
				p.time = 0.0
			elif p.pos.distance_to(p.goal) < 0.8 and p.time > 5.0 and fires.near(p.pos, 9.0).size() < 3:
				var some := mini(n.missing, randi_range(1, 3))
				n.missing -= some
				n.rescued += some
				rescued += some
				_out_of(p.pos, p.look, some)
				p.time = 99.0
				say(Lang.f("%d people rescued at %s", [n.rescued, n.name]), "rescued", 16.0)
		else:
			p.act = ""

## Beside a building, on the side `from` is on.
func _edge_of(b: City.Building, from: Vector3) -> Vector3:
	var r := b.rect(1.6)
	var q := Vector3(clampf(from.x, r.position.x, r.end.x), 0, clampf(from.z, r.position.y, r.end.y))
	return q if terrain.solid_at(q + Vector3(0, -1, 0)) and City.building_at(q.x, q.z, 0.5) == null else _spot(from, b.pos, 60.0, 2.0)

func count_rescued(at: Vector3) -> void:
	rescued += 1
	for n in list:
		if n.at.distance_to(at) < RADIUS + 15.0:
			n.rescued += 1
			say(Lang.f("%d people rescued at %s", [n.rescued, n.name]), "rescued", 16.0)
			return

# ---------------------------------------------------------------- the hospital

## The nearest one that still stands.
func hospital(p: Vector3) -> Dictionary:
	var best := {}
	for st in City.stations:
		if st.kind == "hospital" and not buildings.site.has(st.b) and (best.is_empty() or st.at.distance_to(p) < best.at.distance_to(p)):
			best = st
	return best

## A bed, a plaster, some soup; after a while they walk out again. Everybody does.
func admit(p: People.Person, st: Dictionary) -> void:
	if p.duty:
		return
	var from := p.pos
	people._leave(p)
	p.claimed = false
	p.state = People.IDLE
	ward.append([p, randf_range(35.0, 80.0), st if not st.is_empty() else hospital(from)])

func _visit_ward(dt: float) -> void:
	for w in ward.duplicate():
		w[1] -= dt
		if w[1] > 0.0:
			continue
		var p: People.Person = w[0]
		var st: Dictionary = w[2]
		var calm: bool = people.clock - people.last_blast > 12.0 and scene.war.threats.is_empty()
		if not calm and w[1] > -120.0:      # they stay in while it bangs outside
			continue
		ward.erase(w)
		healed += 1
		p.state = People.AWAY
		p.time = 0.0
		if not st.is_empty() and st.b.out != Vector3.ZERO and st.b.door.distance_to(people.focus) < 120.0 and people._stands(st.b.seed - 1):
			people._be_at(p, st.b.door + st.b.out * 1.3)
			p.st = null
			p.aim = ""
			p.dir = st.b.out
			people._calm(p)
			people.get_well(p, [Color(0.95, 0.30, 0.30), Color(0.98, 0.78, 0.22), Color(0.32, 0.62, 0.95), Color(0.46, 0.80, 0.40)].pick_random())
		say(Lang.f("%d people have left hospital, fit as a fiddle", [healed]), "healed", 25.0)

## People who were found in the ruins come out.
func _out_of(at: Vector3, ruin: Vector3, some: int) -> void:
	for p in people.list:
		if some <= 0:
			return
		if p.state != People.AWAY or p.duty:
			continue
		some -= 1
		p.st = null
		p.aim = ""
		p.fear = ruin
		p.crossing = false
		people._be_at(p, at + Vector3(randf_range(-1.2, 1.2), City.height(at.x, at.z), randf_range(-1.2, 1.2)))
		p.dir = (at - ruin).normalized()
		p.time = 0.0
		p.state = People.RUN
		if randf() < 0.3:
			p.harm = true
			people._lie(p)

func _nurse(u: Squad.Unit, n: Incident) -> void:
	if u.crew.size() < 2 or u.crew.any(func(p): return p.state != People.DUTY):
		var had: People.Person = u.body.get_meta("patient", null) if u.body.has_meta("patient") else null
		if had:                  # put down again
			had.claimed = false
			if had.state == People.CARRIED:
				people._lie(had)
			_drop_stretcher(u)
		return
	var a: People.Person = u.crew[0]
	var b: People.Person = u.crew[1]
	var got: People.Person = u.body.get_meta("patient") if u.body.has_meta("patient") else null
	if got and got.state not in [People.HURT, People.CARRIED]:
		_drop_stretcher(u)
		got = null
	if got == null:
		var free := hurt(n).filter(func(p): return not p.claimed)
		free.sort_custom(func(x, y): return x.pos.distance_to(u.pos) < y.pos.distance_to(u.pos))
		if free.is_empty() or u.load >= 2:
			a.goal = u.place(Vector3(1.8, 0, u.half - 0.5))
			b.goal = u.place(Vector3(1.8, 0, u.half - 2.0))
			if u.load > 0 or n.phase != RESCUE:
				recall(u)
			return
		got = free[0]
		got.claimed = true
		u.body.set_meta("patient", got)
		u.body.set_meta("since", _t)
	if got.state == People.HURT:
		var side := got.dir.cross(Vector3.UP)
		a.goal = got.pos + side * 0.9
		b.goal = got.pos - side * 0.9
		a.look = got.pos
		b.look = got.pos
		a.run = true
		b.run = true
		a.act = "work"
		b.act = "work"
		if a.pos.distance_to(got.pos) < 1.9 and b.pos.distance_to(got.pos) < 1.9:
			n.wait += 1.0
			if n.wait > 9.0:
				n.wait = 0.0
				got.state = People.CARRIED
				var m := MeshInstance3D.new()
				m.mesh = Fleet.stretcher()
				add_child(m)
				u.body.set_meta("stretcher", m)
				a.pos = got.pos + got.dir * 1.3
				b.pos = got.pos - got.dir * 1.3
		elif _t - float(u.body.get_meta("since")) > 16.0:      # no way to get there with a stretcher: helped up, on foot
			got.harm = false
			got.claimed = false
			got.up = got.node.global_basis.orthonormalized()
			got.state = People.RISE
			got.time = 0.0
			n.rescued += 1
			rescued += 1
			u.body.remove_meta("patient")
	else:                        # to the back door of the ambulance
		a.run = false
		b.run = false
		a.act = ""
		b.act = ""
		a.goal = u.place(Vector3(0.0, 0, u.half + 1.3))
		var gap := a.pos - b.pos
		gap.y = 0.0
		b.goal = a.pos - gap.normalized() * 2.5
		b.look = a.pos
		if a.pos.distance_to(a.goal) < 1.0:
			_drop_stretcher(u)
			admit(got, hospital(u.pos))
			u.load += 1
			n.rescued += 1
			rescued += 1
			say(Lang.f("%d people rescued at %s", [n.rescued, n.name]), "rescued", 16.0)

func _drop_stretcher(u: Squad.Unit) -> void:
	if u.body.has_meta("stretcher"):
		u.body.get_meta("stretcher").queue_free()
		u.body.remove_meta("stretcher")
	u.body.remove_meta("patient")

## Every tick: the stretcher hangs between the two who carry it.
func _carry() -> void:
	for u in squad.units:
		if not u.body.has_meta("stretcher") or u.crew.size() < 2:
			continue
		var a: People.Person = u.crew[0]
		var b: People.Person = u.crew[1]
		var gap := a.pos - b.pos
		gap.y = 0.0
		if gap.length() > 2.6:   # never further apart than its handles
			b.pos = a.pos - gap.normalized() * 2.6
		var mid := (a.pos + b.pos) * 0.5 + Vector3(0, (a.floor_y + b.floor_y) * 0.5 + 0.85, 0)
		var d := gap.normalized() if gap.length() > 0.1 else u.dir
		var m: MeshInstance3D = u.body.get_meta("stretcher")
		m.global_transform = Transform3D(Basis.looking_at(d), mid)
		var p: People.Person = u.body.get_meta("patient")
		p.pos = Vector3(mid.x, 0, mid.z)
		people.lay(p, mid + Vector3(0, 0.17, 0), d)

func _guard(u: Squad.Unit, n: Incident) -> void:
	for k in u.crew.size():
		var p: People.Person = u.crew[k]
		if p.state != People.DUTY:
			continue
		var mine = null
		for m in n.mouths:
			if m.who == p:
				mine = m
		if mine == null or mine.done and n.mouths.any(func(m): return not m.done and m.who == null):
			var open := n.mouths.filter(func(m): return not m.done and (m.who == null or m.who.state != People.DUTY))
			open.sort_custom(func(x, y): return x.pos.distance_to(p.pos) < y.pos.distance_to(p.pos))
			if not open.is_empty():
				mine = open[0]
				mine.who = p
		if mine:
			p.goal = mine.pos - mine.d * 1.2 + Squad.right(mine.d) * 3.0
			p.look = mine.pos - mine.d * 20.0
			p.run = not mine.done
			p.act = "wave" if k == 0 else "stand"
			if not mine.done and p.pos.distance_to(p.goal) < 1.2:
				_barrier(mine)
				if n.mouths.all(func(m): return m.done):
					say(Lang.f("Streets closed around %s", [n.name]), "closed", 30.0)
				_gather(mine)
		else:
			p.goal = u.place(Vector3(2.0, 0, -2.0 + k * 3.0))      # on the pavement: the lane beside it is open
			p.act = "wave"

## Passers-by stop at the barrier to look.
func _gather(m: Dictionary) -> void:
	var some := 0
	for p in people.list:
		if some >= 6 or p.duty or p.state != People.WALK or p.crossing or p.pos.distance_to(m.pos) > 34.0 or p.pos.distance_to(m.pos) < 4.0:
			continue
		some += 1
		p.fear = m.pos + m.d * 30.0
		p.state = People.WATCH
		p.time = randf_range(-26.0, 0.0)

func _film(u: Squad.Unit, n: Incident) -> void:
	if u.turret:
		u.turret.rotation.y = lerpf(u.turret.rotation.y, 0.6, 0.05)
	if u.crew.size() < 2:
		return
	var a: People.Person = u.crew[0]
	var b: People.Person = u.crew[1]
	var to := (n.at - u.pos)
	to.y = 0.0
	to = to.normalized()
	if _tick % 60 == 0 or a.act == "":
		a.goal = _spot(u.place(Vector3(2.0 if to.dot(Squad.right(u.dir)) > 0.0 else -2.0, 0, 0)), n.at, 6.0, n.r + 6.0)
		b.goal = a.goal - to * 2.6
		if City.building_at(b.goal.x, b.goal.z, 0.6):
			b.goal = a.goal - to * 1.6
	a.look = b.pos
	b.look = a.pos
	a.act = "talk"
	b.act = "film"
	if b.state == People.DUTY and not u.body.has_meta("camera"):
		var m := MeshInstance3D.new()
		m.mesh = MeshUtil.cached("tv_camera", func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3(0, 0, 0), Vector3(0.24, 0.26, 0.55), Color(0.12, 0.13, 0.15))
			MeshUtil.add_box(st, Vector3(0, 0, -0.36), Vector3(0.18, 0.18, 0.2), Color(0.3, 0.32, 0.36)))
		b.node.add_child(m)
		m.position = Vector3(0.27, 1.5, -0.25)
		u.body.set_meta("camera", m)

func _soldiers(u: Squad.Unit, n: Incident) -> void:
	for k in u.crew.size():
		var p: People.Person = u.crew[k]
		if p.act == "":
			p.goal = _spot(u.place(Vector3(-2.4 if k % 2 else 2.4, 0, k * 1.6 - 2.0)), n.at, 5.0 + k, n.r + 5.0)
			p.look = n.at - Squad.right((n.at - u.pos).normalized()) * (k - 1.5) * 25.0
			p.act = "stand"

## The guns: whatever falls out of the sky.
func _shoot(u: Squad.Unit, dt: float) -> void:
	var base := u.body.global_transform * u.turret.position
	var best: Node3D
	for b in arsenal.falling:
		if is_instance_valid(b) and b.global_position.distance_to(base) < 130.0 and b.global_position.y > 7.0:
			best = b
			break
	var guns: Node3D = u.turret.get_child(0)
	if best == null:
		guns.rotation.x = move_toward(guns.rotation.x, 0.5, dt)
		return
	var to := u.body.global_transform.affine_inverse() * best.global_position - u.turret.position
	u.turret.rotation.y = rotate_toward(u.turret.rotation.y, atan2(-to.x, -to.z), dt * 9.0)
	guns.rotation.x = move_toward(guns.rotation.x, atan2(to.y, Vector2(to.x, to.z).length()), dt * 7.0)
	_shots -= dt
	if _shots > 0.0:
		return
	_shots = 0.055
	_shot.append([guns.global_transform * Vector3([-1.0, 1.0].pick_random(), 0, -3.2), best.global_position + Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2)), 0.0])
	scene.sfx.play("explosion", base, -16.0, 2.6, 0.08, 0.2)
	if randf() < 0.055:
		say(Lang.f("Air defence shot down a bomb over %s", [Lang.place(best.global_position)]), "flak", 6.0)
		arsenal.shot_down(best)

# ---------------------------------------------------------------- the helicopter

func _fly(dt: float) -> void:
	var n: Incident
	for o in list:
		if o.phase != DONE and level >= 2 and o.age > 9.0 or o.phase == REPAIR and heli:
			n = o
	if heli == null:
		_heli_gone += dt
		if n and _heli_gone > 12.0 and enabled:
			heli = Node3D.new()
			heli.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			var m := MeshInstance3D.new()
			m.mesh = Fleet.heli()
			heli.add_child(m)
			var r := MeshInstance3D.new()
			r.name = "Rotor"
			r.mesh = Fleet.rotor()
			r.position.y = 1.3
			heli.add_child(r)
			_heli_spot = SpotLight3D.new()
			_heli_spot.spot_range = 90.0
			_heli_spot.spot_angle = 11.0
			_heli_spot.light_energy = 26.0
			heli.add_child(_heli_spot)
			add_child(heli)
			heli.position = n.at + Vector3(-320, 90, 120)
			_heli_sound = scene.sfx.make_loop("heli_loop", heli, -6.0) as AudioStreamPlayer3D
		return
	heli.get_node("Rotor").rotate_y(dt * 24.0)
	var goal := heli.position + Vector3(-400, 60, 200)
	if n:
		var a := _t * 0.13
		var top := 0.0
		for b in City.buildings_near(n.at, 50.0):
			top = maxf(top, b.size().y)
		goal = n.at + Vector3(cos(a) * 46.0, clampf(top + 14.0, 34.0, 95.0), sin(a) * 46.0)
	elif heli.position.length() > 700.0 and heli.position.distance_to(scene.target) > 420.0:
		heli.queue_free()
		heli = null
		_heli_gone = 0.0
		return
	var want := (goal - heli.position).limit_length(1.0) * minf(goal.distance_to(heli.position) * 0.7, 27.0)
	_heli_v = _heli_v.move_toward(want, 9.0 * dt)
	heli.position += _heli_v * dt
	var look := (n.at if n else goal) - heli.position
	look.y = 0.0
	if look.length() > 1.0:
		var side := _heli_v.cross(Vector3.UP).dot(look.normalized())
		var b := Basis.looking_at(look) * Basis.from_euler(Vector3(-_heli_v.dot(look.normalized()) * 0.012, 0, clampf(side * 0.012, -0.3, 0.3)))
		heli.basis = heli.basis.orthonormalized().slerp(b, 1.0 - exp(-2.0 * dt))
	_heli_spot.visible = n != null and scene.night > 0.4
	if n:
		_heli_spot.look_at(n.at, Vector3.UP)

func _heli_down() -> void:
	var b: RigidBody3D = scene._body(12.0, false)
	scene._solid(b, Vector3(1.8, 2.0, 4.0), Vector3.ZERO)
	scene._solid(b, Vector3(0.5, 0.6, 4.0), Vector3(0, 0.3, 3.6))
	b.global_transform = heli.global_transform
	for c in heli.get_children():
		if c is MeshInstance3D:
			c.reparent(b)
	b.linear_velocity = _heli_v
	b.angular_velocity = Vector3(0.6, 5.0, 0.8)
	b.reset_physics_interpolation()
	fires.light(b.global_position, 1.1, 50.0, b)
	say(Lang.f("A helicopter is down near %s", [Lang.place(heli.position)]), "heli", 5.0)
	heli.queue_free()
	heli = null
	_heli_gone = -60.0
	scene.parachutes.drop(b.global_position, 2, _heli_v)

# ---------------------------------------------------------------- every tick

func _physics_process(dt: float) -> void:
	_t += dt
	_tick += 1
	_fly(dt)
	_carry()
	for i in range(_shot.size() - 1, -1, -1):
		_shot[i][2] += dt
		if _shot[i][2] > 0.25:
			_shot.remove_at(i)
	for u in squad.units:
		if u.kind == "flak" and u.state == Squad.STAND:
			_shoot(u, dt)
	if _tick % 10 != 0:
		return
	_jets.clear()
	_visit_ward(dt * 10.0)
	var busy := false
	for n in list.duplicate():
		n.age += 10.0 * dt
		n.quiet += 10.0 * dt
		busy = busy or n.phase == RESCUE
		_attend(n, 10.0 * dt)
	heat = maxf(heat - dt * 10.0 * (0.02 if busy else 0.12), 0.0)
	level = 0
	if busy or list.any(func(n): return n.phase == REPAIR):
		level = 1
		for k in [1.2, 4.0, 9.0, 22.0]:
			if heat >= k and busy:
				level += 1
	if not scene.war.threats.is_empty():
		level = 5
	if level == 5 and scene.war.threats.is_empty():
		say(Lang.t("The city is under heavy attack. Stay indoors"), "siege", 45.0)
	for u in squad.units.duplicate():
		if u.state == Squad.STAND and u.job == null:
			_boarding(u)
	for p in _walkers.duplicate():      # crews that have lost their vehicle
		if p.state == People.IDLE or p.time > 25.0 and p.state == People.DUTY:
			_release(p)
			_walkers.erase(p)
		elif p.state == People.DUTY and p.act == "off" and p.pos.distance_to(p.goal) < 1.0:
			p.goal = People.corner_of(p.pos)
			p.run = false

func _attend(n: Incident, dt: float) -> void:
	if n.phase == DONE:
		if n.units.is_empty():
			list.erase(n)
		return
	var war: War = scene.war
	if war.danger(n.at) < 80.0:      # nobody goes in there as long as it is about
		n.quiet = minf(n.quiet, 3.0)
		if n.phase == REPAIR:
			repair.stop(n)
			n.phase = RESCUE
			n.sent = {}
		if n.age > 6.0 and _of(n, ["press"]).is_empty() and n.sent.get("press", 0) == 0:
			dispatch(n, "press")
		return
	if n.phase == REPAIR and war.litter_near(n.at, RADIUS):      # first the shell has to go
		return
	if n.phase == REPAIR:
		for u in _of(n, ["police"]):
			if u.state == Squad.STAND:
				_guard(u, n)
		for u in _of(n, ["press"]):
			if u.state == Squad.STAND:
				_film(u, n)
				if n.quiet > 60.0:
					_pack(u)
		repair.work(n, dt)
		return
	if _tick % 60 == 0 and n.quiet > 1.0:
		_count_damage(n)
		_close(n)
	if n.quiet > 1.5:
		_order(n)
	for u in n.units.duplicate():
		if u.state != Squad.STAND:
			continue
		match u.kind:
			"fire", "ladder": _fight(u, n)
			"ambulance": _nurse(u, n)
			"police": _guard(u, n)
			"press": _film(u, n)
			"truck": _soldiers(u, n)
	var burning := fires.near(n.at, RADIUS).size()
	if burning > 0 and n.there:
		say(Lang.f("Fire still burning at %s", [n.name]), "burning", 40.0)
	# nobody can get there, or they search and search and cannot reach them: those who can walk come out by themselves in the end
	if n.quiet > 90.0 or _of(n, ["fire", "ladder"]).filter(func(u): return u.state == Squad.STAND).is_empty():
		n.hopeless += dt
		if n.hopeless > 70.0 and n.missing > 0:
			n.missing -= 1
			n.hopeless -= 3.0
			n.rescued += 1
			rescued += 1
			if not n.buildings.is_empty():
				var b: City.Building = n.buildings.pick_random()
				_out_of(_edge_of(b, n.at), b.pos, 1)
	var waits := hurt(n).filter(func(p): return p.time < 100.0).size() + _stuck(n).size()
	if n.quiet > 14.0 and n.age > 16.0 and burning == 0 and n.missing == 0 and (waits == 0 or n.quiet > 150.0):
		if n.there:
			say(Lang.f("Fire is out at %s", [n.name]), "out", 10.0)
			say(Lang.f("Everybody is safe at %s", [n.name]), "safe", 10.0)
		n.phase = REPAIR
		for u in n.units.duplicate():
			if u.kind not in ["police", "press"]:
				if u.state == Squad.GO:
					n.units.erase(u)
					u.job = null
					squad.go_home(u)
				else:
					_pack(u)
		repair.begin(n)

func _pack(u: Squad.Unit) -> void:
	if u.body.has_meta("camera"):
		u.body.get_meta("camera").queue_free()
		u.body.remove_meta("camera")
	if u.body.has_meta("patient"):
		var p: People.Person = u.body.get_meta("patient")
		p.claimed = false
		_drop_stretcher(u)
		if p.state == People.CARRIED:
			admit(p, hospital(u.pos))
	recall(u)

## Everything is as it was.
func finish(n: Incident) -> void:
	reopen(n)
	n.phase = DONE
	for u in n.units.duplicate():
		if u.state == Squad.GO:
			n.units.erase(u)
			u.job = null
			squad.go_home(u)
		else:
			_pack(u)
	list.erase(n)

func _process(_dt: float) -> void:
	var k := 0
	var h := 0
	for j in _jets:
		var a: Vector3 = j[0]
		var b: Vector3 = j[1]
		var far := a.distance_to(b)
		var high := far * 0.16 + 0.8
		for i in 18:
			if k >= _drops.instance_count:
				break
			var u := fposmod(i / 18.0 + _t * 1.5, 1.0)
			var at := func(w: float) -> Vector3: return a.lerp(b, w) + Vector3(0, high * 4.0 * w * (1.0 - w), 0)
			var p: Vector3 = at.call(u)
			var q: Vector3 = at.call(u + 0.03)
			var fat := 0.8 + u * 2.0
			_drops.set_instance_transform(k, Transform3D(Basis.looking_at(q - p).scaled(Vector3(fat, fat, clampf(far / 14.0, 0.8, 2.6))), p))
			k += 1
		if j[2] != Vector3.INF:
			var from: Vector3 = j[2]
			var to := Vector3(a.x, City.height(a.x, a.z) + 0.07, a.z)
			from.y = to.y
			var side := (to - from).cross(Vector3.UP).normalized()
			var last := from
			for i in range(1, 9):
				if h >= _hoses.instance_count:
					break
				var w := i / 8.0
				var p := from.lerp(to, w) + side * sin(w * 7.0) * 0.8 * (1.0 - w * 0.5)
				if p.distance_to(last) > 0.01:
					_hoses.set_instance_transform(h, Transform3D(Basis.looking_at(p - last).scaled(Vector3(1, 1, p.distance_to(last) + 0.1)), (p + last) * 0.5))
					h += 1
				last = p
	_drops.visible_instance_count = k
	_hoses.visible_instance_count = h
	var s := mini(_shot.size(), _tracers.instance_count)
	_tracers.visible_instance_count = s
	for i in s:
		var a: Vector3 = _shot[i][0]
		var b: Vector3 = _shot[i][1]
		_tracers.set_instance_transform(i, Transform3D(Basis.looking_at(b - a), a.lerp(b, _shot[i][2] / 0.25)))

func numbers() -> Dictionary:
	var count := func(kinds: Array) -> int: return squad.units.reduce(func(a, u): return a + (1 if u.kind in kinds and u.state != Squad.HOME else 0), 0)
	var out := {}
	for k in [["Fire engines", ["fire", "ladder"]], ["Ambulances", ["ambulance"]], ["Police", ["police"]], ["Army", ["truck", "flak"]], ["Press", ["press"]], ["Works", ["van", "dumper"] + Plant.KINDS]]:
		var c: int = count.call(k[1])
		if c > 0:
			out[k[0]] = str(c)
	if scene.war.count() > 0:
		out["Army"] = str(int(out.get("Army", "0")) + scene.war.count())
	if heli and level > 0:
		out["Press"] = "%s + 🚁" % out.get("Press", "0")
	var burning := fires.list.size()
	if burning > 0:
		out["Fires"] = str(burning)
	var h := 0
	for n in list:
		if n.phase == RESCUE:
			h += n.missing + hurt(n).size() + _stuck(n).size()
	if h > 0:
		out["Hurt"] = str(h)
	if rescued > 0:
		out["Rescued"] = str(rescued)
	if not ward.is_empty() or not airlift.aboard.is_empty():
		out["In hospital"] = str(ward.size() + airlift.aboard.size())
	if healed > 0:
		out["Well again"] = str(healed)
	var fixing := list.filter(func(n): return n.phase == REPAIR).size() + repair.sites.size()
	if fixing > 0:
		out["Under repair"] = str(fixing)
	if repair.done > 0:
		out["Repaired"] = str(repair.done)
	return out
