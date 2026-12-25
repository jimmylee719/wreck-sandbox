class_name WorksOut
## Plans, as in works.gd, for what stands outside the city (C16): houses with a garden, sheds and factories, tanks,
## silos, chimneys, harbour cranes, a cargo ship, bridges. All are laid out with their front at -Z.

const GAP := Works.GAP
const T := Works.T
const ASPHALT := Color(0.27, 0.29, 0.33)
const RUST := Color(0.80, 0.24, 0.17)
const STONE := Color(0.74, 0.69, 0.60)

static func fill(p: Works.Plan) -> void:
	match p.kind:
		Works.HOUSE: _house(p)
		Works.MILL: _mill(p)
		Works.TANK: _round(p, 12, 0.0)
		Works.SILO: _round(p, 8, 0.0)
		Works.STACK: _round(p, 8, 0.42)
		Works.CRANE: _crane(p)
		Works.SHIP: _ship(p)
		Works.ARCH: _arch(p)
		Works.STONE: _stone(p)
		Works.BEAMS: _beams(p)

## Part `id` stands on `under`: it stays up as long as `need` of them are there.
static func _on(p: Works.Plan, id: int, under: Array, hp: float, need := 1) -> int:
	for u: int in under:
		p.join(id, u, hp, true)
	p.parts[id].need = need
	return id

# ---------------------------------------------------------------- a house with a garden

## Concrete frame, brick infill. Two storeys: a tiled roof. Three: a flat roof with a steel water tank and a shed of
## corrugated iron that somebody put there later.
static func _house(p: Works.Plan) -> void:
	p.cling = 0.45
	p.pace = 4
	var hc := p.h - T
	var f := Works._frame(p, func(_k, _i, _j): return [Vector3(0.32, hc - GAP, 0.32), [[Vector3.ZERO, Vector3(0.32, hc, 0.32), Works.paint(0.9), null]]],
		func(_k, _x, _z, s: Vector3): return Works._slab_boxes(s, Works.FLOOR, Works.WHITE), Vector2(760.0, 300.0))
	var cells: Dictionary = f[1]
	for k in p.n:
		for e in Works.edge(p):
			var face: int = e[0]
			var s := Vector3(p.bay - 0.32 - GAP, hc - GAP, 0.24)
			var boxes := [[Vector3.ZERO, s, Works.paint(1.0 if k > 0 else 0.93)], [Vector3(0, -s.y * 0.5 + 0.2, 0.01), Vector3(s.x, 0.4, 0.26), Works.STEEL_GREY if k == 0 else Works.paint(0.86)]]
			var pane := -1
			if face == 0 and k == 0 and e[1] == 0:      # the roller shutter of the garage
				for q in 7:
					boxes.append([Vector3(0, -s.y * 0.5 + 0.17 + q * 0.33, 0.05), Vector3(2.4, 0.29, 0.22), Color(0.70, 0.73, 0.76).darkened(0.05 * (q % 2))])
			elif not (face == 0 and k == 0 and e[1] == p.bx / 2):      # there the front door will be
				var w := 1.7 if face < 2 else 1.0
				pane = boxes.size()
				boxes.append([Vector3(0, 0.12, 0.02), Vector3(w, 1.25, 0.26), Works.GLASS])
				boxes.append([Vector3(0, 0.80, 0.05), Vector3(w + 0.2, 0.12, 0.3), Works.WHITE])
				boxes.append([Vector3(0, -0.56, 0.07), Vector3(w + 0.2, 0.1, 0.34), Works.WHITE])
				boxes.append([Vector3(0, 0.12, 0.04), Vector3(0.07, 1.25, 0.26), Works.WHITE])
			var id := Works._infill(p, k, e, f, Vector3(e[2].x, k * p.h + hc * 0.5, e[2].y), Works.wide(face, s), Works.on(face, boxes), Works.SKIN, 120.0)
			if pane >= 0:
				p.glass(id, [pane], false, face, e[1])
	# a balcony with a rail over the garage and the door
	for x in p.bx:
		var a := p.at(x + 0.5, 0)
		var s := Vector3(p.bay - GAP, 0.16, 1.3)
		var boxes := [[Vector3.ZERO, s, Works.WHITE, null], [Vector3(0, 0.95, -0.6), Vector3(s.x, 0.07, 0.07), Works.DARK, null]]
		for q in 6:
			boxes.append([Vector3((q - 2.5) * s.x / 6.0, 0.5, -0.6), Vector3(0.05, 0.9, 0.05), Works.DARK, null])
		var id := p.add(WALL_, 1, Vector3(a.x, p.h - 0.1, a.y - 0.82), s, boxes, Works.GEAR)
		_on(p, id, [cells[Vector3i(x, 0, 0)]], 150.0)
	var top := p.n * p.h
	var d := p.d()
	if p.n < 3:
		var rise := 1.9
		var run := d * 0.5 + 0.55
		var tilt := atan2(rise, d * 0.5)
		var ribs := []
		for i in p.bx + 1:
			var a := p.at(i, 0)
			var boxes := []
			for q in 6:
				boxes.append([Vector3(0, (q + 0.5) * rise / 6 - rise * 0.5, 0), Vector3(0.24, rise / 6, d * (1.0 - (q + 0.9) / 6.0)), Works.paint(0.96), null])
			var id := p.add(WALL_, p.n, Vector3(a.x, top + rise * 0.5, 0), Vector3(0.24, rise - GAP, d * 0.5), boxes, Works.POST)
			var under := []
			for z in p.bz:
				under.append(cells[Vector3i(mini(i, p.bx - 1), z, p.n - 1)])
			ribs.append(_on(p, id, under, 160.0))
		for x in p.bx:
			for side: float in [-1.0, 1.0]:
				var len := run / cos(tilt)
				var over := 0.45 * ((1.0 if x == p.bx - 1 else 0.0) - (1.0 if x == 0 else 0.0))      # the roof juts out over the gables
				var s := Vector3(p.bay - GAP + absf(over), 0.2, len)
				var boxes := [[Vector3.ZERO, Vector3(s.x, 0.12, s.z), Works.trim(0.85), null], [Vector3(0, 0.17, -side * len * 0.5), Vector3(s.x + 0.02, 0.2, 0.34), Works.trim(0.7), null]]
				for q in 6:
					boxes.append([Vector3((q - 2.5) * s.x / 6.0, 0.08, 0), Vector3(0.26, 0.1, s.z), Works.trim(), null])
				var id := p.add(BEAM_, p.n, Vector3(p.at(x + 0.5, 0).x + over * 0.5, top + rise * 0.5 + 0.08, side * run * 0.5), s, boxes, Works.BEAM)
				p.parts[id].turn = Basis(Vector3.RIGHT, tilt * side)
				p.parts[id].mass = 3.0
				_on(p, id, [ribs[x], ribs[x + 1]], 140.0, 2)
		return
	for e in Works.edge(p):          # a parapet
		var s := Vector3(p.bay - GAP, 0.9, 0.2)
		_on(p, p.add(WALL_, p.n, Vector3(e[2].x, top + 0.45, e[2].y), Works.wide(e[0], s), Works.on(e[0], [[Vector3.ZERO, s, Works.paint()], [Vector3(0, 0.46, 0), Vector3(s.x, 0.1, 0.28), Works.WHITE]]), Works.SKIN), [cells[Vector3i(e[3].x, e[3].y, p.n - 1)]], 110.0)
	var at := p.at(0.5, p.bz - 0.5)
	var tank := []
	for q in 4:
		tank.append([Vector3(0, 0.3, 0), Vector3(1.3, 1.5, 0.54), Color(0.78, 0.81, 0.84), Basis(Vector3.UP, q * PI * 0.25)])
		tank.append([Vector3((q % 2 - 0.5) * 0.9, -0.75, (q / 2 - 0.5) * 0.9), Vector3(0.08, 0.7, 0.08), Works.STEEL_GREY, null])
	_on(p, p.add(WALL_, p.n, Vector3(at.x, top + 1.15, at.y), Vector3(1.2, 2.2, 1.2), tank, Works.GEAR), [cells[Vector3i(0, p.bz - 1, p.n - 1)]], 120.0)
	at = p.at(p.bx - 0.5, p.bz - 1.0)
	var shed := [[Vector3(0, -0.2, 0), Vector3(2.6, 2.0, 5.2), Color(0.62, 0.72, 0.70), null], [Vector3(0, 0.95, 0), Vector3(3.0, 0.14, 5.6), Color(0.30, 0.52, 0.62), Basis(Vector3.BACK, 0.12)]]
	_on(p, p.add(WALL_, p.n, Vector3(at.x, top + 1.25, at.y), Vector3(2.6, 2.2, 5.2), shed, Works.GEAR), [cells[Vector3i(p.bx - 1, p.bz - 1, p.n - 1)], cells[Vector3i(p.bx - 1, p.bz - 2, p.n - 1)]], 120.0)

const POST_ := Works.COLUMN
const BEAM_ := Works.SLAB
const WALL_ := Works.WALL

# ---------------------------------------------------------------- a factory with a sawtooth roof

## Steel posts under every valley of the roof. Each tooth has glass on its steep side and rests with its other side on
## the next row of posts.
static func _mill(p: Works.Plan) -> void:
	p.cling = 0.6
	p.pace = 6
	const TOOTH := 2.4
	var posts := {}
	var beams := {}
	for i in p.bx + 1:
		for j in p.bz + 1:
			var a := p.at(i, j)
			var s := Vector3(0.4, p.h - 0.4, 0.4)
			var id := p.add(POST_, 0, Vector3(a.x, s.y * 0.5, a.y), s, Works._i_beam(s, Works.STEEL_GREY), Works.POST)
			p.join(id, -1, 700.0, true)
			p.parts[id].need = 1
			posts[Vector2i(i, j)] = id
			p.feet.append(a)
		for j in p.bz:
			var a := p.at(i, j + 0.5)
			var s := Vector3(0.35, 0.4, p.bay - GAP)
			var id := p.add(BEAM_, 0, Vector3(a.x, p.h - 0.2, a.y), s, [[Vector3.ZERO, s, Works.RED_LEAD, null]], Works.BEAM)
			beams[Vector2i(i, j)] = _on(p, id, [posts[Vector2i(i, j)], posts[Vector2i(i, j + 1)]], 420.0, 2)
	var tilt := atan2(TOOTH, p.bay)
	for x in p.bx:
		for z in p.bz:
			var a := p.at(x, z + 0.5)
			var gs := Vector3(0.16, TOOTH - 0.1, p.bay - GAP)
			var boxes := [[Vector3.ZERO, gs, Works.GLASS, null], [Vector3(0, gs.y * 0.5 - 0.1, 0), Vector3(0.24, 0.2, gs.z), Works.WHITE, null], [Vector3(0, -gs.y * 0.5 + 0.1, 0), Vector3(0.24, 0.2, gs.z), Works.WHITE, null]]
			for q in 4:
				boxes.append([Vector3(0, 0, (q - 1.5) * gs.z * 0.25), Vector3(0.2, gs.y, 0.08), Works.WHITE, null])
			var pane := p.add(WALL_, 1, Vector3(a.x + 0.1, p.h + TOOTH * 0.5, a.y), gs, boxes, Works.POST)
			_on(p, pane, [beams[Vector2i(x, z)]], 170.0)
			p.glass(pane, [0], false, 2, z)
			var s := Vector3(p.bay / cos(tilt) + 0.2, 0.2, p.bay - GAP)
			boxes = [[Vector3.ZERO, Vector3(s.x, 0.14, s.z), Works.trim(1.0 if (x + z) % 2 == 0 else 0.95), null]]
			for q in 5:
				boxes.append([Vector3(0, 0.1, (q - 2) * s.z * 0.21), Vector3(s.x, 0.08, 0.12), Works.trim(0.85), null])
			var id := p.add(BEAM_, 1, Vector3(a.x + p.bay * 0.5, p.h + TOOTH * 0.5 + 0.1, a.y), s, boxes, Works.BEAM)
			p.parts[id].turn = Basis(Vector3.BACK, -tilt)
			p.parts[id].mass = 3.5
			_on(p, id, [pane, beams[Vector2i(x + 1, z)]], 200.0, 2)
	for e in Works.edge(p):
		var f: int = e[0]
		var s := Vector3(p.bay - GAP, p.h - 0.05, 0.2)
		var boxes := [[Vector3(0, -s.y * 0.5 + 0.6, 0), Vector3(s.x, 1.2, 0.3), Works.CONCRETE], [Vector3(0, 0.6, 0), Vector3(s.x, s.y - 1.2, 0.18), Works.paint()]]
		for q in 6:
			boxes.append([Vector3((q - 2.5) * s.x / 6.0, 0.6, 0.02), Vector3(0.1, s.y - 1.2, 0.22), Works.paint(0.88)])
		var gate: bool = f == 0 and e[1] % 2 == 1
		if gate:
			boxes.append([Vector3(0, -s.y * 0.5 + 1.9, 0.08), Vector3(3.8, 3.8, 0.24), Color(0.30, 0.42, 0.52)])
			for q in 6:
				boxes.append([Vector3(0, -s.y * 0.5 + 0.4 + q * 0.62, 0.1), Vector3(3.8, 0.06, 0.26), Works.DARK])
		else:
			boxes.append([Vector3(0, 1.0, 0.04), Vector3(s.x * 0.7, 1.1, 0.2), Works.GLASS])
		var out: Vector3 = Works.OUT[f]
		var id := p.add(WALL_, 0, Vector3(e[2].x, s.y * 0.5, e[2].y) + out * 0.3, Works.wide(f, s), Works.on(f, boxes), Works.SKIN)
		p.join(id, -1, 200.0, true)
		p.parts[id].need = 1
		if not gate:
			p.glass(id, [boxes.size() - 1], false, f, e[1])
		if f < 2:                # the side of a tooth, in steps
			var side := 1.0 if f == 0 else 1.0
			boxes = []
			for q in 6:
				var w := s.x * (1.0 - (q + 0.4) / 6.0)
				boxes.append([Vector3((w - s.x) * 0.5 * side, (q + 0.5) * TOOTH / 6 - TOOTH * 0.5, 0), Vector3(w, TOOTH / 6, 0.2), Works.paint(0.95)])
			var g := p.add(WALL_, 1, Vector3(e[2].x, p.h + TOOTH * 0.5 - 0.05, e[2].y) + out * 0.3, Vector3(s.x * 0.6, TOOTH - 0.1, 0.2), Works.on(f, boxes), Works.SKIN)
			_on(p, g, [id], 140.0)
	var w := p.w()
	var d := p.d()
	p.fixed.append([Vector3(0, 0.03, 0), Vector3(w, 0.06, d), Color(0.58, 0.60, 0.60), null])
	for q in 6:                  # machines
		p.fixed.append([Vector3((q % 3 - 1) * w * 0.28, 0.9, (q / 3 - 0.5) * d * 0.45), Vector3(2.4, 1.8, 1.6), [Color(0.24, 0.50, 0.42), Color(0.90, 0.66, 0.20), Color(0.30, 0.44, 0.62)][q % 3], null])
	p.hollow.append(AABB(Vector3(-w * 0.5 + 0.1, 0, -d * 0.5 + 0.1), Vector3(w - 0.2, p.h, d - 0.2)))

# ---------------------------------------------------------------- tanks, silos, chimneys

## Rings of curved plates on top of one another. `taper`: how much narrower the top is.
static func _round(p: Works.Plan, sides: int, taper: float) -> void:
	p.cling = 0.8
	p.pace = 3
	var r0 := p.w() * 0.5 - 0.2
	var below := []
	for k in p.n:
		var ring := []
		var r := r0 * (1.0 - taper * (k + 0.5) / p.n)
		for q in sides:
			var a := (q + 0.5) / float(sides) * TAU
			var w := 2.0 * r * tan(PI / sides)
			var s := Vector3(w * 0.9, p.h - GAP, 0.3)
			var col := Works.paint(1.0 - 0.03 * (q % 2))
			var boxes := [[Vector3.ZERO, Vector3(w + 0.16, p.h, 0.3), col, null]]
			match p.kind:
				Works.TANK:
					boxes.append([Vector3(0, p.h * 0.5 - 0.06, 0.03), Vector3(w + 0.2, 0.12, 0.36), Works.paint(0.82), null])
					if k == p.n - 1:
						boxes.append([Vector3(0, p.h * 0.5 - 0.7, 0.02), Vector3(w + 0.18, 0.6, 0.32), Works.trim(), null])
						boxes.append([Vector3(0, p.h * 0.5 + 0.9, 0.1), Vector3(w + 0.2, 0.07, 0.07), Works.YELLOW, null])
						boxes.append([Vector3(0, p.h * 0.5 + 0.45, 0.1), Vector3(0.07, 0.9, 0.07), Works.YELLOW, null])
					for u in 5:      # stairs wind up around it
						if q < 7:
							boxes.append([Vector3((2 - u) * w * 0.2, (k + (q * 5 + u) / 35.0) * p.h - (k + 0.5) * p.h, 0.55), Vector3(w * 0.24, 0.08, 0.9), Works.STEEL_GREY, null])
				Works.SILO:
					for u in 3:
						boxes.append([Vector3(0, (u - 1) * p.h * 0.33, 0.03), Vector3(w + 0.2, 0.14, 0.34), Works.paint(0.86), null])
					if q == 0:
						for u in 5:
							boxes.append([Vector3(0, (u - 2) * p.h * 0.2, 0.35), Vector3(0.6, 0.06, 0.1), Works.YELLOW, null])
				Works.STACK:
					if k >= p.n - 4:
						boxes[0][2] = Works.WHITE if (p.n - k) % 2 == 0 else RUST
					if k == p.n - 1:
						boxes.append([Vector3(0, p.h * 0.5 - 0.1, 0.04), Vector3(w + 0.3, 0.3, 0.5), Works.DARK, null])
						boxes.append([Vector3(0, p.h * 0.5 - 0.6, 0.2), Vector3(0.3, 0.3, 0.2), Color(1.0, 0.3, 0.2, 0.0), null])
			var id := p.add(POST_, k, Vector3(cos(a) * r, (k + 0.5) * p.h, sin(a) * r), s, boxes, Works.POST)
			p.parts[id].turn = Basis(Vector3.UP, PI * 0.5 - a)
			p.parts[id].mass = 3.0
			if k == 0:
				p.join(id, -1, 520.0, true)
				p.feet.append(Vector2(cos(a), sin(a)) * r)
			else:
				p.join(id, below[q], 420.0, true)
			p.parts[id].need = 1
			if q > 0:
				p.join(id, ring[q - 1], 200.0)
			if q == sides - 1:
				p.join(id, ring[0], 200.0)
			ring.append(id)
		below = ring
	p.fixed.append([Vector3(0, 0.1, 0), Vector3(p.w() + 1.0, 0.2, p.w() + 1.0), Works.CONCRETE, null])
	if p.kind == Works.STACK:
		return
	var up := 0.12 if p.kind == Works.TANK else 0.7
	var lids := []
	for q in sides:
		var a := (q + 0.5) / float(sides) * TAU
		var w := 2.0 * r0 * tan(PI / sides)
		var l := (r0 + 0.2) / cos(up)
		var boxes := []
		for u in 4:              # a wedge, in steps
			boxes.append([Vector3(0, 0, (u + 0.5) * l * 0.25 - l * 0.5), Vector3(w * (u + 1.0) * 0.25 + 0.1, 0.16, l * 0.25), Works.paint(0.94 - 0.04 * (q % 2)), null])
		var id := p.add(BEAM_, p.n, Vector3(cos(a), 0, sin(a)) * r0 * 0.5 + Vector3(0, p.n * p.h + 0.12 + r0 * 0.5 * tan(up), 0), Vector3(w * 0.4, 0.16, l * 0.8), boxes, Works.BEAM)
		p.parts[id].turn = Basis(Vector3.UP, PI * 0.5 - a) * Basis(Vector3.RIGHT, up)
		p.parts[id].mass = 2.0
		_on(p, id, [below[q]], 200.0)
		if q > 0:
			p.join(id, lids[q - 1], 120.0)
		lids.append(id)

# ---------------------------------------------------------------- the crane that unloads ships

## Four legs on rails, a long boom over the water held by stays from the top of a mast.
static func _crane(p: Works.Plan) -> void:
	p.cling = 0.9
	p.pace = 6
	p.deep = 3.0
	var half := p.w() * 0.5 - 1.0
	var legs := {}
	var col := Works.paint()
	for q in 4:
		var x := half if q % 2 == 1 else -half
		var z := half if q > 1 else -half
		for k in p.n:
			var s := Vector3(1.0, p.h - GAP, 1.0)
			var boxes := [[Vector3.ZERO, Vector3(1.0, p.h, 1.0), Works.paint(1.0 if k % 2 == 0 else 0.96), null]]
			if k == 0:
				for u: float in [-1.0, 1.0]:      # the wheels
					boxes.append([Vector3(u * 1.1, -p.h * 0.5 + 0.55, 0), Vector3(1.6, 0.9, 0.9), Works.DARK, null])
			var id := p.add(POST_, k, Vector3(x, (k + 0.5) * p.h, z), s, boxes, Works.POST)
			p.parts[id].mass = 6.0
			p.join(id, legs[Vector2i(q, k - 1)] if k > 0 else -1, 900.0, true)
			p.parts[id].need = 1
			legs[Vector2i(q, k)] = id
		p.feet.append(Vector2(x, z))
	for k: int in [1, p.n - 1]:      # the portal
		var y := (k + 1) * p.h - 0.6 if k > 1 else k * p.h + 1.0
		for q in 2:
			var s := Vector3(half * 2.0 - 1.0 - GAP, 1.1, 0.8)
			_on(p, p.add(BEAM_, k, Vector3(0, y, half * (q * 2 - 1)), s, [[Vector3.ZERO, s, col, null]], Works.BEAM), [legs[Vector2i(q * 2, k)], legs[Vector2i(q * 2 + 1, k)]], 600.0, 2)
			s = Vector3(0.8, 1.1, half * 2.0 - 1.0 - GAP)
			_on(p, p.add(BEAM_, k, Vector3(half * (q * 2 - 1), y, 0), s, [[Vector3.ZERO, s, col, null]], Works.BEAM), [legs[Vector2i(q, k)], legs[Vector2i(q + 2, k)]], 600.0, 2)
	var rise := p.h * (p.n - 2) - 2.0
	for q in 2:                  # diagonals in the sides
		var len := Vector2(half * 2.0 - 1.5, rise).length()
		var s := Vector3(0.4, 0.4, len * 0.8)
		var id := p.add(WALL_, 1, Vector3(half * (q * 2 - 1), p.h + 1.8 + rise * 0.5, 0), s, [[Vector3.ZERO, Vector3(0.4, 0.4, len), Works.paint(0.9), null]], Works.BRACE)
		p.parts[id].turn = Basis(Vector3.RIGHT, atan2(rise, half * 2.0 - 1.5))
		_on(p, id, [legs[Vector2i(q, p.n - 1)], legs[Vector2i(q + 2, 1)]], 300.0, 2)
	var top := p.n * p.h
	var part := func(z0: float, z1: float) -> int:      # a stretch of the double girder
		var l := absf(z1 - z0)
		var boxes := []
		for u: float in [-1.0, 1.0]:
			boxes.append([Vector3(u * 2.0, 0.5, 0), Vector3(0.5, 0.35, l), col, null])
			boxes.append([Vector3(u * 2.0, -0.6, 0), Vector3(0.6, 0.45, l), col, null])
			var n := maxi(roundi(l / 3.0), 2)
			for i in n:
				var zz := (i + 0.5) * l / n - l * 0.5
				boxes.append([Vector3(u * 2.0, 0, zz), Vector3(0.2, 0.2, l / n * 1.06), Works.paint(0.9), Basis(Vector3.RIGHT, 0.34 * (1.0 if i % 2 == 0 else -1.0))])
		for i in 2:
			boxes.append([Vector3(0, 0.5, (i - 0.5) * l * 0.8), Vector3(4.0, 0.25, 0.3), col, null])
		var id := p.add(BEAM_, p.n, Vector3(0, top + 0.85, (z0 + z1) * 0.5), Vector3(4.4, 1.5, l - GAP), boxes, Works.BEAM)
		p.parts[id].mass = 9.0
		return id
	var mid: int = part.call(-half - 0.6, half + 0.6)
	_on(p, mid, range(4).map(func(q): return legs[Vector2i(q, p.n - 1)]), 700.0, 2)
	var back: int = part.call(half + 0.6, half + 8.0)
	_on(p, back, [mid], 900.0)
	var boom := [mid]
	const REACH := 7.5
	for i in 4:
		var id: int = part.call(-half - 0.6 - (i + 1) * REACH, -half - 0.6 - i * REACH)
		boom.append(_on(p, id, [boom[-1]], 800.0))
	var mast := []
	for u: float in [-1.0, 1.0]:
		var s := Vector3(0.6, 9.0, 0.6)
		mast.append(_on(p, p.add(WALL_, p.n, Vector3(u * 2.0, top + 1.6 + 4.5, -half), s, [[Vector3.ZERO, s, col, null]], Works.BRACE), [mid], 600.0))
	var cs := Vector3(4.6, 0.6, 0.7)
	var head := _on(p, p.add(BEAM_, p.n, Vector3(0, top + 10.9, -half), cs, [[Vector3.ZERO, cs, col, null], [Vector3(0, 0.6, 0), Vector3(0.4, 0.5, 0.4), Color(1.0, 0.3, 0.2, 0.0), null]], Works.BEAM), mast, 500.0)
	for w: Array in [[boom[2], -half - 0.6 - REACH * 1.5], [boom[4], -half - 0.6 - REACH * 3.6], [back, half + 7.0]]:      # stays
		var a := Vector2(-half, top + 10.9)
		var b := Vector2(w[1], top + 1.5)
		var l := a.distance_to(b)
		var boxes := []
		for u: float in [-1.0, 1.0]:
			boxes.append([Vector3(u * 2.0, 0, 0), Vector3(0.16, 0.16, l), Works.DARK, null])
		var id := p.add(WALL_, p.n, Vector3(0, (a.y + b.y) * 0.5, (a.x + b.x) * 0.5), Vector3(3.8, 0.16, l * 0.7), boxes, Works.GEAR)
		p.parts[id].turn = Basis(Vector3.RIGHT, atan2(a.y - b.y, b.x - a.x) if b.x > a.x else -atan2(a.y - b.y, a.x - b.x))
		p.parts[id].mass = 1.5
		_on(p, id, [head, w[0]], 260.0, 2)
	var hs := Vector3(4.6, 3.0, 6.0)      # winches in the shed at the back
	_on(p, p.add(WALL_, p.n, Vector3(0, top + 3.2, half + 2.0), hs, [[Vector3.ZERO, hs, Works.WHITE, null], [Vector3(0, 1.55, 0), Vector3(5.0, 0.2, 6.4), Works.trim(), null], [Vector3(0, 0.3, 0), Vector3(4.66, 0.8, 3.6), Works.GLASS, null]], Works.GEAR), [mid, back], 400.0)
	var z := -half - 0.6 - REACH * 2.0
	var drop := 9.0
	var boxes := [[Vector3(0, drop * 0.5 + 0.4, 0), Vector3(3.6, 0.5, 2.6), Works.DARK, null], [Vector3(2.6, drop * 0.5 - 1.2, 0), Vector3(1.8, 2.2, 2.0), Works.WHITE, null], [Vector3(2.6, drop * 0.5 - 1.0, -0.1), Vector3(1.84, 1.2, 1.9), Works.GLASS, null],
		[Vector3(0, -drop * 0.5 + 0.2, 0), Vector3(6.2, 0.4, 2.2), Works.YELLOW, null], [Vector3(0, -drop * 0.5 - 1.3, 0), Vector3(6.1, 2.6, 2.44), Works.trim(), null]]
	for q in 4:
		boxes.append([Vector3((q % 2 - 0.5) * 2.4, 0, (q / 2 - 0.5) * 1.4), Vector3(0.07, drop, 0.07), Works.DARK, null])
	var load := p.add(WALL_, p.n, Vector3(0, top - 0.3 - drop * 0.5, z), Vector3(5.8, drop, 2.2), boxes, Works.GEAR)
	p.parts[load].mass = 5.0
	_on(p, load, [boom[2]], 400.0)

# ---------------------------------------------------------------- a container ship

## Sections of steel, 8 m each; the keel is at y = 0. The bow points to +X.
static func _ship(p: Works.Plan) -> void:
	p.cling = 0.7
	const L := 8.0
	const RED := Color(0.62, 0.17, 0.14)
	const HULL := Color(0.14, 0.24, 0.38)
	var n := roundi(p.w() / L)
	var wide := p.d()
	var h := p.h
	var decks := []
	var last := []
	for i in n:
		var x := (i + 0.5) * L - p.w() * 0.5
		var narrow := [1.0, 1.0, 0.62][clampi(i - n + 3, 0, 2)] as float
		var bs := Vector3(L - GAP, 0.5, (wide - 1.2) * narrow)
		var bottom := p.add(BEAM_, 0, Vector3(x, 0.25, 0), bs, [[Vector3.ZERO, bs, RED, null]], Works.BEAM)
		p.join(bottom, -1, 700.0, true)
		p.parts[bottom].need = 1
		var sides := []
		for u: float in [-1.0, 1.0]:
			var s := Vector3(L - GAP, h - 0.6, 0.5)
			var at := Vector3(x, h * 0.5 + 0.1, u * (wide * 0.5 - 0.4))
			var turn := 0.0
			if i == n - 1:       # the bow comes to a point
				turn = u * atan2(wide * 0.5 - 0.6, L)
				at.z = u * (wide * 0.25)
				s.x = Vector2(L, wide * 0.5).length()
			var boxes := [[Vector3.ZERO, Vector3(s.x + 0.1, s.y, 0.5), HULL, null], [Vector3(0, -s.y * 0.5 + 1.3, u * 0.02), Vector3(s.x + 0.1, 2.6, 0.52), RED, null], [Vector3(0, -s.y * 0.5 + 2.75, u * 0.03), Vector3(s.x + 0.1, 0.22, 0.54), Works.WHITE, null], [Vector3(0, s.y * 0.5 + 0.5, 0), Vector3(s.x + 0.1, 0.08, 0.08), Works.WHITE, null]]
			for q in 4:
				boxes.append([Vector3((q - 1.5) * 2.0, s.y * 0.5 + 0.25, 0), Vector3(0.06, 0.5, 0.06), Works.WHITE, null])
			var id := p.add(WALL_, 0, at, Vector3(s.x * 0.92, s.y, 0.5), boxes, Works.POST)
			p.parts[id].turn = Basis(Vector3.UP, turn)
			p.parts[id].mass = 5.0
			sides.append(_on(p, id, [bottom], 420.0))
			if last.size() > 0:
				p.join(id, last[sides.size() - 1], 260.0)
		last = sides
		var ds := Vector3(L - GAP, 0.4, (wide - 1.0) * narrow)
		var planks := [[Vector3.ZERO, ds, Color(0.50, 0.34, 0.28), null]]
		if i == n - 1:           # narrower and narrower up to the point of the bow
			planks = range(8).map(func(q): return [Vector3((q - 3.5) * L / 8.0, 0, 0), Vector3(L / 8.0, 0.4, (wide - 0.6) * (1.0 - (q + 0.5) / 8.0)), Color(0.50, 0.34, 0.28), null])
		var deck := p.add(BEAM_, 0, Vector3(x, h - 0.2, 0), ds, planks, Works.BEAM)
		decks.append(_on(p, deck, sides, 380.0))
	var ss := Vector3(0.5, h - 0.6, wide - 1.6)
	_on(p, p.add(WALL_, 0, Vector3(-p.w() * 0.5 + 0.3, h * 0.5 + 0.1, 0), ss, [[Vector3.ZERO, ss, HULL, null], [Vector3(-0.02, -ss.y * 0.5 + 1.3, 0), Vector3(0.52, 2.6, ss.z), RED, null]], Works.POST), last if n == 1 else [p.parts[decks[0]].near[0]], 300.0)
	var under: int = decks[1]
	var x := 1.5 * L - p.w() * 0.5
	for k in 4:                  # where the crew lives, the bridge on top
		var s := Vector3(6.4 - k * 0.5, 2.7 - GAP, wide - 1.6 if k < 3 else wide + 1.0)
		var boxes := [[Vector3.ZERO, s, Works.WHITE, null], [Vector3(0, 0.25, 0), Vector3(s.x + 0.06, 0.8 if k < 3 else 1.3, s.z - 1.0), Works.GLASS, null], [Vector3(0, s.y * 0.5, 0), Vector3(s.x + 0.5, 0.16, s.z + 0.4), Works.trim(), null]]
		for q in 5:
			boxes.append([Vector3(0, 0.25, (q - 2) * s.z * 0.19), Vector3(s.x + 0.1, 1.3, 0.5), Works.WHITE, null])
		var id := p.add(WALL_, 1, Vector3(x, h + 2.7 * (k + 0.5), 0), s, boxes, Works.POST)
		p.parts[id].mass = 6.0
		under = _on(p, id, [under], 400.0)
		p.glass(id, [1], false, 0, k)
	var fs := Vector3(2.0, 4.0, 2.4)
	_on(p, p.add(WALL_, 1, Vector3(0.5 * L - p.w() * 0.5 + 1.0, h + 2.0, 0), fs, [[Vector3.ZERO, fs, Works.trim(), null], [Vector3(0, 1.4, 0), Vector3(2.04, 0.8, 2.44), Works.WHITE, null], [Vector3(0, 2.1, 0), Vector3(1.4, 0.4, 1.8), Works.DARK, null]], Works.GEAR), [decks[0]], 300.0)
	for i in range(2, n - 1):
		for c in 4:
			var stand: int = decks[i]
			for k in 1 + (i * 7 + c * 5) % 3:
				var s := Vector3(6.1, 2.55, 2.4)
				var id := p.add(WALL_, 1, Vector3((i + 0.5) * L - p.w() * 0.5, h + 0.05 + 2.6 * (k + 0.5), (c - 1.5) * 2.55), s, box(BOXES[(i * 3 + c * 5 + k * 2) % BOXES.size()]), Works.GEAR)
				p.parts[id].mass = 2.5
				stand = _on(p, id, [stand], 90.0)

const BOXES := [Color(0.80, 0.26, 0.20), Color(0.20, 0.42, 0.66), Color(0.92, 0.68, 0.20), Color(0.24, 0.54, 0.42), Color(0.86, 0.47, 0.18), Color(0.72, 0.74, 0.76)]

## A shipping container, its middle at the origin, along X.
static func box(c: Color) -> Array:
	var out := [[Vector3.ZERO, Vector3(6.0, 2.5, 2.36), c, null], [Vector3(3.02, 0, 0), Vector3(0.05, 2.3, 0.08), c.darkened(0.4), null]]
	for q in 9:
		out.append([Vector3((q - 4) * 0.66, 0, 0), Vector3(0.24, 2.3, 2.44), c.darkened(0.12), null])
	for q in 4:
		out.append([Vector3(3.03, 0, (q - 1.5) * 0.5), Vector3(0.05, 2.1, 0.06), Works.WHITE, null])
	return out

# ---------------------------------------------------------------- bridges

## The road runs along X, its surface is at y = p.h; y = 0 is the river bed.
static func _deck_boxes(s: Vector3) -> Array:
	var out := [[Vector3(0, s.y * 0.5 - 0.08, 0), Vector3(s.x + GAP, 0.16, s.z - 1.6), ASPHALT, null], [Vector3(0, -0.06, 0), Vector3(s.x + GAP, s.y - 0.14, s.z), Works.CONCRETE, null], [Vector3(0, s.y * 0.5 - 0.075, 0), Vector3(s.x * 0.55, 0.17, 0.16), Works.YELLOW, null]]
	for u: float in [-1.0, 1.0]:
		out.append([Vector3(0, s.y * 0.5 + 0.06, u * (s.z * 0.5 - 0.4)), Vector3(s.x + GAP, 0.3, 0.8), Works.CONCRETE.lightened(0.2), null])
	return out

static func _rail(s: Vector3, col: Color) -> Array:
	var out := []
	for u: float in [-1.0, 1.0]:
		out.append([Vector3(0, s.y * 0.5 + 1.15, u * (s.z * 0.5 - 0.12)), Vector3(s.x + GAP, 0.1, 0.1), col, null])
		out.append([Vector3(0, s.y * 0.5 + 0.7, u * (s.z * 0.5 - 0.12)), Vector3(s.x + GAP, 0.08, 0.08), col, null])
		for q in 2:
			out.append([Vector3((q - 0.5) * s.x * 0.5, s.y * 0.5 + 0.7, u * (s.z * 0.5 - 0.12)), Vector3(0.12, 1.0, 0.12), col, null])
	return out

static func _abutments(p: Works.Plan, col: Color) -> Array:
	var out := []
	for u: float in [-1.0, 1.0]:
		var s := Vector3(p.bay - GAP, p.h - 0.6, p.d())
		var id := p.add(POST_, 0, Vector3(u * (p.w() - p.bay) * 0.5, s.y * 0.5, 0), s, [[Vector3.ZERO, s, col, null], [Vector3(0, s.y * 0.5 - 0.3, 0), Vector3(s.x + 0.2, 0.6, s.z + 0.4), col.lightened(0.15), null]], Works.POST)
		p.join(id, -1, 1400.0, true)
		p.parts[id].need = 1
		p.parts[id].mass = 20.0
		p.feet.append(Vector2(p.parts[id].pos.x, 0))
		out.append(id)
	return out

## Steel: two arches carry the road by hangers. Cut an arch anywhere and it has nothing to lean on any more.
static func _arch(p: Works.Plan) -> void:
	p.cling = 0.8
	p.pace = 5
	var ends := _abutments(p, Works.CONCRETE)
	var ribs := [[], []]
	var half := p.w() * 0.5 - p.bay
	var up := func(x: float) -> float: return p.h + 0.4 + 8.0 * (1.0 - pow(x / half, 2.0))
	var n := p.bx - 2
	for side in 2:
		var z := (side * 2 - 1) * (p.d() * 0.5 - 0.35)
		for i in n:
			var x0 := i * p.bay - half
			var y0: float = up.call(x0)
			var y1: float = up.call(x0 + p.bay)
			var l := Vector2(p.bay, y1 - y0).length()
			var s := Vector3(l - GAP, 0.9, 0.7)
			var id := p.add(BEAM_, 1, Vector3(x0 + p.bay * 0.5, (y0 + y1) * 0.5, z), s, [[Vector3.ZERO, Vector3(l + 0.1, 0.9, 0.7), RUST, null], [Vector3(0, 0.45, 0), Vector3(l + 0.1, 0.12, 0.9), RUST.darkened(0.12), null]], Works.POST)
			p.parts[id].turn = Basis(Vector3.BACK, atan2(y1 - y0, p.bay))
			p.parts[id].mass = 5.0
			ribs[side].append(id)
		for i in n:
			_on(p, ribs[side][i], [ribs[side][i - 1] if i > 0 else ends[0], ribs[side][i + 1] if i < n - 1 else ends[1]], 620.0, 2)
	for i in range(2, n - 2, 2):      # cross beams between the arches, high enough for a lorry
		var x := (i + 0.5) * p.bay - half
		if up.call(x) < p.h + 5.4:
			continue
		var s := Vector3(0.5, 0.5, p.d() - 1.5)
		_on(p, p.add(WALL_, 1, Vector3(x, up.call(x), 0), s, [[Vector3.ZERO, s, RUST, null]], Works.BRACE), [ribs[0][i], ribs[1][i]], 260.0, 2)
	for i in p.bx:
		var x := (i + 0.5) * p.bay - p.w() * 0.5
		var s := Vector3(p.bay - GAP, 0.6, p.d() - 1.6)
		var id := p.add(BEAM_, 1, Vector3(x, p.h - 0.3, 0), s, _deck_boxes(s) + _rail(s, Works.WHITE), Works.BEAM)
		p.parts[id].mass = 7.0
		if i == 0 or i == p.bx - 1:
			_on(p, id, [ends[0 if i == 0 else 1]], 600.0)
			continue
		var hang := []
		for side in 2:
			var y: float = up.call(x)
			var hs := Vector3(0.16, maxf(y - p.h - 0.1, 0.3), 0.16)
			var hid := p.add(WALL_, 1, Vector3(x, p.h - 0.2 + hs.y * 0.5, (side * 2 - 1) * (p.d() * 0.5 - 0.35)), hs, [[Vector3.ZERO, hs, Works.WHITE, null]], Works.GEAR)
			p.parts[hid].mass = 1.0
			hang.append(_on(p, hid, [ribs[side][i - 1]], 260.0))
		_on(p, id, hang, 300.0, 2)      # held by one side only it would tip over

## Stone: a ring of wedges that press against one another, filled up to the road.
static func _stone(p: Works.Plan) -> void:
	p.cling = 0.1
	p.pace = 3
	var ends := _abutments(p, STONE.darkened(0.08))
	var half := p.w() * 0.5 - p.bay
	var n := 11
	var ring := []
	var low := 1.6
	var rise := p.h - 0.9 - low
	var arc := func(i: float) -> Vector2:
		var a := PI - i / n * PI
		return Vector2(cos(a) * (half + 0.3), low + sin(a) * rise - 0.35)
	for i in n:
		var a: Vector2 = arc.call(i)
		var b: Vector2 = arc.call(i + 1.0)
		var l := a.distance_to(b)
		var s := Vector3(l * 0.94, 0.8, p.d() - 0.4)
		var id := p.add(BEAM_, 1, Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0), s, [[Vector3.ZERO, Vector3(l + 0.25, 0.8, p.d() - 0.2), STONE.darkened(0.05 + 0.07 * (i % 2)), null]], Works.POST)
		p.parts[id].turn = Basis(Vector3.BACK, (b - a).angle())
		p.parts[id].mass = 6.0
		ring.append(id)
	for i in n:
		_on(p, ring[i], [ring[i - 1] if i > 0 else ends[0], ring[i + 1] if i < n - 1 else ends[1]], 420.0, 2)
	for i in p.bx:
		var x := (i + 0.5) * p.bay - p.w() * 0.5
		var under := []
		if i > 0 and i < p.bx - 1:
			var y := low
			for q in n:          # the arch below this stretch
				if absf(p.parts[ring[q]].pos.x - x) < p.bay * 0.5 + 0.8:
					y = maxf(y, p.parts[ring[q]].pos.y)
					under.append(ring[q])
			var fill_ := p.h - 0.6 - y - 0.35
			if fill_ > 0.3:
				var fs := Vector3(p.bay - GAP, fill_, p.d() - 0.6)
				var boxes := [[Vector3.ZERO, Vector3(p.bay, fill_, p.d() - 0.6), STONE, null]]
				for q in floori(fill_ / 0.6):
					boxes.append([Vector3(0, -fill_ * 0.5 + 0.6 * (q + 1), 0), Vector3(p.bay, 0.06, p.d() - 0.56), STONE.darkened(0.2), null])
				under = [_on(p, p.add(WALL_, 1, Vector3(x, p.h - 0.6 - fill_ * 0.5, 0), fs, boxes, Works.POST), under, 200.0)]
				p.parts[under[0]].mass = 6.0
		else:
			under = [ends[0 if i == 0 else 1]]
		var s := Vector3(p.bay - GAP, 0.6, p.d())
		var boxes := _deck_boxes(s)
		for u: float in [-1.0, 1.0]:
			boxes.append([Vector3(0, 0.75, u * (p.d() * 0.5 - 0.2)), Vector3(p.bay, 0.9, 0.4), STONE, null])
			boxes.append([Vector3(0, 1.25, u * (p.d() * 0.5 - 0.2)), Vector3(p.bay, 0.14, 0.56), STONE.lightened(0.2), null])
		var id := p.add(BEAM_, 1, Vector3(x, p.h - 0.3, 0), s, boxes, Works.BEAM)
		p.parts[id].mass = 7.0
		_on(p, id, under, 300.0)

## Concrete: beams laid from pier to pier.
static func _beams(p: Works.Plan) -> void:
	p.cling = 0.5
	p.pace = 6
	p.deep = 4.0
	var ends := _abutments(p, Works.CONCRETE)
	var stands := [ends[0]]
	for i in range(2, p.bx - 1, 2):
		var x := i * p.bay - p.w() * 0.5
		var s := Vector3(1.0, p.h - 1.5, 1.4)
		var two := []
		for u: float in [-1.0, 1.0]:
			var id := p.add(POST_, 0, Vector3(x, s.y * 0.5, u * p.d() * 0.27), s, [[Vector3.ZERO, s, Works.CONCRETE, null], [Vector3(0, -s.y * 0.5 + 0.6, 0), Vector3(2.0, 1.2, 2.2), Works.CONCRETE.darkened(0.12), null]], Works.POST)
			p.join(id, -1, 900.0, true)
			p.parts[id].need = 1
			p.parts[id].mass = 8.0
			p.feet.append(Vector2(x, u * p.d() * 0.27))
			two.append(id)
		var cs := Vector3(1.6, 0.9 - GAP, p.d() - 0.6)
		stands.append(_on(p, p.add(BEAM_, 0, Vector3(x, p.h - 1.05, 0), cs, [[Vector3.ZERO, cs, Works.CONCRETE.lightened(0.06), null]], Works.BEAM), two, 600.0, 2))
	stands.append(ends[1])
	for i in stands.size() - 1:
		var x0 := p.parts[stands[i]].pos.x - (p.bay * 0.5 if i == 0 else 0.0)
		var x1 := p.parts[stands[i + 1]].pos.x + (p.bay * 0.5 if i == stands.size() - 2 else 0.0)
		for q in 2:              # two lanes, a row of beams under each
			var s := Vector3(x1 - x0 - GAP, 0.6, p.d() * 0.5 - GAP)
			var z := (q - 0.5) * p.d() * 0.5
			var out := q * 2.0 - 1.0
			var boxes := [[Vector3(0, 0.22, -out * 0.4), Vector3(s.x + GAP, 0.16, s.z - 0.8), ASPHALT, null], [Vector3(0, -0.06, 0), Vector3(s.x + GAP, 0.46, s.z), Works.CONCRETE, null], [Vector3(0, 0.36, out * (s.z * 0.5 - 0.4)), Vector3(s.x + GAP, 0.3, 0.8), Works.CONCRETE.lightened(0.2), null],
				[Vector3(0, 0.8, out * (s.z * 0.5 - 0.15)), Vector3(s.x + GAP, 0.7, 0.24), Works.CONCRETE.lightened(0.1), null], [Vector3(0, 0.225, -out * (s.z * 0.5 - 0.06)), Vector3(s.x * 0.8, 0.17, 0.09), Works.YELLOW, null]]
			var id := p.add(BEAM_, 1, Vector3((x0 + x1) * 0.5, p.h - 0.3, z), s, boxes, Works.BEAM)
			p.parts[id].mass = 9.0
			_on(p, id, [stands[i], stands[i + 1]], 420.0, 2)
