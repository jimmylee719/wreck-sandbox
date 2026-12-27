class_name CityLife
extends Node
## The day of the city (C21). Some eight thousand people live here, as numbers: each has a home and a place to
## go to (both are real buildings on the map) and a plan for working days and for days off. Everything one sees
## follows from those plans: who is on the pavement, how many cars drive where, how full the trains are, and
## which windows are lit. Nothing here is drawn.

const HOUR := 40.0               # seconds a hour takes
const BINS := 48                 # the plans are kept per half hour
const PEOPLE := 8000
const FIRST_TRAIN := 5.0
const LAST_TRAIN := 0.5
enum { HOME, OFFICE, SHOP }
enum { WALK, CAR, RAIL }
const DAYS := ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

var hour := 7.8
var day := 0
var speed := 1.0
var force := -1.0                # tests: this share of all windows is lit, whatever the time
var use: PackedInt32Array = []   # building -> HOME, OFFICE, SHOP
var room: PackedFloat32Array = []
var _awake := [[], []]           # working day / day off -> building -> people awake in it, per half hour
var _trips := [[], []]           # ... -> half hour -> [Vector3i(from, to, how)]
var _flow := [[], []]            # ... -> how -> trips per half hour, 0..1 of the busiest
var _peak := [0.0, 0.0, 0.0]      # trips in the busiest half hour: WALK, CAR, RAIL
var _from := [{}, {}]            # ... -> building * BINS + half hour -> [trip]

func setup() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var homes := PackedInt32Array()
	var works := PackedInt32Array()
	var shops := PackedInt32Array()
	for b in City.buildings:
		var out := Vector2(b.pos.x, b.pos.z).distance_to(City.DOWNTOWN) / 270.0
		var r := rng.randf()
		var u := OFFICE if r < 0.85 - out * 1.5 else (SHOP if r > 0.90 else HOME)
		if b.works in [Works.TOWER, Works.CORE]:
			u = OFFICE
		elif b.works in [Works.HALL, Works.TIMBER]:
			u = SHOP
		elif b.works in [Works.MILL, Works.DEPOT, Works.TERMINAL, Works.ATC, Works.HANGAR]:
			u = OFFICE
		elif b.works == Works.HOUSE:
			u = HOME
		elif b.works == Works.PRECAST or (b.works == Works.BRICK and u == OFFICE):
			u = HOME
		if b in City.banks or b == Zoo.house or b == Aquarium.hall or b in Outlet.shops:
			u = SHOP
		use.append(u)
		var size := b.floors * b.bays.x * b.bays.y
		room.append(size * (1.6 if u == HOME else 2.2))
		var i := use.size() - 1
		if b.works in [Works.SITE, Works.DECK] or b.works in Works.GEARS:      # nobody lives or works there
			continue
		for k in maxi(size / 9, 1):      # large ones come up more often
			(homes if u == HOME else (works if u == OFFICE else shops)).append(i)
	for d in 2:
		for i in City.buildings.size():
			var a := PackedFloat32Array()
			a.resize(BINS)
			_awake[d].append(a)
		for k in BINS:
			_trips[d].append([])
	for n in PEOPLE:
		var home := homes[rng.randi() % homes.size()]
		var kind := rng.randf()
		var work := works[rng.randi() % works.size()] if rng.randf() < 0.82 else shops[rng.randi() % shops.size()]
		var up := rng.randfn(6.6, 0.55)
		var bed := rng.randfn(23.0, 0.9)
		# a working day
		if kind < 0.68:          # nine to five
			var go := up + rng.randf_range(0.7, 1.4)
			var back := rng.randfn(17.9, 0.8) + (rng.randf_range(1.0, 4.0) if rng.randf() < 0.15 else 0.0)
			_stay(0, home, up, go)
			_go(0, home, work, go, rng)
			_stay(0, work, go + 0.3, back)
			if rng.randf() < 0.4:      # out for lunch
				var s := _close_shop(work, shops, rng)
				_go(0, work, s, rng.randfn(12.2, 0.25), rng, true)
				_go(0, s, work, rng.randfn(13.0, 0.25), rng, true)
			if rng.randf() < 0.3:      # shopping or dinner on the way home
				var s := shops[rng.randi() % shops.size()]
				var late := back + rng.randf_range(0.8, 2.6)
				_go(0, work, s, back, rng)
				_stay(0, s, back + 0.2, late)
				_go(0, s, home, late, rng)
				_stay(0, home, late + 0.3, maxf(bed, late + 1.0))
			else:
				_go(0, work, home, back, rng)
				_stay(0, home, back + 0.3, bed)
		elif kind < 0.75:        # the night shift
			_go(0, home, work, rng.randfn(21.3, 0.4), rng)
			_stay(0, work, 21.8, 30.0)
			_go(0, work, home, rng.randfn(6.3, 0.4), rng)
			_stay(0, home, 14.5, 21.0)
		else:                    # at home, with an errand
			var s := _close_shop(home, shops, rng)
			var go := rng.randf_range(9.0, 16.5)
			_stay(0, home, up + 0.8, go)
			_go(0, home, s, go, rng, rng.randf() < 0.7)
			_stay(0, s, go, go + 1.0)
			_go(0, s, home, go + rng.randf_range(0.6, 1.6), rng, rng.randf() < 0.7)
			_stay(0, home, go + 1.3, bed - 0.6)
		# a day off: up late, out in the afternoon, some come home long after midnight
		up += rng.randf_range(1.2, 3.2)
		if rng.randf() < 0.6:
			var close := rng.randf() < 0.55
			var s := _close_shop(home, shops, rng) if close else shops[rng.randi() % shops.size()]
			var go := rng.randf_range(11.0, 19.5)
			var back := go + rng.randf_range(1.5, 5.5)
			_stay(1, home, up, go)
			_go(1, home, s, go, rng, close)
			_stay(1, s, go + 0.2, back)
			_go(1, s, home, back, rng, close)
			_stay(1, home, back + 0.3, maxf(bed + 0.8, back + 0.8))
		else:
			_stay(1, home, up, bed + 0.8)
	for d in 2:
		for how in 3:
			var f := PackedFloat32Array()
			f.resize(BINS)
			for k in BINS:
				for t: Vector3i in _trips[d][k]:
					if t.z == how:
						f[k] += 1.0
			_flow[d].append(f)
	for how in 3:
		var most := 1.0
		for d in 2:
			for v in _flow[d][how]:
				most = maxf(most, v)
		for d in 2:
			for k in BINS:
				_flow[d][how][k] /= most
		_peak[how] = most
	for d in 2:
		for k in BINS:
			for t: Vector3i in _trips[d][k]:
				var key := t.x * BINS + k
				if not _from[d].has(key):
					_from[d][key] = []
				_from[d][key].append(t)

func _stay(d: int, b: int, from: float, to: float) -> void:
	for k in range(floori(from * 2.0), floori(to * 2.0) + 1):
		_awake[d][b][posmod(k, BINS)] += 1.0

func _go(d: int, from: int, to: int, at: float, rng: RandomNumberGenerator, near := false) -> void:
	if from == to:
		return
	var a := City.buildings[from].pos
	var b := City.buildings[to].pos
	var far := absf(a.x - b.x) + absf(a.z - b.z)
	var how := WALK
	if not near and far > 150.0:
		var line := absf(absf(a.x) - Railway.X) < 75.0 and absf(absf(b.x) - Railway.X) < 75.0
		how = RAIL if line and rng.randf() < 0.65 else CAR
	_trips[d][posmod(floori(at * 2.0), BINS)].append(Vector3i(from, to, how))

static func _close_shop(b: int, shops: PackedInt32Array, rng: RandomNumberGenerator) -> int:
	var at := City.buildings[b].pos
	var best := shops[0]
	var d := INF
	for i in 5:
		var s := shops[rng.randi() % shops.size()]
		if City.buildings[s].pos.distance_squared_to(at) < d:
			d = City.buildings[s].pos.distance_squared_to(at)
			best = s
	return best

# ---------------------------------------------------------------- now

func _physics_process(dt: float) -> void:
	hour += dt * speed / HOUR
	if hour >= 24.0:
		hour -= 24.0
		day = (day + 1) % 7

func off() -> int:
	return 1 if day >= 5 else 0

static func _between(a: PackedFloat32Array, h: float) -> float:
	var x := h * 2.0 - 0.5
	return lerpf(a[posmod(floori(x), BINS)], a[posmod(floori(x) + 1, BINS)], fposmod(x, 1.0))

## How busy it is now compared with the busiest half hour: WALK, CAR or RAIL.
func busy(how: int) -> float:
	return _between(_flow[off()][how], hour)

## The share of a building's windows with a light on.
func lights(b: int) -> float:
	if force >= 0.0:
		return force
	if City.buildings[b].works >= Works.PIER:      # the bulbs of the funfair
		return 1.0 if fair() or hour < 0.5 else 0.0
	if City.buildings[b].works in [Works.TERMINAL, Works.ATC]:      # somebody is always there
		return 0.75 if hour >= 4.5 or hour < 0.5 or City.buildings[b].works == Works.ATC else 0.4
	var share := clampf(_between(_awake[off()][b], hour) / room[b] * (3.4 if use[b] == HOME else 1.6), 0.0, 0.92)
	return maxf(share, 0.55 if use[b] == SHOP and hour > 9.0 and hour < 22.5 else 0.015)

## Is the funfair open?
func fair() -> bool:
	return hour >= 10.0 and hour < 23.5

## How many people are about, compared with the busiest moment (0..1).
func crowd() -> float:
	return sqrt(clampf(0.75 * busy(WALK) + 0.6 * busy(RAIL) + 0.5 * busy(CAR), 0.0, 1.0))

## The same for cars: between the rush hours there are still vans, taxis and buses.
func cars() -> float:
	return maxf(sqrt(busy(CAR)), 0.3 * (1.0 - night()))

## A trip that starts at building `b` about now, or null.
func trip_from(b: int):
	var list: Array = _from[off()].get(b * BINS + int(hour * 2.0), [])
	return list.pick_random() if not list.is_empty() else null

## Any trip of this kind that starts about now, or null.
func trip(how: int):
	var list: Array = _trips[off()][int(hour * 2.0)]
	for i in 12:
		if list.is_empty():
			break
		var t: Vector3i = list.pick_random()
		if t.z == how:
			return t
	return null

## Where somebody walking at `p` may be going at this time of day: a building number, or -1.
func place_near(p: Vector3, far := 95.0) -> int:
	var list: Array = _trips[off()][int(hour * 2.0)]
	for i in 24:
		if list.is_empty():
			break
		var b := City.buildings[(list.pick_random() as Vector3i).y]
		if b.out != Vector3.ZERO and b.door.distance_to(p) < far:
			return b.seed - 1
	var near := City.buildings_near(p, 45.0).filter(func(b): return b.out != Vector3.ZERO)
	return near.pick_random().seed - 1 if not near.is_empty() else -1

## [asleep, at home and awake, at work or shopping, on the way], out of PEOPLE
func census() -> Array[int]:
	var h := 0.0
	var w := 0.0
	for b in use.size():
		var n := _between(_awake[off()][b], hour)
		if use[b] == HOME: h += n
		else: w += n
	var way: float = busy(WALK) * _peak[WALK] + busy(CAR) * _peak[CAR] + busy(RAIL) * _peak[RAIL]
	way = minf(way, PEOPLE * 0.6)
	h = minf(h, PEOPLE - way)
	w = clampf(w, 0.0, PEOPLE - way - h)
	return [int(PEOPLE - h - w - way), int(h), int(w), int(way)]

func trains_run() -> bool:
	return hour >= FIRST_TRAIN or hour < LAST_TRAIN

## 0 day .. 1 night
func night() -> float:
	return 1.0 - smoothstep(5.4, 6.9, hour) * (1.0 - smoothstep(17.9, 19.4, hour))

func label() -> String:
	return "%s %02d:%02d  %s" % [DAYS[day], int(hour), int(fposmod(hour, 1.0) * 60.0), part()]

func part() -> String:
	var what := "night"
	if hour >= 5.0 and hour < 6.6: what = "early morning"
	elif hour < 9.2 and hour >= 6.6: what = "morning rush" if off() == 0 else "quiet morning"
	elif hour < 11.5 and hour >= 6.6: what = "morning"
	elif hour < 13.6 and hour >= 6.6: what = "lunch time"
	elif hour < 16.8 and hour >= 6.6: what = "afternoon"
	elif hour < 19.2 and hour >= 6.6: what = "evening rush" if off() == 0 else "evening"
	elif hour < 23.0 and hour >= 6.6: what = "evening"
	elif hour < 5.0: what = "the city sleeps"
	return what
