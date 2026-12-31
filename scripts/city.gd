class_name City
## Where everything is in the city (C13): a district of 8 x 8 blocks; the island around it is in land.gd. Only numbers, no nodes;
## the same every time. The other scripts ask it for streets, buildings, trees and the height of the land.

const BLOCK := 68.0              # from the middle of one street to the next
const R := 4                     # streets run at -R..R times BLOCK, both ways
const EDGE := BLOCK * R          # the outermost streets: a ring road
const CURB := 5.4
const WALK := 9.2                # outer edge of the pavement
const COAST := 345.0             # half width of the land the city stands on (a rounded square), before the island grew
const FLAT := 290.0              # inside this square the ground is flat and at height 0
const SLOPE := 44.0              # width of the beach, down to the sea floor
const SEA_Y := -0.9
const FLOOR_Y := -5.3
const PARKS := [Vector2i(-3, -2), Vector2i(1, 1), Vector2i(-2, 2), Vector2i(2, -4)]
const DOWNTOWN := Vector2(76, -76)
## The buildings round the middle crossing: x, z, bays x, bays z, floors, wall, stripe, construction: one of each
const MIDDLE := [
	[15.2, 15.2, 3, 3, 3, Color(0.86, 0.85, 0.83), Color(0.36, 0.44, 0.52), Works.BRICK],
	[-15.2, 15.2, 3, 3, 5, Color(0.88, 0.56, 0.36), Color(0.72, 0.36, 0.20), Works.PRECAST],
	[-15.2, -15.2, 3, 3, 12, Color(0.84, 0.83, 0.81), Color(0.86, 0.38, 0.22), Works.CORE],
	[15.2, -15.2, 3, 3, 9, Color(0.90, 0.80, 0.58), Color(0.62, 0.46, 0.28), Works.RC],
	[15.2, -29.0, 3, 2, 7, Color(0.74, 0.80, 0.84), Color(0.28, 0.40, 0.52), Works.STEEL],
	[-29.5, 15.2, 2, 3, 7, Color(0.82, 0.82, 0.82), Color(0.30, 0.50, 0.46), Works.DECK]]
## One of a kind: construction, x, z, bays, storeys, bay, height of a storey, wall, stripe
const LANDMARKS := [
	[Works.TOWER, 102.0, -86.3, Vector2i(3, 3), 13, 5.0, 7.2, Color(0.20, 0.40, 0.46), Color(0.92, 0.78, 0.42)],
	[Works.HALL, -102.0, 29.5, Vector2i(4, 6), 1, 6.0, 8.6, Color(0.86, 0.88, 0.90), Color(0.20, 0.46, 0.66)],
	[Works.TIMBER, -34.0, 87.2, Vector2i(5, 4), 1, 3.6, 5.4, Color(0.70, 0.20, 0.15), Color(0.93, 0.70, 0.24)],
	[Works.SITE, -45.5, -17.9, Vector2i(4, 3), 8, 3.4, 3.3, Color(0.7, 0.7, 0.68), Color(0.24, 0.56, 0.42)],
	[Works.SITE, 170.0, -118.1, Vector2i(4, 3), 9, 3.4, 3.3, Color(0.7, 0.7, 0.68), Color(0.24, 0.56, 0.42)],
	[Works.SITE, -170.0, 86.0, Vector2i(4, 3), 6, 3.4, 3.3, Color(0.7, 0.7, 0.68), Color(0.24, 0.56, 0.42)]]
const PAINT := [                 # wall, stripe
	[Color(0.93, 0.89, 0.76), Color(0.80, 0.36, 0.22)], [Color(0.78, 0.40, 0.28), Color(0.93, 0.86, 0.72)],
	[Color(0.94, 0.76, 0.36), Color(0.26, 0.36, 0.56)], [Color(0.52, 0.76, 0.86), Color(0.92, 0.92, 0.90)],
	[Color(0.72, 0.74, 0.77), Color(0.34, 0.42, 0.52)], [Color(0.90, 0.90, 0.88), Color(0.24, 0.52, 0.62)],
	[Color(0.86, 0.60, 0.42), Color(0.55, 0.28, 0.20)], [Color(0.66, 0.78, 0.62), Color(0.93, 0.91, 0.82)]]
const MAX_PIECES := 640          # a building that falls apart into more than this makes the picture stutter

class Building:
	var pos := Vector3.ZERO
	var bays := Vector2i(3, 3)
	var floors := 3
	var bay := 3.0
	var storey := 3.0
	var wall := Color.WHITE
	var stripe := Color.WHITE
	var seed := 0                # which windows are lit at night
	var roof: Array = []         # boxes on the roof: [place (y from the roof up), size, colour]
	var block := Vector2i.ZERO
	var out := Vector3.ZERO      # which way the front door faces (zero: no door on the street)
	var door := Vector3.ZERO     # its middle, on the ground at the wall
	var works := 0               # how it is built: Works.RC...
	var turn := 0                # quarter turns: its front is at -Z, then +X... (only for the ones with a plan)
	var door_at := Vector2i(-1, 0)      # face and half bay of the door (as in structure.gd)
	var lot := Vector2i.ZERO     # which plot of the town it stands on, whatever is built there (builder.gd)
	var lot_works := 0           # and what stands there before anybody changes it
	var lot_floors := 0
	var lot_bay := 3.0
	var lot_storey := 3.0
	var gone := false            # trees grow there now
	func size() -> Vector3:
		return Vector3(bays.x * bay + 0.5, floors * storey, bays.y * bay + 0.5)
	## Bays along the street and away from it.
	func local_bays() -> Vector2i:
		return bays if turn % 2 == 0 else Vector2i(bays.y, bays.x)
	func basis() -> Basis:
		return Basis(Vector3.UP, turn * PI * 0.5)
	func key() -> String:
		return "%d_%s_%d_%.1f_%.1f" % [works, local_bays(), floors, bay, storey]
	func rect(margin := 0.0) -> Rect2:
		var s := size()
		return Rect2(pos.x - s.x * 0.5 - margin, pos.z - s.z * 0.5 - margin, s.x + margin * 2.0, s.z + margin * 2.0)

static var buildings: Array[Building] = []
static var town_lots: Array[Building] = []      # all the plots, those with trees on them too
static var edits := {}           # lot -> [construction or -1 for trees, storeys, paint or -1, 0]: what a player has made of it
static var _stale := false
static var in_town_count := 0        # the first so many are in the city, the others outside (outskirts.gd)
static var by_block := {}        # Vector2i -> Array[Building]
static var street_trees: Array[Vector3] = []
static var park_trees: Array[Vector3] = []
static var palms: Array[Vector3] = []
static var lamps: Array = []     # [place, yaw]

# ---------------------------------------------------------------- the land

## Distance from the middle of the city to the edge of the land in direction `a`.
static func coast(a: float) -> float:
	return Land.coast(a)

## Metres outside the edge of the land (negative: inland).
static func shore(x: float, z: float) -> float:
	return Land.shore(x, z)

static func height(x: float, z: float) -> float:
	if maxf(absf(x), absf(z)) < FLAT:
		return 0.0
	return Land.height(x, z)

## On the street grid of the city, its outer pavement included?
static func in_streets(x: float, z: float) -> bool:
	return maxf(absf(x), absf(z)) < EDGE + WALK

# ---------------------------------------------------------------- streets

static func block_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / BLOCK), floori(z / BLOCK))

static func in_town(b: Vector2i) -> bool:
	return b.x >= -R and b.y >= -R and b.x < R and b.y < R

## The middle of the crossing nearest to `p`.
static func crossing_at(p: Vector3) -> Vector3:
	return Vector3(clampi(roundi(p.x / BLOCK), -R, R) * BLOCK, 0, clampi(roundi(p.z / BLOCK), -R, R) * BLOCK)

static func is_crossing(at: Vector3) -> bool:
	return absf(at.x) < EDGE + 1.0 and absf(at.z) < EDGE + 1.0

## 0 road, 1 pavement, 2 anything else
static func ground_kind(p: Vector3) -> int:
	var q := (p - crossing_at(p)).abs()
	var near := INF
	if absf(p.z) < EDGE + WALK:
		near = q.x
	if absf(p.x) < EDGE + WALK:
		near = minf(near, q.z)
	return 0 if near < CURB else (1 if near < WALK else 2)

static func building_at(x: float, z: float, margin: float) -> Building:
	for b: Building in by_block.get(block_of(x, z), []):
		if b.rect(margin).has_point(Vector2(x, z)):
			if b.works >= Works.PIER and b.works != Works.STALL:      # one walks on it, under it or round its legs
				continue
			if b.works in [Works.BRICK, Works.TIMBER] and b.out != Vector3.ZERO:      # the arcade in front is open
				var in_front := (Vector3(x, 0, z) - b.pos).dot(b.out) - (absf(b.out.dot(b.size())) * 0.5 - b.bay - 0.4)
				if in_front > 0.0:
					continue
			return b
	return null

static func buildings_near(c: Vector3, r: float) -> Array[Building]:
	var out: Array[Building] = []
	var lo := block_of(c.x - r, c.z - r)
	var hi := block_of(c.x + r, c.z + r)
	for bx in range(lo.x, hi.x + 1):
		for bz in range(lo.y, hi.y + 1):
			for b: Building in by_block.get(Vector2i(bx, bz), []):
				if gap(b, c) < r:
					out.append(b)
	return out

static func nearest(p: Vector3) -> Building:
	var best: Building
	for b in buildings_near(p, 60.0):
		if best == null or gap(b, p) < gap(best, p):
			best = b
	return best

## Metres from a building's walls to a point, seen from above.
static func gap(b: Building, c: Vector3) -> float:
	var s := b.size() * 0.5
	return Vector2(maxf(absf(c.x - b.pos.x) - s.x, 0.0), maxf(absf(c.z - b.pos.z) - s.z, 0.0)).length()

# ---------------------------------------------------------------- the plan

## The town as this player has built it. Takes effect with the next plan().
static func use(e: Dictionary) -> void:
	if e != edits:
		edits = e.duplicate(true)
		_stale = true

static func plan() -> void:
	if not buildings.is_empty() and not _stale:
		return
	_stale = false
	buildings = []
	by_block = {}
	street_trees = []
	park_trees = []
	palms = []
	lamps = []
	banks = []
	Land.plan()
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for d in MIDDLE:
		var b := Building.new()
		b.pos = Vector3(d[0], 0, d[1])
		b.bays = Vector2i(d[2], d[3])
		b.floors = d[4]
		b.wall = d[5]
		b.stripe = d[6]
		_add(b, rng)
	for i in MIDDLE.size():
		_construct(buildings[i], MIDDLE[i][7], Works.CORE == MIDDLE[i][7])
	for d in LANDMARKS:
		var b := Building.new()
		b.pos = Vector3(d[1], 0, d[2])
		b.bays = d[3]
		b.floors = d[4]
		b.bay = d[5]
		b.storey = d[6]
		b.wall = d[7]
		b.stripe = d[8]
		_add(b, rng)
		_construct(b, d[0])
	for bx in range(-R, R):
		for bz in range(-R, R):
			if Vector2i(bx, bz) in PARKS:
				_park(Vector2(bx + 0.5, bz + 0.5) * BLOCK, rng)
			else:
				_fill_block(bx, bz, rng)
	_zone()
	_edit()
	_streets()
	_shore(rng)
	park_trees = park_trees.filter(func(p): return building_at(p.x, p.z, 2.2) == null)
	palms = palms.filter(func(p): return not _under_line(p, 7.5))
	street_trees = street_trees.filter(func(p): return not _under_line(p, 1.5))
	for b in buildings:
		_door(b)
		if b.works != Works.RC:
			b.turn = [0, 2, 1, 3][maxi(b.door_at.x, 0)] if b.out != Vector3.ZERO else _front(b)
			if b.works in [Works.BRICK, Works.TIMBER] and b.out != Vector3.ZERO:
				b.door -= b.out * (b.bay - 0.1)
				if b.works == Works.TIMBER:
					b.door += b.out * 0.2
	_stations()
	Bank.choose()
	in_town_count = buildings.size()
	Outskirts.plan()

## The name of the street that leads away from a crossing in direction `d`.
static func street(at: Vector3, d: Vector3) -> Vector3i:
	return Vector3i((at + d.round() * BLOCK * 0.5).round())

## Where help comes from. Each has a garage door beside its front door: {kind, b, at (garage, at the wall), out}
static var stations: Array[Dictionary] = []
static var banks: Array[Building] = []
const HELP := [                  # what, near here, storeys, wall, stripe
	["fire", Vector2(-120, 60), 3, Color(0.80, 0.24, 0.18), Color(0.95, 0.93, 0.88)],
	["fire", Vector2(150, -60), 3, Color(0.80, 0.24, 0.18), Color(0.95, 0.93, 0.88)],
	["police", Vector2(30, 120), 4, Color(0.90, 0.91, 0.93), Color(0.16, 0.30, 0.58)],
	["police", Vector2(-60, -170), 4, Color(0.90, 0.91, 0.93), Color(0.16, 0.30, 0.58)],
	["hospital", Vector2(170, 60), 6, Color(0.95, 0.96, 0.96), Color(0.30, 0.66, 0.58)],
	["hospital", Vector2(-170, -60), 5, Color(0.95, 0.96, 0.96), Color(0.30, 0.66, 0.58)],
	["works", Vector2(60, -110), 2, Color(0.92, 0.72, 0.24), Color(0.36, 0.38, 0.42)],
	["press", Vector2(120, 20), 5, Color(0.34, 0.42, 0.56), Color(0.94, 0.94, 0.92)]]

static func _stations() -> void:
	stations = []
	for h in HELP:
		var best: Building
		var score := INF
		for i in range(MIDDLE.size() + LANDMARKS.size(), buildings.size()):
			var b := buildings[i]
			var d := Vector2(b.pos.x, b.pos.z).distance_to(h[1])
			if d > score or edits.has(b.lot) or b.out == Vector3.ZERO or b.works not in [Works.RC, Works.STEEL, Works.PRECAST] or stations.any(func(s): return s.b == b):
				continue
			var g := _garage(b)
			var road := g + b.out * 10.0
			var line := absf(absf(road.x) - Railway.X) < 8.0 or absf(road.x) < 8.0      # not where pillars or stairs stand
			if line or maxf(absf(road.x), absf(road.z)) > EDGE - 20.0 or absf(roundf(road.x / BLOCK) * BLOCK - road.x) < 16.0 and absf(roundf(road.z / BLOCK) * BLOCK - road.z) < 16.0:
				continue
			best = b
			score = d
		best.works = Works.RC
		best.floors = h[2]
		best.wall = h[3]
		best.stripe = h[4]
		var at := _garage(best)
		stations.append({"kind": h[0], "b": best, "at": at, "out": best.out})
		var free := func(p: Vector3) -> bool:
			var o := p - at
			return absf(o.dot(Vector3(best.out.z, 0, best.out.x))) > 3.0 or o.dot(best.out) < -1.0 or o.dot(best.out) > 11.0
		street_trees = street_trees.filter(free)
		lamps = lamps.filter(func(l): return free.call(l[0]))

## The middle of the garage door of a building, at the wall: on the other side of the front door.
static func _garage(b: Building) -> Vector3:
	var along := Vector3(absf(b.out.z), 0, absf(b.out.x))
	var half := absf(along.dot(b.size())) * 0.5
	var wall := b.pos + b.out * absf(b.out.dot(b.size())) * 0.5
	return wall + along * (half - 2.3) * (-1.0 if (b.door - b.pos).dot(along) > 0.0 else 1.0)

## Puts the front door in the wall nearest to a street, where no tree and no railway stairs are in the way.
static func _door(b: Building) -> void:
	var s := b.size() * 0.5
	var corner := Vector3(b.block.x, 0, b.block.y) * BLOCK
	var best := INF
	for face in 4:
		var o: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][face]
		var wall := b.pos + o * (s.z if face < 2 else s.x)
		var gap := [wall.z - corner.z, corner.z + BLOCK - wall.z, wall.x - corner.x, corner.x + BLOCK - wall.x][face] as float
		if gap > 12.5:
			continue
		if b.works in [Works.SITE, Works.DECK]:
			return
		var bays: int = b.bays.x if face < 2 else b.bays.y
		for n in bays * 2:
			var u := (n / 2 - bays * 0.5) * b.bay + 0.25 + (b.bay - 0.5) * (0.25 + 0.5 * (n % 2))
			var at := wall + (Vector3(u, 0, 0) if face < 2 else Vector3(0, 0, u))
			if b.works in [Works.TOWER, Works.HALL, Works.TIMBER] and absf(u) > b.bay:
				continue
			var cost := absf(u) + gap * 2.0 + float((b.seed + face) % 4) * 0.4
			if cost >= best or street_trees.any(func(t): return Geometry2D.get_closest_point_to_segment(Vector2(t.x, t.z), Vector2(at.x, at.z), Vector2(at.x + o.x * 4.0, at.z + o.z * 4.0)).distance_to(Vector2(t.x, t.z)) < 0.85):
				continue
			if Railway.blocked(at.x + o.x * 1.5, at.z + o.z * 1.5, 0.7) or Railway.blocked(at.x + o.x * 3.1, at.z + o.z * 3.1, 0.7) or Metro.blocked(at.x + o.x * 1.5, at.z + o.z * 1.5, 0.6):
				continue
			best = cost
			b.out = o
			b.door = at
			b.door_at = Vector2i(face, n)

## The place on the pavement in front of a building's door.
static func doorstep(b: Building) -> Vector3:
	var street := (b.door + b.out * 10.5) / BLOCK
	return Vector3(roundf(street.x) * BLOCK - b.out.x * 7.3 if b.out.x != 0.0 else b.door.x, 0, roundf(street.z) * BLOCK - b.out.z * 7.3 if b.out.z != 0.0 else b.door.z)

## Too close to the railway: under the deck, the platforms or by the stairs.
static func _under_line(p: Vector3, room: float) -> bool:
	if maxf(absf(p.x), absf(p.z)) > EDGE + WALK and absf(p.x) < Railway.X + 14.0 and absf(absf(p.z) - EDGE - Railway.CURVE) < room + 3.0:
		return true
	return Railway.blocked(p.x, p.z, room) or Metro.blocked(p.x, p.z, room)

## The side towards the nearest street, for buildings without a front door.
static func _front(b: Building) -> int:
	var c := Vector3(b.block.x + 0.5, 0, b.block.y + 0.5) * BLOCK
	var o := b.pos - c
	if absf(o.z) >= absf(o.x):
		return 0 if o.z < 0.0 else 2
	return 1 if o.x < 0.0 else 3

## Makes a building one of a certain construction. `keep`: it has the storeys it is meant to have.
static func _construct(b: Building, how: int, keep := false) -> void:
	b.works = how
	if how == Works.RC:
		return
	b.roof = []
	match how:
		Works.CORE:
			if not keep:
				b.floors = clampi(roundi(b.floors * 1.25 / 3.0) * 3, 9, 15)
			b.wall = [Color(0.86, 0.90, 0.93), Color(0.32, 0.42, 0.52), Color(0.70, 0.80, 0.84)][b.seed % 3]
		Works.STEEL:
			b.floors = clampi(roundi(b.floors / 3.0) * 3, 6, 12)
			b.wall = [Color(0.86, 0.87, 0.86), Color(0.50, 0.56, 0.62), Color(0.88, 0.80, 0.66)][b.seed % 3]
			b.stripe = [Color(0.66, 0.27, 0.19), Color(0.24, 0.28, 0.33), Color(0.30, 0.46, 0.44)][b.seed % 3]
		Works.BRICK:
			b.floors = 2 + b.seed % 3
			b.wall = [Color(0.72, 0.34, 0.25), Color(0.78, 0.45, 0.32), Color(0.62, 0.30, 0.26), Color(0.84, 0.70, 0.52)][b.seed % 4]
			b.stripe = [Color(0.93, 0.89, 0.80), Color(0.86, 0.76, 0.60)][b.seed % 2]
		Works.PRECAST:
			b.floors = clampi(roundi(b.floors / 2.0) * 2, 4, 10)
			b.wall = [Color(0.86, 0.85, 0.80), Color(0.80, 0.84, 0.86), Color(0.90, 0.82, 0.70)][b.seed % 3]
			b.stripe = [Color(0.30, 0.52, 0.60), Color(0.82, 0.44, 0.26), Color(0.44, 0.58, 0.40), Color(0.86, 0.68, 0.26)][b.seed % 4]
		Works.DECK:
			b.floors = 4
			b.bay = 3.0
			b.storey = 3.0
			b.wall = Color(0.86, 0.86, 0.84)
			b.stripe = [Color(0.20, 0.45, 0.66), Color(0.24, 0.55, 0.40)][b.seed % 2]
	if how in [Works.CORE, Works.STEEL, Works.PRECAST, Works.BRICK]:
		b.floors = mini(b.floors, MAX_PIECES / Works.per_storey(how, b.bays))

## Which part of town is built how: glass and steel in the centre, brick arcades in the old quarter in the west,
## big panels in the housing estates, plain concrete in between.
static func _zone() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in range(MIDDLE.size() + LANDMARKS.size(), buildings.size()):
		var b := buildings[i]
		var out := Vector2(b.pos.x, b.pos.z).distance_to(DOWNTOWN) / 270.0
		var r := rng.randf()
		if b.block.x <= -3 and absi(b.block.y) <= 2:
			if r < 0.85:
				_construct(b, Works.BRICK)
		elif b.floors >= 8 and b.bays.x < 5 and b.bays.y < 5:
			_construct(b, Works.CORE if r < 0.42 else (Works.STEEL if r < 0.74 else Works.RC))
		elif b.floors >= 5:
			_construct(b, Works.PRECAST if r < 0.42 else (Works.STEEL if r < 0.56 else (Works.DECK if r < 0.62 else Works.RC)))
		elif out > 0.55:
			_construct(b, Works.BRICK if r < 0.40 else (Works.DECK if r < 0.45 else Works.RC))
		if b.works == Works.DECK or b.works == Works.BRICK:      # these come in one size of bay
			if b.bay != 3.0:
				b.bay = 3.0
			b.storey = 3.0 if b.works == Works.DECK else 3.2

static func _edit() -> void:
	for b in buildings:
		b.lot = Vector2i(roundi(b.pos.x * 10.0), roundi(b.pos.z * 10.0))
		b.lot_works = b.works
		b.lot_floors = b.floors
		b.lot_bay = b.bay
		b.lot_storey = b.storey
	town_lots = buildings.duplicate()
	if edits.is_empty():
		return
	for i in range(MIDDLE.size() + LANDMARKS.size(), buildings.size()):
		var b := buildings[i]
		if not edits.has(b.lot):
			continue
		var e: Array = edits[b.lot]
		if e[0] == -1:
			b.gone = true
			for k in 4:
				park_trees.append(b.pos + Vector3((k % 2 - 0.5) * b.size().x * 0.5, 0, (k / 2 - 0.5) * b.size().z * 0.5))
			continue
		if not e[0] in Builder.ways(b):
			continue
		var roof := b.roof
		var fits: Array = Builder.storeys(b, e[0])
		if e[0] != b.works:
			_construct(b, e[0])
			if e[0] == Works.RC:
				b.roof = roof
		if e[0] in [Works.DECK, Works.BRICK]:
			b.bay = 3.0
			b.storey = 3.0 if e[0] == Works.DECK else 3.2
		b.floors = e[1] if e[1] in fits else fits[-1]
		if e[2] >= 0:
			b.wall = PAINT[e[2]][0]
			b.stripe = PAINT[e[2]][1]
	buildings.assign(buildings.filter(func(b): return not b.gone))
	by_block = {}
	for i in buildings.size():   # its number is its place in the list
		var b := buildings[i]
		b.seed = i + 1
		if not by_block.has(b.block):
			by_block[b.block] = []
		by_block[b.block].append(b)

static func _add(b: Building, rng: RandomNumberGenerator) -> void:
	b.block = block_of(b.pos.x, b.pos.z)
	b.seed = buildings.size() + 1
	var top := b.size()
	for i in rng.randi_range(1, 2):       # machines and water tanks, each on the middle of one bay
		var s := Vector3(rng.randf_range(1.5, 2.4), rng.randf_range(1.1, 2.2), rng.randf_range(1.4, 2.2))
		var at := Vector2((rng.randi_range(0, b.bays.x - 1) + 0.5 - b.bays.x * 0.5) * b.bay, (rng.randi_range(0, b.bays.y - 1) + 0.5 - b.bays.y * 0.5) * b.bay)
		if b.roof.is_empty() or Vector2(b.roof[0][0].x, b.roof[0][0].z).distance_to(at) > 1.0:
			b.roof.append([Vector3(at.x, s.y * 0.5, at.y), s, [Color(0.60, 0.63, 0.66), Color(0.45, 0.48, 0.52), b.stripe][rng.randi() % 3]])
	assert(top.y > 0.0)
	buildings.append(b)
	if not by_block.has(b.block):
		by_block[b.block] = []
	by_block[b.block].append(b)

## Up to 3 x 3 buildings along the pavements of a block, high in the middle of town and low at its edge.
static func _fill_block(bx: int, bz: int, rng: RandomNumberGenerator) -> void:
	const FROM := 10.45
	const ROOM := BLOCK - FROM * 2.0
	var cut := func() -> Array:      # bays per lot, and where the lots begin
		while true:
			var n := [rng.randi_range(3, 5), rng.randi_range(3, 4), rng.randi_range(3, 5)]
			var sum: float = (n[0] + n[1] + n[2]) * 3.0 + 1.5
			if sum < ROOM - 4.4:
				var free := (ROOM - sum) * 0.5
				return [n, [FROM, FROM + n[0] * 3.0 + 0.5 + free, BLOCK - FROM - n[2] * 3.0 - 0.5]]
		return []
	var xs: Array = cut.call()
	var zs: Array = cut.call()
	for i in 3:
		for k in 3:
			if rng.randf() < (0.55 if i == 1 and k == 1 else 0.07):
				if i == 1 and k == 1:
					for t in 2:
						park_trees.append(Vector3(bx * BLOCK + 34.0 + rng.randf_range(-4, 4), 0, bz * BLOCK + 32.0 + t * 5.0))
				continue
			var b := Building.new()
			b.bays = Vector2i(xs[0][i], zs[0][k])
			b.pos = Vector3(bx * BLOCK + xs[1][i] + b.bays.x * 1.5 + 0.25, 0, bz * BLOCK + zs[1][k] + b.bays.y * 1.5 + 0.25)
			var out := Vector2(b.pos.x, b.pos.z).distance_to(DOWNTOWN) / 270.0
			var want := lerpf(12.5, 2.4, clampf(pow(out, 0.62), 0.0, 1.0)) + rng.randf_range(-1.6, 2.2)
			if b.bays == Vector2i(4, 4) and want > 7.0:      # the high ones have wider bays and storeys
				b.bays = Vector2i(3, 3)
				b.bay = 4.0
				b.storey = 3.6
				want += 3.0
			b.floors = clampi(roundi(want), 2, 14)
			var per := (b.bays.x + 1) * (b.bays.y + 1) + b.bays.x * b.bays.y + 4 * (b.bays.x + b.bays.y)
			b.floors = mini(b.floors, MAX_PIECES / per)
			var p: Array = PAINT[rng.randi() % PAINT.size()]
			b.wall = p[0]
			b.stripe = p[1]
			if buildings.slice(0, MIDDLE.size() + LANDMARKS.size()).any(func(m): return m.rect(2.2 if m.works != Works.SITE else 4.2).intersects(b.rect())):
				continue
			_add(b, rng)

static func _park(c: Vector2, rng: RandomNumberGenerator) -> void:
	for i in 26:
		var p := c + Vector2(rng.randf_range(-22, 22), rng.randf_range(-22, 22))
		if p.distance_to(c) > 11.0 and minf(absf(p.x - c.x), absf(p.y - c.y)) > 3.0:
			if park_trees.all(func(t): return Vector2(t.x, t.z).distance_to(p) > 4.2):
				park_trees.append(Vector3(p.x, 0, p.y))

static func _streets() -> void:
	for i in range(-R, R + 1):
		for k in range(-R, R):
			for s: float in [-1.0, 1.0]:
				for u: float in [15.5, 27.0, 41.0, 52.5]:
					street_trees.append(Vector3(i * BLOCK + 8.2 * s, 0, k * BLOCK + u))
					street_trees.append(Vector3(k * BLOCK + u, 0, i * BLOCK + 8.2 * s))
				for u: float in [11.0, 34.0, 57.0]:
					lamps.append([Vector3(i * BLOCK + 6.2 * s, 0, k * BLOCK + u), 0.0 if s < 0 else PI])
				for u: float in [22.0, 46.0]:
					lamps.append([Vector3(k * BLOCK + u, 0, i * BLOCK + 6.2 * s), -PI * 0.5 if s > 0 else PI * 0.5])

static func _shore(rng: RandomNumberGenerator) -> void:
	for i in 1100:
		var a := rng.randf() * TAU
		var d := rng.randf_range(-44.0, 5.0)
		var rad := coast(a) + d
		var p := Vector3(cos(a) * rad, 0, sin(a) * rad)
		if maxf(absf(p.x), absf(p.z)) < EDGE + WALK + 4.0 or palms.any(func(q): return q.distance_to(p) < 7.5):
			continue
		if Land.HARBOUR.grow(12.0).has_point(Vector2(p.x, p.z)) or Land.near_river(p.x, p.z) < 4.0 or Land.near_road(p.x, p.z) < 7.0:
			continue
		p.y = height(p.x, p.z)
		palms.append(p)
