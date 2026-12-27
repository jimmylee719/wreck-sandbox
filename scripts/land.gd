class_name Land
## The island around the city (C16): coast, mountain, river, country roads, fields, woods, harbour. Only numbers.
## The city lies in the east on flat ground; the land goes on to the west and the north. The mountain stands in the
## north-west, the river runs down from it, between the city and the suburb, to the sea in the south-west.
## Heights are worked out once, on a grid of 4 m; everything that asks how high the land is reads them there.

const HALF := 1216.0             # the map reaches from -HALF to HALF
const G := 4.0                   # metres between two known heights
const N := 609                   # known heights per side; the first at -HALF - 0.5
const FINE := 1216               # pixels per side of the painted maps (2 m each)
const FALL := [90.0, 64.0, 36.0, 9.0, 2.5, -0.88]      # how high its water is at most at the first points of RIVER
const RIVER_Y := -0.88           # where it reaches the plain it is as high as the sea
const ROAD := 4.2                # half width of a country road
const LANE := 2.1
const HARBOUR := Rect2(-500, 360, 290, 240)      # filled up and flat; its south side is the quay
const QUAY_Z := 600.0
const AIRPORT := Rect2(130, 438, 880, 300)       # filled up in the sea, with a wall of rocks round it (C15)
const CAUSEWAY := Rect2(192, 326, 24, 120)       # the way there
const AQUA := Rect2(72, 326, 120, 94)            # filled up beside it for the aquarium (C47)
const SUBURB := Rect2(-735, -225, 310, 450)
const FARMS := Rect2(-300, -745, 560, 400)
## How much further out than the old coast: [degrees from east over south, metres]
const MORE := [[0, 0], [82, 0], [102, 60], [125, 330], [145, 530], [180, 690], [206, 770], [225, 740], [250, 600], [270, 530], [300, 330], [325, 70], [345, 0], [360, 0]]
const PEAKS := [[Vector2(-640, -640), 450.0, 172.0], [Vector2(-880, -430), 300.0, 88.0], [Vector2(-420, -790), 260.0, 66.0]]
const RIVER := [[-610, -545, 3.0], [-560, -500, 3.5], [-520, -440, 4.5], [-455, -410, 5.5], [-405, -350, 7.0], [-385, -270, 9.0], [-366, -170, 11.0], [-372, -60, 11.0], [-362, 50, 11.5], [-376, 160, 12.0], [-420, 240, 12.5], [-500, 296, 13.0], [-590, 330, 14.0], [-660, 400, 16.0], [-725, 500, 20.0], [-790, 610, 26.0]]
enum { LAWN, WHEAT, RICE, PLOUGHED, CABBAGE, WOOD, YARD, GRAVEL, PLAZA, POOL, RUNWAY }

class Road:
	var name := ""
	var pts := PackedVector2Array()      # every 4 m or so
	var h := PackedFloat32Array()        # height of the road there
	var len := 0.0
	var ends: Array[Vector2] = []
	var bridges: Array = []              # [from metre, to metre, kind]
	func at(s: float) -> Vector3:
		var u := clampf(s / len, 0.0, 1.0) * (pts.size() - 1)
		var i := mini(int(u), pts.size() - 2)
		var p := pts[i].lerp(pts[i + 1], u - i)
		return Vector3(p.x, lerpf(h[i], h[i + 1], u - i), p.y)

static var roads: Array[Road] = []
static var river := PackedVector2Array()
static var river_w := PackedFloat32Array()       # half width
static var river_y := PackedFloat32Array()       # height of the water
static var heights := PackedFloat32Array()
static var road_map: Image       # r: distance to a road (16 m), g: which side of its middle (+-4 m), b: distance to the water of the river (-32..32 m)
static var cover_map: Image      # what grows or lies there: LAWN...
static var shore_map: Image
static var slope_map: Image
static var fields: Array = []    # [Rect2, what grows]
static var woods: Array = []     # [place, size, which tree]
static var _coast := PackedFloat32Array()
static var _steep := PackedFloat32Array()
static var _noise: FastNoiseLite

# ---------------------------------------------------------------- the coast

static func _far(a: float) -> float:
	var c := absf(cos(a))
	var s := absf(sin(a))
	var d := fposmod(rad_to_deg(a), 360.0)
	var more := 0.0
	for i in MORE.size() - 1:
		if d <= MORE[i + 1][0]:
			more = lerpf(MORE[i][1], MORE[i + 1][1], smoothstep(0.0, 1.0, (d - MORE[i][0]) / float(MORE[i + 1][0] - MORE[i][0])))
			break
	var wild := smoothstep(0.0, 300.0, more)
	return City.COAST / pow(pow(c, 5.0) + pow(s, 5.0), 0.2) + 5.0 * sin(a * 5.0 + 0.6) + 3.0 * sin(a * 9.0 + 2.0) + more + wild * (26.0 * sin(a * 13.0 + 1.0) + 13.0 * sin(a * 29.0) + 6.0 * sin(a * 61.0 + 0.4))

const RAYS := 1440
static func _need_coast() -> void:
	if not _coast.is_empty():
		return
	for i in RAYS + 1:
		var a := float(i) / RAYS * TAU
		var r := _far(a)
		_coast.append(r)
		var e := 0.004
		_steep.append(1.0 / sqrt(1.0 + pow((_far(a + e) - _far(a - e)) / (2.0 * e) / r, 2.0)))

static func coast(a: float) -> float:
	_need_coast()
	var u := fposmod(a, TAU) / TAU * RAYS
	var i := mini(int(u), RAYS - 1)
	return lerpf(_coast[i], _coast[i + 1], u - i)

## Metres outside the edge of the land (negative: inland).
static func shore(x: float, z: float) -> float:
	_need_coast()
	var u := fposmod(atan2(z, x), TAU) / TAU * RAYS
	var i := mini(int(u), RAYS - 1)
	var d := (sqrt(x * x + z * z) - lerpf(_coast[i], _coast[i + 1], u - i)) * _steep[i]
	return minf(d, quay(x, z))

## The same for the land people made.
static func quay(x: float, z: float) -> float:
	return minf(_rim(HARBOUR, x, z), airport(x, z))

static func airport(x: float, z: float) -> float:
	return minf(minf(_rim(AIRPORT, x, z), _rim(CAUSEWAY, x, z)), _rim(AQUA, x, z))

static func _rim(r: Rect2, x: float, z: float) -> float:
	var m := r.get_center()
	var q := Vector2(absf(x - m.x) - r.size.x * 0.5, absf(z - m.y) - r.size.y * 0.5)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)

# ---------------------------------------------------------------- the shape of the land

static func _out_of(r: Rect2, x: float, z: float) -> float:
	return Vector2(maxf(maxf(r.position.x - x, x - r.end.x), 0.0), maxf(maxf(r.position.y - z, z - r.end.y), 0.0)).length()

## Hills and mountains before river and roads were cut into them.
static func _wild(x: float, z: float) -> float:
	var sh := shore(x, z)
	var air := airport(x, z)
	if air < 0.0:
		return 0.0
	if sh >= 0.0:
		var q := quay(x, z)
		var deep := lerpf(-7.5, City.FLOOR_Y, smoothstep(30.0, 110.0, q))      # dredged for ships in front of the quay
		return lerpf(0.0, deep, smoothstep(0.0, 13.0 if q < sh + 4.0 and (z > QUAY_Z - 4.0 or air < sh + 0.5) else City.SLOPE, sh))
	var keep := smoothstep(0.0, 110.0, _out_of(Rect2(-City.FLAT, -City.FLAT, City.FLAT * 2.0, City.FLAT * 2.0), x, z))
	keep = minf(keep, minf(smoothstep(0.0, 90.0, minf(_out_of(SUBURB, x, z), _out_of(FARMS, x, z))), smoothstep(0.0, 60.0, _out_of(HARBOUR, x, z))))
	if keep <= 0.0:
		return 0.0
	var h := 0.0
	for p: Array in PEAKS:
		var v: Vector2 = Vector2(x, z) - p[0]
		var d: float = v.length()
		if d > p[1] * 1.3:
			continue
		var a := v.angle()
		var ridge := absf(sin(a * 3.5 + _noise.get_noise_2d(x * 0.4, z * 0.4) * 3.0))
		var wide: float = p[1] * (0.86 + 0.26 * ridge)
		var u := clampf(1.0 - d / wide, 0.0, 1.0)
		h = maxf(h, p[2] * pow(u, 1.55) * (0.94 + 0.45 * _noise.get_noise_2d(x * 0.55, z * 0.55)) + h * 0.25)
	h += 7.0 * smoothstep(-0.25, 0.55, _noise.get_noise_2d(x * 0.32 + 400.0, z * 0.32)) + 0.8
	return h * keep * smoothstep(0.0, 70.0, -sh)

static func _smooth(p: Array, step: float) -> PackedVector2Array:
	var c := Curve2D.new()
	for i in p.size():
		var a := Vector2(p[maxi(i - 1, 0)][0], p[maxi(i - 1, 0)][1])
		var b := Vector2(p[mini(i + 1, p.size() - 1)][0], p[mini(i + 1, p.size() - 1)][1])
		var m := Vector2(p[i][0], p[i][1])
		var l := minf(m.distance_to(a), m.distance_to(b)) * 0.36 if i > 0 and i < p.size() - 1 else 0.0
		c.add_point(m, -(b - a).normalized() * l, (b - a).normalized() * l)
	var n := maxi(roundi(c.get_baked_length() / step), 1)
	var out := PackedVector2Array()
	for i in n + 1:
		out.append(c.sample_baked(c.get_baked_length() * i / n, true))
	return out

static func _road(name: String, p: Array, curved := true) -> Road:
	var r := Road.new()
	r.name = name
	if curved:
		r.pts = _smooth(p, 4.0)
	else:
		for i in p.size() - 1:
			var a := Vector2(p[i][0], p[i][1])
			var b := Vector2(p[i + 1][0], p[i + 1][1])
			var n := maxi(roundi(a.distance_to(b) / 4.0), 1)
			for k in n:
				r.pts.append(a.lerp(b, float(k) / n))
		r.pts.append(Vector2(p[-1][0], p[-1][1]))
	for i in r.pts.size() - 1:
		r.len += r.pts[i].distance_to(r.pts[i + 1])
	r.ends = [r.pts[0], r.pts[-1]]
	roads.append(r)
	return r

const COLS := [-470.0, -545.0, -620.0, -695.0]
const ROWS := [-190.0, -95.0, 0.0, 95.0, 190.0]

static func _lay_roads() -> void:
	const E := -City.EDGE
	_road("west", [[E, 0], [-300, 0], [-420, 0], [-470, 0]])
	_road("north", [[-136, E], [-136, -335], [-116, -395], [-66, -450], [-60, -530]])
	_road("farm east", [[-60, -530], [60, -545], [150, -500], [160, -400], [136, -330], [136, E]])
	_road("farm west", [[-60, -530], [-160, -560], [-240, -520], [-300, -440], [-340, -385], [-372, -372], [-400, -372], [-450, -372], [-478, -368], [-500, -330], [-478, -260], [-470, -190]])
	_road("south", [[-136, 272], [-136, 330], [-160, 385], [-212, 415]])
	_road("airport causeway", [[204, City.EDGE], [204, 460]], false)
	_road("airport road", [[204, 460], [860, 460]], false)
	_road("dock street", [[-212, 415], [-300, 415], [-400, 415], [-485, 415]])
	_road("river road", [[-485, 415], [-530, 405], [-550, 378], [-550, 350], [-550, 280], [-550, 255], [-545, 225], [-545, 190]])
	_road("coast road", [[-695, 0], [-770, -10], [-850, -60], [-900, -150], [-890, -240], [-820, -290], [-740, -280], [-695, -230], [-695, -190]])
	_road("lookout", [[-545, -190], [-548, -260], [-600, -310], [-700, -322], [-790, -350], [-800, -400], [-740, -415], [-660, -395], [-590, -400], [-560, -440], [-600, -470], [-680, -468]])
	for x: float in COLS:
		for k in ROWS.size() - 1:
			_road("lane", [[x, ROWS[k]], [x, ROWS[k + 1]]], false)
	for z: float in ROWS:
		for k in COLS.size() - 1:
			_road("lane", [[COLS[k], z], [COLS[k + 1], z]], false)

static func plan() -> void:
	if not heights.is_empty():
		return
	_need_coast()
	_noise = FastNoiseLite.new()
	_noise.seed = 4
	_noise.frequency = 0.012
	_noise.fractal_octaves = 2
	_noise.fractal_gain = 0.32
	heights.resize(N * N)
	var rows := []
	rows.resize(N)
	var task := WorkerThreadPool.add_group_task(func(k: int):
		var row := PackedFloat32Array()
		row.resize(N)
		var z := k * G - HALF - 0.5
		for i in N:
			row[i] = _wild(i * G - HALF - 0.5, z)
		rows[k] = row, N)
	WorkerThreadPool.wait_for_group_task_completion(task)
	heights.clear()
	for r: PackedFloat32Array in rows:
		heights.append_array(r)
	_flow()
	_lay_roads()
	for r in roads:
		_grade(r)
	_cut()
	_paint()
	_plant()
	_slopes()

static func height(x: float, z: float) -> float:
	var u := (x + HALF + 0.5) / G
	var v := (z + HALF + 0.5) / G
	if u < 0.0 or v < 0.0 or u >= N - 1.0 or v >= N - 1.0:
		return City.FLOOR_Y
	var i := int(u)
	var k := int(v)
	u -= i
	v -= k
	var n := i + N * k
	# the same two triangles the ground is drawn with
	if u >= v:
		return heights[n] + (heights[n + 1] - heights[n]) * u + (heights[n + N + 1] - heights[n + 1]) * v
	return heights[n] + (heights[n + N + 1] - heights[n + N]) * u + (heights[n + N] - heights[n]) * v

## How steep it is there: 0 flat, 1 forty-five degrees.
static func steep(x: float, z: float) -> float:
	return Vector2(height(x + 3, z) - height(x - 3, z), height(x, z + 3) - height(x, z - 3)).length() / 6.0

## How much the ground faces up, evened out over 16 m, so that the edge between grass and rock runs smoothly.
static func _slopes() -> void:
	var px := PackedByteArray()
	px.resize(N * N)
	px.fill(255)
	for k in range(2, N - 2):
		for i in range(2, N - 2):
			var n := i + N * k
			var x := heights[n + 2] - heights[n - 2]
			var z := heights[n + 2 * N] - heights[n - 2 * N]
			if x != 0.0 or z != 0.0:
				px[n] = int(255.0 / sqrt(1.0 + (x * x + z * z) / 256.0))
	slope_map = Image.create_from_data(N, N, false, Image.FORMAT_R8, px)

# ---------------------------------------------------------------- river and roads

static func _flow() -> void:
	river = _smooth(RIVER, 6.0)
	var y := INF
	for i in river.size():
		var u := float(i) / (river.size() - 1) * (RIVER.size() - 1)
		var k := mini(int(u), RIVER.size() - 2)
		river_w.append(lerpf(RIVER[k][2], RIVER[k + 1][2], u - k))
		var most := lerpf(FALL[mini(k, 5)], FALL[mini(k + 1, 5)], u - k)
		y = maxf(minf(minf(y, most), height(river[i].x, river[i].y) - 1.6), RIVER_Y)
		river_y.append(y)

## [distance to the middle of the river, half width there, height of the water]
static func river_at(x: float, z: float) -> Vector3:
	var best := Vector3(INF, 10.0, RIVER_Y)
	var p := Vector2(x, z)
	for i in river.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, river[i], river[i + 1])
		var d := q.distance_to(p)
		if d < best.x:
			best = Vector3(d, river_w[i], river_y[i])
	return best

## The road follows the land, but smoothly, and climbs onto its bridges.
static func _grade(r: Road) -> void:
	for p in r.pts:
		r.h.append(maxf(height(p.x, p.y), 0.0))
	for pass_ in 40:
		var h := r.h.duplicate()
		for i in range(1, h.size() - 1):
			h[i] = (r.h[i - 1] + r.h[i] * 2.0 + r.h[i + 1]) * 0.25
		r.h = h
	for i in range(1, r.h.size()):       # no road is steeper than this: rather a cutting
		r.h[i] = minf(r.h[i], r.h[i - 1] + 0.62)
	for i in range(r.h.size() - 2, -1, -1):
		r.h[i] = minf(r.h[i], r.h[i + 1] + 0.62)
	if r.name == "lane":
		return
	var from := -1
	var wet := []
	for i in r.pts.size():
		var q := river_at(r.pts[i].x, r.pts[i].y)
		var over := q.x < q.y + 5.0
		if over and from < 0:
			from = i
		elif not over and from >= 0:
			wet.append([from, i, q.z])
			from = -1
	var step := r.len / (r.pts.size() - 1)
	for w in wet:
		var top: float = maxf(w[2] + 4.4, maxf(r.h[w[0]], r.h[w[1]]))
		for i in r.pts.size():
			var ramp := maxf(62.0, (top - r.h[i]) * 11.0)
			var off := maxf(maxf(w[0] - i, i - w[1]) * step, 0.0)
			r.h[i] = maxf(r.h[i], lerpf(top, r.h[i], smoothstep(2.0, ramp, off)))
		r.bridges.append([w[0] * step, w[1] * step, {"west": 0, "farm west": 1, "river road": 2}.get(r.name, 0)])

static func _cut() -> void:
	# the river bed, with banks that rise from the water
	var bed := {}
	for i in river.size():
		var p := river[i]
		var reach := river_w[i] + 60.0
		for a in range(floori((p.x - reach + HALF) / G), ceili((p.x + reach + HALF) / G) + 1):
			for b in range(floori((p.y - reach + HALF) / G), ceili((p.y + reach + HALF) / G) + 1):
				if a < 0 or b < 0 or a >= N or b >= N:
					continue
				var d := Vector2(a * G - HALF - 0.5, b * G - HALF - 0.5).distance_to(p)
				if d < reach and (not bed.has(a + N * b) or d < bed[a + N * b][0]):
					bed[a + N * b] = [d, i]
	for n in bed:
		var i: int = bed[n][1]
		var t: float = bed[n][0] - maxf(river_w[i], 4.4)      # never narrower than the grid can show
		var y := river_y[i]
		var floor_ := y - 2.8 * smoothstep(0.0, -5.0, t) + clampf(t, -4.0, 0.0) * 0.1
		if t < 0.0:
			heights[n] = minf(heights[n], floor_ - 0.25)
		else:
			heights[n] = minf(heights[n], y + 0.15 + t * 0.22 + maxf(t - 14.0, 0.0) * 0.45)
			if t < 9.0 and y > RIVER_Y + 0.1:
				heights[n] = maxf(heights[n], y + minf(t * 0.2, 0.7))
	# the roads: cut into a slope or raised on a bank
	var near := {}
	for r in roads:
		var step := r.len / (r.pts.size() - 1)
		for i in r.pts.size():
			if r.bridges.any(func(b): return i * step > b[0] + 2.0 and i * step < b[1] - 2.0):
				continue
			var p := r.pts[i]
			if City.in_streets(p.x, p.y):
				continue
			for a in range(floori((p.x - 22.0 + HALF) / G), ceili((p.x + 22.0 + HALF) / G) + 1):
				for b in range(floori((p.y - 22.0 + HALF) / G), ceili((p.y + 22.0 + HALF) / G) + 1):
					var d := Vector2(a * G - HALF - 0.5, b * G - HALF - 0.5).distance_to(p)
					if d < 22.0 and (not near.has(a + N * b) or d < near[a + N * b][0]):
						near[a + N * b] = [d, r.h[i]]
	for n in near:
		var w := 1.0 - smoothstep(ROAD + 3.4, 21.0, near[n][0])
		if bed.has(n) and bed[n][0] < river_w[bed[n][1]] + 2.0:
			w = 0.0
		var x: float = (n % N) * G - HALF - 0.5
		var z: float = (n / N) * G - HALF - 0.5
		if maxf(absf(x), absf(z)) < City.FLAT:
			continue
		heights[n] = lerpf(heights[n], near[n][1], w)
	for n in heights.size():         # flat is flat
		if absf(heights[n]) < 0.02:
			heights[n] = 0.0

static func near_road(x: float, z: float) -> float:
	var u := int((x + HALF) * 0.5)
	var v := int((z + HALF) * 0.5)
	if u < 0 or v < 0 or u >= FINE or v >= FINE:
		return 16.0
	return road_map.get_pixel(u, v).r * 16.0

## Metres to the water of the river (negative: in it), up to 32.
static func near_river(x: float, z: float) -> float:
	var u := int((x + HALF) * 0.5)
	var v := int((z + HALF) * 0.5)
	if u < 0 or v < 0 or u >= FINE or v >= FINE:
		return 32.0
	return road_map.get_pixel(u, v).b * 64.0 - 32.0

static func cover(x: float, z: float) -> int:
	var u := int((x + HALF) * 0.5)
	var v := int((z + HALF) * 0.5)
	if u < 0 or v < 0 or u >= FINE or v >= FINE:
		return LAWN
	return roundi(cover_map.get_pixel(u, v).r * 255.0)

## The maps the ground shader paints from.
static func _paint() -> void:
	var px := PackedByteArray()
	px.resize(FINE * FINE * 3)
	px.fill(255)
	var best := PackedFloat32Array()
	best.resize(FINE * FINE)
	best.fill(INF)
	for r in roads:
		var step := r.len / (r.pts.size() - 1)
		for i in r.pts.size() - 1:
			if r.bridges.any(func(b): return (i + 0.5) * step > b[0] + 1.0 and (i + 0.5) * step < b[1] - 1.0):
				continue
			var a := r.pts[i]
			var b := r.pts[i + 1]
			var side := (b - a).orthogonal().normalized()
			_each(a, b, 16.0, func(n: int, p: Vector2):
				var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
				if d < best[n]:
					best[n] = d
					px[n * 3] = mini(int(d / 16.0 * 255.0), 255)
					px[n * 3 + 1] = clampi(int((p - a).dot(side) / 8.0 * 255.0 + 127.5), 0, 255))
	best.fill(INF)
	for i in river.size() - 1:
		var a := river[i]
		var b := river[i + 1]
		_each(a, b, river_w[i] + 32.0, func(n: int, p: Vector2):
			var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) - river_w[i]
			if d < best[n]:
				best[n] = d
				px[n * 3 + 2] = clampi(int((d + 32.0) / 64.0 * 255.0), 0, 255))
	road_map = Image.create_from_data(FINE, FINE, false, Image.FORMAT_RGB8, px)
	const C := 304
	var sh := PackedFloat32Array()
	for k in C:
		for i in C:
			sh.append(clampf(shore((i + 0.5) * 8.0 - HALF, (k + 0.5) * 8.0 - HALF), -200.0, 600.0))
	shore_map = Image.create_from_data(C, C, false, Image.FORMAT_RF, sh.to_byte_array())

static func _each(a: Vector2, b: Vector2, r: float, f: Callable) -> void:
	for v in range(maxi(floori((minf(a.y, b.y) - r + HALF) * 0.5), 0), mini(ceili((maxf(a.y, b.y) + r + HALF) * 0.5), FINE)):
		for u in range(maxi(floori((minf(a.x, b.x) - r + HALF) * 0.5), 0), mini(ceili((maxf(a.x, b.x) + r + HALF) * 0.5), FINE)):
			f.call(u + FINE * v, Vector2(u * 2.0 + 1.0 - HALF, v * 2.0 + 1.0 - HALF))

## The water of the river, a ribbon down its bed. It reaches a little under the banks: a hole blown there fills up.
## UV: metres from the middle over half the width, metres from the source.  UV2.x: how steeply it falls.
static func river_mesh() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ix := PackedInt32Array()
	var s := 0.0
	const ACROSS := 5
	for i in river.size():
		var fwd := (river[mini(i + 1, river.size() - 1)] - river[maxi(i - 1, 0)]).normalized()
		if i > 0:
			s += river[i].distance_to(river[i - 1])
		var plain := river_y[i] < RIVER_Y + 0.05
		var fall := (river_y[maxi(i - 1, 0)] - river_y[mini(i + 1, river.size() - 1)]) / 12.0
		var w := river_w[i] + 9.0 if plain else maxf(river_w[i], 4.4) + 1.5
		if shore(river[i].x, river[i].y) > 14.0:
			break
		for k in ACROSS:
			var o := (k / (ACROSS - 1.0) * 2.0 - 1.0) * w
			var p := river[i] + fwd.orthogonal() * o
			vs.append(Vector3(p.x, river_y[i], p.y))
			ns.append(Vector3(fwd.x * fall, 1.0, fwd.y * fall).normalized())
			uv.append(Vector2(o / river_w[i], s))
			uv2.append(Vector2(fall, 0))
		if i > 0:
			for k in ACROSS - 1:
				var q := vs.size() - ACROSS + k
				ix.append_array([q - ACROSS, q, q - ACROSS + 1, q - ACROSS + 1, q, q + 1])
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = ix
	return a

# ---------------------------------------------------------------- what grows there

static func _fill(px: PackedByteArray, r: Rect2, what: int) -> PackedByteArray:
	for v in range(int((r.position.y + HALF) * 0.5), int((r.end.y + HALF) * 0.5)):
		for u in range(int((r.position.x + HALF) * 0.5), int((r.end.x + HALF) * 0.5)):
			px[u + FINE * v] = what
	return px

static func _plant() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var px := PackedByteArray()
	px.resize(FINE * FINE)
	px = _fill(px, Rect2(HARBOUR.position + Vector2(8, 28), HARBOUR.size - Vector2(8, 12)), YARD)      # over the edge of the quay, down into the water
	# fields of different sizes, left where road, river and slope allow it
	var x := FARMS.position.x
	while x < FARMS.end.x - 30.0:
		var w := rng.randi_range(22, 40) * 2.0
		var z := FARMS.position.y
		while z < FARMS.end.y - 24.0:
			var d := rng.randi_range(14, 30) * 2.0
			var f := Rect2(x + 2.0, z + 2.0, w - 4.0, d - 4.0)
			var free := true
			for i in 5:
				for k in 5:
					var p := f.position + f.size * Vector2(i, k) * 0.25
					if near_road(p.x, p.y) < 8.0 or near_river(p.x, p.y) < 14.0 or shore(p.x, p.y) > -26.0 or steep(p.x, p.y) > 0.2 or maxf(absf(p.x), absf(p.y)) < City.FLAT + 8.0:
						free = false
			for y in Outskirts.YARDS:
				if f.grow(1.0).intersects(Rect2(y[0] - Vector2(22, 22), Vector2(44, 44))):
					free = false
			if free:
				var what: int = [WHEAT, RICE, PLOUGHED, CABBAGE, WHEAT, RICE, LAWN][rng.randi() % 7]
				fields.append([f, what])
				px = _fill(px, f, what)
			z += d
		x += w
	cover_map = Image.create_from_data(FINE, FINE, false, Image.FORMAT_R8, px)
	# woods: thick on the lower slopes, thin towards the top, a few trees everywhere else
	var step := 7.4
	for i in int(HALF * 2.0 / step):
		for k in int(HALF * 2.0 / step):
			var p := Vector2(i, k) * step - Vector2.ONE * HALF + Vector2(rng.randf_range(0.8, 6.6), rng.randf_range(0.8, 6.6))
			if p.x > City.FLAT or p.y > City.FLAT + 60.0 or maxf(absf(p.x), absf(p.y)) < City.FLAT + 4.0:
				continue
			var h := height(p.x, p.y)
			if h < -0.05 or h > 118.0 or shore(p.x, p.y) > -16.0:
				continue
			var thick := smoothstep(-0.10, 0.22, _noise.get_noise_2d(p.x * 0.9 + 90.0, p.y * 0.9)) * smoothstep(3.5, 9.0, h) * (1.0 - smoothstep(70.0, 118.0, h)) * 0.78 + 0.03
			thick = maxf(thick, smoothstep(0.16, 0.34, _noise.get_noise_2d(p.x * 1.5 - 300.0, p.y * 1.5 + 70.0)) * 0.5 * (1.0 - smoothstep(60.0, 100.0, h)))      # groves on the plain
			if rng.randf() > thick or steep(p.x, p.y) > 0.95:
				continue
			if Outskirts.YARDS.any(func(y): return (y[0] - p).abs().x < 24.0 and (y[0] - p).abs().y < 24.0):
				continue
			if near_road(p.x, p.y) < 7.5 or near_river(p.x, p.y) < 3.0 or cover(p.x, p.y) != LAWN or SUBURB.has_point(p) or HARBOUR.grow(6.0).has_point(p):
				continue
			woods.append([Vector3(p.x, h, p.y), rng.randf_range(0.8, 1.35), 0 if rng.randf() < clampf(h / 45.0, 0.12, 0.85) else 1 + rng.randi() % 3])
