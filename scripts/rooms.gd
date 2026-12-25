class_name Rooms
## What is inside the buildings (C22): partition walls, beds, sofas, desks, shelves. Nobody sees it until a wall
## is gone. A room fills one bay of a floor and is part of that floor; things that fall out become loose bodies.
## A thing is a list of boxes [centre, size, colour], measured from the middle of the room's floor.

enum { BED, LIVING, KITCHEN, BATH, STUDY, DESKS, MEETING, PANTRY, SERVERS, SHELVES, COUNTER, CLOTHES }
const HOME := [BED, LIVING, KITCHEN, BATH, BED, LIVING, STUDY]
const OFFICE := [DESKS, DESKS, DESKS, MEETING, DESKS, PANTRY, SERVERS]
const SHOP := [SHELVES, CLOTHES, SHELVES, COUNTER]
const TURNS := 4
const WHITE := Color(0.95, 0.95, 0.93)
const WOOD := Color(0.70, 0.50, 0.32)
const DARK := Color(0.20, 0.22, 0.26)
const SOFT := [Color(0.84, 0.36, 0.28), Color(0.28, 0.50, 0.70), Color(0.94, 0.74, 0.30), Color(0.40, 0.62, 0.46), Color(0.62, 0.44, 0.66)]
const WALLS := [Color(0.96, 0.90, 0.78), Color(0.80, 0.90, 0.92), Color(0.95, 0.84, 0.80), Color(0.86, 0.92, 0.82)]
const LAMP := Color(1.0, 0.96, 0.86, 0.0)       # burns when it is dark and somebody is in

static var _things := {}

## The number of a room: what it is for, which way round, which colours.
static func choose(use: int, n: int) -> int:
	var kinds: Array = [HOME, OFFICE, SHOP][use]
	return kinds[n % kinds.size()] + 16 * ((n / 7) % TURNS) + 64 * ((n / 3) % SOFT.size())

## Everything that can fall out of a room.
static func things(room: int) -> Array:
	if _things.has(room):
		return _things[room]
	var col: Color = SOFT[room / 64]
	var out := []
	match room % 16:
		BED:
			out = [[[Vector3(-0.35, 0.22, 0.2), Vector3(1.4, 0.3, 1.9), WOOD], [Vector3(-0.35, 0.45, 0.25), Vector3(1.34, 0.2, 1.8), WHITE], [Vector3(-0.35, 0.5, 0.55), Vector3(1.4, 0.18, 1.2), col], [Vector3(-0.35, 0.6, -0.5), Vector3(1.0, 0.14, 0.35), WHITE], [Vector3(-0.35, 0.6, -0.78), Vector3(1.45, 0.9, 0.08), WOOD]],
				[[Vector3(0.95, 0.95, -0.5), Vector3(0.5, 1.9, 1.1), WOOD.lightened(0.15)], [Vector3(0.69, 0.95, -0.5), Vector3(0.03, 1.7, 0.03), DARK]],
				[[Vector3(0.85, 0.25, 0.6), Vector3(0.45, 0.5, 0.45), WOOD], [Vector3(0.85, 0.68, 0.6), Vector3(0.26, 0.34, 0.26), Color(1.0, 0.9, 0.7)]]]
		LIVING:
			out = [[[Vector3(0, 0.25, 0.85), Vector3(1.9, 0.4, 0.75), col], [Vector3(0, 0.62, 1.1), Vector3(1.9, 0.5, 0.25), col.darkened(0.1)], [Vector3(-0.9, 0.45, 0.85), Vector3(0.2, 0.3, 0.75), col.darkened(0.1)], [Vector3(0.9, 0.45, 0.85), Vector3(0.2, 0.3, 0.75), col.darkened(0.1)]],
				[[Vector3(0, 0.36, 0.05), Vector3(1.0, 0.08, 0.5), WOOD], [Vector3(0, 0.16, 0.05), Vector3(0.7, 0.32, 0.3), WOOD.darkened(0.2)]],
				[[Vector3(0, 0.25, -1.05), Vector3(1.6, 0.45, 0.35), WHITE], [Vector3(0, 0.95, -1.08), Vector3(1.3, 0.75, 0.08), DARK]],
				[[Vector3(1.05, 0.2, -0.9), Vector3(0.35, 0.4, 0.35), Color(0.80, 0.45, 0.30)], [Vector3(1.05, 0.8, -0.9), Vector3(0.6, 0.8, 0.6), Color(0.30, 0.58, 0.30)]]]
		KITCHEN:
			out = [[[Vector3(-0.25, 0.42, -1.0), Vector3(1.7, 0.84, 0.55), WHITE], [Vector3(-0.25, 0.87, -1.0), Vector3(1.76, 0.06, 0.6), DARK], [Vector3(-0.6, 0.92, -1.0), Vector3(0.5, 0.04, 0.4), Color(0.7, 0.73, 0.76)]],
				[[Vector3(0.95, 0.9, -1.0), Vector3(0.62, 1.8, 0.6), Color(0.80, 0.84, 0.86)], [Vector3(0.72, 1.0, -0.68), Vector3(0.05, 0.6, 0.05), DARK]],
				[[Vector3(0, 0.72, 0.45), Vector3(1.3, 0.07, 0.8), WOOD], [Vector3(-0.5, 0.35, 0.45), Vector3(0.08, 0.7, 0.6), WOOD.darkened(0.2)], [Vector3(0.5, 0.35, 0.45), Vector3(0.08, 0.7, 0.6), WOOD.darkened(0.2)]],
				[[Vector3(-0.35, 0.42, 1.05), Vector3(0.4, 0.06, 0.4), col], [Vector3(-0.35, 0.2, 1.05), Vector3(0.3, 0.4, 0.3), WOOD], [Vector3(-0.35, 0.7, 1.23), Vector3(0.4, 0.5, 0.05), col]],
				[[Vector3(0.4, 0.42, 1.05), Vector3(0.4, 0.06, 0.4), col], [Vector3(0.4, 0.2, 1.05), Vector3(0.3, 0.4, 0.3), WOOD], [Vector3(0.4, 0.7, 1.23), Vector3(0.4, 0.5, 0.05), col]]]
		BATH:
			out = [[[Vector3(-0.75, 0.28, 0), Vector3(0.8, 0.56, 1.8), WHITE], [Vector3(-0.75, 0.55, 0), Vector3(0.6, 0.04, 1.6), Color(0.45, 0.76, 0.86)]],
				[[Vector3(0.75, 0.2, -0.8), Vector3(0.4, 0.4, 0.55), WHITE], [Vector3(0.75, 0.55, -1.05), Vector3(0.45, 0.6, 0.18), WHITE]],
				[[Vector3(0.85, 0.42, 0.5), Vector3(0.5, 0.84, 0.7), Color(0.72, 0.82, 0.84)], [Vector3(0.85, 0.87, 0.5), Vector3(0.55, 0.06, 0.75), WHITE]]]
		STUDY:
			out = [_desk(Vector3(-0.3, 0, -0.85), 0.0), _chair(Vector3(-0.3, 0, -0.2), col), _shelf(Vector3(1.0, 0, 0.3), room), [[Vector3(-0.5, 0.2, 0.9), Vector3(1.2, 0.35, 0.6), col]]]
		DESKS:
			out = [_desk(Vector3(-0.65, 0, -0.75), 0.0), _desk(Vector3(0.65, 0, -0.75), 0.0), _chair(Vector3(-0.65, 0, -0.1), DARK), _chair(Vector3(0.65, 0, -0.1), DARK), _desk(Vector3(0, 0, 0.95), 0.0),
				[[Vector3(1.05, 0.5, 0.9), Vector3(0.42, 1.0, 0.5), Color(0.62, 0.66, 0.70)], [Vector3(1.05, 0.5, 0.64), Vector3(0.3, 0.03, 0.03), DARK]]]
		MEETING:
			out = [[[Vector3(0, 0.72, 0), Vector3(1.0, 0.07, 1.9), WOOD], [Vector3(0, 0.36, 0), Vector3(0.4, 0.7, 1.2), DARK]], _chair(Vector3(-0.85, 0, -0.45), col), _chair(Vector3(-0.85, 0, 0.45), col), _chair(Vector3(0.85, 0, -0.45), col), _chair(Vector3(0.85, 0, 0.45), col),
				[[Vector3(0, 1.4, -1.15), Vector3(1.5, 0.85, 0.06), WHITE]]]
		PANTRY:
			out = [[[Vector3(0, 0.45, -1.0), Vector3(2.0, 0.9, 0.55), WOOD], [Vector3(0, 0.93, -1.0), Vector3(2.1, 0.06, 0.6), WHITE], [Vector3(-0.5, 1.12, -1.0), Vector3(0.3, 0.32, 0.3), DARK]], [[Vector3(0.95, 0.9, 0.6), Vector3(0.7, 1.8, 0.7), Color(0.84, 0.24, 0.20)], [Vector3(0.58, 1.05, 0.6), Vector3(0.04, 1.1, 0.5), Color(0.85, 0.93, 0.97)]],
				[[Vector3(-0.5, 0.9, 0.5), Vector3(0.7, 0.05, 0.7), WHITE], [Vector3(-0.5, 0.45, 0.5), Vector3(0.1, 0.9, 0.1), DARK]]]
		SERVERS:
			for q in 3:
				out.append([[Vector3((q - 1) * 0.8, 0.95, -0.5), Vector3(0.65, 1.9, 0.8), DARK], [Vector3((q - 1) * 0.8, 1.2, -0.08), Vector3(0.5, 0.08, 0.04), Color(0.3, 0.9, 0.5)], [Vector3((q - 1) * 0.8, 0.8, -0.08), Vector3(0.5, 0.08, 0.04), Color(0.3, 0.7, 0.95)]])
		SHELVES:
			out = [_shelf(Vector3(-0.85, 0, 0), room), _shelf(Vector3(0.05, 0, 0), room + 1), _shelf(Vector3(0.95, 0, 0), room + 2)]
		COUNTER:
			out = [[[Vector3(0, 0.5, 0.2), Vector3(2.0, 1.0, 0.55), col], [Vector3(0, 1.02, 0.2), Vector3(2.1, 0.06, 0.65), WHITE], [Vector3(0.5, 1.2, 0.2), Vector3(0.35, 0.3, 0.3), DARK]], _shelf(Vector3(-0.6, 0, -0.9), room, true), _shelf(Vector3(0.6, 0, -0.9), room + 2, true)]
		CLOTHES:
			for q in 2:
				var rail := [[Vector3((q - 0.5) * 1.3, 1.4, 0), Vector3(0.05, 0.05, 1.7), DARK], [Vector3((q - 0.5) * 1.3, 0.7, -0.8), Vector3(0.05, 1.4, 0.05), DARK], [Vector3((q - 0.5) * 1.3, 0.7, 0.8), Vector3(0.05, 1.4, 0.05), DARK]]
				for r in 6:
					rail.append([Vector3((q - 0.5) * 1.3, 0.98, (r - 2.5) * 0.25), Vector3(0.5, 0.75, 0.12), SOFT[(r * 2 + q + room) % 5]])
				out.append(rail)
	var turned := []
	var b := Basis(Vector3.UP, (room / 16 % 4) * PI * 0.5)
	for t: Array in out:
		var list := []
		for x: Array in t:
			var s: Vector3 = (b * (x[1] as Vector3)).abs()
			list.append([b * (x[0] as Vector3), s, x[2], null])
		turned.append(list)
	_things[room] = turned
	return turned

static func _desk(at: Vector3, _a: float) -> Array:
	return [[at + Vector3(0, 0.72, 0), Vector3(1.1, 0.06, 0.6), WHITE], [at + Vector3(-0.5, 0.35, 0), Vector3(0.06, 0.7, 0.55), DARK], [at + Vector3(0.5, 0.35, 0), Vector3(0.06, 0.7, 0.55), DARK],
		[at + Vector3(0, 1.02, -0.15), Vector3(0.55, 0.34, 0.05), DARK], [at + Vector3(0, 1.02, -0.12), Vector3(0.49, 0.28, 0.03), Color(0.45, 0.75, 0.95)], [at + Vector3(0, 0.78, 0.12), Vector3(0.42, 0.03, 0.15), DARK]]

static func _chair(at: Vector3, col: Color) -> Array:
	return [[at + Vector3(0, 0.45, 0), Vector3(0.46, 0.08, 0.46), col], [at + Vector3(0, 0.22, 0), Vector3(0.08, 0.44, 0.08), DARK], [at + Vector3(0, 0.04, 0), Vector3(0.46, 0.05, 0.46), DARK], [at + Vector3(0, 0.78, 0.22), Vector3(0.44, 0.5, 0.06), col]]

static func _shelf(at: Vector3, n: int, flat := false) -> Array:
	var out := []
	for q in 4:
		out.append([Vector3(0, 0.08 + q * 0.52, 0), Vector3(0.4, 0.05, 1.8), WHITE])
		if q < 3:
			for r in 4:
				out.append([Vector3(0, 0.30 + q * 0.52, (r - 1.5) * 0.43), Vector3(0.3, 0.32, 0.34), SOFT[(n + q * 2 + r * 3) % 5]])
	for z: float in [-0.9, 0.9]:
		out.append([Vector3(0, 0.85, z), Vector3(0.42, 1.7, 0.05), WHITE])
	for b in out:
		if flat:
			b[0] = Vector3(b[0].z * 0.6, b[0].y, b[0].x)
			b[1] = Vector3(b[1].z * 0.6, b[1].y, b[1].x)
		b[0] += at
	return out

## What stays: a partition on two sides with a gap for the door, a carpet, and the lamp on the ceiling above.
static func fittings(room: int, bay: float, high: float) -> Array:
	var kind := room % 16
	var col: Color = WALLS[(room / 16) % 4]
	var out := []
	var half := bay * 0.5
	if kind <= STUDY:
		out.append([Vector3(half - 0.06, high * 0.5, -0.55), Vector3(0.1, high, bay - 1.3), col, null])
		out.append([Vector3(half - 0.06, high - 0.2, half - 0.6), Vector3(0.1, 0.4, 1.0), col, null])
		if kind != LIVING:
			out.append([Vector3(-0.5, high * 0.5, half - 0.06), Vector3(bay - 1.2, high, 0.1), col, null])
		out.append([Vector3(0, 0.02, 0), Vector3(bay - 0.4, 0.04, bay - 0.4), {BED: Color(0.80, 0.70, 0.58), LIVING: Color(0.74, 0.56, 0.38), KITCHEN: Color(0.90, 0.88, 0.82), BATH: Color(0.62, 0.82, 0.86), STUDY: Color(0.70, 0.52, 0.36)}[kind], null])
	elif kind <= SERVERS:
		out.append([Vector3(0, 0.015, 0), Vector3(bay - 0.1, 0.03, bay - 0.1), Color(0.46, 0.52, 0.58), null])
		if kind != DESKS:
			out.append([Vector3(half - 0.06, high * 0.5, 0.35), Vector3(0.08, high, bay - 1.0), Color(0.72, 0.86, 0.92), null])
	else:
		out.append([Vector3(0, 0.015, 0), Vector3(bay - 0.1, 0.03, bay - 0.1), Color(0.88, 0.84, 0.76), null])
	return out

static func _add(st: SurfaceTool, list: Array, up: float, alpha := 1.0) -> void:
	for b: Array in list:
		MeshUtil.add_box(st, b[0] + Vector3(0, up, 0), b[1], Color(b[2], alpha))

## The room standing on height `up`. `empty`: the things in it are gone. `lamp`: lamplight falls on it at night.
static func into(st: SurfaceTool, room: int, bay: float, high: float, up: float, empty := false, lamp := true) -> void:
	var alpha := 0.97 if lamp else 1.0
	_add(st, fittings(room, bay, high), up, alpha)
	if not empty:
		for t: Array in things(room):
			_add(st, t, up, alpha)

## One thing on its own, around its middle: [mesh, size, middle]
static func thing(room: int, i: int) -> Array:
	var box := AABB()
	for b: Array in things(room)[i]:
		var a := AABB(b[0] - b[1] * 0.5, b[1])
		box = a if box.size == Vector3.ZERO else box.merge(a)
	var mid := box.get_center()
	var mesh := MeshUtil.cached("thing_%d_%d" % [room, i], func(st: SurfaceTool): _add(st, things(room)[i].map(func(b): return [b[0] - mid, b[1], b[2]]), 0.0))
	return [mesh, box.size, mid]
