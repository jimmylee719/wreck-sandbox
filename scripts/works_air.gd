class_name WorksAir
## Plans, as in works.gd, for the buildings of the airport (C15): the terminal (a hall with a wave of a roof, and
## lower piers on both sides of it), the control tower, the hangars. The street is at -Z, the aircraft at +Z.

const POST_ := Works.COLUMN
const BEAM_ := Works.SLAB
const WALL_ := Works.WALL
const GAP := Works.GAP
const T := 0.4
const PANE := Color(0.30, 0.56, 0.74, 0.0)
const FRAME := Color(0.94, 0.95, 0.95)
const NAME := "ISLAND AIRPORT"

static func fill(p: Works.Plan) -> void:
	match p.kind:
		Works.TERMINAL: _terminal(p)
		Works.ATC: _tower(p)
		Works.HANGAR: _hangar(p)

static func _on(p: Works.Plan, id: int, under: Array, hp: float, need := 1) -> int:
	for u: int in under:
		p.join(id, u, hp, true)
	p.parts[id].need = need
	return id

# ---------------------------------------------------------------- letters

## Three wide, five high; a row per entry, the left one is the highest bit.
const GLYPHS := {"A": [2, 5, 7, 5, 5], "C": [7, 4, 4, 4, 7], "D": [6, 5, 5, 5, 6], "E": [7, 4, 6, 4, 7], "G": [7, 4, 5, 5, 7], "I": [2, 2, 2, 2, 2], "K": [5, 5, 6, 5, 5],
	"L": [4, 4, 4, 4, 7], "N": [7, 5, 5, 5, 5], "O": [7, 5, 5, 5, 7], "P": [7, 5, 7, 4, 4], "R": [6, 5, 6, 5, 5], "S": [7, 4, 7, 1, 7], "T": [7, 2, 2, 2, 2],
	"0": [7, 5, 5, 5, 7], "1": [2, 6, 2, 2, 7], "2": [7, 1, 7, 4, 7], "3": [7, 1, 3, 1, 7], "4": [5, 5, 7, 1, 1], "5": [7, 4, 7, 1, 7], "6": [7, 4, 7, 5, 7], "7": [7, 1, 1, 1, 1], "8": [7, 5, 7, 5, 7], "9": [7, 5, 7, 1, 7]}

## The strokes of a text as bars: [middle (x to the right, y up, from the lower left corner), size], one unit = a cell.
static func strokes(text: String) -> Array:
	var out := []
	for n in text.length():
		var g: Array = GLYPHS.get(text[n], [0, 0, 0, 0, 0])
		for c in 3:              # upright strokes first, they are the long ones
			var from := -1
			for r in 6:
				var on: bool = r < 5 and g[r] & (4 >> c)
				if on and from < 0:
					from = r
				elif not on and from >= 0:
					if r - from > 1:
						out.append([Vector2(n * 4 + c + 0.5, 5.0 - (from + r) * 0.5), Vector2(1, r - from)])
					from = -1
		for r in 5:
			var from := -1
			for c in 4:
				var on: bool = c < 3 and g[r] & (4 >> c)
				if on and from < 0:
					from = c
				elif not on and from >= 0:
					if c - from > 1 or not ((r > 0 and g[r - 1] & (4 >> from)) or (r < 4 and g[r + 1] & (4 >> from))):
						out.append([Vector2(n * 4 + (from + c) * 0.5, 4.5 - r), Vector2(c - from, 1)])
					from = -1
	return out

# ---------------------------------------------------------------- the terminal

## How high the roof is over row `j` of the columns.
static func _crest(p: Works.Plan, j: float) -> float:
	var top := p.h * 2.0
	if p.bz < 3:
		return top
	return top + 3.6 * sin(clampf(j / p.bz, -0.05, 1.05) * PI * 0.72) + 0.6 * j

static func _terminal(p: Works.Plan) -> void:
	p.cling = 0.5
	p.pace = 5
	var hall := p.bz >= 3
	var cols := {}
	var cells := {}
	for k in 2:
		for i in p.bx + 1:
			for j in p.bz + 1:
				var a := p.at(i, j)
				var y0 := k * p.h
				var high := p.h - T if k == 0 else _crest(p, j) - y0 - 0.35
				var s := Vector3(0.8, high - GAP, 0.8) if k == 0 else Vector3(0.6, high - GAP, 0.6)
				var boxes := [[Vector3.ZERO, s, Works.CONCRETE if k == 0 else FRAME, null]]
				if k == 1 and hall:      # they branch out like trees
					for q: float in [-1.0, 1.0]:
						boxes.append([Vector3(q * 1.1, high * 0.5 - 1.3, 0), Vector3(0.28, 3.2, 0.28), FRAME, Basis(Vector3.BACK, -q * 0.75)])
				var id := p.add(POST_, k, Vector3(a.x, y0 + high * 0.5, a.y), s, boxes, Works.POST)
				p.parts[id].mass = 6.0
				if k == 0:
					p.join(id, -1, 1100.0, true)
					p.feet.append(a)
				else:
					p.join(id, cols[Vector3i(i, j, 0)], 800.0, true)
					p.join(id, cells[Vector3i(mini(i, p.bx - 1), mini(j, p.bz - 1), 0)], 260.0)
				p.parts[id].need = 1
				cols[Vector3i(i, j, k)] = id
		for x in p.bx:
			for z in p.bz:
				var a := p.at(x + 0.5, z + 0.5)
				var y0 := p.h - T * 0.5 if k == 0 else (_crest(p, z) + _crest(p, z + 1)) * 0.5
				var rise := 0.0 if k == 0 else _crest(p, z + 1) - _crest(p, z)
				var tilt := atan2(rise, p.bay)
				var s := Vector3(p.bay - GAP, T - GAP, p.bay / cos(tilt) - GAP)
				var boxes: Array
				if k == 0:
					boxes = Works._slab_boxes(s, Works.FLOOR, Works.CONCRETE)
					for q in 3:
						boxes.append([Vector3((q - 1) * p.bay * 0.33, -0.4, 0), Vector3(0.3, 0.45, s.z - 0.1), Works.STEEL_GREY, null])
				else:
					boxes = [[Vector3.ZERO, s, Works.paint(1.0 if (x + z) % 2 == 0 else 0.97), null]]
					for q in 5:      # seams of the metal roof
						boxes.append([Vector3((q - 2) * p.bay * 0.2, 0.24, 0), Vector3(0.1, 0.12, s.z), Works.paint(0.86), null])
					if hall:
						boxes.append([Vector3(p.bay * 0.3, 0.22, 0), Vector3(1.5, 0.16, s.z * 0.8), Works.GLASS, null])
						if z == 0 or z == p.bz - 1:      # the eaves
							var out := -1.0 if z == 0 else 1.0
							boxes.append([Vector3(0, -0.02, out * (s.z * 0.5 + 1.5)), Vector3(s.x, 0.26, 3.0), Works.paint(0.96), null])
							boxes.append([Vector3(0, 0.0, out * (s.z * 0.5 + 3.0)), Vector3(s.x, 0.5, 0.2), Works.trim(), null])
					else:
						for q: float in [-1.0, 1.0]:
							if z == (0 if q < 0.0 else p.bz - 1):
								boxes.append([Vector3(0, 0.3, q * (s.z * 0.5 - 0.1)), Vector3(s.x, 0.9, 0.3), Works.trim(), null])
				var id := p.add(BEAM_, k, Vector3(a.x, y0, a.y), s, boxes, Works.BEAM)
				p.parts[id].turn = Basis(Vector3.RIGHT, -tilt)
				p.parts[id].mass = 7.0 if k == 0 else 4.0
				for q in 4:
					p.join(id, cols[Vector3i(x + q % 2, z + q / 2, k)], 420.0, true)
				if x > 0:
					p.join(id, cells[Vector3i(x - 1, z, k)], 200.0)
				if z > 0:
					p.join(id, cells[Vector3i(x, z - 1, k)], 200.0)
				p.parts[id].need = 3
				cells[Vector3i(x, z, k)] = id
	# the walls: glass from floor to roof, only the ground floor towards the apron is for the baggage
	for k in 2:
		for e in Works.edge(p):
			var f: int = e[0]
			var j: float = 0.0 if f == 0 else (float(p.bz) if f == 1 else e[3].y + 0.5)
			var high := (p.h - T if k == 0 else minf(_crest(p, j - 0.5), _crest(p, j + 0.5)) - p.h - 0.35 if f > 1 and hall else _crest(p, j) - p.h - 0.35) - GAP
			if k == 0:
				high = p.h - GAP
			var s := Vector3(p.bay - GAP, high, 0.2)
			var boxes := []
			var panes := []
			if k == 0 and f == 1:
				boxes.append([Vector3.ZERO, s, Works.paint(0.80)])
				for q in 2:
					boxes.append([Vector3((q - 0.5) * p.bay * 0.48, -0.55, 0.06), Vector3(4.2, high - 1.5, 0.22), Works.DARK if (e[1] + q) % 3 == 0 else Color(0.62, 0.66, 0.70)])
				boxes.append([Vector3(0, high * 0.5 - 0.35, 0.1), Vector3(s.x, 0.7, 0.3), Works.trim()])
			elif f > 1 and not hall:
				boxes.append([Vector3.ZERO, s, Works.paint(0.92)])
				panes.append(boxes.size())
				boxes.append([Vector3(0, 0.3, 0.03), Vector3(s.x * 0.7, 1.8, 0.2), PANE])
			else:
				panes.append(0)
				boxes.append([Vector3.ZERO, Vector3(s.x, s.y, 0.12), PANE])
				for q in 7:
					boxes.append([Vector3((q - 3) * p.bay / 6.0, 0, 0.06), Vector3(0.12 if q % 3 != 0 else 0.3, high, 0.26), FRAME])
				for q in roundi(high / 2.2):
					boxes.append([Vector3(0, -high * 0.5 + (q + 1) * 2.2, 0.05), Vector3(s.x, 0.1, 0.22), FRAME])
				boxes.append([Vector3(0, -high * 0.5 + 0.2, 0.05), Vector3(s.x, 0.4, 0.26), Works.trim() if k == 1 else Works.CONCRETE])
				if k == 0 and f == 0:      # automatic doors
					boxes.append([Vector3(0, -high * 0.5 + 1.4, 0.1), Vector3(3.6, 2.8, 0.28), Color(0.20, 0.32, 0.42)])
					boxes.append([Vector3(0, -high * 0.5 + 1.4, 0.12), Vector3(0.1, 2.8, 0.3), FRAME])
			var id := p.add(WALL_, k, Vector3(e[2].x, k * p.h + high * 0.5, e[2].y) + Works.OUT[f] * 0.5, Works.wide(f, s), Works.on(f, boxes), Works.SKIN)
			p.parts[id].mass = 3.0
			if k == 0:
				p.join(id, -1, 150.0, true)
				p.join(id, cells[Vector3i(e[3].x, e[3].y, 0)], 110.0)
			else:
				_on(p, id, [cells[Vector3i(e[3].x, e[3].y, 0)]], 130.0)
				p.join(id, cells[Vector3i(e[3].x, e[3].y, 1)], 90.0)
			p.parts[id].need = 1
			if not panes.is_empty():
				p.glass(id, panes, true, f, e[1])
	# a roof over the kerb where the cars stop
	for x in p.bx:
		var a := p.at(x + 0.5, 0)
		var s := Vector3(p.bay - 0.3, 0.26, 4.2)
		var boxes := [[Vector3.ZERO, s, FRAME, null], [Vector3(0, 0, -2.1), Vector3(s.x, 0.46, 0.2), Works.trim(), null], [Vector3(0, -0.16, 0), Vector3(s.x * 0.7, 0.06, 0.4), Color(1.0, 0.95, 0.8, 0.0), null]]
		_on(p, p.add(WALL_, 0, Vector3(a.x, p.h - 1.0, a.y - 2.9), s, boxes, Works.GEAR), [cols[Vector3i(x, 0, 0)], cols[Vector3i(x + 1, 0, 0)]], 170.0, 2)
	if hall and p.bay > 10.0:
		_sign(p, cells)
	elif not hall:
		for x in p.bx:
			if x % 2 == 0:
				Works._roof_unit(p, cells[Vector3i(x, 0, 1)], Vector3(p.at(x + 0.5, 0).x, p.h * 2.0 + T * 0.5, 1.0), Vector3(4.0, 1.6, 2.6), Works.CONCRETE)
	p.fixed.append([Vector3(0, 0.03, 0), Vector3(p.w(), 0.06, p.d()), Color(0.82, 0.83, 0.82), null])
	p.fixed.append([Vector3(0, 0.05, -p.d() * 0.5 - 2.6), Vector3(p.w(), 0.1, 4.6), Works.CONCRETE, null])
	for x in p.bx:               # check-in desks, benches, belts
		var at := p.at(x + 0.5, 0.9)
		p.fixed.append([Vector3(at.x, 0.6, at.y), Vector3(7.0, 1.1, 1.0), [Color(0.12, 0.48, 0.60), Color(0.90, 0.46, 0.24)][x % 2], null])
		p.fixed.append([Vector3(at.x, 0.4, at.y + p.bay * 0.8), Vector3(6.0, 0.6, 1.4), Works.DARK, null])
	p.hollow.append(AABB(Vector3(-p.w() * 0.5 + 0.1, 0, -p.d() * 0.5 + 0.1), Vector3(p.w() - 0.2, p.h * 2.0 - 0.6, p.d() - 0.2)))

## Letters that stand on the edge of the roof, each by itself.
static func _sign(p: Works.Plan, cells: Dictionary) -> void:
	const CELL := 0.62
	for n in NAME.length():
		if NAME[n] == " ":
			continue
		var x := (NAME.length() * 0.5 - n) * CELL * 4.0      # read from the street, that is towards -X
		var boxes := []
		for s in strokes(NAME[n]):
			boxes.append([Vector3(-(s[0].x - 1.5) * CELL, (s[0].y - 2.5) * CELL, 0), Vector3(s[1].x * CELL, s[1].y * CELL, 0.4), Works.trim(), null])
		var size := Vector3(3.0 * CELL, 5.0 * CELL, 0.4)
		var at := clampi(floori(x / p.bay + p.bx * 0.5), 0, p.bx - 1)
		boxes.append([Vector3(0, -2.5 * CELL - 0.3, 0.1), Vector3(0.14, 0.6, 0.14), Works.STEEL_GREY, null])
		_on(p, p.add(WALL_, 1, Vector3(x, _crest(p, 0) + 0.7 + size.y * 0.5, -p.d() * 0.5 + 0.2), size, boxes, Works.GEAR), [cells[Vector3i(at, 0, 1)]], 120.0)

# ---------------------------------------------------------------- the control tower

## A concrete tube; four walls to a storey, each resting on those below. On top the room with glass all round.
static func _tower(p: Works.Plan) -> void:
	p.cling = 0.85
	p.pace = 3
	p.deep = 3.0
	var w := p.w()
	var under := []
	for k in p.n:
		var ring := []
		for f in 4:
			var s := Vector3(w if f < 2 else w - 0.8, p.h - GAP, 0.4)
			var boxes := [[Vector3.ZERO, s, Works.paint(1.0 if k % 2 == 0 else 0.97)], [Vector3(0, s.y * 0.5 - 0.1, 0), Vector3(s.x + 0.02, 0.16, 0.46), Works.paint(0.84)]]
			for q: float in [-1.0, 1.0]:
				boxes.append([Vector3(q * w * 0.33, 0, 0.05), Vector3(0.5, s.y, 0.44), Works.trim()])
			boxes.append([Vector3(0, 0.1, 0.03), Vector3(1.1, p.h * 0.62, 0.42), PANE])
			var o: Vector3 = Works.OUT[f]
			var id := p.add(WALL_, k, Vector3(0, (k + 0.5) * p.h, 0) + o * (w * 0.5 - 0.2), Works.wide(f, s), Works.on(f, boxes), Works.BRACE)
			p.parts[id].mass = 8.0
			p.parts[id].core = true
			p.glass(id, [4], false, f, 0)
			for r: int in ring:
				p.join(id, r, 1500.0)
			if k == 0:
				p.join(id, -1, 1900.0, true)
				p.parts[id].need = 1
				p.feet.append(Vector2(o.x, o.z) * w * 0.5)
			else:
				_on(p, id, under, 1500.0, 3)
			ring.append(id)
		under = ring
	var top := p.n * p.h
	var wide := w + 5.0
	var deck := p.add(BEAM_, p.n, Vector3(0, top + 0.4, 0), Vector3(wide, 0.8, wide), [[Vector3.ZERO, Vector3(wide, 0.7, wide), Works.CONCRETE, null], [Vector3(0, -0.8, 0), Vector3(wide - 2.4, 1.0, wide - 2.4), Works.paint(0.9), null], [Vector3(0, 0.1, 0), Vector3(wide + 0.06, 0.3, wide + 0.06), Works.trim(), null]], Works.BEAM)
	p.parts[deck].mass = 14.0
	_on(p, deck, under, 1100.0, 2)
	for f in 4:                  # a railing round the gallery
		var s := Vector3(wide - 0.2, 1.1, 0.1)
		var boxes := [[Vector3(0, 0.5, 0), Vector3(s.x, 0.1, 0.1), FRAME], [Vector3(0, 0.05, 0), Vector3(s.x, 0.06, 0.06), FRAME]]
		for q in 7:
			boxes.append([Vector3((q - 3) * s.x / 6.2, 0, 0), Vector3(0.08, 1.1, 0.08), FRAME])
		_on(p, p.add(WALL_, p.n, Vector3(0, top + 1.35, 0) + Works.OUT[f] * (wide * 0.5 - 0.1), Works.wide(f, s), Works.on(f, boxes), Works.GEAR), [deck], 120.0)
	var cab := w + 1.0
	var lean := 0.24
	var posts := []
	for q in 4:
		var at := Vector3((q % 2 - 0.5) * (cab - 0.4), top + 2.7, (q / 2 - 0.5) * (cab - 0.4))
		posts.append(_on(p, p.add(POST_, p.n, at, Vector3(0.4, 3.8, 0.4), [[Vector3.ZERO, Vector3(0.35, 3.8, 0.35), Works.DARK, null]], Works.POST), [deck], 500.0))
	for f in 4:
		var s := Vector3(cab + 0.4, 2.9, 0.14)
		var boxes := [[Vector3.ZERO, s, Color(0.16, 0.42, 0.46, 0.0)]]
		for q in 5:
			boxes.append([Vector3((q - 2) * s.x * 0.245, 0, 0.03), Vector3(0.12, 2.9, 0.18), Works.DARK])
		var id := p.add(WALL_, p.n, Vector3(0, top + 3.1, 0) + Works.OUT[f] * (cab * 0.5 + 0.1), Works.wide(f, s), Works.on(f, boxes), Works.SKIN)
		var axis := Vector3.UP.cross(Works.OUT[f])
		p.parts[id].turn = Basis(axis, lean)      # leaning out, against reflections
		p.glass(id, [0], true, f, 0)
		_on(p, id, [deck], 160.0)
		var low := Vector3(cab, 1.0, 0.2)
		_on(p, p.add(WALL_, p.n, Vector3(0, top + 1.3, 0) + Works.OUT[f] * (cab * 0.5 - 0.35), Works.wide(f, low), Works.on(f, [[Vector3.ZERO, low, Works.paint(0.92)]]), Works.SKIN), [deck], 200.0)
	var lid := p.add(BEAM_, p.n, Vector3(0, top + 4.85, 0), Vector3(cab + 2.0, 0.5, cab + 2.0), [[Vector3.ZERO, Vector3(cab + 2.0, 0.5, cab + 2.0), Works.paint(), null], [Vector3(0, 0.05, 0), Vector3(cab + 2.06, 0.24, cab + 2.06), Works.trim(), null]], Works.BEAM)
	p.parts[lid].mass = 6.0
	_on(p, lid, posts, 420.0, 3)
	var mast := [[Vector3(0, 0, 0), Vector3(0.22, 6.0, 0.22), Works.WHITE, null]]
	for q in 3:
		mast.append([Vector3(0, -1.0 + q * 1.4, 0), Vector3(1.6 - q * 0.4, 0.08, 0.08), Works.RED_LEAD, null])
	mast.append([Vector3(-2.2, -2.3, 1.6), Vector3(1.4, 1.4, 1.4), Works.WHITE, null])
	_on(p, p.add(WALL_, p.n, Vector3(0, top + 8.1, 0), Vector3(0.3, 6.0, 0.3), mast, Works.GEAR), [lid], 160.0)
	p.hollow.append(AABB(Vector3(-w * 0.5 + 0.35, 0, -w * 0.5 + 0.35), Vector3(w - 0.7, top, w - 0.7)))

# ---------------------------------------------------------------- hangars

## The hall of works.gd with sliding doors over the whole front, one leaf to a bay.
static func _hangar(p: Works.Plan) -> void:
	Works._hall(p)
	for q in p.parts:
		if q.role != Works.SKIN or q.level != 0 or q.pos.z > -p.d() * 0.5:
			continue
		var s := q.size
		var odd := roundi(q.pos.x / p.bay + p.bx * 0.5 - 0.5) % 2
		var boxes := [[Vector3(0, 0, 0), s, Works.paint(0.94 if odd else 1.0)], [Vector3(0, -s.y * 0.5 + 1.0, 0.05), Vector3(s.x, 0.7, 0.2), Works.trim()], [Vector3(0, -s.y * 0.5 + 6.4, 0.04), Vector3(s.x * 0.84, 1.5, 0.2), Works.GLASS]]
		for k in 9:
			boxes.append([Vector3((k - 4) * s.x * 0.115, 0, 0.06), Vector3(0.14, s.y, 0.2), Works.paint(0.86)])
		boxes.append([Vector3(-s.x * 0.5 + 0.1, 0, 0.09), Vector3(0.24, s.y, 0.24), Works.DARK])
		boxes.append([Vector3(0, s.y * 0.5 - 0.4, 0.2), Vector3(s.x, 0.8, 0.5), Works.trim(0.8)])
		q.boxes = Works.on(0, boxes)
