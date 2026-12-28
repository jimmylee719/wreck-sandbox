class_name Buses
extends Node3D
## Bus lines (C36). Two lines, each a loop that is driven both ways. The buses keep their distance: one that has caught up
## with the bus before it waits at the stop. The boards at the stops count down to the next bus from where it really is.

const ROWS := [[-3, -1], [-1, 2]]      # the two streets each line runs along
const COL := [Color(0.88, 0.34, 0.18), Color(0.16, 0.46, 0.72)]
const NUM := 8
const PACE := 5.6                # metres a second on the whole, with lights and stops

var traffic: Traffic
var people: People
var life: CityLife
var _boards: Array = []          # [label, stop]
var _tick := 0

## The corners of a line in the order they come: [crossing, direction one comes to it from].
static func way(line: int) -> Array:
	var z: Array = ROWS[line / 2]
	var e := City.R * City.BLOCK
	var a := float(z[0]) * City.BLOCK
	var b := float(z[1]) * City.BLOCK
	if line % 2 == 0:
		return [[Vector3(e, 0, a), Vector3.RIGHT], [Vector3(e, 0, b), Vector3.BACK], [Vector3(-e, 0, b), Vector3.LEFT], [Vector3(-e, 0, a), Vector3.FORWARD]]
	return [[Vector3(-e, 0, a), Vector3.LEFT], [Vector3(-e, 0, b), Vector3.BACK], [Vector3(e, 0, b), Vector3.RIGHT], [Vector3(e, 0, a), Vector3.FORWARD]]

static func length(line: int) -> float:
	return City.R * City.BLOCK * 4.0 + absf(ROWS[line / 2][1] - ROWS[line / 2][0]) * City.BLOCK * 2.0

## Metres along the line, from its first corner. -1: not on it.
static func along(line: int, p: Vector3, d: Vector3) -> float:
	var w := way(line)
	var s := 0.0
	for k in 4:
		var a: Vector3 = w[k][0]
		var n: Array = w[(k + 1) % 4]
		var to: Vector3 = n[0] - a
		if n[1].dot(d) > 0.7 and absf((p - a).dot(Traffic.right(n[1]))) < 6.0 and (p - a).dot(n[1]) > -8.0 and (p - a).dot(n[1]) < to.length() + 8.0:
			return clampf(s + (p - a).dot(n[1]), 0.0, length(line))
		s += to.length()
	return -1.0

func setup() -> void:
	for s in Daily.stops:
		var side := Traffic.right(s[1])
		var l := Label3D.new()
		l.font_size = 40
		l.pixel_size = 0.0042
		l.outline_size = 0
		l.modulate = Color(1.0, 0.72, 0.20) * 1.4
		l.modulate.a = 1.0
		l.double_sided = false
		l.visibility_range_end = 70.0
		var back := MeshInstance3D.new()
		back.mesh = MeshUtil.cached("bus_board", func(st: SurfaceTool): MeshUtil.add_box(st, Vector3.ZERO, Vector3(1.5, 0.36, 0.08), Color(0.08, 0.09, 0.11)))
		back.visibility_range_end = 160.0
		add_child(back)
		back.transform = Transform3D(Basis.looking_at(side), s[0] + side * (8.75 - Traffic.LANE - 0.70) + Vector3(0, 2.70, 0))
		back.add_child(l)
		l.position = Vector3(0, 0, 0.045)
		_boards.append([l, s, back])

## Seconds until the next bus of a line is here, or -1.
func due(line: int, at: float) -> float:
	var best := INF
	var all := length(line)
	for c in traffic.cars:
		if c.kind == "bus" and c.line == line and not c.waiting:
			var s := along(line, c.pos, c.dir)
			if s >= 0.0 and c.served.distance_to(c.pos) > 3.0:
				best = minf(best, fposmod(at - s, all))
	return best / pace if best < INF else -1.0

## How long a bus stays at the stop: longer when it is right behind the one before.
func stay(c: Traffic.Car) -> float:
	var s := along(c.line, c.pos, c.dir)
	var n := 0
	var gap := INF
	for o in traffic.cars:
		if o.kind == "bus" and o.line == c.line and not o.waiting:
			n += 1
			var q := along(o.line, o.pos, o.dir)
			if o != c and q >= 0.0:
				gap = minf(gap, fposmod(q - s, length(c.line)))
	if s < 0.0 or n < 2 or c.gap < 6.0:
		return 5.0
	return 5.0 if gap > length(c.line) / n * 0.55 else 13.0

var pace := PACE                 # metres a second they really make at the moment, stops and red lights included
var _seen := {}                  # bus -> how far along its line it was

func _measure() -> void:
	var far := 0.0
	var n := 0
	for c in traffic.cars:
		if c.kind != "bus" or c.waiting:
			_seen.erase(c)
			continue
		var s := along(c.line, c.pos, c.dir)
		if s < 0.0:              # in a bend
			continue
		if _seen.has(c) and _tick - _seen[c][1] < 1200:
			var d := fposmod(s - _seen[c][0], length(c.line))
			if d < 200.0:
				far += d / ((_tick - _seen[c][1]) / 60.0)
				n += 1
		_seen[c] = [s, _tick]
	if n > 0:
		pace = clampf(lerpf(pace, far / n, 0.12), PACE * 0.5, PACE * 1.5)

func _physics_process(_dt: float) -> void:
	_tick += 1
	if _tick % 300 == 0:
		_measure()
	if _boards.is_empty():
		return
	var b: Array = _boards[_tick % _boards.size()]
	var s: Array = b[1]
	if people.focus.distance_to(s[0]) > 90.0:
		return
	var text := ""
	for line in 4:
		var at := along(line, s[0], s[1])
		if at < 0.0:
			continue
		var t := due(line, at)
		text += ("" if text == "" else "   ") + "%d  %s" % [line / 2 + 1, "--" if t < 0.0 else "%d:%02d" % [int(t) / 60, int(t) % 60]]
	b[0].text = text
	b[2].visible = not people.terrain.dug_at(s[0] + Traffic.right(s[1]) * 6.0)
