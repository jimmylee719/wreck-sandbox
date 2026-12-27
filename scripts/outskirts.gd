class_name Outskirts
## What people built outside the city (C16): the suburb across the river, farms, the harbour with its factories, the
## bridges. Only numbers; the buildings are added to City.buildings, after those of the city.

const LOTS := 5                  # along each side of a block of the suburb
const SEG := 3.95                # length of a piece of fence
const ROOFS := [Color(0.86, 0.42, 0.20), Color(0.72, 0.26, 0.20), Color(0.30, 0.42, 0.54), Color(0.88, 0.52, 0.24), Color(0.36, 0.48, 0.40)]
const WALLS := [Color(0.95, 0.93, 0.86), Color(0.96, 0.86, 0.66), Color(0.86, 0.90, 0.92), Color(0.93, 0.78, 0.68), Color(0.82, 0.88, 0.78), Color(0.90, 0.90, 0.88)]
## Farmyards: middle, which way the road is
const YARDS := [[Vector2(-104, -462), Vector3.RIGHT], [Vector2(196, -440), Vector3.LEFT], [Vector2(62, -582), Vector3.BACK], [Vector2(-182, -596), Vector3.BACK], [Vector2(-222, -452), Vector3.LEFT], [Vector2(96, -500), Vector3.FORWARD]]
const BRIDGES := [Works.ARCH, Works.STONE, Works.BEAMS]

static var fences: Array = []    # [place, yaw, which kind]
static var boxes: Array = []     # containers: [place, yaw, colour]
static var trees: Array[Vector3] = []
static var lamps: Array = []     # as City.lamps
static var slots: Array = []     # where cars park: [building, place, the way out]
static var bridges := {}         # Land.Road -> [building...]

static func _put(works: int, at: Vector3, bays: Vector2i, floors: int, bay: float, storey: float, out: Vector3, wall: Color, stripe: Color) -> City.Building:
	var b := City.Building.new()
	b.works = works
	b.pos = at
	b.turn = {Vector3.FORWARD: 0, Vector3.BACK: 2, Vector3.LEFT: 1, Vector3.RIGHT: 3}[out]
	b.bays = bays if b.turn % 2 == 0 else Vector2i(bays.y, bays.x)
	b.floors = floors
	b.bay = bay
	b.storey = storey
	b.wall = wall
	b.stripe = stripe
	b.block = City.block_of(at.x, at.z)
	b.seed = City.buildings.size() + 1
	City.buildings.append(b)
	if not City.by_block.has(b.block):
		City.by_block[b.block] = []
	City.by_block[b.block].append(b)
	return b

static func _paint(a: Vector3, b: Vector3, what: int) -> void:
	var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z))
	var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z))
	var r := Rect2i(Vector2i(((lo + Vector2.ONE * Land.HALF) * 0.5).round()), Vector2i(((hi - lo) * 0.5).round()).max(Vector2i.ONE))
	Land.cover_map.fill_rect(r, Color8(what, 0, 0))

static func plan() -> void:
	fences = []
	boxes = []
	trees = []
	lamps = []
	slots = []
	bridges = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	_suburb(rng)
	_farms(rng)
	_harbour(rng)
	_span()
	Outlet.plan()
	Zoo.plan()
	Farm.plan()
	Park.plan()
	WorksPark.track()            # worked out here once: the plans are drawn on several threads (buildings.gd)
	Airport.plan()
	Aquarium.plan()

# ---------------------------------------------------------------- the suburb

static func _suburb(rng: RandomNumberGenerator) -> void:
	for c in Land.COLS.size() - 1:
		for r in Land.ROWS.size() - 1:
			var z0: float = Land.ROWS[r]
			if c == 1 and r == 1:      # a green in the middle
				for i in 26:
					trees.append(Vector3(rng.randf_range(Land.COLS[c + 1] + 9, Land.COLS[c] - 9), 0, z0 + rng.randf_range(9, 86)))
				continue
			for side in 2:
				var road: float = Land.COLS[c + side]
				var out := Vector3.RIGHT if side == 0 else Vector3.LEFT
				for i in LOTS:
					_lot(Vector3(road, 0, z0 + 8.0 + (i + 0.5) * SEG * 4.0), out, i, rng)
	for x: float in Land.COLS:
		for r in Land.ROWS.size() - 1:
			for u: float in [24.0, 71.0]:
				lamps.append([Vector3(x - 4.9, 0, Land.ROWS[r] + u), 0.0])

## One house and its garden. `at`: on the middle of the road in front of it, `out`: from the house to the road.
static func _lot(at: Vector3, out: Vector3, i: int, rng: RandomNumberGenerator) -> void:
	var bays := Vector2i(3 if rng.randf() < 0.7 else 2, 3)
	var deep := bays.y * 3.0 * 0.5
	var pos := at - out * (12.4 + deep + rng.randf_range(0.0, 2.0))
	var b := _put(Works.HOUSE, pos, bays, 3 if rng.randf() < 0.3 else 2, 3.0, 3.0, out, WALLS[rng.randi() % WALLS.size()], ROOFS[rng.randi() % ROOFS.size()])
	var right := b.basis() * Vector3.RIGHT
	b.out = out
	b.door = pos + out * (deep + 0.25) + right * (bays.x / 2 + 0.5 - bays.x * 0.5) * 3.0
	var garage := right * (0.5 - bays.x * 0.5) * 3.0
	var front := pos + out * deep
	var far := (at - pos).dot(out)
	_paint(front + garage - right * 1.4 - out * 0.0, pos + out * (far - 4.0) + garage + right * 1.4, Land.PLAZA)
	slots.append([b.seed - 1, front + garage + out * 3.6, out])
	var kind := rng.randi() % 3
	for k in 8:                  # between the neighbours
		var p := at - out * (5.4 + (k + 0.5) * SEG)
		fences.append([p - right * SEG * 2.0, atan2(out.x, out.z) + PI * 0.5, kind])
		if (i == LOTS - 1) == (right.z > 0.0) and (i == LOTS - 1 or i == 0):
			fences.append([p + right * SEG * 2.0, atan2(out.x, out.z) + PI * 0.5, kind])
	for k in 4:
		var u := (k - 1.5) * SEG
		if out == Vector3.RIGHT:
			fences.append([at - out * (5.4 + SEG * 8.0) + right * u, atan2(out.x, out.z), kind])
		if absf(u - garage.dot(right)) > 3.0 and absf(u - (b.door - pos).dot(right)) > 2.4:
			fences.append([at - out * 5.4 + right * u, atan2(out.x, out.z), kind])
	var back := pos - out * (deep + 3.0)
	match rng.randi() % 4:
		0: _paint(back - right * 4.0, back - right * 0.0 - out * 8.0, Land.POOL)
		1: _paint(back - right * 5.0, back + right * 1.0 - out * 6.0, Land.CABBAGE)
	trees.append(back + right * rng.randf_range(3.5, 5.5) - out * rng.randf_range(1.0, 7.0))
	if rng.randf() < 0.6:
		trees.append(front + right * rng.randf_range(5.0, 6.4) + out * rng.randf_range(2.0, 5.0))

# ---------------------------------------------------------------- farms

static func _farms(rng: RandomNumberGenerator) -> void:
	for y: Array in YARDS:
		var m := Vector3(y[0].x, 0, y[0].y)
		var out: Vector3 = y[1]
		var right := Basis(Vector3.UP, {Vector3.FORWARD: 0, Vector3.BACK: 2, Vector3.LEFT: 1, Vector3.RIGHT: 3}[out] * PI * 0.5) * Vector3.RIGHT
		var b := _put(Works.HOUSE, m + right * 12.0, Vector2i(3, 3), 2, 3.0, 3.0, out, WALLS[rng.randi() % 3], ROOFS[rng.randi() % 2])
		b.out = out
		b.door = b.pos + out * 4.75
		_put(Works.DEPOT, m - right * 8.0 - out * 2.0, Vector2i(4, 5), 1, 3.0, 4.6, out, Color(0.70, 0.22, 0.17), Color(0.40, 0.44, 0.48))
		for k in 1 + rng.randi() % 2:
			_put(Works.SILO, m - right * (18.5 - 0.0) + out * (3.0 - k * 7.0), Vector2i(2, 2), 5, 2.4, 2.2, out, Color(0.80, 0.82, 0.84), Color(0.7, 0.7, 0.7))
		_paint(m - right * 20.0 - out * 13.0, m + right * 20.0 + out * 13.0, Land.GRAVEL)
		_paint(m - right * 2.0, m + right * 3.0 + out * 26.0, Land.GRAVEL)
		slots.append([b.seed - 1, m + right * 3.0 + out * 4.0, out])
		trees.append(m + right * 18.0 - out * 9.0)
		trees.append(m + right * 5.0 - out * 11.0)

# ---------------------------------------------------------------- the harbour and its factories

static func _harbour(rng: RandomNumberGenerator) -> void:
	var n := Vector3.FORWARD
	var red := Color(0.90, 0.44, 0.14)
	for x: float in [-464.0, -430.0]:
		var b := _put(Works.MILL, Vector3(x, 0, 446), Vector2i(4, 4), 1, 6.0, 6.0, n, [Color(0.84, 0.80, 0.70), Color(0.66, 0.74, 0.78)][int(x) % 2 + (1 if x < -450 else 0)], Color(0.36, 0.50, 0.60))
		_park(b, 7)
		_put(Works.STACK, Vector3(x + 6.0, 0, 468), Vector2i(2, 2), 14, 2.6, 2.4, n, Color(0.80, 0.74, 0.68), red)
	var i := 0
	for x: float in [-394.0, -364.0, -334.0]:
		_park(_put(Works.DEPOT, Vector3(x, 0, 446), Vector2i(4, 5), 1, 5.0, 6.4, n, [Color(0.86, 0.87, 0.86), Color(0.36, 0.56, 0.70), Color(0.90, 0.80, 0.56)][i], [Color(0.24, 0.46, 0.66), Color(0.90, 0.90, 0.88), Color(0.50, 0.34, 0.26)][i]), 5)
		i += 1
	for t: Vector2 in [Vector2(-296, 440), Vector2(-274, 440), Vector2(-252, 440), Vector2(-285, 462), Vector2(-263, 462), Vector2(-241, 462)]:
		_put(Works.TANK, Vector3(t.x, 0, t.y), Vector2i(5, 5), 3, 3.2, 2.8, n, Color(0.92, 0.92, 0.90), [Color(0.86, 0.36, 0.20), Color(0.24, 0.48, 0.66)][int(t.x) % 2])
	var office := _put(Works.STEEL, Vector3(-240, 0, 396), Vector2i(4, 3), 4, 3.0, 3.0, Vector3.BACK, Color(0.86, 0.87, 0.86), Color(0.24, 0.40, 0.56))
	_park(office, 6)
	for x: float in [-430.0, -352.0, -274.0]:
		_put(Works.CRANE, Vector3(x, 0, 590), Vector2i(4, 4), 4, 4.0, 6.2, Vector3.BACK, red, WorksOut.BOXES[int(-x) % 6])
	_put(Works.SHIP, Vector3(-352, -4.4, 608.5), Vector2i(18, 3), 1, 4.0, 7.6, n, Color.WHITE, Color(0.86, 0.36, 0.20))
	for row in 3:                # stacks of containers, with lanes between them for the lorries
		for k in 5:
			for c in 34:
				var x := -486.0 + c * 6.4 + c / 6 * 7.0
				if x > -224.0 or c % 6 == 5 and row == 1:
					continue
				var high := roundi(clampf(rng.randf_range(-1.6, 3.4) + sin(c * 0.9 + row * 2.0), 0.0, 4.0))
				for h in high:
					boxes.append([Vector3(x, 1.28 + h * 2.56, 502.0 + row * 24.0 + k * 2.62), 0.0, rng.randi() % 6])
	for x in range(-470, -220, 42):
		lamps.append([Vector3(x, 0, 409.8), -PI * 0.5])
		lamps.append([Vector3(x, 0, 492.0), -PI * 0.5])

## Parking places in front of a building.
static func _park(b: City.Building, n: int) -> void:
	var right := b.basis() * Vector3.RIGHT
	var out := b.basis() * Vector3.FORWARD
	b.out = out
	var deep := absf(out.dot(b.size())) * 0.5
	b.door = b.pos + out * (deep + 0.1)
	for i in n:
		slots.append([b.seed - 1, b.pos + out * (deep + 6.0) + right * (i - (n - 1) * 0.5) * 3.0, out])

# ---------------------------------------------------------------- bridges

static func _span() -> void:
	for r in Land.roads:
		for s: Array in r.bridges:
			var a := r.at(s[0])
			var b := r.at(s[1])
			var m := (a + b) * 0.5
			var bed := Land.river_at(m.x, m.z).z - 3.5
			var bays := ceili((s[1] - s[0] + 2.5) / 3.5)
			var along_x := absf(b.x - a.x) > absf(b.z - a.z)
			var it := _put(BRIDGES[s[2]], Vector3(m.x, bed, m.z), Vector2i(bays, 3), 1, 3.5, r.at((s[0] + s[1]) * 0.5).y - bed, Vector3.FORWARD if along_x else Vector3.LEFT, Color.WHITE, Color.WHITE)
			if not bridges.has(r):
				bridges[r] = []
			bridges[r].append([it, s[0], s[1]])
