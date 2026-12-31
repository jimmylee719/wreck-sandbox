class_name Missions
extends Node3D
## Short things to do (D02). Each is played in a city of its own, fresh from the box; the player's own city waits on disk
## meanwhile. What counts is what really happens to the island: a tunnel that is open, blocks without electricity, a span
## that hangs in its place again. Three stars at most; the stars together unlock toys and clothes.

signal ended(won: bool, stars: int, better: bool)
signal told(line: String)

enum { NONE, RUN, OVER }
## by: what the stars are for ("shots" or "seconds"); three: up to here three stars; two: up to here two; limit: seconds (0: none)
const LIST := [
	{id = "metro", name = "Knock, knock, metro", what = "Blow a hole down to the metro tunnel", hint = "The bunker buster digs deepest. The tunnel runs under the wide street.", by = "shots", three = 1, two = 3, limit = 0, weapon = 2, hour = 9.0, view = [Vector3(0, 0, 34), 12.0, -42.0, 58.0]},
	{id = "fountain", name = "Four fountains", what = "Burst water pipes until four fountains spout", hint = "The water pipes lie under the streets that run east and west.", by = "shots", three = 4, two = 6, limit = 0, weapon = 0, hour = 13.0, view = [Vector3(30, 0, 0), 20.0, -48.0, 70.0]},
	{id = "balloon", name = "Water fight", what = "Soak ten people with water balloons", hint = "Left button throws. Aim a little above their heads.", by = "seconds", three = 60, two = 100, limit = 180, hero = Vector3(12, 0, 60), hour = 12.2},
	{id = "treasure", name = "Treasure hunt", what = "Dig up three treasure chests with the digger", hint = "Drive up to a cross, then hold the left button. Dig deeper at the same spot.", by = "seconds", three = 100, two = 160, limit = 300, hero = Vector3(102, 0, 102), ride = "digger", hour = 10.0},
	{id = "dark", name = "Lights out", what = "Put half the city in the dark", hint = "All the electricity comes in from the west, through one cable under the middle street.", by = "shots", three = 1, two = 2, limit = 0, weapon = 2, hour = 21.0, view = [Vector3(-60, 0, -8), 0.0, -50.0, 150.0]},
	{id = "rings", name = "Ring rally", what = "Fly the Skylark through all ten rings", hint = "Space climbs, Shift sinks. The arrow shows the next ring.", by = "seconds", three = 70, two = 105, limit = 240, hero = Vector3(68, 0, 128), ride = "flyer", hour = 16.5},
	{id = "ambulance", name = "Make way!", what = "Bring two patients to hospital", hint = "Follow the arrow. Stop inside the ring. Q is the siren.", by = "seconds", three = 110, two = 170, limit = 300, hero = Vector3(170, 0, 60), ride = "ambulance", hour = 10.5},
	{id = "tower", name = "The tall one", what = "Bring down the nine-storey tower", hint = "Dynamite low down, all along one side, then F: it falls that way.", by = "shots", three = 5, two = 9, limit = 0, weapon = 7, hour = 11.0, view = [Vector3(15, 12, -15), 20.0, -20.0, 75.0]},
	{id = "bridge", name = "Mend the bridge", what = "Three spans are missing: bring three girders within ten minutes", hint = "Load at the works yard, unload at the bridge. The arrow shows the way.", by = "seconds", three = 240, two = 390, limit = 600, hero = Vector3(60, 0, -110), ride = "flatbed", hour = 8.5},
	{id = "neat", name = "Careful, neighbours!", what = "Pull down the marked house and leave the others whole", hint = "A few charges on the marked house. Two scratched neighbours are allowed.", by = "shots", three = 3, two = 6, limit = 0, weapon = 7, hour = 14.0},
	{id = "lava", name = "To the hot rock", what = "Dig until you reach the lava", hint = "Always into the same hole, again and again.", by = "shots", three = 5, two = 8, limit = 0, weapon = 2, hour = 15.0, view = [Vector3(102, 0, 102), 15.0, -52.0, 70.0]},
	{id = "beast", name = "Who sleeps down there?", what = "Wake the beast and send it home again", hint = "Crows circle over its lair. Dig there; the army helps.", by = "seconds", three = 150, two = 280, limit = 0, weapon = 2, hour = 17.0}]

## What the stars buy: [stars, what, name, kind]
const PRIZES := [[2, "builder", "Builder's clothes", "wear"], [4, "confetti", "Confetti bomb", "toy"], [8, "raincoat", "Duck raincoat", "wear"], [12, "duck", "Giant rubber duck", "toy"],
	[16, "golddigger", "Golden digger", "ride"], [20, "astronaut", "Space suit", "wear"], [27, "cape", "Hero cape", "wear"], [36, "gold", "Golden everything", "wear"]]

static var wanted := ""          # the city that is being set up is for this one

var scene: Node3D
var on := {}                     # the row of LIST that is being played
var state := NONE
var time := 0.0
var shots := 0
var now := 0
var goal := 1
var given := 0                   # stars, at the end
var gained := 0                  # how many of them are new
var _spots: Array = []           # places to go to, one after another: [where, radius, what happens there]
var _spot := 0
var _mark: Goal
var _arrow: MeshInstance3D
var _chests: Array = []          # [node, its cross]
var _house: City.Building
var _high := 1.0
var _still := 0.0
var _load: MeshInstance3D
var _guest: People.Person
var _begin := 0.0
var _start_lost := 0

static func row(id: String) -> Dictionary:
	for m in LIST:
		if m.id == id: return m
	return {}

static func open(id: String) -> bool:      # another prize that is ours?
	for p in PRIZES:
		if p[1] == id: return Profile.total() >= p[0]
	return true

static func after(id: String) -> String:
	for i in LIST.size() - 1:
		if LIST[i].id == id: return LIST[i + 1].id
	return ""

## A ring of light on the ground, or upright in the air, with an arrow that bobs over it.
class Goal extends Node3D:
	var ring := MeshInstance3D.new()
	var tip := MeshInstance3D.new()
	var t := 0.0
	var upright := false
	var lift := 5.2
	static func shine(c: Color) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.disable_fog = true
		return m
	func _init(r: float, col: Color, up := false) -> void:
		upright = up
		var m := TorusMesh.new()
		m.inner_radius = r - (0.55 if up else 0.4)
		m.outer_radius = r
		m.rings = 24
		m.ring_segments = 6
		ring.mesh = m
		ring.material_override = shine(col)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		if up: ring.rotation.x = PI * 0.5
		else: ring.scale.y = 0.25
		var c := CylinderMesh.new()
		c.top_radius = 1.0
		c.bottom_radius = 0.0
		c.height = 1.9
		c.radial_segments = 4
		tip.mesh = c
		tip.material_override = shine(Color(col, 0.95))
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tip.visible = not up
		add_child(tip)
	func _process(dt: float) -> void:
		t += dt / maxf(Engine.time_scale, 0.05)
		tip.position.y = lift + absf(sin(t * 3.0)) * 1.1
		tip.rotation.y = t * 1.6
		var s := 1.0 + 0.04 * sin(t * 4.0)
		ring.scale = Vector3(s, 1.0 if upright else 0.25, s)

func setup(s: Node3D) -> void:
	scene = s
	scene.arsenal.fired.connect(func(_w: int): shots += 1)
	if wanted != "":
		on = row(wanted)
	wanted = ""
	if on.is_empty(): return
	state = RUN
	scene.city.hour = on.hour
	scene.city.speed = 1.0
	if on.has("weapon"):
		scene.weapon = on.weapon
		scene.menu.choose(on.weapon)
	if on.has("view"):
		scene.target = on.view[0]
		scene.yaw = deg_to_rad(on.view[1])
		scene.pitch = deg_to_rad(on.view[2])
		scene.dist = on.view[3]
	call("_set_" + on.id)

## Before the city stands: always the same one.
static func before(c: Node3D) -> void:
	if wanted == "": return
	City.use({})
	c._seed = 7
	c.city.day = 2
	c.city.hour = row(wanted).hour

func _physics_process(dt: float) -> void:
	if state != RUN: return
	if _begin >= 0.0:            # the child can only be set down when the ground is there
		_begin += dt
		if _begin < 0.25: return
		_begin = -1.0
		if on.has("hero"): _step_out()
	time += dt
	call("_see_" + on.id, dt)
	if state == RUN and on.limit > 0 and time > on.limit: finish(false)

func _process(_dt: float) -> void:
	if state != RUN or _arrow == null: return
	var to := _aim()
	_arrow.visible = to != Vector3.INF and scene.hero.on
	if not _arrow.visible: return
	var from: Vector3 = scene.hero.global_position + Vector3(0, 3.6 if scene.hero.state == Hero.RIDE else 2.5, 0)
	var d := to - from
	if on.id != "rings": d.y = 0.0
	_arrow.global_position = from
	if d.length() > 0.5: _arrow.look_at(from + d, Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT)

func _aim() -> Vector3:
	if not _chests.is_empty():
		var best := Vector3.INF
		for q in _chests:
			if q[0].visible and (best == Vector3.INF or q[0].global_position.distance_to(scene.hero.global_position) < best.distance_to(scene.hero.global_position)): best = q[0].global_position
		return best
	return _spots[_spot][0] if _spot < _spots.size() else Vector3.INF

func used() -> float:
	return float(shots) if on.by == "shots" else time

func finish(won: bool) -> void:
	if state != RUN: return
	state = OVER
	var by := used()
	given = (3 if by <= on.three else (2 if by <= on.two else 1)) if won else 0
	var better := false
	if won:
		var had := Profile.total()
		better = Profile.won(on.id, given, by)
		gained = Profile.total() - had
		scene.sfx.play("sparkle", scene.cam.global_position, 0.0, 1.0, 0.0)
		scene.sfx.play("firework", scene.cam.global_position, -8.0, 1.2, 0.0)
	else:
		scene.sfx.play("boing", scene.cam.global_position, -2.0, 0.7, 0.0)
	if _arrow: _arrow.visible = false
	if _mark: _mark.visible = false
	ended.emit(won, given, better)

## What is on the screen while it lasts: [name, goal, how far, what is used up, stars still to be had]
func lines() -> Array:
	var by := used()
	var left := ""
	if on.limit > 0: left = "%d:%02d" % [int(maxf(on.limit - time, 0.0)) / 60, int(maxf(on.limit - time, 0.0)) % 60]
	elif on.by == "shots": left = "%s %d" % [Lang.t("Shots"), shots]
	else: left = "%d:%02d" % [int(time) / 60, int(time) % 60]
	return [Lang.t(on.name), Lang.t(on.what), "%d / %d" % [mini(now, goal), goal], left, 3 if by <= on.three else (2 if by <= on.two else 1)]

# ---------------------------------------------------------------- the child and its places

func _step_out() -> void:
	var h: Hero = scene.hero
	scene.target = on.hero
	h.enter()
	if on.has("ride"):
		h.pick = Hero.FLEET.find(on.ride) if on.ride in Hero.FLEET else 0
		var b := h.call_one(on.ride)
		if b: h.get_in(b, on.ride)
	if on.id == "bridge": _bed()
	_arrow = MeshInstance3D.new()
	_arrow.mesh = MeshUtil.cached("goal_arrow", func(st: SurfaceTool):
		var c := Color(1.0, 0.80, 0.18, 0.0)
		Beast.spike(st, Vector3(0, 0, -0.1), Vector3(0, 0, -1.3), 0.55, c, 4)
		MeshUtil.add_box(st, Vector3(0, 0, 0.35), Vector3(0.24, 0.16, 0.9), c))
	_arrow.material_override = MeshUtil.indoor_material()
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_arrow)

func _go_to(i: int) -> void:
	_spot = i
	_still = 0.0
	if _mark: _mark.queue_free()
	_mark = null
	if i >= _spots.size(): return
	_mark = Goal.new(_spots[i][1], Color(1.0, 0.80, 0.18, 0.8) if on.id != "rings" else Color(0.30, 0.90, 1.0, 0.85), on.id == "rings")
	add_child(_mark)
	_mark.position = _spots[i][0] + (Vector3(0, 0.25, 0) if on.id != "rings" else Vector3.ZERO)
	if on.id == "rings":
		var from: Vector3 = _spots[i - 1][0] if i > 0 else scene.hero.global_position
		var to: Vector3 = _spots[i + 1][0] if i + 1 < _spots.size() else _spots[i][0] * 2.0 - from
		_mark.rotation.y = atan2((to - from).x, (to - from).z)

## Stands (nearly) still in the ring with the right vehicle?
func _arrived(dt: float) -> bool:
	if _spot >= _spots.size(): return false
	var h: Hero = scene.hero
	var p := h.global_position - Vector3(_spots[_spot][0])
	var here: bool = h.state == Hero.RIDE and h.car and h.car.kind == on.ride and Vector2(p.x, p.z).length() < _spots[_spot][1] and absf(h.car.speed) < 1.6
	_still = _still + dt if here else 0.0
	return _still > 0.7

# ---------------------------------------------------------------- the missions

func _set_metro() -> void: pass
func _see_metro(_dt: float) -> void:
	if scene.metro.breached:
		now = 1
		if scene.quiet(): finish(true)

func _set_fountain() -> void:
	goal = 4
	for w: WaterMain in scene.waters: w.burst.connect(func(_p: Vector3): now += 1)
func _see_fountain(_dt: float) -> void:
	if now >= goal: finish(true)

func _set_balloon() -> void: goal = 10
func _see_balloon(_dt: float) -> void:
	now = scene.pranks.wet
	if now >= goal: finish(true)

func _set_treasure() -> void:
	goal = 3
	var c: Vector3 = on.hero
	var free := []
	for k in 160:
		var a := k * 2.4
		var p := c + Vector3(cos(a), 0, sin(a)) * (7.0 + sqrt(k) * 1.5)
		if City.ground_kind(p) == 2 and City.building_at(p.x, p.z, 4.0) == null and City.park_trees.all(func(t): return Vector2(t.x - p.x, t.z - p.z).length() > 4.5) and scene.scenery.items.all(func(i): return Vector2(i.at.x - p.x, i.at.z - p.z).length() > 2.6) and free.all(func(q): return q.distance_to(p) > 11.0):
			free.append(p)
			if free.size() == goal: break
	for p: Vector3 in free:
		var chest := MeshInstance3D.new()
		chest.mesh = MeshUtil.cached("treasure", func(st: SurfaceTool):
			var wood := Color(0.55, 0.33, 0.16)
			var gold := Color(1.0, 0.80, 0.22)
			MeshUtil.add_box(st, Vector3(0, 0.30, 0), Vector3(1.3, 0.6, 0.8), wood)
			MeshUtil.add_box(st, Vector3(0, 0.72, 0), Vector3(1.34, 0.26, 0.84), wood.lightened(0.12))
			for x: float in [-0.5, 0.5]: MeshUtil.add_box(st, Vector3(x, 0.44, 0), Vector3(0.12, 0.92, 0.88), gold)
			MeshUtil.add_box(st, Vector3(0, 0.56, -0.43), Vector3(0.24, 0.26, 0.06), gold))
		chest.material_override = MeshUtil.material()
		add_child(chest)
		chest.position = p + Vector3(0, -3.6, 0)
		var cross := MeshInstance3D.new()
		cross.mesh = MeshUtil.cached("cross_mark", func(st: SurfaceTool):
			for a: float in [PI * 0.25, -PI * 0.25]: MeshUtil.add_box(st, Vector3(0, 0.09, 0), Vector3(3.0, 0.08, 0.5), Color(0.92, 0.16, 0.14, 0.0), Basis(Vector3.UP, a)))
		cross.material_override = MeshUtil.indoor_material()
		add_child(cross)
		cross.position = p
		_chests.append([chest, cross])
func _see_treasure(_dt: float) -> void:
	for q in _chests:
		var at: Vector3 = q[0].position
		if q[1].visible and not scene.terrain.solid_at(at + Vector3(0, 2.8, 0)): q[1].visible = false
		if q[0].visible and not scene.terrain.solid_at(at + Vector3(0, 0.6, 0)):
			q[0].visible = false
			q[1].visible = false
			now += 1
			scene.sfx.play("sparkle", at, 2.0, 1.0, 0.0)
			scene.events.burst(at + Vector3(0, 1.5, 0), Vector3.UP, 40)
			told.emit(Lang.t("Treasure!"))
	if now >= goal: finish(true)

func _set_dark() -> void: goal = 32
func _see_dark(_dt: float) -> void:
	var n := 0
	for x in range(1, 9):
		for y in range(1, 9): n += 1 if scene._dark.get_pixel(x, y).r < 0.5 else 0
	now = n
	if now >= goal: finish(true)

const RINGS := [Vector3(68, 18, 96), Vector3(68, 26, 34), Vector3(68, 32, -34), Vector3(98, 38, -68), Vector3(136, 42, -100), Vector3(136, 40, -164), Vector3(98, 34, -204), Vector3(34, 34, -204), Vector3(0, 30, -164), Vector3(0, 24, -96)]
func _set_rings() -> void:
	goal = RINGS.size()
	for r in RINGS: _spots.append([r, 7.0])
	_go_to.call_deferred(0)
func _see_rings(_dt: float) -> void:
	if scene.hero.global_position.distance_to(_spots[_spot][0]) < 7.2:
		now += 1
		scene.sfx.play("sparkle", scene.hero.global_position, 0.0, 0.8 + now * 0.05, 0.0)
		if now >= goal: finish(true)
		else: _go_to(_spot + 1)

func _set_ambulance() -> void:
	goal = 2
	var home := {}
	for st in City.stations:
		if st.kind == "hospital" and st.at.x > 0.0: home = st
	on = on.duplicate()
	var road := _road_by(home.at + home.out * 10.0)
	on.hero = road
	for p: Vector3 in [Vector3(34, 0, 136), Vector3(102, 0, 0)]:
		_spots.append([p, 6.5])
		_spots.append([road, 7.5])
	_go_to(0)
	_guest = scene.people.hire(1)[0]
	_wait_at(_spots[0][0])
## The nearest point in the middle of a road.
static func _road_by(p: Vector3) -> Vector3:
	var c := City.crossing_at(p)
	return Vector3(c.x, 0, p.z) if absf(c.x - p.x) < absf(c.z - p.z) else Vector3(p.x, 0, c.z)
func _wait_at(p: Vector3) -> void:
	var c := City.crossing_at(p)
	var side := Vector3(0, 0, 7.4) if absf(c.z - p.z) < absf(c.x - p.x) else Vector3(7.4, 0, 0)
	_guest.pos = p + side
	_guest.floor_y = 0.15
	_guest.goal = _guest.pos
	_guest.look = p
	_guest.act = "wave"
	_guest.state = People.DUTY
	_guest.time = 0.0
	_guest.node.visible = true
func _see_ambulance(dt: float) -> void:
	if _guest.node.visible and _guest.act == "": _guest.act = "wave"
	if not _arrived(dt): return
	scene.sfx.play("door_chime", scene.hero.global_position, -4.0, 1.2, 0.0)
	if _spot % 2 == 0:
		_guest.node.visible = false
		_guest.state = People.IDLE
		told.emit(Lang.t("Aboard! Now to hospital"))
	else:
		now += 1
		told.emit(Lang.t("In good hands"))
		if now >= goal:
			finish(true)
			return
		_wait_at(_spots[_spot + 1][0])
	_go_to(_spot + 1)

func _set_tower() -> void: _choose(City.nearest(Vector3(15.2, 0, -15.2)))
func _see_tower(_dt: float) -> void:
	if _down() < 0.45: finish(true)

func _choose(b: City.Building) -> void:
	_house = b
	_high = b.size().y
	_mark = Goal.new(maxf(b.size().x, b.size().z) * 0.5 + 2.6, Color(1.0, 0.45, 0.15, 0.85))
	add_child(_mark)
	_mark.position = Vector3(b.pos.x, 0.35, b.pos.z)
	_mark.lift = b.size().y + 3.0
	_mark.tip.scale = Vector3.ONE * 2.0
## How much of its height still stands (1: all of it).
func _down() -> float:
	if not scene.buildings.real.has(_house): return 1.0
	var s: Structure = scene.buildings.real[_house]
	var top := 0.0
	for p in s.pieces:
		if is_instance_valid(p) and not p.released: top = maxf(top, p.global_position.y)
	return top / _high

## A house with room around it.
func _set_neat() -> void:
	var best: City.Building
	var room := 0.0
	for b in City.buildings.slice(0, City.in_town_count):
		if b.floors < 3 or b.floors > 6 or b.works not in [Works.RC, Works.PRECAST, Works.BRICK] or City.stations.any(func(s): return s.b == b): continue
		var gap := 60.0
		for o in City.buildings_near(b.pos, 60.0):
			if o != b:
				var d: Vector3 = (b.pos - o.pos).abs() - (b.size() + o.size()) * 0.5
				gap = minf(gap, maxf(d.x, d.z))
		if gap > room:
			room = gap
			best = b
	_choose(best)
	scene.target = best.pos
	scene.dist = 60.0
	scene.pitch = deg_to_rad(-38.0)
func _hurt_others() -> int:
	var n := 0
	for b in scene.buildings.real:
		if b != _house and scene.buildings.real[b].broken_count > 4: n += 1
	return n
func _see_neat(_dt: float) -> void:
	if _hurt_others() > 2: finish(false)
	elif _down() < 0.45 and scene.quiet():
		_still += _dt
		if _still > 4.0: finish(true)      # what falls may still hit somebody

func _set_lava() -> void: pass
func _see_lava(_dt: float) -> void:
	if not scene._lavas.is_empty(): finish(true)

func _set_beast() -> void:
	goal = 2
	var l = scene.depths.lairs[0]
	var g := City.height(l.at.x, l.at.z)
	_mark = Goal.new(9.0, Color(1.0, 0.45, 0.15, 0.85))
	add_child(_mark)
	_mark.position = Vector3(l.at.x, g + 0.4, l.at.z)
	scene.target = Vector3(l.at.x, g, l.at.z)
	scene.dist = 85.0
	scene.pitch = deg_to_rad(-45.0)
	scene.depths.woken.connect(func(b: Beast):
		now = 1
		_mark.visible = false
		b.beaten.connect(func(_b): 
			now = 2
			finish(true)))
func _see_beast(_dt: float) -> void: pass

# ---------------------------------------------------------------- the bridge

const GIRDER := Vector3(1.5, 0.75, 6.2)
func _set_bridge() -> void:
	goal = 3
	var yard := {}
	for st in City.stations:
		if st.kind == "works": yard = st
	var load_at := _road_by(yard.at + yard.out * 10.0)
	on = on.duplicate()
	on.hero = load_at
	var h: Highway = scene.highway
	h.hold = true
	var gone := PackedInt32Array()
	for i in h.spans.size():
		if absf(h.spans[i].a.x - Highway.X) < 1.0 and h.spans[i].a.z > -48.0 and gone.size() < goal: gone.append(i)
	h.resume(gone)
	var mid: Vector3 = (h.spans[gone[0]].a + h.spans[gone[2]].b) * 0.5
	var site := Vector3(City.EDGE, 0, mid.z)      # on the ring road beside it
	for k in goal:
		_spots.append([load_at, 7.5])
		_spots.append([site, 7.5])
	_go_to(0)
func _bed() -> void:
	_load = MeshInstance3D.new()
	_load.mesh = MeshUtil.cached("girder", func(st: SurfaceTool):
		var c := Color(0.95, 0.52, 0.14)
		MeshUtil.add_box(st, Vector3(0, 0, 0), Vector3(0.24, GIRDER.y, GIRDER.z), c)
		for y: float in [-1.0, 1.0]: MeshUtil.add_box(st, Vector3(0, y * GIRDER.y * 0.5, 0), Vector3(GIRDER.x, 0.14, GIRDER.z), c.lightened(0.08))
		for k in 5: MeshUtil.add_box(st, Vector3(0, 0, -2.6 + k * 1.3), Vector3(GIRDER.x * 0.9, GIRDER.y, 0.10), c.darkened(0.12)))
	_load.material_override = MeshUtil.material()
	_load.position = Vector3(0, 1.72, 1.35)
	_load.visible = false
	if scene.hero.car: scene.hero.car.body.add_child(_load)
func _see_bridge(dt: float) -> void:
	now = scene.highway.mended
	if now >= goal:
		finish(true)
		return
	if not is_instance_valid(_load) or not _arrived(dt): return
	var b: RigidBody3D = scene.hero.car.body
	if _spot % 2 == 0:
		_load.visible = true
		b.mass += 6.0            # one feels it
		scene.sfx.play("metal_clang" if scene.sfx.has("metal_clang") else "debris_fall", b.global_position, -2.0, 0.9, 0.0)
		told.emit(Lang.t("Girder loaded: to the bridge!"))
	else:
		_load.visible = false
		b.mass -= 6.0
		scene.highway.raise_next()
		told.emit(Lang.t("Up it goes!"))
	_go_to(_spot + 1)
