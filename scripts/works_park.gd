class_name WorksPark
## Plans for the funfair on the pier (C23), used like those in works_out.gd: the pier on its piles and everything on
## it that stands still. What turns, swings and rides is in park.gd. Rides are drawn up with the deck at y = 0.

const POST_ := Works.COLUMN
const BEAM_ := Works.SLAB
const WALL_ := Works.WALL
const GAP := Works.GAP
const TILE := 6.0                # one square of the deck
const DECK := 2.7                # its top above the streets
const BED := -5.6                # the piles stand down there
const PLANKS := [Color(0.72, 0.55, 0.37), Color(0.67, 0.50, 0.33), Color(0.75, 0.58, 0.40)]
const PILE := Color(0.64, 0.64, 0.62)
const BULB := Color(1.0, 0.88, 0.55, 0.0)      # alpha 0: burns at night
const RED := Color(0.86, 0.24, 0.20)
const TEAL := Color(0.12, 0.58, 0.62)
const CREAM := Color(0.97, 0.93, 0.82)

const HUB := 25.4                # the axle of the big wheel above the deck
const RIM := 22.0
const SHIP_HUB := 13.0

static func fill(p: Works.Plan) -> void:
	match p.kind:
		Works.PIER:
			if p.bx == 3:
				_ramp(p)
			else:
				_pier(p)
		Works.WHEEL: _wheel(p)
		Works.COASTER: _coaster(p)
		Works.CAROUSEL: _carousel(p)
		Works.GALLEON: _galleon(p)
		Works.GATE: _gate(p)
		Works.STALL: _stall(p)

static func _on(p: Works.Plan, id: int, under: Array, hp: float, need := 1) -> int:
	for u: int in under:
		p.join(id, u, hp, true)
	p.parts[id].need = need
	return id

## On the deck (or in the sea bed).
static func _foot(p: Works.Plan, id: int, hp: float) -> int:
	p.join(id, -1, hp, true)
	p.parts[id].need = 1
	p.feet.append(Vector2(p.parts[id].pos.x, p.parts[id].pos.z))
	return id

static func _lit(p: Works.Plan, id: int) -> int:
	p.parts[id].home = true      # its bulbs go out with the electricity
	return id

## A straight member from `a` to `b`. `boxes` are drawn along Z.
static func _strut(p: Works.Plan, kind: int, level: int, a: Vector3, b: Vector3, thick: Vector2, col: Color, role: int, bulbs := 0) -> int:
	var l := a.distance_to(b)
	var s := Vector3(thick.x, thick.y, l)
	var boxes := [[Vector3.ZERO, s, col, null]]
	for i in bulbs:
		boxes.append([Vector3(0, 0, (i + 0.5) / bulbs * l - l * 0.5), Vector3(thick.x + 0.12, thick.y + 0.12, 0.26), BULB, null])
	var id := p.add(kind, level, (a + b) * 0.5, Vector3(thick.x, thick.y, l * 0.96), boxes, role)
	var d := (b - a).normalized()
	p.parts[id].turn = Basis.looking_at(d, Vector3.RIGHT if absf(d.y) > 0.9 else Vector3.UP)
	if bulbs > 0:
		_lit(p, id)
	return id

# ---------------------------------------------------------------- the pier

## Rows of four concrete piles, a beam across their heads, the planks on top. The squares of the deck are the first
## parts, row by row, so that park.gd can ask for one.
static func _pier(p: Works.Plan) -> void:
	p.cling = 0.35
	p.pace = 5
	var tiles := []
	for i in p.bx:
		for j in p.bz:
			var a := p.at(i + 0.5, j + 0.5)
			var s := Vector3(TILE - GAP, 0.22, TILE - GAP)
			var boxes := []
			for q in 8:
				boxes.append([Vector3(0, 0, (q - 3.5) * TILE / 8.0), Vector3(TILE, 0.22, TILE / 8.0 - 0.05), PLANKS[(q * 2 + i + j) % 3], null])
			for q in 3:          # joists
				boxes.append([Vector3((q - 1) * 2.4, -0.2, 0), Vector3(0.24, 0.2, TILE - 0.1), PLANKS[1].darkened(0.3), null])
			var id := p.add(BEAM_, 1, Vector3(a.x, p.h - 0.11, a.y), s, boxes, Works.BEAM)
			p.parts[id].mass = 5.0
			tiles.append(id)
	for i in p.bx:
		var piles := []
		for j in p.bz:
			var a := p.at(i + 0.5, j + 0.5)
			var s := Vector3(0.7, p.h - 0.9, 0.7)
			var id := p.add(POST_, 0, Vector3(a.x, s.y * 0.5, a.y), s, [[Vector3.ZERO, s, PILE, null], [Vector3(0, p.h * 0.5 - 1.75, 0), Vector3(0.76, 0.9, 0.76), PILE.darkened(0.35), null]], Works.POST)
			p.parts[id].mass = 6.0
			piles.append(_foot(p, id, 800.0))
		for q in p.bz / 2:
			var a := p.at(i + 0.5, q * 2 + 1.0)
			var s := Vector3(0.9, 0.5, TILE * 2.0 - GAP)
			var cap := p.add(BEAM_, 0, Vector3(a.x, p.h - 0.65, a.y), s, [[Vector3.ZERO, s, PILE.lightened(0.08), null]], Works.BEAM)
			p.parts[cap].mass = 6.0
			_on(p, cap, [piles[q * 2], piles[q * 2 + 1]], 520.0, 2)
			for k in 2:
				_on(p, tiles[i * p.bz + q * 2 + k], [cap], 330.0)
	for i in p.bx:
		for j in p.bz:
			if i > 0:
				p.join(tiles[i * p.bz + j], tiles[(i - 1) * p.bz + j], 90.0)

## From the beach up to the deck, rising towards +X.
static func _ramp(p: Works.Plan) -> void:
	p.cling = 0.3
	var y0 := -BED
	for i in p.bx:
		for j in p.bz:
			var a := p.at(i + 0.5, j + 0.5)
			var low := y0 + DECK * i / p.bx
			var s := Vector3(TILE, 0.22, TILE - GAP)
			var boxes := []
			for q in 8:
				boxes.append([Vector3((q - 3.5) * TILE / 8.0, 0, 0), Vector3(TILE / 8.0 - 0.04, 0.22, TILE), PLANKS[(q * 2 + i) % 3], null])
			var id := p.add(BEAM_, 1, Vector3(a.x, low + DECK / p.bx * 0.5 - 0.09, a.y), s, boxes, Works.BEAM)
			p.parts[id].turn = Basis(Vector3.BACK, atan2(DECK / p.bx, TILE))
			p.parts[id].mass = 5.0
			if j != 1:           # a railing on either side
				var z := (j - 1) * (TILE * 0.5 - 0.12)
				for y: float in [0.5, 0.85, 1.22]:
					boxes.append([Vector3(0, y, z), Vector3(TILE, 0.1, 0.08 if y < 1.0 else 0.2), Works.WHITE if y < 1.0 else TEAL, null])
				for q in 3:
					boxes.append([Vector3((q - 1) * 2.4, 0.6, z), Vector3(0.14, 1.2, 0.14), Works.WHITE, null])
			var hs := Vector3(0.6, low - 0.15, 0.6)
			var post := p.add(POST_, 0, Vector3(a.x, hs.y * 0.5, a.y), hs, [[Vector3.ZERO, hs, PILE, null]], Works.POST)
			_on(p, id, [_foot(p, post, 700.0)], 330.0)

# ---------------------------------------------------------------- the big wheel: what it hangs in

## Two pairs of legs lean against each other, one pair on either side of the wheel. The last two parts are the
## bearings: when one of them goes, the wheel is free.
static func _wheel(p: Works.Plan) -> void:
	p.cling = 0.7
	var tops := []
	for z: float in [-1.0, 1.0]:
		var hub := Vector3(0, HUB, z * 3.2)
		var uppers := []
		var lowers := []
		for x: float in [-1.0, 1.0]:
			var base := Vector3(x * 10.5, 0.0, z * 8.0)
			var mid := base.lerp(hub, 0.48)
			var fs := Vector3(2.2, 0.8, 2.2)
			var foot := p.add(POST_, 0, base + Vector3(0, 0.4, 0), fs, [[Vector3.ZERO, fs, PILE, null]], Works.POST)
			_foot(p, foot, 1000.0)
			var a := _strut(p, POST_, 0, base + Vector3(0, 0.6, 0), mid, Vector2(0.85, 0.85), CREAM, Works.POST, 5)
			p.parts[a].mass = 7.0
			lowers.append(_on(p, a, [foot], 900.0))
			var b := _strut(p, POST_, 1, mid, hub, Vector2(0.75, 0.75), CREAM, Works.POST, 5)
			p.parts[b].mass = 6.0
			uppers.append(_on(p, b, [a], 900.0))
		var m0 := p.parts[lowers[0]].pos * 2.0 - Vector3(-10.5, 0.6, z * 8.0)
		var tie := _strut(p, WALL_, 1, m0, Vector3(-m0.x, m0.y, m0.z), Vector2(0.4, 0.4), RED, Works.BRACE, 6)
		_on(p, tie, lowers, 420.0, 2)
		tops.append([hub, uppers, z])
	for x: float in [-1.0, 1.0]:      # steps and the platform one gets on from
		var s := Vector3(7.0, 0.5, 2.6)
		_foot(p, p.add(WALL_, 0, Vector3(0, 0.25, x * 4.2), s, [[Vector3.ZERO, s, TEAL, null], [Vector3(0, 0.25, 0), Vector3(7.1, 0.06, 2.7), CREAM, null]], Works.GEAR), 260.0)
	var hs := Vector3(2.4, 2.8, 2.0)
	_foot(p, p.add(WALL_, 0, Vector3(5.4, 1.4, 5.6), hs, [[Vector3.ZERO, hs, CREAM, null], [Vector3(0, 0.35, 0), Vector3(2.46, 1.0, 1.6), Works.GLASS, null], [Vector3(0, 1.45, 0), Vector3(2.9, 0.18, 2.5), RED, null]], Works.GEAR), 220.0)
	for t in tops:
		var s := Vector3(2.4, 2.4, 1.0)
		var id := p.add(WALL_, 2, t[0], s, [[Vector3.ZERO, s, RED, null], [Vector3(0, 0, t[2] * 0.55), Vector3(1.5, 1.5, 0.2), BULB, Basis(Vector3.BACK, PI * 0.25)]], Works.POST)
		p.parts[id].mass = 6.0
		_lit(p, id)
		_on(p, id, t[1], 700.0, 2)

# ---------------------------------------------------------------- the roller coaster

const HX := 33.0                 # the outer lap; the inner one is smaller
const HZ := 28.0
const SPAN := 6.0                # between two supports
## [laps from the station, height of the track above the deck]
const HILLS := [[0.0, 1.8], [0.07, 1.8], [0.36, 20.0], [0.39, 20.0], [0.57, 3.0], [0.78, 12.5], [0.90, 11.5], [1.14, 3.0], [1.33, 9.0], [1.50, 2.6], [1.65, 6.0], [1.80, 2.0], [1.88, 1.8], [2.0, 1.8]]

static var _track := []          # [places every half metre, up there, metres in all, metres at MARKS]
const MARKS := [0.07, 0.375, 1.86]      # laps: the chain begins, it lets go, the brakes begin

static func _lap(u: float, hx: float, hz: float, r: float) -> Vector2:
	var sides := [hz - r, r * PI * 0.5, (hx - r) * 2.0, r * PI * 0.5, (hz - r) * 2.0, r * PI * 0.5, (hx - r) * 2.0, r * PI * 0.5, hz - r]
	var all := 0.0
	for s: float in sides:
		all += s
	var d := fposmod(u, 1.0) * all
	var at := Vector2(-hx, 0)
	var dir := Vector2(0, -1)
	for i in sides.size():
		var s: float = sides[i]
		var part := minf(d, s)
		if i % 2 == 0:
			at += dir * part
		else:
			var a := part / r
			var side := dir.rotated(PI * 0.5)
			at += dir * sin(a) * r + side * (1.0 - cos(a)) * r
			dir = dir.rotated(a)
		d -= part
		if d <= 0.0:
			break
	return at

## The line of the track: two laps, the inner one passes under the outer one on its way back to the station.
static func track() -> Array:
	if not _track.is_empty():
		return _track
	var raw := PackedVector3Array()
	const N := 2000
	for i in N:
		var t := i * 2.0 / N
		var s := smoothstep(0.76, 1.04, t) - smoothstep(1.72, 1.99, t)
		var q := _lap(t, lerpf(HX, 21.0, s), lerpf(HZ, 16.0, s), lerpf(14.0, 11.0, s))
		var y := 0.0
		for k in HILLS.size() - 1:
			if t >= HILLS[k][0] and t <= HILLS[k + 1][0]:
				y = lerpf(HILLS[k][1], HILLS[k + 1][1], smoothstep(HILLS[k][0], HILLS[k + 1][0], t))
		raw.append(Vector3(q.x, y, q.y))
	var all := 0.0
	for i in N:
		all += raw[i].distance_to(raw[(i + 1) % N])
	var n := roundi(all / SPAN) * 12      # a whole number of spans, twelve pieces each
	var step := all / n
	var at := PackedVector3Array([raw[0]])
	var gone := 0.0
	var marks := []
	for i in N:
		var a := raw[i]
		var b := raw[(i + 1) % N]
		var l := a.distance_to(b)
		if marks.size() < MARKS.size() and i * 2.0 / N >= MARKS[marks.size()]:
			marks.append(gone)
		while at.size() * step <= gone + l and at.size() < n:
			at.append(a.lerp(b, (at.size() * step - gone) / l))
		gone += l
	var ups := PackedVector3Array()
	for i in n:                  # banked, so that nobody is pressed against the side
		var a := at[posmod(i - 6, n)]
		var b := at[i]
		var c := at[(i + 6) % n]
		var d0 := Vector2(b.x - a.x, b.z - a.z)
		var d1 := Vector2(c.x - b.x, c.z - b.z)
		var bend := d0.angle_to(d1) / maxf((d0.length() + d1.length()) * 0.5, 0.1)
		var v2 := 2.0 * 9.8 * maxf(20.5 - b.y, 0.0) * 0.6 if i > n * 0.2 and i < n * 0.9 else 9.0
		var dir := (c - a).normalized()
		ups.append(Vector3.UP.rotated(dir, clampf(atan(bend * v2 / 9.8) * 0.8, -1.0, 1.0)))
	for k in 5:
		var soft := ups.duplicate()
		for i in n:
			soft[i] = (ups[posmod(i - 5, n)] + ups[i] + ups[(i + 5) % n]).normalized()
		ups = soft
	_track = [at, ups, all, marks]
	return _track

## Where something `m` metres from the station is on the track; -Z is forward.
static func on_track(m: float) -> Transform3D:
	var t := track()
	var n: int = t[0].size()
	var u := fposmod(m / t[2], 1.0) * n
	var i := int(u) % n
	var j := (i + 1) % n
	var a: Vector3 = t[0][i]
	var b: Vector3 = t[0][j]
	var d: Vector3 = (b - a).lerp(t[0][(j + 1) % n] - b, u - int(u))
	return Transform3D(Basis.looking_at(d, (t[1][i] as Vector3).lerp(t[1][j], u - int(u))), a.lerp(b, u - int(u)))

static func spans() -> int:
	return roundi(track()[2] / SPAN)

## A steel tube with two rails on arms, on supports of steel tube. The pieces of track are the first parts.
static func _coaster(p: Works.Plan) -> void:
	p.cling = 0.6
	p.pace = 4
	var t := track()
	var n := spans()
	var long: float = t[2] / n
	var segs := []
	for i in n:
		var x := on_track((i + 0.5) * long)
		var back := x.affine_inverse()
		var boxes := []
		const CUT := 4
		for q in CUT:
			var a := on_track((i + float(q) / CUT) * long)
			var b := on_track((i + (q + 1.0) / CUT) * long)
			for r in 3:
				var o: Vector3 = [Vector3(-0.62, 0, 0), Vector3(0.62, 0, 0), Vector3(0, -0.52, 0)][r]
				var s := a * o
				var e := b * o
				var at := Transform3D(Basis.looking_at(e - s, (a.basis.y + b.basis.y) * 0.5), (s + e) * 0.5)
				var w := 0.16 if r < 2 else 0.42
				boxes.append([back * at.origin, Vector3(w, w, s.distance_to(e) + 0.05), Works.WHITE if r < 2 else Works.trim(), back.basis * at.basis])
			var m := back * a
			boxes.append([m * Vector3(0, -0.2, 0), Vector3(1.3, 0.12, 0.2), Works.trim(0.8), m.basis])
			if q % 2 == 0:
				for u: float in [-1.0, 1.0]:
					boxes.append([m * Vector3(u * 0.3, -0.55, 0), Vector3(0.2, 0.26, 0.26), BULB, m.basis])
		var id := p.add(BEAM_, 2, x.origin + x.basis.y * -0.25, Vector3(1.4, 0.55, long * 0.94), boxes, Works.BEAM)
		for b in boxes:
			b[0] -= Vector3(0, -0.25, 0)
		p.parts[id].turn = x.basis
		p.parts[id].mass = 4.0
		_lit(p, id)
		segs.append(id)
	var posts := []
	for i in n:
		var x := on_track(i * long)
		var free := true
		for k in range(0, t[0].size(), 3):      # nothing may stand on a track further down
			var q: Vector3 = t[0][k]
			if q.y < x.origin.y - 3.0 and Vector2(q.x - x.origin.x, q.z - x.origin.z).length() < 2.4 + x.origin.y * 0.09:
				free = false
				break
		posts.append(_support(p, x) if free else -1)
	for i in n:
		var rest := []
		for k in 2:
			var post: int = posts[(i + k) % n]
			rest.append(post if post >= 0 else segs[posmod(i + k * 2 - 1, n)])
		_on(p, segs[i], rest, 420.0, 2)
		if posts[(i + 1) % n] >= 0:
			p.join(segs[i], segs[(i + 1) % n], 160.0)
	_station(p)
	for q in 11:                 # flower beds in the middle
		var a := q / 11.0 * TAU
		var big := q % 3 == 0
		var s := Vector3(4.6 if big else 3.0, 0.6, 3.0)
		var boxes := [[Vector3.ZERO, s, CREAM, null], [Vector3(0, 0.2, 0), Vector3(s.x - 0.4, 0.5, s.z - 0.4), Color(0.36, 0.24, 0.16), null]]
		for k in 5:
			boxes.append([Vector3((k - 2) * s.x * 0.17, 0.75 + 0.2 * (k % 2), (k % 3 - 1) * 0.6), Vector3.ONE * (0.8 + 0.25 * (k % 2)), [Color(0.27, 0.52, 0.24), Color(0.34, 0.60, 0.27)][k % 2], Basis(Vector3.UP, k * 0.7)])
			boxes.append([Vector3((k - 2) * s.x * 0.18, 1.25 + 0.2 * (k % 2), (k % 3 - 1) * 0.7), Vector3(0.36, 0.3, 0.36), [RED, Works.YELLOW, Color(0.93, 0.55, 0.65)][(q + k) % 3], null])
		var ring := 0.35 if q % 2 == 0 else 0.62
		_foot(p, p.add(WALL_, 0, Vector3(cos(a) * 17.0 * ring * 1.4, 0.3, sin(a) * 11.0 * ring * 1.4), s, boxes, Works.GEAR), 200.0)

static func _support(p: Works.Plan, x: Transform3D) -> int:
	var top := x * Vector3(0, -0.7, 0)
	var side := Vector3(x.basis.x.x, 0, x.basis.x.z).normalized()
	var under := -1
	if top.y < 7.0:
		var s := Vector3(0.4, top.y, 0.4)
		under = p.add(POST_, 0, Vector3(top.x, top.y * 0.5, top.z), s, [[Vector3.ZERO, s, Works.paint(), null], [Vector3(0, 0.1 - top.y * 0.5, 0), Vector3(1.0, 0.2, 1.0), Works.paint(0.8), null]], Works.POST)
		p.parts[under].mass = 3.0
		return _foot(p, under, 520.0)
	var lift := 2 if top.y > 12.0 else 1
	var spread := top.y * 0.16
	for k in lift:
		var y0 := top.y * k / lift
		var y1 := top.y * (k + 1.0) / lift
		var h := y1 - y0
		var w0 := lerpf(spread, 0.25, y0 / top.y)
		var w1 := lerpf(spread, 0.25, y1 / top.y)
		var boxes := []
		var l := Vector2(h, w0 - w1).length()
		for u: float in [-1.0, 1.0]:
			boxes.append([Vector3(u * (w0 + w1) * 0.5, 0, 0), Vector3(0.36, l + 0.1, 0.36), Works.paint(), Basis(Vector3.BACK, u * atan2(w0 - w1, h))])
			if k == 0:
				boxes.append([Vector3(u * w0, 0.1 - h * 0.5, 0), Vector3(0.9, 0.2, 0.9), Works.paint(0.8), null])
		boxes.append([Vector3(0, h * 0.5 - 0.3, 0), Vector3(w1 * 2.0 + 0.3, 0.24, 0.24), Works.paint(0.9), null])
		var dl := Vector2(w0 + w1, h * 0.8).length()
		boxes.append([Vector3.ZERO, Vector3(0.14, dl, 0.14), Works.paint(0.9), Basis(Vector3.BACK, atan2(w0 + w1, h * 0.8))])
		var id := p.add(POST_, k, Vector3(top.x, (y0 + y1) * 0.5, top.z), Vector3(maxf((w0 + w1) * 0.8, 0.6), h - GAP, 0.5), boxes, Works.POST)
		p.parts[id].turn = Basis(side, Vector3.UP, side.cross(Vector3.UP))
		p.parts[id].mass = 5.0
		under = _foot(p, id, 620.0) if k == 0 else _on(p, id, [under], 560.0)
	return under

const STATION := Vector3(-36.6, 0, 1.0)      # middle of the platform one gets on from
static func _station(p: Works.Plan) -> void:
	var s := Vector3(4.6, 1.7, 15.0)
	var c := STATION
	var floor_ := p.add(BEAM_, 0, c + Vector3(0, 0.85, 0), s, [[Vector3.ZERO, s, TEAL, null], [Vector3(0, 0.86, 0), Vector3(4.7, 0.06, 15.1), CREAM, null], [Vector3(2.2, 0.9, 0), Vector3(0.2, 0.06, 15.0), Works.YELLOW, null]], Works.BEAM)
	p.parts[floor_].mass = 9.0
	_foot(p, floor_, 700.0)
	for q in 4:                  # steps at the end
		var ss := Vector3(4.0, 0.34 * (4 - q), 0.5)
		var st := p.add(WALL_, 0, c + Vector3(0, ss.y * 0.5, 7.75 + q * 0.5), ss, [[Vector3.ZERO, ss, CREAM.darkened(0.1 * (q % 2)), null]], Works.GEAR)
		_foot(p, st, 240.0)
	var legs := []
	for q in 4:
		var ls := Vector3(0.24, 3.4, 0.24)
		legs.append(_on(p, p.add(POST_, 0, c + Vector3(-1.9, 1.7 + 1.7, (q - 1.5) * 4.6), ls, [[Vector3.ZERO, ls, Works.WHITE, null]], Works.POST), [floor_], 260.0))
	for q in 3:
		var rs := Vector3(7.6, 0.24, 5.0 - GAP)
		var boxes := []
		for k in 5:
			boxes.append([Vector3(0, 0, (k - 2) * 1.0), Vector3(7.6, 0.24, 1.0), Works.trim() if (k + q) % 2 == 0 else Works.WHITE, null])
			boxes.append([Vector3(-3.8, -0.1, (k - 2) * 1.0), Vector3(0.2, 0.2, 0.2), BULB, null])
			boxes.append([Vector3(3.8, -0.1, (k - 2) * 1.0), Vector3(0.2, 0.2, 0.2), BULB, null])
		var roof := p.add(BEAM_, 1, c + Vector3(1.4, 5.25, (q - 1) * 5.0), rs, boxes, Works.BEAM)
		_lit(p, roof)
		_on(p, roof, [legs[q], legs[q + 1]], 240.0, 2)

# ---------------------------------------------------------------- merry-go-round and pirate ship

static func _carousel(p: Works.Plan) -> void:
	var s := Vector3(12.0, 0.35, 12.0)
	var boxes := []
	for q in 4:
		boxes.append([Vector3.ZERO, Vector3(14.0, 0.34 + q * 0.004, 5.8), CREAM if q % 2 == 0 else RED, Basis(Vector3.UP, q * PI * 0.25)])
	var base := p.add(BEAM_, 0, Vector3(0, 0.175, 0), s, boxes, Works.BEAM)
	p.parts[base].mass = 9.0
	_foot(p, base, 700.0)
	var ps := Vector3(1.5, 5.6, 1.5)      # the last part: what it all turns round
	var pole := p.add(POST_, 0, Vector3(0, 0.35 + ps.y * 0.5, 0), ps, [[Vector3.ZERO, Vector3(1.1, 5.6, 1.1), Works.WHITE, null], [Vector3.ZERO, Vector3(1.1, 5.6, 1.1), Works.WHITE, Basis(Vector3.UP, PI * 0.25)]], Works.POST)
	p.parts[pole].mass = 6.0
	_on(p, pole, [base], 620.0)

## Two trestles and the axle the ship hangs from (the last part).
static func _galleon(p: Works.Plan) -> void:
	p.cling = 0.7
	var tops := []
	for z: float in [-1.0, 1.0]:
		var hub := Vector3(0, SHIP_HUB, z * 3.0)
		for x: float in [-1.0, 1.0]:
			var id := _strut(p, POST_, 0, Vector3(x * 6.5, 0, z * 3.6), hub, Vector2(0.6, 0.6), Works.paint(), Works.POST, 6)
			p.parts[id].mass = 6.0
			var fs := Vector3(1.8, 0.6, 1.8)
			var foot := _foot(p, p.add(POST_, 0, Vector3(x * 6.5, 0.3, z * 3.6), fs, [[Vector3.ZERO, fs, PILE, null]], Works.POST), 800.0)
			tops.append(_on(p, id, [foot], 700.0))
		var y := 4.0
		var w := 6.5 * (1.0 - y / SHIP_HUB)
		var zz := z * lerpf(3.6, 3.0, y / SHIP_HUB)
		_on(p, _strut(p, WALL_, 0, Vector3(-w, y, zz), Vector3(w, y, zz), Vector2(0.3, 0.3), Works.trim(), Works.BRACE), [tops[-1], tops[-2]], 300.0, 2)
	for x: float in [-1.0, 1.0]:
		var s := Vector3(2.4, 0.7, 4.0)
		_foot(p, p.add(WALL_, 0, Vector3(x * 1.4, 0.35, -5.4), s, [[Vector3.ZERO, s, TEAL, null], [Vector3(0, 0.36, 0), Vector3(2.5, 0.06, 4.1), CREAM, null]], Works.GEAR), 240.0)
	var axle := _strut(p, BEAM_, 1, Vector3(0, SHIP_HUB, -3.6), Vector3(0, SHIP_HUB, 3.6), Vector2(0.8, 0.8), RED, Works.BEAM)
	p.parts[axle].mass = 6.0
	_on(p, axle, tops, 420.0, 3)

# ---------------------------------------------------------------- the way in, and the stalls

const FONT := {"P": [6, 5, 6, 4, 4], "A": [2, 5, 7, 5, 5], "L": [4, 4, 4, 4, 7], "M": [5, 7, 7, 5, 5], "I": [7, 2, 2, 2, 7], "E": [7, 4, 6, 4, 7], "R": [6, 5, 6, 5, 5]}

## Across the pier, seen from the town (-X).
static func _gate(p: Works.Plan) -> void:
	var stands := []
	for z: float in [-1.0, 1.0]:
		var under := -1
		for k in 3:
			var s := Vector3(2.6 - k * 0.3, 3.0 - GAP, 2.6 - k * 0.3)
			var boxes := [[Vector3.ZERO, s, Works.paint(), null], [Vector3(0, 1.4, 0), Vector3(s.x + 0.3, 0.24, s.z + 0.3), Works.trim(), null]]
			for q in 3:
				boxes.append([Vector3(0, (q - 1) * 0.8, 0), Vector3(s.x + 0.08, 0.16, 0.3), BULB, null])
			var id := _lit(p, p.add(POST_, k, Vector3(0, (k + 0.5) * 3.0, z * 8.6), s, boxes, Works.POST))
			p.parts[id].mass = 5.0
			under = _foot(p, id, 560.0) if k == 0 else _on(p, id, [under], 380.0)
		stands.append(under)
		var rs := Vector3(2.6, 1.8, 2.6)
		var hat := []
		for q in 5:
			hat.append([Vector3(0, (q - 2) * 0.42, 0), Vector3(2.7 - q * 0.5, 0.42, 2.7 - q * 0.5), Works.trim() if q % 2 == 0 else Works.WHITE, null])
		_on(p, p.add(WALL_, 3, Vector3(0, 9.95, z * 8.6), rs, hat, Works.GEAR), [under], 200.0)
	var words := "PALM PIER"
	var half := []
	for q in 2:                  # two halves of the sign, bolted together in the middle
		var s := Vector3(0.8, 3.0, 7.6 - GAP)
		var boxes := [[Vector3.ZERO, s, TEAL, null], [Vector3(0, 1.5, 0), Vector3(1.0, 0.24, s.z), Works.trim(), null], [Vector3(0, -1.5, 0), Vector3(1.0, 0.24, s.z), Works.trim(), null]]
		for k in 8:
			boxes.append([Vector3(0, 1.72, (k - 3.5) * 0.95), Vector3(0.24, 0.24, 0.24), BULB, null])
		var z0 := (q - 0.5) * 7.6
		for w in words.length():
			var rows: Array = FONT.get(words[w], [])
			for r in rows.size():
				for c in 3:
					if rows[r] & (4 >> c):
						var z := (w - 4) * 1.55 + (c - 1) * 0.38
						if (z < 0.0) == (q == 1) or (z == 0.0 and q == 1):      # and for those who go home
							boxes.append([Vector3(0.42, 0.8 - r * 0.38, -z - z0), Vector3(0.14, 0.36, 0.36), Color(1.0, 0.95, 0.80, 0.0), null])
						if (z > 0.0) == (q == 1) or (z == 0.0 and q == 1):
							boxes.append([Vector3(-0.42, 0.8 - r * 0.38, z - z0), Vector3(0.14, 0.36, 0.36), Color(1.0, 0.95, 0.80, 0.0), null])
		var id := _lit(p, p.add(BEAM_, 2, Vector3(0, 7.4, z0), s, boxes, Works.BEAM))
		half.append(id)
	for q in 2:
		_on(p, half[q], [stands[q], half[1 - q]], 300.0, 2)

## A stall with a striped awning; the counter faces the street side (-Z).
static func _stall(p: Works.Plan) -> void:
	p.cling = 0.3
	var w := p.w()
	var d := p.d()
	var walls := []
	for f in 4:
		var face: Array = [[Vector3(0, 0.6, -d * 0.5 + 0.1), Vector3(w, 1.2, 0.2)], [Vector3(0, 1.35, d * 0.5 - 0.1), Vector3(w, 2.7, 0.2)], [Vector3(-w * 0.5 + 0.1, 1.35, 0), Vector3(0.2, 2.7, d - 0.42)], [Vector3(w * 0.5 - 0.1, 1.35, 0), Vector3(0.2, 2.7, d - 0.42)]][f]
		var boxes := [[Vector3.ZERO, face[1], Works.paint(), null]]
		if f == 0:
			boxes.append([Vector3(0, 0.62, -0.15), Vector3(w + 0.1, 0.1, 0.7), CREAM, null])
			for q in 5:          # what is for sale
				boxes.append([Vector3((q - 2) * w * 0.18, 0.8, 0), Vector3(0.24, 0.26, 0.24), [RED, Works.YELLOW, TEAL, CREAM, Color(0.93, 0.55, 0.65)][q], null])
		if f == 1:
			boxes.append([Vector3(0, 0.3, -0.14), Vector3(w * 0.8, 1.1, 0.1), Works.paint(0.7), null])
			boxes.append([Vector3(0, 1.1, -0.2), Vector3(w * 0.7, 0.12, 0.12), BULB, null])
		var id := p.add(WALL_, 0, face[0], face[1], boxes, Works.POST)
		_lit(p, id)
		walls.append(_foot(p, id, 150.0))
	var s := Vector3(w + 0.8, 0.2, d + 0.8)
	var roof := []
	for q in 8:
		var col := Works.trim() if q % 2 == 0 else Works.WHITE
		roof.append([Vector3((q - 3.5) * s.x / 8.0, 0, 0), Vector3(s.x / 8.0, 0.2, s.z), col, null])
		roof.append([Vector3((q - 3.5) * s.x / 8.0, -0.22, -s.z * 0.5 - 0.35), Vector3(s.x / 8.0, 0.12, 1.0), col, Basis(Vector3.RIGHT, -0.5)])
	_on(p, p.add(BEAM_, 1, Vector3(0, 2.8, 0), s, roof, Works.BEAM), [walls[1], walls[2], walls[3]], 120.0, 2)
