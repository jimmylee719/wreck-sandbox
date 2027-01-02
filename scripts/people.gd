class_name People
extends Node3D
## People on the pavements round the place the player looks at (the rest of the district is too far away to
## see them; they turn up as the camera moves on). They walk, wait for their green and use the zebra crossings.
## Every one has somewhere to go (CityLife): they come out of a front door, walk there and go in.
## When something blows up they run for it; close ones are bowled over by the blast (or by falling
## debris), then get up again and run. Nobody bleeds and nobody dies. Some take the train: up the stairs, wait
## on the platform, in through the doors, and out again somewhere else.

signal fright(at: Vector3, r: float)      # something terrible walks about
signal scream(pos: Vector3)
signal splash(pos: Vector3)
signal saved(p: Person)          # out of a place no helicopter gets to: straight to the hospital

const PAVE := 7.3                # middle of the pavement, from the middle of the street
const NEAR := 105.0              # they live this close to where the player looks
const GONE := 105.0              # from the blast: far enough to be out of the story
const TOTAL := 190               # at the busiest time of day
const IDLERS := 46               # and so many more where there are parks, terraces and bus stops
const RIDERS := 56               # so many start out on the trains
const UNDER := 85                # and so many more are kept for the metro station one can look into

enum { WALK, WAIT, REACT, RUN, FLY, RISE, STUCK, AWAY, ROUTE, PLATFORM, ABOARD, LANE, SWIM, DUTY, HURT, CARRIED, CLIMB, IDLE, WATCH, GRAB, PLAY, HERO }      # HERO: the player's child (hero.gd moves it)

class Person:
	var node: MeshInstance3D
	var body: RigidBody3D        # only while it is thrown about
	var state := 0
	var pos := Vector3.ZERO
	var goal := Vector3.ZERO     # without the personal offset
	var corner := Vector3.ZERO   # the street corner they come from
	var off := Vector3.ZERO
	var dir := Vector3.FORWARD
	var speed := 1.4
	var swing := 0.0             # as it is drawn just now
	var arms := 0.0
	var lean := 0.0
	var goes := false            # took a step in this tick
	var stays := 1.0             # 1: moves its feet on the spot
	var loose := [0.0, 0.0, 0.0, 0.0]      # arms and legs in the air (limp)
	var phase := 0.0
	var time := 0.0
	var floor_y := 0.0
	var fear := Vector3.ZERO     # what they run from
	var crossing := false        # on the road
	var up := Basis.IDENTITY     # orientation when they start to get up
	var route: Array[Vector3] = []      # places to walk to one after another (up and down stairs too)
	var aim := ""                # "wait", "board" or "out": what comes at the end of the route
	var st: Railway.Station
	var train: Railway.Train
	var asked: Railway.Station   # has already thought about taking the train here
	var hurry := false
	var dest := -1               # number of the building they are going to
	var gate: Railway.Station    # ... or first to this station
	var road: Land.Road          # out in the country: along this road,
	var along := Vector3.ZERO    # x: metres, y: which way, z: which side of it
	var field: Rect2             # or at work in this field
	var fun := -1                # at the funfair: what they are at (Park.FUN)
	var tries := 0
	var duty := false            # a firefighter, a policeman, a paramedic... (Response gives the orders)
	var harm := false            # will not get up by himself
	var high := 0.0              # the highest point of the flight
	var joke := 0.0              # seconds it still laughs, hops or dances (mischief.gd)
	var joke_kind := ""
	var joke_long := 0.0
	var act := ""                # what they do once they are where they were sent
	var look := Vector3.INF      # facing this
	var run := false
	var claimed := false         # somebody is on the way to help
	var spot: Daily.Spot         # sits, plays, buys something there
	var jog := false             # out for a run
	var dog := false             # has one along
	var well: Node3D             # just out of hospital: a bandage and a balloon
	func on_ground() -> bool:
		return state not in [4, 7, 10, 12, 15, 16, 17] and floor_y < 3.5 and floor_y > -1.5

var life: CityLife
var buildings: Buildings
var railway: Railway
var metro: Metro
var stations: Array[Railway.Station] = []      # of both
var wanted := TOTAL              # so many are out at this time of day
var out := 0                     # and so many are
var entered := 0                 # have gone in at a door / come out of one
var left_home := 0
var traffic: Traffic
var park: Park
var daily: Daily
var pranks: Mischief
var terrain: DigTerrain
var focus := Vector3.ZERO        # where the player looks
var list: Array[Person] = []
var last_blast := -99.0
var last_at := Vector3.INF
var clock := 0.0
var _tick := 0
var _mesh: ArrayMesh
var _ray := PhysicsRayQueryParameters3D.new()

func setup() -> void:
	_mesh = _build()
	stations.append_array(railway.stations)
	stations.append_array(metro.stops)
	var trains: Array[Railway.Train] = railway.trains.duplicate()
	trains.append_array(metro.trains)
	_count()
	for i in TOTAL + IDLERS + RIDERS + UNDER:
		var p := Person.new()
		p.node = MeshInstance3D.new()
		p.node.mesh = _mesh
		p.node.scale = Vector3.ONE * randf_range(1.02, 1.2)
		add_child(p.node)
		p.node.set_instance_shader_parameter("shirt", Color.from_hsv(randf(), randf_range(0.25, 0.85), randf_range(0.55, 0.95)))
		p.node.set_instance_shader_parameter("trousers", Color.from_hsv(randf_range(0.55, 0.7), randf_range(0.1, 0.5), randf_range(0.18, 0.6)))
		p.node.set_instance_shader_parameter("skin", Color(0.95, 0.76, 0.62).lerp(Color(0.38, 0.24, 0.17), randf()))
		p.node.set_instance_shader_parameter("hair", [Color(0.12, 0.09, 0.08), Color(0.35, 0.2, 0.1), Color(0.75, 0.58, 0.3), Color(0.6, 0.6, 0.6)].pick_random())
		p.off = Vector3(randf_range(-0.55, 0.45), 0, randf_range(-0.55, 0.45))
		p.speed = randf_range(1.15, 1.75)
		p.phase = randf() * TAU
		list.append(p)
		if i < RIDERS:
			_hide_in(p, trains[i % trains.size()])
		elif out < wanted and _arrive(p, 0.0):
			out += 1
		else:
			_leave(p)
	railway.opened.connect(_exchange)
	metro.opened.connect(_exchange)
	railway.derailed.connect(_spill)

static func _build() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var part := func(limb: float, joint: float, id: int, c: Vector3, s: Vector3, low := 0.0):
		st.set_uv(Vector2(limb, joint))
		st.set_uv2(Vector2(id, low))      # low: below the knee or the elbow
		MeshUtil.add_box(st, c, s, Color.WHITE)
	for x: float in [-1.0, 1.0]:
		part.call(x, 0.78, 2, Vector3(x * 0.11, 0.60, 0), Vector3(0.175, 0.42, 0.195))
		part.call(x, 0.78, 2, Vector3(x * 0.11, 0.26, 0), Vector3(0.155, 0.40, 0.175), 1.0)
		part.call(x, 0.78, 4, Vector3(x * 0.11, 0.05, -0.04), Vector3(0.18, 0.10, 0.30), 2.0)
		part.call(x * 2.0, 1.32, 1, Vector3(x * 0.30, 1.19, 0), Vector3(0.135, 0.32, 0.165))
		part.call(x * 2.0, 1.32, 1, Vector3(x * 0.30, 1.00, 0), Vector3(0.12, 0.13, 0.15), 1.0)
		part.call(x * 2.0, 1.32, 0, Vector3(x * 0.30, 0.83, 0), Vector3(0.105, 0.25, 0.125), 1.0)
	part.call(0.0, 0.0, 1, Vector3(0, 1.08, 0), Vector3(0.44, 0.60, 0.25))
	part.call(0.0, 0.0, 0, Vector3(0, 1.53, 0), Vector3(0.27, 0.28, 0.27))
	part.call(0.0, 0.0, 3, Vector3(0, 1.67, 0.03), Vector3(0.30, 0.12, 0.30))
	part.call(0.0, 0.0, 3, Vector3(0, 1.57, 0.13), Vector3(0.30, 0.22, 0.09))
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/person.gdshader")
	st.set_material(m)
	return st.commit()

## The street corner in the quadrant of a crossing that `p` is in.
static func corner_of(p: Vector3) -> Vector3:
	var at := City.crossing_at(p)
	return at + Vector3(PAVE if p.x > at.x else -PAVE, 0, PAVE if p.z > at.z else -PAVE)

## The next street corner along the pavement in direction `d`, or the same one if the town ends there.
static func _along(corner: Vector3, d: Vector3) -> Vector3:
	var next := corner + d * (City.BLOCK - PAVE * 2.0)
	return next if City.is_crossing(City.crossing_at(corner) + d * City.BLOCK) else corner

## The two ways along the pavement (away from the crossing) from a street corner.
static func _arms(corner: Vector3) -> Array:
	var at := City.crossing_at(corner)
	return [Vector3(signf(corner.x - at.x), 0, 0), Vector3(0, 0, signf(corner.z - at.z))]

static func _outside(p: Vector3) -> bool:
	return maxf(absf(p.x), absf(p.z)) > City.EDGE + 30.0

## Comes into the picture beside a country road, or in a field.
func _stroll(p: Person, far: float) -> bool:
	p.st = null
	p.gate = null
	p.dest = -1
	p.crossing = false
	p.field = Rect2()
	p.road = null
	var here := Vector2(focus.x, focus.z)
	if randf() < 0.3 and life.night() < 0.5:
		var near := Land.fields.filter(func(f): return f[1] != Land.LAWN and f[0].get_center().distance_to(here) < NEAR)
		if not near.is_empty():
			p.field = near.pick_random()[0].grow(-3.0)
			p.goal = _in_field(p)
			p.pos = _in_field(p)
	if p.field.size == Vector2.ZERO:
		var near := []
		for r in Land.roads:
			for i in range(1, r.pts.size() - 1, 3):
				var d := r.pts[i].distance_to(here)
				if d < NEAR and d > far * 0.8:
					near.append([r, r.len * i / (r.pts.size() - 1)])
		if near.is_empty():
			return false
		var w: Array = near.pick_random()
		p.road = w[0]
		p.along = Vector3(w[1], [1.0, -1.0].pick_random(), [1.0, -1.0].pick_random())
		if not _verge(p, p.along.x):
			return false
		p.pos = p.goal
		p.along.x += p.along.y * 6.0
		_verge(p, p.along.x)
	if _inside(p.pos):
		return false
	p.floor_y = City.height(p.pos.x, p.pos.z)
	p.state = LANE
	p.time = 0.0
	p.node.visible = true
	p.dir = (p.goal - p.pos).normalized() if p.goal != p.pos else Vector3.FORWARD
	p.node.position = p.pos + Vector3(0, p.floor_y, 0)
	_show(p, 0.0, 0.0)
	p.node.reset_physics_interpolation()
	return true

static func _in_field(p: Person) -> Vector3:
	return Vector3(randf_range(p.field.position.x, p.field.end.x), 0, randf_range(p.field.position.y, p.field.end.y))

## The next place on the verge of the road. False: the road ends, or a bridge begins.
func _verge(p: Person, s: float) -> bool:
	if s < 9.0 or s > p.road.len - 9.0:
		return false
	for b in p.road.bridges:
		if s > b[0] - 9.0 and s < b[1] + 9.0:
			return false
	var a := p.road.at(s - 1.0)
	var b := p.road.at(s + 1.0)
	var q := p.road.at(s) + (b - a).cross(Vector3.UP).normalized() * p.along.z * 4.75
	p.goal = Vector3(q.x, 0, q.z)
	return true

func _along_lane(p: Person, dt: float, think: bool) -> void:
	if p.field.size != Vector2.ZERO:      # a few steps, then bent over the plants for a while
		if p.pos.distance_to(p.goal) < 0.5:
			if p.time > 6.0:
				p.goal = _in_field(p) if randf() < 0.2 else p.pos + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
				p.goal = p.goal.clamp(Vector3(p.field.position.x, 0, p.field.position.y), Vector3(p.field.end.x, 0, p.field.end.y))
				p.time = 0.0
			_show(p, 0.0, 0.35 + 0.35 * sin(p.time * 3.0))
			return
	elif p.pos.distance_to(p.goal) < 0.4:
		p.along.x += p.along.y * 6.0
		if not _verge(p, p.along.x):
			p.along.y = -p.along.y
			p.along.x += p.along.y * 12.0
			if not _verge(p, p.along.x):
				_leave(p)
				return
	p.dir = (p.goal - p.pos).normalized()
	if think:
		var g := _ground(p, p.pos + p.dir * 0.6)
		if g == 2:
			return
		if g == 1:
			if not _steer(p, p.dir):
				return
			p.pos += p.dir * 0.3
			if randf() < 0.1:
				_leave(p)
				return
	_step(p, p.speed, dt, 0.55, 0.0)

## Comes into the picture on some pavement, at least `far` metres from where the player looks.
func _arrive(p: Person, far: float) -> bool:
	p.jog = false
	if Park.near(focus) and randf() < 0.85 and _visit(p, far):
		return true
	if far == 0.0 and not _outside(focus) and randf() < 0.42 and daily.place(p):
		return true
	if _outside(focus):
		return _stroll(p, far)
	if (railway.service or metro.service) and randf() < 0.05 + 0.12 * life.busy(CityLife.RAIL) and _wait_somewhere(p, far):
		return true
	if far > 0.0 and randf() < 0.8:
		return _come_out(p)
	var a := randf() * TAU
	var q := focus + Vector3(cos(a), 0, sin(a)) * sqrt(randf_range(far * far, NEAR * NEAR))
	if maxf(absf(q.x), absf(q.z)) > City.EDGE + PAVE:      # grass and sea: that part of the crowd stays away
		return false
	p.corner = corner_of(q)
	var arm: Vector3 = _arms(p.corner).pick_random()
	p.goal = _along(p.corner, arm)
	if p.goal == p.corner:
		return false
	p.pos = p.corner.lerp(p.goal, randf()) + p.off
	if p.pos.distance_to(focus) < far:
		return false
	p.pos = Metro.sidestep(Railway.sidestep(p.pos, (p.off.x + 0.55) * 0.6))
	p.floor_y = 0.0
	p.crossing = false
	p.state = WALK
	p.gate = null
	p.jog = randf() < (0.16 if life.hour > 5.0 and life.hour < 8.5 or life.hour > 17.5 and life.hour < 21.0 else 0.03)
	p.dest = life.place_near(p.pos)
	_set_off(p)
	p.node.visible = true
	p.dir = (p.goal - p.pos).normalized()
	_show(p, 0.0, 0.0)
	p.node.reset_physics_interpolation()
	return true

## Can somebody still go in there?
func _stands(b: int) -> bool:
	var c := City.buildings[b]
	return c.out != Vector3.ZERO and not buildings.site.has(c) and (not buildings.real.has(c) or Buildings.unhurt(buildings.real[c]))

func _count() -> void:
	wanted = roundi(TOTAL * lerpf(0.02, 1.0, life.crowd()) * ((0.85 if Park.near(focus, 50.0) and life.fair() else 0.24) if _outside(focus) else 1.0))
	if not _outside(focus):
		wanted += roundi(IDLERS * minf(life.crowd() * 1.6 + 0.1, 1.0) * (1.0 - life.night() * 0.6))
	out = list.reduce(func(n, p): return n + (0 if p.duty or p.state in [AWAY, ABOARD, HURT, CARRIED, IDLE] or p.floor_y < -3.0 else 1), 0)

## Nobody sees the people in a closed station, so there are none. Once one can look in, they have been there all along.
func fill(h: Metro.Hall) -> void:
	if h.breached or h.stops.is_empty() or not metro.service:
		return
	var below := list.reduce(func(n, p): return n + (1 if p.st is Metro.Stop and p.state != ABOARD and (p.st as Metro.Stop).hall == h and p.floor_y < -3.0 else 0), 0) as int
	var want := int(UNDER * clampf(0.25 + life.crowd() * 0.7, 0.0, 0.9))
	for p in list:
		if below >= want:
			return
		if p.state != AWAY:
			continue
		below += 1
		var s: Metro.Stop = h.stops.pick_random()
		p.st = s
		p.hurry = false
		p.crossing = false
		p.dest = -1
		p.gate = null
		p.time = 0.0
		var u := randf()
		if u < 0.40:             # at a counter
			p.route = s.way_shop()
			_be_at(p, p.route[-1])
			_done_shopping(p)
		elif u < 0.65 and s.on:  # waiting
			_be_at(p, s.place())
			p.aim = "wait"
			p.state = PLATFORM
			p.dir = s.to_train()
		else:                    # on the way somewhere
			var way := s.way_out() if u < 0.8 else s.way_up()
			p.aim = "out" if u < 0.8 else "wait"
			var i := randi_range(2, way.size() - 3)
			_be_at(p, way[i].lerp(way[i + 1], randf()))
			p.route = way.slice(i + 1)
			p.route.append(s.gate() if u < 0.8 else s.place())
			p.state = ROUTE

func _be_at(p: Person, at: Vector3) -> void:
	p.pos = Vector3(at.x, 0, at.z)
	p.floor_y = at.y
	p.node.visible = true
	p.node.position = at
	p.node.reset_physics_interpolation()

## The station is closed over again: they go on without being drawn.
func forget(h: Metro.Hall) -> void:
	for p in list:
		if p.st is Metro.Stop and (p.st as Metro.Stop).hall == h and p.floor_y < -1.0 and p.state in [ROUTE, PLATFORM]:
			_leave(p)

## Comes out of a front door near the player and sets off.
func _come_out(p: Person) -> bool:
	var near := City.buildings_near(focus, 85.0)
	if near.is_empty():
		return false
	for i in 14:
		var b: City.Building = near.pick_random()
		if not _stands(b.seed - 1):
			continue
		var t = life.trip_from(b.seed - 1)
		if t == null or t.z == CityLife.CAR:      # nobody goes out now, or they drive out of the car park
			continue
		p.gate = _nearest_gate(b.door) if t.z == CityLife.RAIL else null
		p.dest = t.y if City.buildings[t.y].out != Vector3.ZERO and t.y < City.in_town_count else life.place_near(b.door)
		p.pos = b.door - b.out * 0.45
		p.floor_y = 0.0
		p.dir = b.out
		p.st = null
		p.aim = "street"
		p.hurry = false
		p.crossing = false
		p.time = 0.0
		p.route = [b.door + b.out * 1.2, City.doorstep(b) + p.off * 0.6] as Array[Vector3]
		p.state = ROUTE
		p.node.visible = true
		p.node.position = p.pos
		_show(p, 0.0, 0.0)
		p.node.reset_physics_interpolation()
		left_home += 1
		return true
	return false

func _nearest_gate(q: Vector3) -> Railway.Station:
	var best: Railway.Station
	for st in stations:
		if st.usable() and st.on and not st.line.broken and (best == null or st.gate().distance_to(q) < best.gate().distance_to(q)):
			best = st
	return best

## Where they have to be on the pavement: the station's stairs, or the front door they want to go in at.
func _target(p: Person) -> Vector3:
	return p.gate.gate() if p.gate else City.doorstep(City.buildings[p.dest])

## The two street corners at the ends of the piece of pavement `q` lies on.
static func _ends(q: Vector3) -> Array[Vector3]:
	var c := corner_of(q)
	var arms := _arms(c)
	var arm: Vector3 = arms[0] if (q - c).dot(arms[0]) > (q - c).dot(arms[1]) else arms[1]
	return [c, _along(c, arm)]

static func _walk_to(a: Vector3, ends: Array[Vector3]) -> float:
	return minf(absf(a.x - ends[0].x) + absf(a.z - ends[0].z), absf(a.x - ends[1].x) + absf(a.z - ends[1].z))

## From the middle of a pavement: which way first?
func _set_off(p: Person) -> void:
	var here := _ends(p.pos)
	var first := randi() % 2
	if p.dest >= 0 or p.gate:
		var q := _target(p)
		var there := _ends(q)
		if _walk_to(here[0], there) < 0.5 and _walk_to(here[1], there) < 0.5:      # on this very pavement
			first = 0 if (here[0] - here[1]).dot(q - p.pos) > 0.0 else 1
		else:
			first = 0 if _walk_to(here[0], there) <= _walk_to(here[1], there) else 1
	p.goal = here[first]
	p.corner = here[1 - first]

func _next(p: Person) -> void:
	p.crossing = false
	p.corner = p.goal
	var arms := _arms(p.corner)
	if p.dest >= 0 and not _stands(p.dest):
		p.dest = -1
	if p.dest < 0 or (out > wanted * 1.15 + 3.0 and randf() < 0.5):      # it is getting late: in at the nearest door
		p.dest = life.place_near(p.corner, 95.0 if p.dest < 0 else 45.0)
	if p.dest >= 0 or p.gate:
		var ends := _ends(_target(p))
		var here := _walk_to(p.corner, ends)
		if here < 0.5:
			p.goal = ends[1] if p.corner.distance_to(ends[0]) < 0.5 else ends[0]
			if p.goal != p.corner:
				return
		var ways := []
		for i in 4:
			var to: Vector3 = _along(p.corner, arms[i]) if i < 2 else p.corner - arms[i % 2] * PAVE * 2.0
			if to != p.corner and _walk_to(to, ends) < here - 1.0:
				ways.append([to, i])
		if not ways.is_empty():
			var w: Array = ways.pick_random()
			p.goal = w[0]
			if w[1] >= 2:
				p.state = WAIT
			return
	var way := randi() % 4
	if way < 2:                  # along the block
		p.goal = _along(p.corner, arms[way])
	if way >= 2 or p.goal == p.corner:      # across the street
		p.goal = p.corner - arms[way % 2] * PAVE * 2.0
		p.state = WAIT

# ---------------------------------------------------------------- every tick

var _was := Vector3.ZERO         # where the player looked a moment ago

func _physics_process(dt: float) -> void:
	clock += dt
	_tick += 1
	_was = _was.lerp(focus, 0.02)
	if _tick % 30 == 0:
		_count()
		for h in metro.halls:
			if h.shown:
				fill(h)
		for st in stations:
			st.waiting = 0
		for p in list:
			if p.st and (p.state == PLATFORM or (p.state == ROUTE and p.aim in ["wait", "shop"])):
				p.st.waiting += 1
	for i in list.size():
		var p := list[i]
		p.time += dt
		var think := (_tick + i) % 4 == 0
		if p.well and (p.state in [AWAY, ABOARD, IDLE, FLY] or p.time > 90.0 and p.state == WALK and p.pos.distance_to(focus) > 70.0):
			p.well.queue_free()
			p.well = null
		if p.spot and p.state != PLAY:
			if p.spot.kid and p.state != AWAY:
				pass             # a child stays small
			else:
				p.node.scale = Vector3.ONE * randf_range(1.02, 1.2)
			daily.leave(p)
		if think and not p.duty and p.state not in [AWAY, FLY, ABOARD, CARRIED, IDLE] and p.pos.distance_squared_to(focus) > 140.0 * 140.0:
			_leave(p)            # the player has moved on
			p.time = 0.0
		if p.joke > 0.0:
			if p.duty or p.body or p.crossing or p.state not in [WALK, WAIT, PLAY, LANE] or clock - last_blast < 4.0:
				p.joke = 0.0
			else:
				pranks.play(p, dt)
				continue
		match p.state:
			WALK:
				var to := p.goal + p.off - p.pos
				to.y = 0.0
				if to.length() < 0.35:
					_next(p)
					_show(p, 0.0, 0.0)
					continue
				p.dir = to.normalized()
				var v := p.speed * (2.1 if p.jog else (1.35 if p.crossing else 1.0))
				if think:
					var g := _ground(p, p.pos + p.dir * 0.6)
					if g == 2:
						continue
					if g == 1:
						if p.crossing or not _onto_pavement(p):
							_turn_back(p)
						_show(p, 0.0, 0.0)
						continue
				_step(p, v, dt, 0.95 if p.jog else 0.55, 0.0)
				p.pos = Metro.sidestep(Railway.sidestep(p.pos, (p.off.x + 0.55) * 0.6))
				if think and not p.crossing:
					_consider(p)
					if p.state == WALK and randf() < 0.05:
						var s := daily.free_near(p.pos, 44.0)
						if s:
							daily.take(p, s, false)
							continue
					if out > wanted * 1.15 + 3.0 and randf() < 0.012:      # it is getting late: in at the next door
						var b := life.place_near(p.pos + p.dir * 14.0, 16.0)
						if b >= 0 and City.doorstep(City.buildings[b]).distance_to(p.pos + p.dir * 14.0) < 14.0:
							p.dest = b
							p.gate = null
					if p.state == WALK and p.dest >= 0 and p.gate == null:
						_go_in(p)
			WAIT:
				p.dir = (p.goal - p.corner).normalized()
				if think and traffic.walk(p.dir, City.crossing_at(p.pos)):
					p.state = WALK
					p.crossing = true
				_show(p, 0.0, 0.0)
			REACT:      # freeze for a moment, look at it
				var see := p.fear - p.pos
				see.y = 0.0
				if see.length() > 0.5:
					p.dir = see.normalized()
				_show(p, 0.0, 0.0)
				if p.time > p.speed * 0.3:
					p.state = RUN
					p.time = 0.0
			RUN:
				if (_tick + i) % 6 == 0:
					var away := p.pos - p.fear
					away.y = 0.0
					if not _steer(p, away.normalized()):
						continue
				_step(p, 3.4 + p.speed * 1.4, dt, 1.0, 1.0 if i % 3 == 0 else 0.0)
				if p.pos.distance_to(p.fear) > GONE:
					_leave(p)
				elif p.time > 9.0 + p.speed * 4.0:
					_calm(p)
			FLY:
				_fly(p)
			RISE:
				var k := clampf(p.time / 0.7, 0.0, 1.0)
				var upright := Basis(Vector3.UP, atan2(-p.dir.x, -p.dir.z))
				var b := p.up.slerp(upright, k * k * (3.0 - 2.0 * k))
				p.node.global_transform = Transform3D(b.scaled(Vector3.ONE * p.node.scale.x), p.pos + Vector3(0, p.floor_y + 0.85 * (1.0 - k), 0) - b.y * 0.85 * (1.0 - k))
				if p.harm and not p.duty and p.floor_y > -1.2:
					_lie(p)
				elif k >= 1.0:
					p.time = 0.0
					p.state = RUN if p.floor_y > -1.2 else STUCK
					if p.duty:
						p.state = DUTY
					elif p.harm and p.state == RUN:
						_lie(p)
			STUCK:      # at the bottom of a hole: wave for help
				p.phase += dt * 7.0
				_show(p, 0.0, 1.0)
				if think and _ground(p, p.pos) == 1 and p.state == STUCK:
					_throw(p, Vector3.ZERO)
			DUTY:
				_serve(p, dt, think)
			HURT:                # waits for the ambulance; if none comes they get up again after a while
				if think and _ground(p, p.pos) == 2:
					continue
				if p.time > 120.0 and not p.claimed:
					p.harm = false
					p.up = p.node.global_basis.orthonormalized()
					p.state = RISE
					p.time = 0.0
			WATCH:               # stands at the barrier and looks
				p.dir = Vector3(p.fear.x - p.pos.x, 0, p.fear.z - p.pos.z).normalized()
				_show(p, 0.0, 0.0 if i % 3 else 0.5)      # some of them film it
				if p.time > 22.0:
					p.state = WALK
			PLAY:
				if p.spot == null or not daily.play(p, dt, think):
					_calm(p)
			GRAB:                # after the money
				var to := p.goal - p.pos if p.goal != Vector3.INF else Vector3.ZERO
				to.y = 0.0
				if to.length() < 0.6:
					p.phase += dt * 9.0
					_show(p, 0.2, 0.35 + 0.35 * sin(p.phase))
					continue
				if think:
					p.dir = to.normalized()
					var g := _ground(p, p.pos + p.dir * 0.7)
					if g == 2 or g == 1 and not _steer(p, p.dir):
						continue
				_step(p, 3.0 + p.speed, dt, 1.0, 0.5 if i % 2 else 0.0)
			CLIMB:               # up a rope out of the hole
				var k := clampf(p.time / 3.0, 0.0, 1.0)
				var q := p.look.lerp(p.goal, k)
				p.pos = Vector3(q.x, 0, q.z)
				p.floor_y = q.y
				p.phase += dt * 6.0
				_show(p, 0.4, 0.8)
				if k >= 1.0:
					p.time = 0.0
					p.state = RUN
			ROUTE:
				_follow(p, dt, think)
			SWIM:
				_swim(p, dt)
			LANE:
				_along_lane(p, dt, think)
			PLATFORM:
				if think:
					_on_platform(p)
				_show(p, 0.0, 0.0)
			AWAY:
				if p.time > 0.0 and think and out < wanted and (clock - last_blast > 22.0 or focus.distance_to(p.fear) > 170.0):
					if _arrive(p, 0.0 if focus.distance_to(_was) > 60.0 else 75.0):
						out += 1
					else:
						p.time = -randf_range(0.2, 1.5)
			ABOARD:
				if think and not (metro if p.train is Subway.Train else railway).service and p.train.standing:
					_leave(p)    # last stop

## Somebody lies on the ground, on their back.
func _lie(p: Person) -> void:
	p.state = HURT
	p.time = 0.0
	p.claimed = false
	lay(p, Vector3(p.pos.x, p.floor_y + 0.17, p.pos.z), p.dir)

## Draws somebody lying at `at` (the middle of the body), head towards `d`.
func lay(p: Person, at: Vector3, d: Vector3) -> void:
	var h := Vector3(d.x, 0, d.z).normalized() if Vector2(d.x, d.z).length() > 0.01 else Vector3.FORWARD
	var b := Basis(Vector3.UP.cross(h), h, Vector3.DOWN)      # face up
	p.node.global_transform = Transform3D(b.scaled(Vector3.ONE * p.node.scale.x), at - h * 0.85)
	p.node.set_instance_shader_parameter("pose", Vector4(0, 0, 0, 0))

## Home from the hospital: a white bandage, an arm in a sling and a balloon.
func get_well(p: Person, col: Color) -> void:
	if p.well:
		p.well.queue_free()
	p.well = MeshInstance3D.new()
	(p.well as MeshInstance3D).mesh = MeshUtil.cached("get_well_%s" % col.to_html(), func(st: SurfaceTool):
		var w := Color(0.97, 0.97, 0.95)
		MeshUtil.add_box(st, Vector3(0, 1.60, 0), Vector3(0.32, 0.09, 0.32), w)
		MeshUtil.add_box(st, Vector3(0.24, 1.10, -0.17), Vector3(0.36, 0.16, 0.12), w, Basis(Vector3.BACK, 0.25))
		MeshUtil.add_box(st, Vector3(-0.36, 1.75, -0.05), Vector3(0.02, 1.7, 0.02), w)
		Beast.boulder(st, Transform3D(Basis(), Vector3(-0.36, 2.85, -0.05)), Vector3(0.62, 0.74, 0.62), col, 3, 9)
		MeshUtil.add_box(st, Vector3(-0.36, 2.48, -0.05), Vector3(0.08, 0.07, 0.08), col.darkened(0.2)))
	(p.well as MeshInstance3D).material_override = MeshUtil.material()
	p.node.add_child(p.well)

## `n` people who are not passers-by: they wait until they are sent somewhere.
func hire(n: int) -> Array[Person]:
	var got: Array[Person] = []
	for i in n:
		var p := Person.new()
		p.duty = true
		p.node = MeshInstance3D.new()
		p.node.mesh = _mesh
		p.node.scale = Vector3.ONE * randf_range(1.08, 1.18)
		p.node.visible = false
		add_child(p.node)
		p.node.set_instance_shader_parameter("skin", Color(0.95, 0.76, 0.62).lerp(Color(0.38, 0.24, 0.17), randf()))
		p.speed = randf_range(1.4, 1.7)
		p.phase = randf() * TAU
		p.state = IDLE
		p.pos = Vector3(0, -80, 0)
		list.append(p)
		got.append(p)
	return got

## Goes where he was sent, then does what he is there for.
func _serve(p: Person, dt: float, think: bool) -> void:
	var to := Vector3(p.goal.x - p.pos.x, 0, p.goal.z - p.pos.z)
	if to.length() > 0.45:
		if think or p.dir.dot(to) < 0.0:
			p.dir = to.normalized()
			var g := _ground(p, p.pos + p.dir * 0.7)
			if g == 2 or g == 1 and not _steer(p, p.dir):
				return
		_step(p, p.speed * (2.3 if p.run else 1.0), dt, 0.95 if p.run else 0.55, 0.0)
		return
	if think and _ground(p, p.pos) == 2:
		return
	if p.look != Vector3.INF:
		var d := p.look - p.pos
		d.y = 0.0
		if d.length() > 0.1:
			p.dir = d.normalized()
	p.phase += dt * 5.0
	match p.act:
		"hose", "film": _show(p, 0.0, 0.52)
		"wave": _show(p, 0.0, 0.55 + 0.4 * sin(p.phase * 0.8))
		"work": _show(p, 0.35, 0.3 + 0.25 * sin(p.phase * 1.7))
		"talk": _show(p, 0.0, 0.18 + 0.12 * sin(p.phase * 0.9))
		_: _show(p, 0.0, 0.0)

## How fast the legs go (radians a second) so that the foot on the ground does not slide: person.gdshader has the same numbers.
static func gait(v: float, swing: float, size := 1.1) -> float:
	var run := clampf(swing * 2.0 - 1.1, 0.0, 1.0)
	var stands := lerpf(0.62, 0.38, run) - 0.8 * maxf(swing - 0.95, 0.0)
	return minf(PI * stands * v / maxf(0.60 * swing * (1.0 - 0.35 * run) * size, 0.12), 16.0)

## Nobody holds them: arms and legs hang on their joints and lag behind the body, the wind and the weight pull at them.
## `l`: [leg angle, its speed, arm angle, its speed], changed here. Returns the pose.
static func limp(l: Array, b: Basis, v: Vector3, turn: Vector3, dt: float) -> Vector4:
	var wind := b.inverse() * v
	var spin := b.inverse() * turn
	var hard := clampf(v.length() / 9.0, 0.0, 1.0)
	var legs := clampf(atan2(wind.z, maxf(wind.y, 0.0) + 5.0) * 1.1 - spin.x * 0.10, -0.9, 1.5)
	var arms := clampf(atan2(wind.z, maxf(wind.y, 0.0) + 4.0) - spin.x * 0.12 + clampf(-wind.y * 0.17, 0.0, 2.4), -1.2, 2.7)
	l[1] += ((legs - l[0]) * 60.0 - l[1] * 6.0) * dt
	l[0] += l[1] * dt
	l[3] += ((arms - l[2]) * 45.0 - l[3] * 4.5) * dt
	l[2] += l[3] * dt
	return Vector4(l[0], 0.05 + 0.22 * hard + minf(absf(spin.y) * 0.03, 0.2), l[2], -1.0)

func _step(p: Person, v: float, dt: float, swing: float, arms: float) -> void:
	if daily and not daily.rings.is_empty():
		p.dir = daily.around(p, p.dir)
	p.pos += p.dir * v * dt
	p.phase += gait(v, p.swing, p.node.scale.x) * dt
	p.goes = true
	_show(p, swing, arms)

func _show(p: Person, swing: float, arms: float) -> void:
	var y := lerpf(p.node.position.y, p.floor_y, 0.3)
	var s := p.node.scale.x
	var want := atan2(-p.dir.x, -p.dir.z)
	p.node.position = Vector3(p.pos.x, y, p.pos.z)
	var by := wrapf(want - p.node.rotation.y, -PI, PI)
	p.swing = lerpf(p.swing, swing, 0.14)      # nobody stops from one moment to the next
	p.arms = lerpf(p.arms, arms, 0.2)
	p.lean = lerpf(p.lean, clampf(by * 0.35, -0.16, 0.16) * p.swing, 0.12)      # into the bend
	p.node.rotation = Vector3(clampf((p.swing - swing) * 0.22, -0.16, 0.16), p.node.rotation.y + by * 0.16, p.lean)
	p.node.scale = Vector3.ONE * s
	p.stays = move_toward(p.stays, 0.0 if p.goes else 1.0, 0.12)      # who stands lifts his feet, but puts them down where they were
	p.goes = false
	p.node.set_instance_shader_parameter("pose", Vector4(fposmod(p.phase, TAU * 20.0), p.swing + 4.0 * roundf(p.stays * 50.0), p.arms, 0.0))

## Looks at the ground at `at`: 0 fine, 1 no way through, 2 knocked over by something moving.
func _ground(p: Person, at: Vector3) -> int:
	if _inside(at):
		return 1
	_ray.from = Vector3(at.x, p.floor_y + 2.1, at.z)
	_ray.to = Vector3(at.x, p.floor_y - 1.4, at.z)
	var h := get_world_3d().direct_space_state.intersect_ray(_ray)
	if h.is_empty():
		if not _firm(p.pos + Vector3(0, p.floor_y - 1.0, 0)):      # nothing underfoot any more
			_throw(p, Vector3.ZERO)
			return 2
		return 1
	var b := h.collider as RigidBody3D
	if b and not b.freeze and not b.has_meta("person") and b.linear_velocity.length() > 2.5 and b.mass * b.linear_velocity.length() > 0.6:
		_throw(p, b.linear_velocity * 0.7 + Vector3.UP * 2.0)
		return 2
	if h.position.y > p.floor_y + 0.65 or h.position.y < p.floor_y - 1.0:
		return 1
	p.floor_y = h.position.y
	return 0

## Ground, or the deck of the pier.
func _firm(at: Vector3) -> bool:
	return terrain.solid_at(at) or park.holds(at)

func _inside(at: Vector3) -> bool:
	return City.building_at(at.x, at.z, 0.45) != null or Railway.blocked(at.x, at.z, 0.1) or Metro.blocked(at.x, at.z, 0.1)

## Picks the free direction closest to `want`. Returns false when the person was knocked over.
func _steer(p: Person, want: Vector3) -> bool:
	for a: float in [0.0, 0.45, -0.45, 1.0, -1.0, 1.7, -1.7, 2.5]:
		var d := want.rotated(Vector3.UP, a if p.phase > PI else -a)
		if _inside(p.pos + d * 2.5):
			continue
		var g := _ground(p, p.pos + d * 0.9)
		if g == 2:
			return false
		if g == 0:
			p.dir = d
			return true
	return true

func _turn_back(p: Person) -> void:
	var c := p.corner
	p.corner = p.goal
	p.goal = c

## Off the pavement (after running): walk round what is in the way. True if that was the case.
func _onto_pavement(p: Person) -> bool:
	if City.ground_kind(p.pos) != 2:
		return false
	return _steer(p, p.dir) and _nudge(p)

func _nudge(p: Person) -> bool:
	p.pos += p.dir * 0.25
	return true

func _calm(p: Person) -> void:
	if Park.within(p.pos.x, p.pos.z):
		p.fun = -1
		_amuse(p)
		return
	if _outside(p.pos):
		_leave(p)
		return
	p.dest = -1
	p.gate = null
	p.state = WALK
	p.crossing = false
	p.goal = corner_of(p.pos)
	p.corner = _along(p.goal, _arms(p.goal).pick_random())

func _leave(p: Person) -> void:
	if p.aim == "board" and p.state == ROUTE and p.train:
		p.train.boarding = maxi(p.train.boarding - 1, 0)
	p.state = AWAY
	p.time = -randf_range(0.0, 15.0)
	p.harm = false
	p.jog = false
	if p.node.scale.x < 0.95:
		p.node.scale = Vector3.ONE * randf_range(1.02, 1.2)
	p.node.visible = false
	p.pos = Vector3(0, -80, 0)

# ---------------------------------------------------------------- bombs

func blast(at: Vector3, r: float) -> void:
	last_blast = clock
	last_at = at
	for p in list:
		if p.state in [AWAY, ABOARD, IDLE]:
			continue
		var off := p.pos + Vector3(0, p.floor_y, 0) - at
		var d := off.length()
		p.fear = Vector3(at.x, 0, at.z)
		if d < r * 2.0:
			var f := pow(1.0 - d / (r * 2.0), 0.7)
			var out := Vector3(off.x, 0, off.z).normalized()
			_throw(p, (out * 0.9 + Vector3.UP * 0.8) * f * (9.0 + r * 1.2))
			p.harm = not p.duty and d < r * 1.6 and randf() < 0.45
			if randf() < 0.25:
				scream.emit(p.pos)
		elif d < 95.0 and p.state in [WALK, WAIT, REACT, RUN, LANE, WATCH, GRAB, PLAY]:
			if p.state != RUN:
				p.state = REACT
			p.time = 0.0
			p.crossing = false
			if randf() < 0.1:
				scream.emit(p.pos)
		elif d < 95.0 and p.state in [ROUTE, PLATFORM] and (p.time >= 0.0 or p.aim == "fair") and p.aim != "board":
			if p.st == null:     # on a doorstep
				p.state = REACT
				p.aim = ""
				p.time = 0.0
				continue
			_flee_platform(p)

func _throw(p: Person, vel: Vector3) -> void:
	if p.body == null:
		p.body = RigidBody3D.new()
		p.body.angular_damp = 1.2
		p.body.set_meta("person", true)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.5, 1.7, 0.36)
		cs.shape = bs
		p.body.add_child(cs)
		Matter.make(p.body, "body")
		p.high = p.floor_y
		add_child(p.body)
		p.body.global_transform = Transform3D(Basis(Vector3.UP, p.node.rotation.y), Vector3(p.pos.x, p.floor_y + 0.95, p.pos.z))
		p.body.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-3, 3), randf_range(-5, 5)) * minf(vel.length() / 6.0, 1.0)
	p.body.linear_velocity += vel
	p.body.sleeping = false
	if p.aim == "board" and p.state == ROUTE and p.train:
		p.train.boarding = maxi(p.train.boarding - 1, 0)
	p.state = FLY
	p.node.visible = true
	p.time = 0.0
	p.crossing = false

func _fly(p: Person) -> void:
	var t := p.body.global_transform
	p.pos = Vector3(t.origin.x, 0, t.origin.z)
	p.phase += 0.22
	p.high = maxf(p.high, t.origin.y)
	var b := t.basis.orthonormalized()
	p.node.global_transform = Transform3D(b.scaled(Vector3.ONE * p.node.scale.x), t.origin - b.y * 0.85)
	Matter.sail(p.body, p.body.linear_velocity.length(), Matter.of(p.body).behind)
	p.node.set_instance_shader_parameter("pose", limp(p.loose, b, p.body.linear_velocity, p.body.angular_velocity, 1.0 / 60.0))
	if t.origin.y < City.SEA_Y - 0.2 and Land.shore(t.origin.x, t.origin.z) > 6.0:
		p.body.queue_free()
		p.body = null
		p.state = SWIM
		p.time = 0.0
		p.floor_y = City.SEA_Y - 1.25
		p.node.rotation = Vector3.ZERO
		splash.emit(Vector3(p.pos.x, City.SEA_Y, p.pos.z))
	elif t.origin.y < -62.0:
		p.body.queue_free()
		p.body = null
		if p.duty:
			p.state = IDLE
			p.node.visible = false
		else:                    # far too deep to walk home from there
			p.up = Basis.IDENTITY
			saved.emit(p)
	elif p.time > 1.0 and (p.body.sleeping or p.body.linear_velocity.length() < 0.35 or p.time > 9.0):
		_ray.from = t.origin + Vector3(0, 0.3, 0)
		_ray.to = t.origin - Vector3(0, 1.6, 0)
		_ray.exclude = [p.body.get_rid()]
		var h := get_world_3d().direct_space_state.intersect_ray(_ray)
		_ray.exclude = []
		if h.is_empty() and p.time < 25.0 and not p.body.test_move(t, Vector3(0, -0.12, 0)):      # slow, but only because this is the top of the flight
			p.body.sleeping = false
			return
		p.floor_y = t.origin.y - 0.3
		if h:
			p.floor_y = h.position.y
		p.body.queue_free()
		p.body = null
		p.up = b
		var away := p.pos - p.fear
		away.y = 0.0
		p.dir = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
		p.state = RISE
		p.time = 0.0
		if p.high - t.origin.y > 8.0 and not p.duty:      # from that high up it hurts: the ambulance comes
			p.harm = true

# ---------------------------------------------------------------- at the funfair

## Turns up somewhere on the pier or on the way to it.
func _visit(p: Person, far: float) -> bool:
	if not life.fair():
		return false
	for i in 8:
		var w: Array = Park.WAYS.pick_random()
		var a: Vector2 = Park.PLACES[w[0]]
		var q := a.lerp(Park.PLACES[w[1]], randf())
		var at := Vector3(q.x, 0, q.y) + p.off * 1.6
		var d := at.distance_to(focus)
		if d > NEAR or d < far * 0.7 or not _firm(at + Vector3(0, -1, 0)):
			continue
		p.st = null
		p.gate = null
		p.dest = -1
		p.crossing = false
		p.hurry = false
		p.field = Rect2()
		p.road = null
		p.fun = -1
		_be_at(p, Vector3(at.x, Park.floor_at(at.x, at.z), at.z))
		_amuse(p)
		return true
	return false

## What next? Along the ways of the pier to the next ride, stall or view; in the evening back to town.
func _amuse(p: Person) -> void:
	var route: Array[Vector3] = []
	if p.fun >= 0:               # first back the way they came
		var s: Array = Park.FUN[p.fun][1]
		for i in range(s.size() - 1, -1, -1):
			route.append(Vector3(s[i].x, Park.DECK + s[i].y, s[i].z) + p.off * 0.5)
	var from: int = Park.FUN[p.fun][0] if p.fun >= 0 else Park.nearest_place(p.pos)
	p.aim = "home"
	p.fun = -1
	p.state = ROUTE
	p.time = 0.0
	p.tries = 0
	if life.fair() and randf() > 0.06:
		for i in 6:
			var f := randi() % Park.FUN.size()
			var way := Park.steps(from, f, p.off)
			if way.all(func(q): return _firm(Vector3(q.x, -1, q.z))):
				p.fun = f
				p.aim = "fair"
				route.append_array(way)
				break
	if p.aim == "home":
		for i in Park.way(from, 0):
			route.append(Park._stand(Park.PLACES[i]) + p.off * 1.6)
	p.route = route

## They have got there: on to the ride if it is waiting, or just look for a while.
func _enjoy(p: Person) -> void:
	if p.fun < 0:
		_amuse(p)
		return
	var f: Array = Park.FUN[p.fun]
	p.dir = (f[2] as Vector3).normalized()
	p.route = [Vector3(p.pos.x, p.floor_y, p.pos.z)] as Array[Vector3]
	p.tries += 1
	if park.boarding(f[3]) and randf() < 0.6:
		_leave(p)
		p.time = -randf_range(15.0, 40.0)
	elif p.tries > (10 if f[3] in ["wheel", "coaster", "ship", "carousel"] else 2):
		_amuse(p)
	else:
		p.time = -randf_range(2.0, 7.0)

## In the sea: they wave, and swim ashore.
func _swim(p: Person, dt: float) -> void:
	p.dir = -p.pos.normalized()
	p.phase += dt * 5.0
	p.pos += p.dir * dt * 0.9
	p.floor_y = City.SEA_Y - 1.2 + sin(p.phase * 0.5) * 0.1
	var bed := City.height(p.pos.x, p.pos.z)
	if bed > p.floor_y:
		p.floor_y = bed
		p.fear = p.pos - p.dir * 6.0
		p.state = RUN
		p.time = 0.0
	_show(p, 0.4, 1.0 if fposmod(p.phase, 9.0) < 5.0 else 0.2)

## Somebody is thrown out of a ride.
func toss(from: Vector3, vel: Vector3) -> void:
	for p in list:
		if p.state == AWAY:
			p.pos = Vector3(from.x, 0, from.z)
			p.floor_y = from.y - 0.95
			p.fear = from
			p.st = null
			p.aim = ""
			p.node.visible = true
			_throw(p, vel)
			if randf() < 0.4:
				scream.emit(from)
			return

## Something big comes along: out of its way.
func flee(at: Vector3, r: float) -> void:
	fright.emit(at, r)
	last_blast = clock
	last_at = at
	for p in list:
		if p.pos.distance_to(at) > r or p.st != null and p.state == ROUTE:
			continue
		if p.state == RUN:
			p.fear = at
		elif p.state in [WALK, WAIT, LANE, ROUTE, WATCH, GRAB, PLAY]:
			p.fear = at
			p.state = REACT
			p.aim = ""
			p.time = 0.0
			p.crossing = false
			if randf() < 0.08:
				scream.emit(p.pos)

# ---------------------------------------------------------------- taking the train

func _hide_in(p: Person, t: Railway.Train) -> void:
	p.state = ABOARD
	p.train = t
	p.aim = ""
	p.node.visible = false
	p.pos = Vector3(0, -80, 0)

## Passing the stairs of a station: some go up.
func _consider(p: Person) -> void:
	for st in stations:
		if (st == p.asked and p.gate != st) or p.pos.distance_squared_to(st.gate()) > 2.6:
			continue
		p.asked = st
		var go := p.gate == st or randf() < 0.25
		if p.gate == st:
			p.gate = null
		if go and st.line.service and st.usable() and st.on and not st.line.broken and st.waiting < 24:
			st.waiting += 1
			p.st = st
			if st is Metro.Stop and randf() < 0.4:
				p.aim = "shop"
				p.route = st.way_shop()
			else:
				p.aim = "wait"
				p.route = st.way_up()
				p.route.append(st.place())
			p.state = ROUTE
			p.hurry = false
			p.time = 0.0
		return

## Passing the front door they want: in they go.
func _go_in(p: Person) -> void:
	var b := City.buildings[p.dest]
	var step := City.doorstep(b)
	if absf((p.pos - step).dot(b.out)) > 1.6 or absf((p.pos - step).dot(Vector3(b.out.z, 0, b.out.x))) > 0.35:
		return
	if not _stands(p.dest) or not terrain.solid_at(b.door + b.out + Vector3(0, -1, 0)):
		p.dest = -1
		return
	p.st = null
	p.aim = "in"
	p.time = 0.0
	p.route = [b.door + b.out * 0.5, b.door - b.out * 0.45] as Array[Vector3]
	p.state = ROUTE

## Turns up on a platform, already waiting.
func _wait_somewhere(p: Person, far: float) -> bool:
	var mine := stations.duplicate()
	mine.shuffle()
	for st: Railway.Station in mine:
		var d := st.far(focus)
		if d < NEAR and d > far and st.usable() and st.on and not st.line.broken and st.waiting < st.room():
			st.waiting += 1
			p.st = st
			if st is Metro.Stop and randf() < 0.5:      # at a counter in the underground street
				var way: Array[Vector3] = st.way_shop()
				p.route = way
				p.hurry = false
				p.crossing = false
				_be_at(p, way[-1])
				_done_shopping(p)
				return true
			var at := st.place()
			p.aim = "wait"
			p.hurry = false
			p.time = 0.0
			p.crossing = false
			p.state = PLATFORM
			p.pos = Vector3(at.x, 0, at.z)
			p.floor_y = at.y
			p.dir = st.to_train()
			p.node.visible = true
			p.node.position = at
			p.node.reset_physics_interpolation()
			return true
	return false

## Walks from place to place. Heights in between follow the line, so stairs work by themselves.
func _follow(p: Person, dt: float, think: bool) -> void:
	if p.time < 0.0:             # still in the train, waiting to get out (or looking at the sea)
		if p.aim == "fair":
			_show(p, 0.0, 0.0)
		return
	if not p.node.visible:
		p.node.visible = true
		p.node.position.y = p.floor_y
		p.node.reset_physics_interpolation()
	if think and _drops(p):
		return
	if think and p.st == null and not _firm(p.pos + p.dir * 0.6 + Vector3(0, -1, 0)):
		if not _firm(p.pos + Vector3(0, -1, 0)):
			_throw(p, Vector3.ZERO)
		elif p.aim == "fair":
			p.fear = p.pos + p.dir * 4.0
			p.state = RUN
			p.time = 0.0
		else:
			_calm(p)             # a hole in front of the door
		return
	if think and p.aim == "fair" and not park.loose.is_empty() and _ground(p, p.pos) == 2:
		return
	var to := p.route[0] - Vector3(p.pos.x, p.floor_y, p.pos.z)
	var flat := Vector2(to.x, to.z).length()
	var v := p.speed * (2.2 if p.hurry else 1.15) * (0.7 if absf(to.y) > 0.5 else 1.0)
	if flat <= v * dt + 0.05:
		p.pos = Vector3(p.route[0].x, 0, p.route[0].z)
		p.floor_y = p.route[0].y
		p.route.pop_front()
		if p.route.is_empty():
			_done(p)
		return
	p.dir = Vector3(to.x, 0, to.z) / flat
	p.floor_y += to.y * v * dt / flat
	_step(p, v, dt, 0.9 if p.hurry else 0.55, 0.0)

## The platform or the stairs are gone from under them.
func _drops(p: Person) -> bool:
	if p.st == null or p.st.at_street(p.floor_y):
		return false
	if p.st.fallen(Vector3(p.pos.x, p.floor_y, p.pos.z)):
		p.fear = p.pos
		_throw(p, Vector3.ZERO)
		return true
	return false

## Stands at a counter for a while, then goes back up (or on to the train).
func _done_shopping(p: Person) -> void:
	p.time = -randf_range(4.0, 25.0)
	p.dir = Vector3(signf(p.pos.x), 0, randf_range(-0.3, 0.3)).normalized()
	p.state = ROUTE
	p.aim = "out"
	var way: Array[Vector3] = p.st.way_shop()
	var here := Vector3(p.pos.x, p.floor_y, p.pos.z)
	p.route = way.slice(0, 6)
	p.route.append(Vector3(signf(p.pos.x) * 2.4, here.y, here.z))
	p.route.reverse()
	p.route.append(p.st.gate())
	_show(p, 0.0, 0.0)

func _done(p: Person) -> void:
	match p.aim:
		"shop":
			_done_shopping(p)
		"wait":
			p.state = PLATFORM
		"board":
			p.train.boarding = maxi(p.train.boarding - 1, 0)
			if p.st.train == p.train:
				p.aim = ""
				_hide_in(p, p.train)
			else:                # just missed it
				p.aim = "wait"
				p.route = [p.st.place()] as Array[Vector3]
		"fair":
			_enjoy(p)
		"home":                  # back in town
			p.aim = ""
			p.floor_y = 0.0
			p.time = 0.0
			p.dest = life.place_near(p.pos)
			p.corner = corner_of(p.pos)
			p.goal = p.corner
			p.state = WALK
		"in":
			entered += 1
			_leave(p)
		"street":
			p.aim = ""
			p.time = 0.0
			p.asked = null
			p.state = WALK
			_set_off(p)
		"out":
			p.gate = null
			p.dest = life.place_near(p.pos)
			p.asked = p.st
			p.aim = ""
			p.floor_y = 0.0
			p.time = 0.0
			p.corner = corner_of(p.pos)
			if p.hurry:
				p.state = RUN
				return
			p.state = WALK
			p.goal = corner_of(p.pos)
			if p.st.street and randf() < 0.5:
				p.goal = _along(p.goal, _arms(p.goal)[1])

func _on_platform(p: Person) -> void:
	if _drops(p):
		return
	var to := p.st.to_train()
	p.dir = p.dir.lerp(to, 0.2).normalized() if p.dir.dot(to) > -0.95 else p.st.x.basis.z
	if not p.st.usable():
		if p.st is Metro.Stop and p.time > 3.0 + p.speed * 3.0:
			_go_down(p)
		return
	if (p.st.line.broken or not p.st.line.service) and p.time > 12.0 + p.speed * 6.0:      # no train will come
		_go_down(p)
		return
	var t := p.st.train
	if t and list.reduce(func(n, o): return n + (1 if o.state == ABOARD and o.train == t else 0), 0) + t.boarding < Railway.SEATS:
		p.train = t
		t.boarding += 1
		p.aim = "board"
		p.state = ROUTE
		p.time = 0.0
		p.route = p.st.door_near(p.pos)

func _go_down(p: Person) -> void:
	p.aim = "out"
	p.state = ROUTE
	p.route = p.st.way_out()
	p.route.append(p.st.gate())
	p.time = 0.0

func _flee_platform(p: Person) -> void:
	p.time = 0.0
	if p.hurry or not p.st.usable():
		return
	p.hurry = true
	if p.st.at_street(p.floor_y):
		p.state = REACT
		p.aim = ""
		p.hurry = false
	elif p.state == PLATFORM:
		_go_down(p)
	else:                        # on the way: turn round if need be
		p.aim = "out"
		p.route = p.st.escape(Vector3(p.pos.x, p.floor_y, p.pos.z))
		p.route.append(p.st.gate())
	if randf() < 0.1:
		scream.emit(p.pos)

## Doors open. Those whose stop it is get out; far from the player that is only bookkeeping.
func _exchange(t: Railway.Train, st: Railway.Station) -> void:
	var near := st.far(focus) < NEAR + 15.0 and st.usable()
	var on := 0
	for p in list:
		if p.state != ABOARD or p.train != t:
			continue
		if randf() > 0.45:
			on += 1
			continue
		if not near:
			p.state = AWAY
			p.time = -randf_range(0.0, 10.0)
			continue
		var way := st.from_train()
		var from := way[0]
		p.st = st
		p.hurry = false
		_go_down(p)
		p.route.push_front(way[1])
		p.pos = Vector3(from.x, 0, from.z)
		p.floor_y = from.y
		p.dir = -st.to_train()
		p.time = -randf_range(0.1, 3.0)
	if not near:
		for p in list:
			if on >= 2 + int(12.0 * life.busy(CityLife.RAIL)):
				break
			if p.state == AWAY:
				_hide_in(p, t)
				on += 1

## The train came off the line: everybody is thrown out.
func _spill(t: Railway.Train) -> void:
	for p in list:
		if p.state != ABOARD or p.train != t:
			continue
		var c: RigidBody3D = t.cars.pick_random()
		var from := c.global_transform * Vector3(2.3 if randf() < 0.5 else -2.3, 0, randf_range(-5, 5))
		p.pos = Vector3(from.x, 0, from.z)
		p.floor_y = from.y + 1.2
		p.fear = c.global_position
		p.node.visible = true
		_throw(p, c.linear_velocity * 0.7 + Vector3(randf_range(-2, 2), randf_range(2, 5), randf_range(-2, 2)))
		if randf() < 0.3:
			scream.emit(p.pos)
