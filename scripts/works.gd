class_name Works
## How buildings are really put up (C22). For every kind of construction this draws up a plan: the parts, what
## each part rests on. Only data, no nodes. The same plan is used for the breakable building (structure.gd) and for
## the untouched picture of it (buildings.gd), so nobody sees the one take the place of the other.
## Everything is laid out with the street at -Z; the building is turned afterwards.

enum { RC, CORE, TOWER, STEEL, BRICK, PRECAST, HALL, TIMBER, SITE, DECK,
	HOUSE, DEPOT, MILL, TANK, SILO, STACK, CRANE, SHIP, ARCH, STONE, BEAMS,      # these are in works_out.gd
	TERMINAL, ATC, HANGAR,       # these in works_air.gd
	PIER, WHEEL, COASTER, CAROUSEL, GALLEON, GATE, STALL }      # and these in works_park.gd
const NAMES := ["rc", "core", "tower", "steel", "brick", "precast", "hall", "timber", "site", "deck",
	"house", "depot", "mill", "tank", "silo", "stack", "crane", "ship", "arch", "stone", "beams",
	"terminal", "atc", "hangar",
	"pier", "wheel", "coaster", "carousel", "galleon", "gate", "stall"]
const GEARS := [TANK, SILO, STACK, CRANE, SHIP, ARCH, STONE, BEAMS, PIER, WHEEL, COASTER, CAROUSEL, GALLEON, GATE, STALL]      # nobody lives or works in these
enum { POST, BEAM, BRACE, SKIN, GEAR }      # what a part does: carries down, spans, stops swaying, keeps the rain out, stands about
const COLUMN := 0                # the same numbers as in structure.gd
const SLAB := 1
const WALL := 2

const OUT: Array[Vector3] = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]
const T := 0.3                   # thickness of a floor
const GAP := 0.02
const CONCRETE := Color(0.70, 0.70, 0.68)
const RAW := Color(0.60, 0.59, 0.57)
const FLOOR := Color(0.80, 0.84, 0.88)
const RED_LEAD := Color(0.66, 0.27, 0.19)          # primer on steel
const STEEL_GREY := Color(0.56, 0.60, 0.65)
const WOOD := Color(0.62, 0.43, 0.26)
const TILE := Color(0.80, 0.38, 0.20)
const GLASS := Color(0.36, 0.62, 0.88, 0.0)        # alpha 0: may be lit at night
const WHITE := Color(0.93, 0.93, 0.91)
const DARK := Color(0.16, 0.20, 0.26)
const HOLE := Color(0.12, 0.15, 0.2)
const YELLOW := Color(0.95, 0.72, 0.14)

## Two paints are chosen per building: walls and trim. In a plan they are marked by a negative red.
static func paint(shade := 1.0) -> Color:
	return Color(-1, shade, 0)
static func trim(shade := 1.0) -> Color:
	return Color(-2, shade, 0)
static func mixed(c: Color, wall: Color, stripe: Color) -> Color:
	if c.r >= 0.0:
		return c
	var p := wall if c.r > -1.5 else stripe
	return Color(minf(p.r * c.g, 1.0), minf(p.g * c.g, 1.0), minf(p.b * c.g, 1.0))

class Part:
	var kind := 0
	var level := 0
	var pos := Vector3.ZERO
	var turn := Basis.IDENTITY
	var size := Vector3.ONE      # of the solid block
	var boxes: Array = []        # [centre, size, colour, Basis or null]
	var panes: Array = []        # which of the boxes are glass
	var clear := false           # a broken pane leaves nothing (otherwise one looks into a dark room)
	var role := 0
	var mass := 2.0
	var need := 0                # how many of the parts it rests on must be there (0: the storey as a whole decides)
	var loose := false           # comes off by itself, not together with its neighbours
	var apart := false           # not part of the building's weight (tower crane, scaffold)
	var core := false
	var home := false
	var rank := 0.0
	var along_x := false
	var near: Array[int] = []    # the parts it touches

class Plan:
	var kind := 0
	var bx := 3                  # bays along the street
	var bz := 3
	var n := 3
	var bay := 3.0
	var h := 3.0
	var parts: Array[Part] = []
	var joints: Array = []       # [part, part or -1 for the ground, strength, does the first rest on the second]
	var hollow: Array[AABB] = [] # nobody ever looks in there from outside
	var fixed: Array = []        # boxes that cannot break: plinths, floors on the ground, fences
	var ball := Vector3.ZERO     # where the tuned mass damper hangs
	var pace := 0                # ticks between one part falling and the next that rested on it
	var cling := 0.6             # share of the joints between falling parts that hold
	var deep := 1.0              # how far down the foundation needs solid ground
	var feet: Array[Vector2] = []
	var strips := false          # foundations run under the walls
	func w() -> float: return bx * bay
	func d() -> float: return bz * bay
	func at(i: float, j: float) -> Vector2:
		return Vector2((i - bx * 0.5) * bay, (j - bz * 0.5) * bay)
	func add(kind_: int, level: int, pos: Vector3, size: Vector3, boxes: Array, role: int) -> int:
		var p := Part.new()
		p.kind = kind_
		p.level = level
		p.pos = pos
		p.size = size
		p.boxes = boxes
		p.role = role
		var usual: float = [3.0, 6.0, 2.0][kind_]
		p.mass = usual * clampf(size.x * size.y * size.z / [0.67, 2.7, 0.95][kind_], 0.4, 1.15)      # thin parts are lighter
		parts.append(p)
		return parts.size() - 1
	func join(a: int, b: int, strength: float, rests := false) -> void:
		joints.append([a, b, strength, rests])
		if b >= 0:
			parts[a].near.append(b)
			parts[b].near.append(a)
	func glass(i: int, panes: Array, clear: bool, face: int, u: int) -> void:
		var p := parts[i]
		p.panes = panes
		p.clear = clear
		p.home = true
		p.rank = Structure.home_rank(kind * 7 + bx, face, u, p.level)
		p.along_x = face < 2

## A box on a wall: u along it, y up, o out of it.  `a`: turned in the plane of the wall.
static func on(face: int, boxes: Array) -> Array:
	var out := []
	for b in boxes:
		var c: Vector3 = b[0]
		var s: Vector3 = b[1]
		var a: float = b[3] if b.size() > 3 else 0.0
		var o := c.z * (-1.0 if face == 0 or face == 2 else 1.0)
		if face < 2:
			out.append([Vector3(c.x, c.y, o), s, b[2], Basis(Vector3.BACK, a) if a != 0.0 else null])
		else:
			out.append([Vector3(o, c.y, c.x), Vector3(s.z, s.y, s.x), b[2], Basis(Vector3.RIGHT, -a) if a != 0.0 else null])
	return out

static func wide(face: int, s: Vector3) -> Vector3:
	return s if face < 2 else Vector3(s.z, s.y, s.x)

## The bays of the outer walls: [face, number along it, middle, cell behind it, first corner, second corner]
static func edge(p: Plan) -> Array:
	var out := []
	for f in 4:
		for b in (p.bx if f < 2 else p.bz):
			if f < 2:
				var j := 0 if f == 0 else p.bz
				out.append([f, b, p.at(b + 0.5, j), Vector2i(b, 0 if f == 0 else p.bz - 1), Vector2i(b, j), Vector2i(b + 1, j)])
			else:
				var i := 0 if f == 2 else p.bx
				out.append([f, b, p.at(i, b + 0.5), Vector2i(0 if f == 2 else p.bx - 1, b), Vector2i(i, b), Vector2i(i, b + 1)])
	return out

static func plan(kind: int, bays: Vector2i, floors: int, bay: float, storey: float) -> Plan:
	var p := Plan.new()
	p.kind = kind
	p.bx = bays.x
	p.bz = bays.y
	p.n = floors
	p.bay = bay
	p.h = storey
	match kind:
		CORE, TOWER: _core(p)
		STEEL: _steel(p)
		BRICK: _brick(p)
		PRECAST: _precast(p)
		HALL, DEPOT: _hall(p)
		TIMBER: _timber(p)
		SITE: _site(p)
		DECK: _deck(p)
		_:
			if kind >= PIER:
				WorksPark.fill(p)
			elif kind >= TERMINAL:
				WorksAir.fill(p)
			else:
				WorksOut.fill(p)
	return p

## Number of blocks per storey, to keep a building breakable without stutter.
static func per_storey(kind: int, bays: Vector2i) -> int:
	var x := bays.x
	var z := bays.y
	match kind:
		CORE, TOWER: return 2 * (x + z) * 2 + x * z - (x - 2) * (z - 2) + 2 * (x + z - 4)
		STEEL: return (x + 1) * (z + 1) + x * z + 4 * (x + z) + 4
		BRICK: return 2 * (x + 1) * z + 4 * x + x * z
		PRECAST: return (x + 1) * z + 2 * x + x * z
	return (x + 1) * (z + 1) + x * z + 4 * (x + z)

# ---------------------------------------------------------------- a frame: columns and floors, storey by storey

## Columns and floors joined the way the plain concrete building of structure.gd is. Returns [columns, floors].
static func _frame(p: Plan, col: Callable, slab: Callable, strong: Vector2) -> Array:
	var cols := {}
	var cells := {}
	var hc := p.h - T
	for k in p.n:
		for i in p.bx + 1:
			for j in p.bz + 1:
				var a := p.at(i, j)
				var c: Array = col.call(k, i, j)
				var id := p.add(COLUMN, k, Vector3(a.x, k * p.h + hc * 0.5, a.y), c[0], c[1], POST)
				cols[Vector3i(i, j, k)] = id
				p.join(id, cols[Vector3i(i, j, k - 1)] if k > 0 else -1, strong.x)
				if k > 0:
					p.join(id, cells[Vector3i(mini(i, p.bx - 1), mini(j, p.bz - 1), k - 1)], strong.y)
		for x in p.bx:
			for z in p.bz:
				var a := p.at(x + 0.5, z + 0.5)
				var size := Vector3(p.bay - GAP, T - GAP, p.bay - GAP)
				var id := p.add(SLAB, k, Vector3(a.x, (k + 1) * p.h - T * 0.5, a.y), size, slab.call(k, x, z, size), BEAM)
				cells[Vector3i(x, z, k)] = id
				for q in 4:
					p.join(id, cols[Vector3i(x + q % 2, z + q / 2, k)], strong.y)
				if x > 0:
					p.join(id, cells[Vector3i(x - 1, z, k)], strong.y)
				if z > 0:
					p.join(id, cells[Vector3i(x, z - 1, k)], strong.y)
	for i in p.bx + 1:
		for j in p.bz + 1:
			p.feet.append(p.at(i, j))
	return [cols, cells]

## Something that fills (part of) a bay of the outer wall and is held by the frame round it.
static func _infill(p: Plan, k: int, e: Array, f: Array, pos: Vector3, size: Vector3, boxes: Array, role: int, hp: float, left := true, right := true) -> int:
	var id := p.add(WALL, k, pos, size, boxes, role)
	if left:
		p.join(id, f[0][Vector3i(e[4].x, e[4].y, k)], hp)
	if right:
		p.join(id, f[0][Vector3i(e[5].x, e[5].y, k)], hp)
	p.join(id, f[1][Vector3i(e[3].x, e[3].y, k)], hp)
	p.join(id, f[1][Vector3i(e[3].x, e[3].y, k - 1)] if k > 0 else -1, hp)
	return id

static func _slab_boxes(size: Vector3, top: Color, rim: Color) -> Array:
	return [[Vector3(0, 0.01, 0), Vector3(size.x - 0.02, size.y, size.z - 0.02), top, null], [Vector3(0, -0.03, 0), Vector3(size.x + 0.04, size.y - 0.04, size.z + 0.04), rim, null]]

static func _roof_unit(p: Plan, on_part: int, pos: Vector3, size: Vector3, col: Color) -> void:
	var id := p.add(WALL, p.n, pos + Vector3(0, size.y * 0.5, 0), size, [[Vector3.ZERO, size, col, null], [Vector3(0, size.y * 0.5, 0), Vector3(size.x * 0.6, 0.1, size.z * 0.6), DARK, null]], GEAR)
	p.join(id, on_part, 140.0, true)
	p.parts[id].need = 1

# ---------------------------------------------------------------- concrete core, glass curtain wall

## The core (lifts, stairs, pipes) is poured first and stands by itself. Floors reach from it to thin columns at the
## edge. The glass carries nothing: every pane hangs on the floor above it.
static func _core(p: Plan) -> void:
	var tall := p.kind == TOWER
	p.cling = 0.55
	p.deep = 6.0
	var hc := p.h - T
	var cols := {}
	var cells := {}
	var core := {}               # storey -> its walls
	var top := p.n - (1 if tall else 0)      # the damper hangs in the last storey of the tower
	var cw := 0.95 if tall else 0.42
	var steel := WHITE if tall else STEEL_GREY
	var glass: Color = Color(0.24, 0.52, 0.62) if tall else [Color(0.30, 0.58, 0.82), Color(0.30, 0.62, 0.64), Color(0.42, 0.52, 0.60)][(p.bx * 2 + p.bz + p.n / 3) % 3]
	for k in p.n:
		# the core
		core[k] = []
		if k < top:
			for f in 4:
				var len := (p.bx - 2) if f < 2 else (p.bz - 2)
				for b in len:
					var a: Vector2 = [p.at(b + 1.5, 1), p.at(b + 1.5, p.bz - 1), p.at(1, b + 1.5), p.at(p.bx - 1, b + 1.5)][f]
					var out := 0.0
					var s := Vector3(p.bay - 0.34 if f < 2 else p.bay + 0.26, p.h - GAP, 0.34)
					var boxes := [[Vector3.ZERO, s, CONCRETE], [Vector3(0, s.y * 0.5 - 0.06, 0), Vector3(s.x, 0.06, s.z + 0.03), RAW]]
					if f < 2:        # lift doors and the door to the stairs
						for q in (2 if tall else 1):
							boxes.append([Vector3(-0.5, -s.y * 0.5 + 1.1 + q * p.h * 0.5, 0), Vector3(1.0, 2.1, s.z + 0.05), Color(0.62, 0.66, 0.70)])
							boxes.append([Vector3(-0.5, -s.y * 0.5 + 1.1 + q * p.h * 0.5, 0), Vector3(0.04, 2.1, s.z + 0.08), DARK])
							boxes.append([Vector3(0.75, -s.y * 0.5 + 1.1 + q * p.h * 0.5, 0), Vector3(0.7, 2.0, s.z + 0.05), Color(0.35, 0.60, 0.42)])
					var id := p.add(WALL, k, Vector3(a.x, k * p.h + p.h * 0.5, a.y), wide(f, s), on(f, boxes), BRACE)
					var q := p.parts[id]
					q.core = true
					q.mass = 8.0
					for o: int in core[k]:
						p.join(id, o, 2600.0)
					if k == 0:
						p.join(id, -1, 2600.0, true)
						q.need = 1
					core[k].append(id)
			if k > 0:
				for id: int in core[k]:
					for o: int in core[k - 1]:
						p.join(id, o, 2600.0, true)
					p.parts[id].need = ceili(core[k - 1].size() * 0.45)
		# thin columns round the edge
		for i in p.bx + 1:
			for j in p.bz + 1:
				if i > 0 and i < p.bx and j > 0 and j < p.bz:
					continue
				var a := p.at(i, j)
				var s := Vector3(cw, hc - GAP, cw)
				var id := p.add(COLUMN, k, Vector3(a.x, k * p.h + hc * 0.5, a.y), s, [[Vector3.ZERO, s, steel, null]], POST)
				cols[Vector3i(i, j, k)] = id
				p.join(id, cols[Vector3i(i, j, k - 1)] if k > 0 else -1, 1300.0 if tall else 800.0, true)
				p.parts[id].need = 1
				if k > 0:
					p.join(id, cells[Vector3i(mini(i, p.bx - 1), mini(j, p.bz - 1), k - 1)], 380.0)
				if k == 0:
					p.feet.append(a)
		# floors between the two
		for x in p.bx:
			for z in p.bz:
				var inner := x > 0 and x < p.bx - 1 and z > 0 and z < p.bz - 1
				if inner and k < top - 1:
					continue
				var a := p.at(x + 0.5, z + 0.5)
				var s := Vector3(p.bay - (0.36 if inner else GAP), T - GAP, p.bay - (0.36 if inner else GAP))
				var boxes := _slab_boxes(s, paint(0.62) if k == p.n - 1 else FLOOR, STEEL_GREY)
				for q: float in [-0.3, 0.3]:
					boxes.append([Vector3(q * s.x, -0.27, 0), Vector3(0.14, 0.26, s.z - 0.1), RED_LEAD, null])
				if tall and not inner:       # the floor halfway up this double storey
					boxes.append([Vector3(0, -p.h * 0.5, 0), s, FLOOR, null])
				var id := p.add(SLAB, k, Vector3(a.x, (k + 1) * p.h - T * 0.5, a.y), s, boxes, BEAM)
				cells[Vector3i(x, z, k)] = id
				var rests := 0
				for q in 4:
					var c := Vector3i(x + q % 2, z + q / 2, k)
					if cols.has(c):
						p.join(id, cols[c], 420.0, true)
						rests += 1
				if not core[k].is_empty():
					for w: int in core[k]:
						var o := p.parts[w].pos
						if Vector2(o.x, o.z).distance_to(a) < p.bay * 0.52:
							p.join(id, w, 520.0, true)
							rests += 1
				if x > 0 and cells.has(Vector3i(x - 1, z, k)):
					p.join(id, cells[Vector3i(x - 1, z, k)], 300.0, inner)
				if z > 0 and cells.has(Vector3i(x, z - 1, k)):
					p.join(id, cells[Vector3i(x, z - 1, k)], 300.0, inner)
				p.parts[id].need = 2 if rests != 1 else 1
		# the glass skin
		for e in edge(p):
			var f: int = e[0]
			var out := 0.12 if tall else 0.17
			var width := p.bay - GAP if not tall else p.bay - cw
			var s := Vector3(width, p.h - GAP, 0.12)
			var c: Vector3 = Vector3(e[2].x, k * p.h + p.h * 0.5, e[2].y) + OUT[f] * out
			var held: int = cells[Vector3i(e[3].x, e[3].y, k)]
			var belt := tall and k % 5 == 4
			if tall and k == p.n - 1:
				continue
			var boxes := []
			var panes := []
			if belt:             # storeys full of steel trusses tie the outer columns to the core
				var l := Vector2(width, p.h - 0.7).length()
				var a := atan2(p.h - 0.7, width)
				boxes = [[Vector3(0, 0, -0.3), Vector3(width, s.y, 0.06), DARK], [Vector3(0, 0, 0.06), Vector3(l, 0.42, 0.3), WHITE, a], [Vector3(0, 0, 0.06), Vector3(l, 0.42, 0.3), WHITE, -a],
					[Vector3(0, s.y * 0.5 - 0.2, 0.06), Vector3(width, 0.4, 0.34), WHITE], [Vector3(0, -s.y * 0.5 + 0.2, 0.06), Vector3(width, 0.4, 0.34), WHITE]]
			else:
				var rows := 2 if tall else 1
				var rh := s.y / rows
				for r in rows:
					var y0 := -s.y * 0.5 + rh * r
					for q in 2:
						var tint: float = [1.0, 0.9, 0.96][(k * 5 + e[1] * 3 + q + f + r * 2) % 3]
						panes.append(boxes.size())
						boxes.append([Vector3((q - 0.5) * width * 0.5, y0 + rh * 0.44, 0), Vector3(width * 0.5 - 0.06, rh * 0.80, 0.08), Color(glass.r * tint, glass.g * tint, glass.b * tint, 0.0)])
					boxes.append([Vector3(0, y0 + rh * 0.92, 0), Vector3(width, rh * 0.16, 0.12), paint(0.9)])
					boxes.append([Vector3(0, y0 + 0.03, 0.03), Vector3(width, 0.07, 0.14), WHITE])
				for q in 3:
					boxes.append([Vector3((q - 1) * (width * 0.5 - 0.03), 0, 0.05), Vector3(0.08, s.y, 0.2), trim() if tall else WHITE])
			var id := p.add(WALL, k, c, wide(f, s), on(f, boxes), BRACE if belt else SKIN)
			p.join(id, held, 150.0 if not belt else 700.0, true)
			p.parts[id].need = 1
			p.parts[id].loose = not belt
			if k > 0:
				p.join(id, cells[Vector3i(e[3].x, e[3].y, k - 1)], 110.0)
			if not belt:
				p.glass(id, panes, true, f, e[1])
	var w := p.w()
	var d := p.d()
	p.hollow.append(AABB(Vector3(-w * 0.5, 0, -d * 0.5), Vector3(w, p.n * p.h - (p.h if tall else 0.4), d)))
	var roof: int = cells[Vector3i(1, 1, p.n - 1)]
	var y := p.n * p.h
	if tall:
		p.ball = Vector3(0, y - p.h * 0.62, 0)
		# a crown and a spire
		for q in 4:
			var s := p.bay * (2.2 - q * 0.45)
			var id := p.add(WALL, p.n, Vector3(0, y + 0.9 + q * 1.8, 0), Vector3(s, 1.8 - GAP, s), [[Vector3.ZERO, Vector3(s, 1.5, s), paint(), null], [Vector3(0, 0.8, 0), Vector3(s + 0.4, 0.2, s + 0.4), trim(), null]], GEAR)
			p.join(id, roof if q == 0 else id - 1, 500.0, true)
			p.parts[id].need = 1
		var id := p.add(WALL, p.n, Vector3(0, y + 7.2 + 6.0, 0), Vector3(0.5, 12, 0.5), [[Vector3(0, -2, 0), Vector3(0.7, 8, 0.7), WHITE, null], [Vector3(0, 4, 0), Vector3(0.3, 4, 0.3), trim(), null]], GEAR)
		p.join(id, id - 1, 300.0, true)
		p.parts[id].need = 1
	else:
		_roof_unit(p, roof, Vector3(0, y, 0), Vector3(p.bay * 0.8, 1.9, p.bay * 0.7), CONCRETE)
		_roof_unit(p, cells[Vector3i(0, 0, p.n - 1)], Vector3(-w * 0.5 + p.bay * 0.6, y, -d * 0.5 + p.bay * 0.6), Vector3(1.6, 1.0, 1.4), STEEL_GREY)

# ---------------------------------------------------------------- steel frame

static func _dim(c: Color, f: float) -> Color:
	return Color(c.r, c.g * f, 0) if c.r < 0.0 else c.darkened(1.0 - f)

static func _i_beam(s: Vector3, col: Color) -> Array:
	return [[Vector3(0, 0, -s.z * 0.5 + 0.035), Vector3(s.x, s.y, 0.07), col, null], [Vector3(0, 0, s.z * 0.5 - 0.035), Vector3(s.x, s.y, 0.07), col, null], [Vector3.ZERO, Vector3(0.07, s.y, s.z - 0.1), _dim(col, 0.9), null],
		[Vector3(0, -s.y * 0.5 + 0.35, 0), Vector3(s.x + 0.06, 0.3, s.z + 0.05), _dim(col, 0.75), null]]      # the bolted splice

## Rolled steel columns and beams bolted together, stiffened by crosses of diagonals. Steel gives before it breaks.
static func _steel(p: Plan) -> void:
	p.cling = 0.9
	var f := _frame(p, func(k: int, _i: int, _j: int) -> Array:
			var s := Vector3(0.42, p.h - T - GAP, 0.42)
			return [s, _i_beam(s, trim())],
		func(k: int, _x: int, _z: int, s: Vector3) -> Array:
			var b := _slab_boxes(s, paint(0.6) if k == p.n - 1 else FLOOR, trim(0.9))
			b.append([Vector3(0, -0.28, 0), Vector3(0.16, 0.28, s.z - 0.1), RED_LEAD, null])
			for q: float in [-1.0, 1.0]:
				b.append([Vector3(0, -0.28, q * (s.z * 0.5 - 0.1)), Vector3(s.x - 0.4, 0.28, 0.14), RED_LEAD, null])
			return b,
		Vector2(1200, 620))
	for k in p.n:
		for e in edge(p):
			var face: int = e[0]
			var many := p.bx if face < 2 else p.bz
			var out: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][face]
			var mid := Vector3(e[2].x, k * p.h + (p.h - T) * 0.5, e[2].y)
			var clear := p.bay - 0.44
			for q in 2:
				var s := Vector3(clear * 0.5 - GAP, p.h - T - GAP, 0.16)
				var side := out.cross(Vector3.UP).abs() * (q - 0.5) * clear * 0.5
				var boxes := [[Vector3.ZERO, s, paint()], [Vector3(0, 0.25, 0.02), Vector3(s.x, s.y * 0.44, 0.18), GLASS], [Vector3(0, 0.25, 0.04), Vector3(0.06, s.y * 0.44, 0.18), DARK]]
				for r in 3:
					boxes.append([Vector3((r - 1) * s.x * 0.33, -s.y * 0.33, 0.05), Vector3(0.05, s.y * 0.3, 0.12), paint(0.86)])
				boxes.append([Vector3(0, s.y * 0.5 - 0.12, 0.04), Vector3(s.x, 0.24, 0.16), paint(0.8)])
				var id := _infill(p, k, e, f, mid + side + out * 0.06, wide(face, s), on(face, boxes), SKIN, 120.0, q == 0, q == 1)
				p.glass(id, [1], false, face, e[1] * 2 + q)
			if e[1] == many / 2 and not (face == 0 and k == 0):
				var len := Vector2(p.bay, p.h).length()
				var a := atan2(p.h, p.bay)
				var id := _infill(p, k, e, f, mid + out * 0.32, wide(face, Vector3(p.bay * 0.9, p.h - T, 0.12)),
					on(face, [[Vector3.ZERO, Vector3(len, 0.2, 0.14), trim(), a], [Vector3.ZERO, Vector3(len, 0.2, 0.13), trim(), -a], [Vector3.ZERO, Vector3(0.6, 0.6, 0.18), trim(0.8)]]), BRACE, 700.0)
				p.parts[id].mass = 1.5
	p.hollow.append(AABB(Vector3(-p.w() * 0.5, 0, -p.d() * 0.5), Vector3(p.w(), p.n * p.h - 0.4, p.d())))
	var a := p.at(1.5, p.bz - 0.5)
	_roof_unit(p, f[1][Vector3i(1, p.bz - 1, p.n - 1)], Vector3(a.x, p.n * p.h, a.y), Vector3(2.0, 1.4, 1.6), STEEL_GREY)

# ---------------------------------------------------------------- brick shophouses

## Old street houses side by side: brick walls between them carry the timber floors and the roof. No columns, no steel.
## On the street the ground floor stands back behind an arcade.
static func _brick(p: Plan) -> void:
	p.cling = 0.15
	p.pace = 5
	p.strips = true
	var hh := p.h * 0.5
	var party := {}              # [line, bay, half storey] -> part
	var floors := {}
	var front := {}
	for k in p.n:
		for i in p.bx + 1:
			for j in p.bz:
				var a := p.at(i, j + 0.5)
				for q in 2:
					var key := Vector3i(i, j, k * 2 + q)
					var s := Vector3(0.36, hh - GAP, p.bay - GAP)
					var y := k * p.h + hh * (q + 0.5)
					var id := -1
					if k == 0 and j == 0:
						if q == 0:        # a pillar of the arcade
							var ps := Vector3(0.52, p.h - 0.5, 0.52)
							id = p.add(COLUMN, 0, Vector3(a.x, ps.y * 0.5, p.at(0, 0).y + 0.1), ps - Vector3(0, GAP, 0), [[Vector3.ZERO, ps, paint(0.96), null], [Vector3(0, -ps.y * 0.5 + 0.25, 0), Vector3(0.62, 0.5, 0.62), CONCRETE, null], [Vector3(0, ps.y * 0.5 - 0.1, 0), Vector3(0.66, 0.2, 0.66), WHITE, null]], POST)
							p.join(id, -1, 420.0, true)
							p.parts[id].need = 1
						else:             # and the beam behind it
							var bs := Vector3(0.36, 0.5 - GAP, p.bay - GAP)
							id = p.add(WALL, 0, Vector3(a.x, p.h - 0.25, a.y), bs, [[Vector3.ZERO, bs, paint(0.9), null]], POST)
							p.join(id, party[Vector3i(i, 0, 0)], 300.0, true)
							p.parts[id].need = 1
					else:
						id = p.add(WALL, k, Vector3(a.x, y, a.y), s, [[Vector3.ZERO, s, paint(0.92 if q == 0 else 1.0), null], [Vector3(0, -s.y * 0.5 + 0.03, 0), Vector3(s.x + 0.02, 0.05, s.z), paint(0.72), null], [Vector3(0, 0, 0), Vector3(s.x + 0.02, 0.04, s.z), paint(0.8), null]], POST)
						if k == 0 and q == 0:
							p.join(id, -1, 260.0, true)
						else:
							p.join(id, party[Vector3i(i, j, k * 2 + q - 1)], 260.0, true)
						p.parts[id].need = 1
						p.parts[id].mass = 3.0
						if j > 0 and party.has(Vector3i(i, j - 1, k * 2 + q)):
							p.join(id, party[Vector3i(i, j - 1, k * 2 + q)], 150.0)
					party[key] = id
				if k == 0:
					p.feet.append(a)
		# timber floors span from wall to wall
		if k < p.n - 1:
			for x in p.bx:
				for z in p.bz:
					var a := p.at(x + 0.5, z + 0.5)
					var s := Vector3(p.bay - 0.38, 0.16, p.bay - GAP)
					var boxes := [[Vector3.ZERO, s, WOOD, null]]
					for q in 4:
						boxes.append([Vector3(0, -0.17, (q - 1.5) * s.z * 0.25), Vector3(s.x + 0.2, 0.2, 0.12), WOOD.darkened(0.25), null])
					var id := p.add(SLAB, k, Vector3(a.x, (k + 1) * p.h - 0.08, a.y), s, boxes, BEAM)
					p.parts[id].mass = 2.5
					p.join(id, party[Vector3i(x, z, k * 2 + 1)], 170.0, true)
					p.join(id, party[Vector3i(x + 1, z, k * 2 + 1)], 170.0, true)
					p.parts[id].need = 2
					floors[Vector3i(x, z, k)] = id
		# street and back walls: windows with white surrounds, shops on the ground floor
		for face in 2:
			for b in p.bx:
				var shop := k == 0 and face == 0
				var a := p.at(b + 0.5, 0 if face == 0 else p.bz)
				if shop:
					a = p.at(b + 0.5, 1)
				for q in 2:
					var s := Vector3((p.bay - 0.38) * 0.5 - GAP, p.h - GAP, 0.3)
					var boxes := []
					var pane := 1
					if shop:
						boxes = [[Vector3(0, s.y * 0.5 - 0.35, 0), Vector3(s.x, 0.7, 0.3), paint(0.9)], [Vector3(0, -0.35, 0), Vector3(s.x, s.y - 0.7, 0.12), Color(0.30, 0.46, 0.52, 0.0)],
							[Vector3(0, 0.75, 0.1), Vector3(s.x, 0.5, 0.2), [Color(0.80, 0.24, 0.18), Color(0.20, 0.45, 0.62), Color(0.90, 0.66, 0.20), Color(0.24, 0.52, 0.34)][(b * 3 + p.bx) % 4]], [Vector3((q - 0.5) * -s.x * 0.9, -0.35, 0.02), Vector3(0.1, s.y - 0.7, 0.2), WOOD]]
					else:
						boxes = [[Vector3.ZERO, s, paint()], [Vector3(0, 0.1, 0.02), Vector3(0.62, 1.35, 0.32), GLASS], [Vector3(0, 0.86, 0.05), Vector3(0.86, 0.2, 0.34), WHITE], [Vector3(0, 1.0, 0.05), Vector3(0.5, 0.12, 0.34), WHITE],
							[Vector3(0, -0.63, 0.07), Vector3(0.86, 0.1, 0.36), WHITE], [Vector3(0, 0.1, 0.05), Vector3(0.06, 1.35, 0.3), WHITE], [Vector3(0, s.y * 0.5 - 0.1, 0.05), Vector3(s.x, 0.16, 0.34), trim()]]
						for r in 3:
							boxes.append([Vector3(0, -s.y * 0.5 + 0.25 + r * 0.22, 0.006), Vector3(s.x, 0.03, 0.3), paint(0.78)])
					var id := p.add(WALL, k, Vector3(a.x + (q - 0.5) * (p.bay - 0.38) * 0.5, (k + 0.5) * p.h, a.y), s, on(face, boxes), SKIN if shop else POST)
					p.glass(id, [pane], false, face, b * 2 + q)
					var side := party[Vector3i(b + q, (1 if shop else 0) if face == 0 else p.bz - 1, k * 2)] as int
					if k == 0:
						p.join(id, -1, 200.0, true)
					elif k == 1 and face == 0:
						p.join(id, party[Vector3i(b + q, 0, 0)], 200.0, true)
					else:
						p.join(id, front[Vector3i(b * 2 + q, face, k - 1)], 200.0, true)
					p.join(id, side, 130.0)
					p.parts[id].need = 1
					front[Vector3i(b * 2 + q, face, k)] = id
				if face == 0 and k == 1 and b % 2 == 0:      # a sign that sticks out over the street
					var col: Color = [Color(0.84, 0.22, 0.18), Color(0.15, 0.42, 0.62), Color(0.95, 0.74, 0.22)][(b / 2 + p.bz) % 3]
					var s := Vector3(0.14, 1.7, 0.75)
					var id := p.add(WALL, k, Vector3(a.x + p.bay * 0.36, p.h * 1.5 + 0.1, a.y - 0.62), s, [[Vector3.ZERO, s, col, null], [Vector3.ZERO, Vector3(0.17, 1.4, 0.45), Color(0.98, 0.95, 0.85, 0.0), null]], GEAR)
					p.join(id, front[Vector3i(b * 2 + 1, 0, 1)], 60.0, true)
					p.parts[id].need = 1
					p.parts[id].mass = 0.6
	# pitched roof, the ridge along the street; stepped gables on the walls between the houses
	var top := p.n * p.h
	var d := p.d()
	const RISE := 1.7
	var run := d * 0.5 + 0.45
	var tilt := atan2(RISE, d * 0.5)
	var ends := p.n * 2 - 1
	for i in p.bx + 1:
		var a := p.at(i, 0)
		var boxes := []
		for q in 4:
			boxes.append([Vector3(0, (q + 0.5) * RISE / 4 - RISE * 0.5, 0), Vector3(0.36, RISE / 4, d * (1.0 - (q + 0.8) * 0.25) - 0.1), paint(0.94), null])
		var id := p.add(WALL, p.n, Vector3(a.x, top + RISE * 0.5, 0), Vector3(0.36, RISE - GAP, d * 0.6), boxes, POST)
		for j in p.bz:
			p.join(id, party[Vector3i(i, j, ends)], 170.0, true)
		p.parts[id].need = ceili(p.bz * 0.5)
		party[Vector3i(i, -1, 0)] = id
	for b in p.bx:
		var a := p.at(b + 0.5, 0)
		for side: float in [-1.0, 1.0]:
			var len := run / cos(tilt)
			var s := Vector3(p.bay - GAP, 0.2, len)
			var boxes := [[Vector3.ZERO, Vector3(s.x, 0.1, s.z), TILE.darkened(0.15), null], [Vector3(0, -0.12, 0), Vector3(s.x, 0.12, s.z - 0.5), WOOD, null]]
			for q in 5:
				boxes.append([Vector3((q - 2) * s.x * 0.2, 0.08, 0), Vector3(0.24, 0.1, s.z), TILE, null])
			boxes.append([Vector3(0, 0.16, -side * len * 0.5), Vector3(s.x + 0.02, 0.2, 0.34), TILE.darkened(0.3), null])
			var id := p.add(SLAB, p.n, Vector3(a.x, top + RISE * 0.5 + 0.06, side * (run * 0.5)), s, boxes, BEAM)
			p.parts[id].turn = Basis(Vector3.RIGHT, tilt * side)
			p.parts[id].mass = 3.0
			for q in 2:
				p.join(id, party[Vector3i(b + q, -1, 0)], 150.0, true)
			p.parts[id].need = 2
		# a parapet hides the gutter towards the street
		var ps := Vector3(p.bay - GAP, 0.9, 0.24)
		var id := p.add(WALL, p.n, Vector3(a.x, top + 0.45, -d * 0.5 - 0.02), ps, on(0, [[Vector3.ZERO, ps, paint()], [Vector3(0, 0.45, 0), Vector3(ps.x, 0.14, 0.34), WHITE], [Vector3(0, 0.62, 0), Vector3(ps.x * 0.5, 0.4, 0.24), paint()], [Vector3(0, 0.85, 0), Vector3(ps.x * 0.56, 0.12, 0.32), WHITE], [Vector3(0, 0.55, 0.05), Vector3(0.36, 0.36, 0.26), WHITE]]), SKIN)
		p.join(id, front[Vector3i(b * 2, 0, p.n - 1)], 120.0, true)
		p.join(id, front[Vector3i(b * 2 + 1, 0, p.n - 1)], 120.0, true)
		p.parts[id].need = 1
	var w := p.w()
	p.hollow.append(AABB(Vector3(-w * 0.5 + 0.1, 0, -d * 0.5 + p.bay + 0.1), Vector3(w - 0.2, top, d - p.bay - 0.2)))
	p.hollow.append(AABB(Vector3(-w * 0.5 + 0.1, p.h, -d * 0.5 + 0.1), Vector3(w - 0.2, top - p.h, p.bay + 0.2)))
	p.fixed.append([Vector3(0, 0.03, 0), Vector3(w + 0.4, 0.06, d + 0.4), Color(0.66, 0.50, 0.42), null])

# ---------------------------------------------------------------- precast concrete panels

## A house of cards made of concrete: room-high panels from the factory, set on top of one another by crane. The walls
## across the building carry the hollow floor planks; the joints are the weak spot.
static func _precast(p: Plan) -> void:
	p.cling = 0.12
	p.pace = 7
	p.strips = true
	var walls := {}
	var floors := {}
	var front := {}
	for k in p.n:
		for i in p.bx + 1:
			for j in p.bz:
				var a := p.at(i, j + 0.5)
				var gable := i == 0 or i == p.bx
				var s := Vector3(0.24, p.h - GAP * 2, p.bay - 0.05)
				var boxes := [[Vector3.ZERO, s, paint() if gable else CONCRETE, null],
					[Vector3.ZERO, Vector3(0.12, p.h, p.bay), CONCRETE, null]]      # the mortar in the joints
				if gable:        # the edges of the panels show
					boxes.append([Vector3(0, 0, 0), Vector3(0.26, s.y - 0.5, s.z - 0.5), paint(1.06), null])
					if (j + p.bz) % 2 == 1 and i == 0:
						boxes.append([Vector3(0, 0, 0), Vector3(0.28, s.y, 0.7), trim(), null])
				var id := p.add(WALL, k, Vector3(a.x, (k + 0.5) * p.h, a.y), s, boxes, POST)
				p.join(id, walls[Vector3i(i, j, k - 1)] if k > 0 else -1, 300.0, true)
				p.parts[id].need = 1
				p.parts[id].mass = 5.0
				if j > 0:
					p.join(id, walls[Vector3i(i, j - 1, k)], 110.0)
				walls[Vector3i(i, j, k)] = id
				if k == 0:
					p.feet.append(a)
		for x in p.bx:
			for z in p.bz:
				var a := p.at(x + 0.5, z + 0.5)
				var s := Vector3(p.bay - 0.1, 0.24, p.bay - 0.04)
				var last := k == p.n - 1
				var boxes := [[Vector3.ZERO, s, paint(0.66) if last else FLOOR, null]]
				for q in 5:      # hollow planks
					boxes.append([Vector3(0, 0, (q - 2) * s.z * 0.19), Vector3(s.x + 0.02, 0.1, 0.2), DARK, null])
				var id := p.add(SLAB, k, Vector3(a.x, (k + 1) * p.h - 0.12, a.y), s, boxes, BEAM)
				p.join(id, walls[Vector3i(x, z, k)], 95.0, true)
				p.join(id, walls[Vector3i(x + 1, z, k)], 95.0, true)
				p.parts[id].need = 2
				if z > 0:
					p.join(id, floors[Vector3i(x, z - 1, k)], 80.0)
				floors[Vector3i(x, z, k)] = id
		for face in 2:
			for b in p.bx:
				var a := p.at(b + 0.5, 0 if face == 0 else p.bz)
				var s := Vector3(p.bay - 0.05, p.h - 0.05, 0.22)
				var balcony := (b + (1 if face == 1 else 0)) % 2 == 0 and k > 0
				var boxes := [[Vector3.ZERO, s, paint(1.0 if (b + k) % 2 == 0 else 0.95)], [Vector3.ZERO, Vector3(p.bay, p.h, 0.1), CONCRETE]]
				if balcony:
					boxes.append([Vector3(0, -0.12, 0.02), Vector3(1.7, 2.2, 0.24), GLASS])
					boxes.append([Vector3(0, -0.12, 0.04), Vector3(0.08, 2.2, 0.24), WHITE])
					boxes.append([Vector3(0, -1.28, 0.5), Vector3(p.bay - 0.4, 0.14, 1.0), CONCRETE])
					boxes.append([Vector3(0, -0.72, 0.96), Vector3(p.bay - 0.4, 1.0, 0.08), trim()])
					for q: float in [-1.0, 1.0]:
						boxes.append([Vector3(q * (p.bay * 0.5 - 0.24), -0.72, 0.5), Vector3(0.08, 1.0, 1.0), trim(0.9)])
				else:
					boxes.append([Vector3(0, 0.15, 0.02), Vector3(1.5, 1.3, 0.24), GLASS])
					boxes.append([Vector3(0, 0.15, 0.04), Vector3(0.07, 1.3, 0.24), WHITE])
					boxes.append([Vector3(0, -0.56, 0.06), Vector3(1.7, 0.1, 0.3), CONCRETE])
				var id := p.add(WALL, k, Vector3(a.x, (k + 0.5) * p.h, a.y) + Vector3(0, 0, -0.12 if face == 0 else 0.12), s, on(face, boxes), SKIN)
				var z := 0 if face == 0 else p.bz - 1
				p.join(id, front[Vector3i(b, face, k - 1)] if k > 0 else -1, 160.0, true)
				p.join(id, walls[Vector3i(b, z, k)], 140.0, true)
				p.join(id, walls[Vector3i(b + 1, z, k)], 140.0, true)
				p.parts[id].need = 2
				p.parts[id].mass = 3.5
				p.glass(id, [1], false, face, b)
				front[Vector3i(b, face, k)] = id
	var y := p.n * p.h
	p.hollow.append(AABB(Vector3(-p.w() * 0.5, 0, -p.d() * 0.5), Vector3(p.w(), y - 0.3, p.d())))
	var a := p.at(1.5, p.bz * 0.5)
	_roof_unit(p, floors[Vector3i(1, p.bz / 2, p.n - 1)], Vector3(a.x, y, p.at(0, p.bz / 2 + 0.5).y), Vector3(2.2, 1.9, 2.0), CONCRETE)

# ---------------------------------------------------------------- a hall with a long-span roof

## Nothing stands in the middle: steel trusses reach across from one row of columns to the other.
static func _hall(p: Plan) -> void:
	p.cling = 0.7
	p.pace = 9
	var w := p.w()
	var half := w * 0.5
	var ends := p.h - 0.2        # height of the column heads
	const RISE := 2.6
	const DEEP := 1.3
	var posts := {}
	var truss := {}
	var tilt := atan2(RISE, half)
	for j in p.bz + 1:
		var z := p.at(0, j).y
		for side in 2:
			var sx := -1.0 if side == 0 else 1.0
			var s := Vector3(0.5, ends, 0.5)
			var id := p.add(COLUMN, 0, Vector3(sx * half, ends * 0.5, z), s, _i_beam(s, STEEL_GREY), POST)
			p.join(id, -1, 900.0, true)
			p.parts[id].need = 1
			p.parts[id].mass = 5.0
			posts[Vector2i(j, side)] = id
			p.feet.append(Vector2(sx * half, z))
		for side in 2:           # each truss comes in two halves, bolted together in the middle
			var sx := -1.0 if side == 0 else 1.0
			var boxes := [[Vector3(0, -DEEP * 0.5, 0), Vector3(half, 0.2, 0.24), WHITE, null], [Vector3(0, DEEP * 0.5 + 0.0, 0), Vector3(half / cos(tilt), 0.22, 0.26), WHITE, Basis(Vector3.BACK, -sx * tilt)]]
			for q in 5:
				var u := (q - 2) * half * 0.22      # along x, higher towards the middle
				var up := DEEP * 0.5 - sx * u * tan(tilt)
				boxes.append([Vector3(u, (up - DEEP * 0.5) * 0.5, 0), Vector3(0.13, up + DEEP * 0.5, 0.13), WHITE, null])
				if q < 4:
					var u2 := u + half * 0.22
					var up2 := DEEP * 0.5 - sx * u2 * tan(tilt)
					var lo := Vector2(u, -DEEP * 0.5) if sx < 0.0 else Vector2(u, up)
					var hi := Vector2(u2, up2) if sx < 0.0 else Vector2(u2, -DEEP * 0.5)
					var m := (lo + hi) * 0.5
					boxes.append([Vector3(m.x, m.y, 0), Vector3((hi - lo).length(), 0.12, 0.12), WHITE, Basis(Vector3.BACK, (hi - lo).angle())])
			var id := p.add(SLAB, 1, Vector3(sx * half * 0.5, ends + DEEP * 0.5 + 0.1, z), Vector3(half - 0.1, DEEP, 0.3), boxes, BEAM)
			p.join(id, posts[Vector2i(j, side)], 520.0, true)
			p.parts[id].need = 2
			p.parts[id].mass = 8.0
			truss[Vector2i(j, side)] = id
		p.join(truss[Vector2i(j, 0)], truss[Vector2i(j, 1)], 460.0, true)
		p.joints.append([truss[Vector2i(j, 1)], truss[Vector2i(j, 0)], 460.0, true])
	# sheets of roofing from truss to truss
	for j in p.bz:
		var z := p.at(0, j + 0.5).y
		for side in 2:
			var sx := -1.0 if side == 0 else 1.0
			for q in 2:
				var len := (half + 0.6) / 2.0 / cos(tilt)
				var mid := (q + 0.5) * (half + 0.6) * 0.5
				var s := Vector3(len - GAP, 0.22, p.bay - GAP)
				var boxes := [[Vector3.ZERO, Vector3(s.x, 0.14, s.z), paint(1.0 if (j + q) % 2 == 0 else 0.96), null]]
				for r in 3:
					boxes.append([Vector3(0, 0.1, (r - 1) * s.z * 0.33), Vector3(s.x, 0.08, 0.12), trim(), null])
					boxes.append([Vector3((r - 1) * s.x * 0.36, -0.15, 0), Vector3(0.12, 0.18, s.z), STEEL_GREY, null])
				if q == 0 and j % 2 == 1:
					boxes.append([Vector3(0, 0.12, 0), Vector3(s.x * 0.5, 0.1, 1.2), GLASS, null])
				var y := ends + DEEP + 0.45 + RISE - mid * tan(tilt)
				var id := p.add(SLAB, 1, Vector3(sx * mid, y, z), s, boxes, BEAM)
				p.parts[id].turn = Basis(Vector3.BACK, -sx * tilt)
				p.parts[id].mass = 3.0
				p.join(id, truss[Vector2i(j, side)], 170.0, true)
				p.join(id, truss[Vector2i(j + 1, side)], 170.0, true)
				p.parts[id].need = 2
	# light walls, only against wind and rain
	for e in edge(p):
		var f: int = e[0]
		var high := p.h - 0.1 + (1.0 if f < 2 else 0.0)
		var s := Vector3(p.bay - GAP, high, 0.2)
		var boxes := [[Vector3(0, -high * 0.5 + 1.2, 0), Vector3(s.x, 2.4, 0.3), CONCRETE], [Vector3(0, 0.6, 0), Vector3(s.x, high - 1.2 - 1.2, 0.16), paint()], [Vector3(0, high * 0.5 - 1.6, 0.03), Vector3(s.x, 1.5, 0.18), GLASS]]
		for q in 5:
			boxes.append([Vector3((q - 2) * s.x * 0.22, high * 0.5 - 1.6, 0.06), Vector3(0.1, 1.6, 0.2), WHITE])
		boxes.append([Vector3(0, high * 0.5 - 0.35, 0.05), Vector3(s.x, 0.4, 0.2), trim()])
		if f == 0 and (e[1] == p.bx / 2 or e[1] == p.bx / 2 - 1):
			boxes.append([Vector3(0, -high * 0.5 + 1.6, 0.1), Vector3(s.x - 0.8, 3.0, 0.24), Color(0.30, 0.52, 0.66, 0.0)])
			boxes.append([Vector3(0, -high * 0.5 + 3.4, 0.9), Vector3(s.x, 0.24, 1.8), trim()])
		var out: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][f]
		var id := p.add(WALL, 0, Vector3(e[2].x, high * 0.5, e[2].y) + out * 0.3, wide(f, s), on(f, boxes), SKIN)
		p.join(id, -1, 200.0, true)
		p.parts[id].need = 1
		p.parts[id].mass = 3.0
		p.glass(id, [2], false, f, e[1])
		if f < 2:                # the gable above it
			var u0: float = absf(e[2].x) - p.bay * 0.5
			var gh := RISE * (1.0 - (u0 + p.bay * 0.5) / half) + 0.7
			var gs := Vector3(p.bay - GAP, gh, 0.2)
			var g := p.add(WALL, 1, Vector3(e[2].x, high + gh * 0.5, e[2].y) + out * 0.3, gs, on(f, [[Vector3.ZERO, gs, paint(0.94)]]), SKIN)
			p.join(g, id, 160.0, true)
			p.parts[g].need = 1
	var d := p.d()
	p.hollow.append(AABB(Vector3(-half + 0.1, 0, -d * 0.5 + 0.1), Vector3(w - 0.2, p.h + 0.9, d - 0.2)))
	p.hollow.append(AABB(Vector3(-half * 0.5, 0, -d * 0.5 + 0.1), Vector3(half, p.h + 2.0, d - 0.2)))
	if p.kind != HALL:           # crates and hay instead of a court
		p.fixed.append([Vector3(0, 0.03, 0), Vector3(w, 0.06, d), Color(0.60, 0.58, 0.54), null])
		for q in 12:
			p.fixed.append([Vector3((q % 4 - 1.5) * w * 0.2, 0.55 + 0.5 * (q % 3), (q / 4 - 1) * d * 0.27), Vector3(1.3, 1.1 + (q % 3), 1.3), [WOOD, Color(0.86, 0.72, 0.36), WOOD.darkened(0.2)][q % 3], null])
		return
	# the court
	p.fixed.append([Vector3(0, 0.03, 0), Vector3(w, 0.06, d), Color(0.42, 0.56, 0.62), null])
	p.fixed.append([Vector3(0, 0.05, 0), Vector3(15, 0.06, 26), Color(0.86, 0.62, 0.36), null])
	for b in [[Vector3(0, 0.07, 0), Vector3(14, 0.06, 0.14)], [Vector3(-7, 0.07, 0), Vector3(0.14, 0.06, 24)], [Vector3(7, 0.07, 0), Vector3(0.14, 0.06, 24)], [Vector3(0, 0.07, -12), Vector3(14, 0.06, 0.14)], [Vector3(0, 0.07, 12), Vector3(14, 0.06, 0.14)]]:
		p.fixed.append([b[0], b[1], WHITE, null])
	for z: float in [-1.0, 1.0]:
		p.fixed.append([Vector3(0, 1.8, z * 12.6), Vector3(0.2, 3.6, 0.2), DARK, null])
		p.fixed.append([Vector3(0, 3.6, z * 12.3), Vector3(1.9, 1.2, 0.1), WHITE, null])
	for q in 4:
		for x: float in [-1.0, 1.0]:
			p.fixed.append([Vector3(x * (8.4 + q * 0.7), 0.25 + q * 0.2, 0), Vector3(0.7, 0.5 + q * 0.4, 24), [Color(0.85, 0.30, 0.22), Color(0.92, 0.92, 0.9)][q % 2], null])

# ---------------------------------------------------------------- a timber temple

## Posts stand on stones, beams are plugged into them without a nail, and a heavy tiled roof holds it all down.
static func _timber(p: Plan) -> void:
	p.cling = 0.94
	p.pace = 4
	const BASE := 0.7
	const RED := Color(0.70, 0.20, 0.15)
	const GREEN := Color(0.20, 0.45, 0.40)
	const GOLD := Color(0.93, 0.70, 0.24)
	var w := p.w()
	var d := p.d()
	var posts := {}
	var along := {}
	var across := {}
	var head := p.h - 0.9
	for i in p.bx + 1:
		for j in p.bz + 1:
			var a := p.at(i, j)
			var s := Vector3(0.46, head - BASE, 0.46)
			var boxes := [[Vector3.ZERO, s, RED, null], [Vector3.ZERO, s, RED.lightened(0.06), Basis(Vector3.UP, PI * 0.25)], [Vector3(0, -s.y * 0.5 + 0.15, 0), Vector3(0.8, 0.3, 0.8), CONCRETE, null]]
			for q in 3:          # brackets that hand the roof's weight on to the post
				boxes.append([Vector3(0, s.y * 0.5 - 0.15 - q * 0.22, 0), Vector3(1.5 - q * 0.45, 0.16, 0.24), [GOLD, GREEN, GOLD][q], null])
				boxes.append([Vector3(0, s.y * 0.5 - 0.15 - q * 0.22, 0), Vector3(0.24, 0.16, 1.5 - q * 0.45), [GREEN, GOLD, GREEN][q], null])
			var id := p.add(COLUMN, 0, Vector3(a.x, BASE + s.y * 0.5, a.y), s, boxes, POST)
			p.join(id, -1, 420.0, true)
			p.parts[id].need = 1
			posts[Vector2i(i, j)] = id
			p.feet.append(a)
	for j in p.bz + 1:
		for i in p.bx:
			var a := p.at(i + 0.5, j)
			var s := Vector3(p.bay - 0.1, 0.5, 0.3)
			var id := p.add(SLAB, 0, Vector3(a.x, head + 0.25, a.y), s, [[Vector3.ZERO, s, GREEN, null], [Vector3.ZERO, Vector3(s.x * 0.6, 0.3, 0.34), GOLD, null], [Vector3(0, -0.55, 0), Vector3(s.x, 0.22, 0.2), RED, null]], BEAM)
			p.join(id, posts[Vector2i(i, j)], 330.0, true)
			p.join(id, posts[Vector2i(i + 1, j)], 330.0, true)
			p.parts[id].need = 2
			p.parts[id].mass = 3.0
			along[Vector2i(i, j)] = id
	for i in p.bx + 1:
		for j in p.bz:
			var a := p.at(i, j + 0.5)
			var s := Vector3(0.3, 0.4, p.bay - 0.4)
			var id := p.add(SLAB, 0, Vector3(a.x, head + 0.7, a.y), s, [[Vector3.ZERO, s, GREEN.darkened(0.1), null]], BEAM)
			for q in 2:
				p.join(id, along[Vector2i(mini(i, p.bx - 1), j + q)], 260.0, true)
			p.parts[id].need = 1
			across[Vector2i(i, j)] = id
	# doors and walls between the posts, a porch in front
	for e in edge(p):
		var f: int = e[0]
		var a: Vector2 = e[2]
		var bay := Vector2i(e[4])
		var porch: bool = (f == 2 or f == 3) and e[1] == 0
		if porch:
			continue
		if f == 0:
			a = p.at(e[1] + 0.5, 1)
		var s := Vector3(p.bay - 0.5, head - BASE - 0.5, 0.16)
		var door := f == 0
		var boxes := [[Vector3.ZERO, s, RED.darkened(0.12) if door else Color(0.90, 0.84, 0.72)]]
		if door:
			for q in 4:
				boxes.append([Vector3((q - 1.5) * s.x * 0.24, 0.45, 0.02), Vector3(s.x * 0.18, s.y * 0.5, 0.18), Color(0.96, 0.80, 0.46, 0.0)])
				boxes.append([Vector3((q - 1.5) * s.x * 0.24, -s.y * 0.32, 0.02), Vector3(s.x * 0.18, s.y * 0.2, 0.18), GOLD])
		else:
			boxes.append([Vector3(0, 0.3, 0.02), Vector3(1.3, 1.3, 0.18), GREEN])
		var id := p.add(WALL, 0, Vector3(a.x, BASE + s.y * 0.5, a.y), wide(f, s), on(f, boxes), SKIN)
		p.join(id, -1, 110.0, true)
		p.parts[id].need = 1
		p.join(id, posts[bay if not door else bay + Vector2i(0, 1)], 80.0)
		if door:
			p.glass(id, [1, 3, 5, 7], false, f, e[1])
	# the roof: flat at the eaves, steep at the ridge
	var y0 := head + 0.95
	var eave := d * 0.5 + 1.5
	var knee := d * 0.27
	const LOW := 1.5
	const HIGH := 2.9
	var lower := {}
	var upper := {}
	for i in range(-1, p.bx + 1):
		var end := i < 0 or i == p.bx
		var width := 1.3 if end else p.bay
		var x := p.at(i + 0.5, 0).x if not end else (-1.0 if i < 0 else 1.0) * (w * 0.5 + 0.65)
		var c := clampi(i, 0, p.bx - 1)
		for side in 2:
			var sz := -1.0 if side == 0 else 1.0
			for q in 2:
				var from := Vector2(eave, y0) if q == 0 else Vector2(knee, y0 + LOW)
				var to := Vector2(knee, y0 + LOW) if q == 0 else Vector2(0, y0 + LOW + HIGH)
				var len := from.distance_to(to)
				var tilt := atan2(to.y - from.y, from.x - to.x)
				var m := (from + to) * 0.5
				var s := Vector3(width - GAP, 0.3, len)
				var boxes := [[Vector3.ZERO, Vector3(s.x, 0.18, s.z), TILE.darkened(0.25), null]]
				var ribs := 2 if end else 6
				for r in ribs:
					boxes.append([Vector3((r - (ribs - 1) * 0.5) * width / ribs, 0.14, 0), Vector3(width / ribs * 0.5, 0.16, s.z + 0.02), Color(0.90, 0.46, 0.16), null])
				if q == 0:
					boxes.append([Vector3(0, 0.02, sz * len * 0.5), Vector3(s.x, 0.34, 0.16), GOLD, null])
					if end:      # the corners sweep up
						boxes.append([Vector3((-1.0 if i < 0 else 1.0) * 0.35, 0.45, sz * (len * 0.5 - 0.5)), Vector3(0.34, 0.3, 1.8), GREEN, Basis(Vector3.RIGHT, -sz * 0.5)])
				var id := p.add(SLAB, 1, Vector3(x, m.y, sz * m.x), s, boxes, BEAM)
				p.parts[id].turn = Basis(Vector3.RIGHT, sz * tilt)
				p.parts[id].mass = 5.0
				if q == 0:
					p.join(id, along[Vector2i(c, 0 if side == 0 else p.bz)], 300.0, true)
					p.join(id, along[Vector2i(c, 1 if side == 0 else p.bz - 1)], 300.0, true)
					p.parts[id].need = 1
					lower[Vector2i(i, side)] = id
				else:
					p.join(id, lower[Vector2i(i, side)], 300.0, true)
					p.parts[id].need = 1
					upper[Vector2i(i, side)] = id
				if i >= 0:
					p.join(id, (lower if q == 0 else upper)[Vector2i(i - 1, side)], 300.0)
		p.join(upper[Vector2i(i, 0)], upper[Vector2i(i, 1)], 300.0)
		var rs := Vector3(width - GAP, 0.7, 0.5)
		var boxes := [[Vector3.ZERO, rs, GREEN, null], [Vector3(0, 0.38, 0), Vector3(rs.x, 0.12, 0.62), GOLD, null]]
		if end:                  # swallowtail ends
			boxes.append([Vector3((-1.0 if i < 0 else 1.0) * 0.55, 0.75, 0), Vector3(1.5, 0.24, 0.3), GOLD, Basis(Vector3.BACK, (-1.0 if i < 0 else 1.0) * 0.6)])
		elif i == p.bx / 2:
			boxes.append([Vector3(0, 0.95, 0), Vector3(0.7, 1.1, 0.4), Color(0.86, 0.24, 0.18), null])
			boxes.append([Vector3(0, 1.6, 0), Vector3(0.4, 0.4, 0.4), GOLD, Basis(Vector3.BACK, PI * 0.25)])
		var id := p.add(WALL, 1, Vector3(x, y0 + LOW + HIGH + 0.35, 0), rs, boxes, GEAR)
		p.join(id, upper[Vector2i(i, 0)], 200.0, true)
		p.join(id, upper[Vector2i(i, 1)], 200.0, true)
		p.parts[id].need = 1
	for side: float in [-1.0, 1.0]:      # the gable under the roof's ends
		var boxes := []
		for q in 4:
			boxes.append([Vector3(0, q * 0.95 - 1.4, 0), Vector3(0.2, 0.95, d * [1.02, 0.62, 0.40, 0.18][q]), [Color(0.90, 0.84, 0.72), RED][q % 2], null])
		var i := 0 if side < 0.0 else p.bx
		var id := p.add(WALL, 1, Vector3(side * w * 0.5, y0 + 1.75, 0), Vector3(0.2, 3.6, d * 0.5), boxes, SKIN)
		p.join(id, across[Vector2i(i, 1)], 200.0, true)
		p.join(id, across[Vector2i(i, p.bz - 2)], 200.0, true)
		p.parts[id].need = 1
	p.fixed.append([Vector3(0, BASE * 0.5 - 0.02, 0.3), Vector3(w + 1.2, BASE, d + 0.7), CONCRETE.lightened(0.1), null])
	for q in 3:
		p.fixed.append([Vector3(0, BASE * (0.75 - q * 0.25) - 0.04, -d * 0.5 - 0.15 - q * 0.28), Vector3(p.bay * 1.6, BASE * 0.26, 0.6), CONCRETE.darkened(0.05), null])
	p.hollow.append(AABB(Vector3(-w * 0.5 + 0.1, BASE + 0.05, -d * 0.5 + p.bay + 0.1), Vector3(w - 0.2, head + 1.0, d - p.bay - 0.2)))
	p.hollow.append(AABB(Vector3(-w * 0.5 + 0.12, y0 + 0.1, -d * 0.25), Vector3(w - 0.24, 1.6, d * 0.5)))

# ---------------------------------------------------------------- a building site

## Every stage at once: finished rooms below, bare concrete in the middle, props and shuttering under the fresh floors,
## bars waiting for the next pour on top. Scaffolding in front, a tower crane at the side.
static func _site(p: Plan) -> void:
	p.cling = 0.6
	var fresh := p.n - 2
	var f := _frame(p, func(k: int, i: int, j: int) -> Array:
			var s := Vector3(0.52, p.h - T - GAP, 0.52)
			var b := [[Vector3.ZERO, s, RAW, null], [Vector3(0, s.y * 0.2, 0), Vector3(0.54, 0.04, 0.54), RAW.darkened(0.2), null]]
			if k == p.n - 1:     # bars for the next storey
				for q in 4:
					b.append([Vector3((q % 2 - 0.5) * 0.36, s.y * 0.5 + 0.9, (q / 2 - 0.5) * 0.36), Vector3(0.06, 1.7, 0.06), TILE.darkened(0.2), null])
				b.append([Vector3(0, s.y * 0.5 + 0.8, 0), Vector3(0.44, 0.05, 0.44), TILE.darkened(0.2), null])
				b.append([Vector3(0, s.y * 0.5 + 1.3, 0), Vector3(0.44, 0.05, 0.44), TILE.darkened(0.2), null])
			return [s, b],
		func(k: int, _x: int, _z: int, s: Vector3) -> Array:
			var b := _slab_boxes(s, RAW.lightened(0.08), RAW)
			b.append([Vector3(0, -0.25, -s.z * 0.5 + 0.15), Vector3(s.x, 0.3, 0.26), RAW.darkened(0.06), null])
			if k == p.n - 1:     # mats of bars
				for q in 4:
					b.append([Vector3((q - 1.5) * s.x * 0.25, 0.18, 0), Vector3(0.05, 0.05, s.z), TILE.darkened(0.15), null])
			return b,
		Vector2(620, 260))
	for k in p.n:
		for e in edge(p):
			var face: int = e[0]
			var out: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][face]
			var mid := Vector3(e[2].x, k * p.h + (p.h - T) * 0.5, e[2].y)
			if k < fresh - 1 and (k < 2 or (e[1] + k + face) % 3 > 0):
				var bare := k >= 2
				for q in 2:
					var s := Vector3((p.bay - 0.54) * 0.5 - GAP, p.h - T - GAP, 0.2)
					var side := out.cross(Vector3.UP).abs() * (q - 0.5) * (p.bay - 0.54) * 0.5
					var skin := TILE.lightened(0.12) if bare else Color(0.90, 0.88, 0.82)
					var boxes := [[Vector3.ZERO, s, skin], [Vector3(0, 0.15, 0.01), Vector3(s.x * 0.55, 1.3, 0.22), HOLE if bare else Color(0.36, 0.62, 0.88)]]
					if bare:
						for r in 5:
							boxes.append([Vector3(0, (r - 2) * 0.55, 0.004), Vector3(s.x, 0.04, 0.2), CONCRETE])
					_infill(p, k, e, f, mid + side, wide(face, s), on(face, boxes), SKIN, 120.0, q == 0, q == 1)
			if face == 0 or face == 3:      # scaffolding
				var s := Vector3(p.bay - 0.04, p.h, 0.7)
				var boxes := []
				for q: float in [-0.5, 0.5]:
					for o: float in [-0.3, 0.3]:
						boxes.append([Vector3(q * (p.bay - 0.12), 0, o), Vector3(0.07, p.h, 0.07), STEEL_GREY])
					boxes.append([Vector3(0, q * p.h * 0.5 + p.h * 0.25 + 0.55, 0.3), Vector3(p.bay, 0.05, 0.05), STEEL_GREY])
				boxes.append([Vector3(0, -p.h * 0.5 + 0.06, 0), Vector3(p.bay, 0.08, 0.66), WOOD.lightened(0.15)])
				boxes.append([Vector3(0, 0, 0.3), Vector3(Vector2(p.bay, p.h).length() * 0.96, 0.05, 0.05), STEEL_GREY, atan2(p.h, p.bay) * (1.0 if e[1] % 2 == 0 else -1.0)])
				if (e[1] + k * 2) % 5 != 0 and k < p.n - 1 and k > 0:
					boxes.append([Vector3(0, 0, 0.38), Vector3(p.bay - 0.08, p.h - 0.1, 0.03), Color(0.24, 0.56, 0.42)])
				var id := p.add(WALL, k, Vector3(e[2].x, (k + 0.5) * p.h, e[2].y) + out * 0.75, wide(face, s), on(face, boxes), GEAR)
				p.join(id, _under(p, id), 90.0, true)
				p.join(id, f[1][Vector3i(e[3].x, e[3].y, k)], 70.0)
				p.parts[id].need = 1
				p.parts[id].mass = 0.8
				p.parts[id].apart = true
		if k >= fresh:           # steel props and boards carry the floor above until it is hard
			for x in p.bx:
				for z in p.bz:
					var a := p.at(x + 0.5, z + 0.5)
					var hc := p.h - T - 0.04
					var boxes := [[Vector3(0, hc * 0.5 - 0.06, 0), Vector3(p.bay - 0.7, 0.1, p.bay - 0.7), WOOD.lightened(0.1), null]]
					for q in 4:
						boxes.append([Vector3((q % 2 - 0.5) * 1.6, -0.1, (q / 2 - 0.5) * 1.6), Vector3(0.09, hc - 0.2, 0.09), Color(0.86, 0.36, 0.16), null])
					var id := p.add(WALL, k, Vector3(a.x, k * p.h + hc * 0.5, a.y), Vector3(1.8, hc, 1.8), boxes, GEAR)
					p.join(id, f[1][Vector3i(x, z, k - 1)], 90.0, true)
					p.join(id, f[1][Vector3i(x, z, k)], 90.0)
					p.parts[id].need = 1
					p.parts[id].mass = 0.8
	# the tower crane
	var foot := Vector3(-p.w() * 0.5 - 1.7, 0, 0.6)
	var last := -1
	var tall := p.n * p.h + 7.0
	var many := ceili(tall / 4.4)
	for q in many:
		var hs := tall / many
		var boxes := []
		for r in 4:
			boxes.append([Vector3((r % 2 - 0.5) * 1.1, 0, (r / 2 - 0.5) * 1.1), Vector3(0.14, hs, 0.14), YELLOW, null])
		var l := Vector2(1.1, hs * 0.5).length()
		var a := atan2(hs * 0.5, 1.1)
		for r in 2:
			for o: float in [-0.55, 0.55]:
				boxes.append([Vector3(0, (r - 0.5) * hs * 0.5, o), Vector3(l, 0.08, 0.08), YELLOW, Basis(Vector3.BACK, a if r == 0 else -a)])
				boxes.append([Vector3(o, (r - 0.5) * hs * 0.5, 0), Vector3(0.08, 0.08, l), YELLOW, Basis(Vector3.RIGHT, a if r == 0 else -a)])
		var id := p.add(COLUMN, 0, foot + Vector3(0, (q + 0.5) * hs, 0), Vector3(1.24, hs - GAP, 1.24), boxes, GEAR)
		p.join(id, last, 700.0, true)
		p.parts[id].need = 1
		p.parts[id].apart = true
		p.parts[id].mass = 3.0
		last = id
	var y := tall
	var cab := p.add(WALL, p.n, foot + Vector3(0, y + 0.8, 0), Vector3(1.8, 1.6, 1.8), [[Vector3(0, -0.6, 0), Vector3(1.9, 0.4, 1.9), DARK, null], [Vector3(-0.2, 0.2, -1.0), Vector3(1.0, 1.4, 1.0), WHITE, null], [Vector3(-0.2, 0.35, -1.45), Vector3(0.8, 0.7, 0.2), Color(0.30, 0.52, 0.66), null], [Vector3(0, 1.4, 0.2), Vector3(0.3, 3.4, 0.3), YELLOW, null]], GEAR)
	p.join(cab, last, 500.0, true)
	var jib := []
	const REACH := 13.0
	for o in 3:
		jib.append([Vector3(0, 0.45 if o == 2 else -0.3, [-0.4, 0.4, 0.0][o]), Vector3(REACH, 0.12, 0.12), YELLOW, null])
	for q in 10:
		jib.append([Vector3((q - 4.5) * REACH * 0.1, 0.05, 0), Vector3(1.4, 0.07, 0.07), YELLOW, Basis(Vector3.BACK, 0.6 if q % 2 == 0 else -0.6)])
	var arm := p.add(WALL, p.n, foot + Vector3(cos(0.75) * REACH * 0.5, y + 1.4 + sin(0.75) * REACH * 0.5, 0), Vector3(REACH, 0.8, 0.8), jib, GEAR)
	p.parts[arm].turn = Basis(Vector3.BACK, 0.75)
	p.join(arm, cab, 320.0, true)
	var tail := p.add(WALL, p.n, foot + Vector3(-2.2, y + 1.0, 0), Vector3(3.4, 1.4, 1.4), [[Vector3(0, -0.5, 0), Vector3(3.6, 0.2, 1.2), YELLOW, null], [Vector3(-1.0, 0.2, 0), Vector3(1.2, 1.3, 1.5), CONCRETE, null]], GEAR)
	p.join(tail, cab, 320.0, true)
	var hook := foot + Vector3(cos(0.75) * REACH, 0, 0)
	var drop := y + 1.4 + sin(0.75) * REACH - (p.n * p.h + 3.2)
	var load := p.add(WALL, p.n, Vector3(hook.x, p.n * p.h + 3.2 + 0.3, hook.z), Vector3(3.2, 0.5, 0.6), [[Vector3.ZERO, Vector3(3.4, 0.3, 0.5), TILE.darkened(0.2), null], [Vector3(0, drop * 0.5, 0), Vector3(0.06, drop, 0.06), DARK, null], [Vector3(0, 0.6, 0), Vector3(0.4, 0.5, 0.3), YELLOW, null]], GEAR)
	p.join(load, arm, 200.0, true)
	for id in [cab, arm, tail, load]:
		p.parts[id].need = 1
		p.parts[id].apart = true
	# striped hoarding round the site
	var w := p.w() * 0.5 + 2.7
	var d := p.d() * 0.5 + 1.15
	for q in 14:
		p.fixed.append([Vector3(lerpf(-w, w, (q + 0.5) / 14.0), 0.95, -d - 0.05), Vector3(w * 2.0 / 14.0, 1.9, 0.08), WHITE if q % 2 == 0 else Color(0.20, 0.50, 0.62), null])
	p.fixed.append([Vector3(0, 0.03, 0), Vector3(w * 2.0, 0.06, d * 2.0), Color(0.58, 0.48, 0.38), null])

## The scaffold bay right below the one just added (or the ground).
static func _under(p: Plan, id: int) -> int:
	var me := p.parts[id]
	if me.level == 0:
		return -1
	for i in range(id - 1, -1, -1):
		var o := p.parts[i]
		if o.level == me.level - 1 and o.apart and absf(o.pos.x - me.pos.x) < 0.1 and absf(o.pos.z - me.pos.z) < 0.1:
			return i
	return -1

# ---------------------------------------------------------------- a car park

## Flat floors straight on columns, no beams: cheap and low. The weak spot is the ring where a column meets the floor.
static func _deck(p: Plan) -> void:
	p.cling = 0.2
	var f := _frame(p, func(_k: int, _i: int, _j: int) -> Array:
			var s := Vector3(0.44, p.h - T - GAP, 0.44)
			return [s, [[Vector3.ZERO, s, WHITE, null], [Vector3(0, -s.y * 0.5 + 0.5, 0), Vector3(0.46, 1.0, 0.46), YELLOW, null]]],
		func(_k: int, x: int, z: int, s: Vector3) -> Array:
			return _slab_boxes(s, Color(0.40, 0.42, 0.45), CONCRETE) + [[Vector3(0, 0.02, (0.5 if z % 2 == 0 else -0.5) * s.z), Vector3(s.x, s.y, 0.1), WHITE, null], [Vector3(0.5 * s.x - 0.05, 0.02, 0), Vector3(0.1, s.y, s.z), WHITE, null]],
		Vector2(760, 230))
	const PAINTS := [Color(0.86, 0.26, 0.20), Color(0.92, 0.92, 0.90), Color(0.20, 0.42, 0.66), Color(0.95, 0.74, 0.22), Color(0.30, 0.33, 0.38), Color(0.36, 0.60, 0.44)]
	for k in p.n + 1:
		if k > 0:
			for e in edge(p):    # parapets
				var face: int = e[0]
				var out: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][face]
				var s := Vector3(p.bay - GAP, 1.0, 0.14)
				var id := p.add(WALL, k, Vector3(e[2].x, k * p.h + 0.4, e[2].y) + out * 0.26, wide(face, s), on(face, [[Vector3.ZERO, s, paint()], [Vector3(0, 0.44, 0.02), Vector3(s.x, 0.14, 0.18), trim()]]), SKIN)
				p.join(id, f[1][Vector3i(e[3].x, e[3].y, k - 1)], 150.0, true)
				p.parts[id].need = 1
		for x in p.bx:
			for z in p.bz:
				if (x * 7 + z * 5 + k * 3) % 5 > 2:
					continue
				var a := p.at(x + 0.5, z + 0.5)
				var c: Color = PAINTS[(x * 3 + z * 7 + k * 5) % 6]
				var boxes := [[Vector3(0, -0.05, 0), Vector3(1.6, 0.55, 2.7), c, null], [Vector3(0, 0.40, 0.1), Vector3(1.35, 0.45, 1.5), DARK, null], [Vector3(0, 0.64, 0.1), Vector3(1.3, 0.06, 1.4), c, null]]
				for q in 4:
					boxes.append([Vector3((q % 2 - 0.5) * 1.5, -0.36, (q / 2 - 0.5) * 1.7), Vector3(0.22, 0.5, 0.5), Color(0.09, 0.09, 0.10), null])
				var id := p.add(WALL, k, Vector3(a.x, k * p.h + 0.62, a.y), Vector3(1.6, 1.2, 2.7), boxes, GEAR)
				p.join(id, f[1][Vector3i(x, z, k - 1)] if k > 0 else -1, 60.0, true)
				p.parts[id].need = 1
				p.parts[id].loose = true
				p.parts[id].mass = 3.0
	p.fixed.append([Vector3(0, 0.03, 0), Vector3(p.w() + 0.3, 0.06, p.d() + 0.3), Color(0.40, 0.42, 0.45), null])

# ---------------------------------------------------------------- pictures

## Adds a plan's boxes to a mesh. `gone`: the glass is broken.
static func boxes_into(st: SurfaceTool, part: Part, wall: Color, stripe: Color, gone := false) -> void:
	for i in part.boxes.size():
		var b: Array = part.boxes[i]
		var c := mixed(b[2], wall, stripe)
		if gone and i in part.panes:
			if part.clear:
				continue
			c = HOLE
		MeshUtil.add_box(st, b[0], b[1], c, b[3] if b[3] != null else Basis.IDENTITY)

static func mesh_of(part: Part, wall: Color, stripe: Color, gone := false) -> ArrayMesh:
	return MeshUtil.cached("part_%x_%s_%s_%s" % [hash([part.boxes, part.panes]), wall.to_html(), stripe.to_html(), gone], func(st: SurfaceTool): boxes_into(st, part, wall, stripe, gone))

## Cuts what lies on the ground into tiles of about four metres, so that a crater takes only the ones over it.
static func tiles(boxes: Array) -> Dictionary:
	const TILE_M := 4.0
	var out := {}
	for b: Array in boxes:
		var s: Vector3 = b[1]
		var nx := maxi(ceili(s.x / TILE_M - 0.01), 1)
		var nz := maxi(ceili(s.z / TILE_M - 0.01), 1)
		for i in nx:
			for j in nz:
				var c: Vector3 = b[0] + Vector3(((i + 0.5) / nx - 0.5) * s.x, 0, ((j + 0.5) / nz - 0.5) * s.z)
				var key := Vector2i(floori(c.x / TILE_M), floori(c.z / TILE_M))
				if not out.has(key):
					out[key] = []
				out[key].append([c, Vector3(s.x / nx, s.y, s.z / nz), b[2], null])
	return out

static func tiles_mesh(boxes: Array, wall: Color, stripe: Color) -> ArrayMesh:
	return MeshUtil.cached("tile_%x_%s_%s" % [hash(boxes), wall.to_html(), stripe.to_html()], func(st: SurfaceTool):
		for b in boxes:
			MeshUtil.add_box(st, b[0], b[1], mixed(b[2], wall, stripe)))

const _U := [Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)]
const _V := [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)]
const _N := [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]

## Everything of an untouched building that can be seen from outside, as arrays for one mesh. Runs on any thread.
## CUSTOM0: colour (or its shade), alpha 0 = a window. UV: x = when its light is on, y = 0 plain, 1 wall paint, 2 trim.
## `least`: leaves out what is thinner than this in two directions (frames, railings), for far away and for shadows.
static func bake(p: Plan, least := 0.0) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedByteArray()
	var index := PackedInt32Array()
	var lists := []
	for part in p.parts:
		lists.append([part, part.boxes])
	lists.append([null, p.fixed])
	for l in lists:
		var part: Part = l[0]
		var base := Transform3D(part.turn, part.pos) if part else Transform3D.IDENTITY
		var around: Array[AABB] = []
		if part:
			for k in part.near:
				var o := p.parts[k]
				if o.turn == Basis.IDENTITY and o.boxes.size() > 0 and (o.boxes[0][1] as Vector3).is_equal_approx(o.size):      # a full block
					around.append(AABB(o.pos - o.size * 0.5, o.size))
		for b: Array in l[1]:
			var d: Vector3 = b[1]
			if d.x + d.y + d.z - d[d.max_axis_index()] - d[d.min_axis_index()] < least:
				continue
			var turn: Basis = base.basis * (b[3] as Basis) if b[3] != null else base.basis
			var mid: Vector3 = base * (b[0] as Vector3)
			var hs: Vector3 = (b[1] as Vector3) * 0.5
			var c: Color = b[2]
			var kind := 0.0 if c.r >= 0.0 else (1.0 if c.r > -1.5 else 2.0)
			var shade := Color(c.g * 0.75, 0, 0) if kind > 0.0 else c      # shades up to 1.33
			var uv := Vector2(part.rank if part and part.home else 0.0, kind)
			for a in 3:
				for sgn: float in [-1.0, 1.0]:
					var n: Vector3 = turn * (_N[a] * sgn)
					var at := mid + n * hs[a]
					var probe := at + n * 0.035
					if at.y < 0.05 and n.y < -0.5:
						continue
					var hidden := false
					for q in p.hollow:
						if q.has_point(probe):
							hidden = true
							break
					if not hidden:
						for q in around:
							if q.has_point(probe) and _covers(q, at, hs, a, turn):
								hidden = true
								break
					if hidden:
						continue
					var u: Vector3 = turn * (_U[a] * hs[(a + 1) % 3])
					var v: Vector3 = turn * (_V[a] * hs[(a + 2) % 3])
					var i := verts.size()
					verts.append_array([at - u - v, at + u - v, at + u + v, at - u + v])
					for q in 4:
						norms.append(n)
						uvs.append(uv)
						cols.append_array([shade.r8, shade.g8, shade.b8, shade.a8])
					index.append_array([i, i + 2, i + 1, i, i + 3, i + 2] if sgn > 0.0 else [i, i + 1, i + 2, i, i + 2, i + 3])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = norms
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_CUSTOM0] = cols
	out[Mesh.ARRAY_INDEX] = index
	return out

## Does this block hide a whole face, or does it only stand in the middle of a big one (a funnel on a deck)?
static func _covers(q: AABB, at: Vector3, hs: Vector3, a: int, turn: Basis) -> bool:
	var b := (a + 1) % 3
	var c := (a + 2) % 3
	if hs[b] * hs[c] < 3.0 or turn != Basis.IDENTITY:
		return true
	var x := minf(at[b] + hs[b], q.end[b]) - maxf(at[b] - hs[b], q.position[b])
	var y := minf(at[c] + hs[c], q.end[c]) - maxf(at[c] - hs[c], q.position[c])
	return x * y > hs[b] * hs[c] * 4.0 * 0.92

static func baked_mesh(arrays: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m
