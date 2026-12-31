class_name Saves
## The city on disk (D01). What is kept is what a player has done to the place: the ground, what still stands of each house,
## torn pipes and cables, lamps and trees that are down, the sites where the works are busy, and the clock. People and
## vehicles are not kept: they come back by themselves, wherever the clock says they are at that hour. Rubble is swept up.
##   take(scene) -> Dictionary, before(scene, d) while the scene is being set up, put(scene, d) when it stands.

const DIR := "user://cities/"
const MAGIC := 0x4b525731        # "1WRK"
const VERSION := 1
const AUTO := "auto"             # the slot the game looks after by itself
const LAST := "last"             # the city before the one that was begun anew

static var on := false           # a player is playing: tests and recordings neither load nor save anything of the player's
static var fresh := true         # the game has just been started
static var straight := false     # the next city begins without the title
static var pending := {}         # the city the scene shall come up with
static var dir := DIR
static var _task := -1

## Is somebody playing? Asked once, when the game starts.
static func begin() -> void:
	if not fresh:
		return
	fresh = false
	if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().is_empty():
		on = true
	Profile.load_()
	if on and pending.is_empty():
		pending = read(AUTO)

# ---------------------------------------------------------------- files

static func path(slot: String) -> String:
	return dir + slot.validate_filename() + ".city"

static func has(slot: String) -> bool:
	return FileAccess.file_exists(path(slot)) or FileAccess.file_exists(path(slot) + ".old")

## The picture of the city is written beside the old one and only then takes its place: a game that is cut off while it
## saves leaves the old one whole.
static func write(slot: String, d: Dictionary, wait := false) -> void:
	settle()
	DirAccess.make_dir_recursive_absolute(dir)
	_task = WorkerThreadPool.add_task(_write.bind(path(slot), d), false, "save")
	if wait:
		settle()

static func settle() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

static func idle() -> bool:
	return _task == -1 or WorkerThreadPool.is_task_completed(_task)

static func pack(d: Dictionary) -> PackedByteArray:
	var raw := var_to_bytes(d)
	var f := StreamPeerBuffer.new()
	f.put_u32(MAGIC)
	f.put_u32(VERSION)
	f.put_u32(raw.size())
	f.put_data(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return f.data_array

## {} when it is no city, or a broken one. No objects are ever made from it, so a file from somebody else can do no harm.
static func unpack(b: PackedByteArray) -> Dictionary:
	if b.size() < 13 or b.decode_u32(0) != MAGIC or b.decode_u32(4) > VERSION or b.decode_u32(8) > 400_000_000:
		return {}
	var raw := b.slice(12).decompress(b.decode_u32(8), FileAccess.COMPRESSION_ZSTD)
	if raw.size() != b.decode_u32(8):
		return {}
	var d = bytes_to_var(raw)
	return d if d is Dictionary else {}

## Is a file from somebody else what it says it is? Every number that is used as a place in a list is in that list.
static func sound(d: Dictionary) -> bool:
	for k in ["hour", "day", "speed", "seed", "bombs"]:
		if not (d.get(k) is int or d.get(k) is float): return false
	var v = d.get("view")
	if not v is Array or v.size() != 5 or not v[0] is Vector3 or not v[0].is_finite() or [1, 2, 3, 4].any(func(i): return not (v[i] is int or v[i] is float)): return false
	if not d.get("plan", {}) is Dictionary or not d.get("ground") is Dictionary: return false
	for k in d.ground:
		if typeof(k) != typeof(d.ground.keys()[0]) or not d.ground[k] is PackedFloat32Array or d.ground[k].size() != d.ground.values()[0].size(): return false
	for k in ["gas", "cable", "boxes", "scenery", "road"]:
		if not d.get(k) is PackedInt32Array: return false
	for k in ["burns", "houses", "sites", "water", "tubes", "halls", "rail", "jobs"]:
		if not d.get(k) is Array: return false
	if d.water.any(func(w): return not (w is Array and w.size() == 3 and w[0] is PackedInt32Array and w[1] is Array and w[1].all(func(q): return q is Array and q.size() == 6))): return false
	if d.tubes.any(func(t): return not (t is Array and t.all(func(q): return q is Vector2i))): return false
	if d.halls.any(func(q): return not (q is Array and q.size() == 3)): return false
	return d.burns.size() == 2 and d.rail.size() == 3 and d.houses.all(func(h): return h is Array and h.size() == 6 and h[0] is int and h[1] is PackedInt32Array and h[2] is PackedInt32Array)

static func _write(to: String, d: Dictionary) -> void:
	var f := FileAccess.open(to + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_buffer(pack(d))
	var ok := f.get_error() == OK
	f.close()
	if not ok:
		return
	if FileAccess.file_exists(to):
		DirAccess.rename_absolute(to, to + ".old")
	DirAccess.rename_absolute(to + ".new", to)

static func read(slot: String) -> Dictionary:
	settle()
	for p: String in [path(slot), path(slot) + ".old"]:
		if FileAccess.file_exists(p):
			var d := unpack(FileAccess.get_file_as_bytes(p))
			if not d.is_empty():
				return d
	return {}

## One city takes the place of another on disk (the last one, before a new one is begun).
static func copy(from: String, to: String) -> void:
	settle()
	if FileAccess.file_exists(path(from)):
		DirAccess.copy_absolute(path(from), path(to))

## [slot, when it was saved], the newest first.
static func list() -> Array:
	settle()
	var out := []
	for f in DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		if f.ends_with(".city") and f != AUTO + ".city":
			out.append([f.trim_suffix(".city"), FileAccess.get_modified_time(dir + f)])
	out.sort_custom(func(a, b): return a[1] > b[1])
	return out

static func forget(slot: String) -> void:
	settle()
	for p: String in [path(slot), path(slot) + ".old"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

# ---------------------------------------------------------------- out of the scene

static func _flat(list: Array, gone: Callable) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in list.size():
		if gone.call(list[i]):
			out.append(i)
	return out

static func take(c: Node3D) -> Dictionary:
	var d := {"hour": c.city.hour, "day": c.city.day, "speed": c.city.speed, "seed": c._seed, "bombs": c.bombs, "when": Time.get_unix_time_from_system()}
	d.plan = City.edits.duplicate(true)
	d.view = [c.target if not c.hero.on else c.hero.global_position, c.yaw, c.pitch, c.dist, c.weapon]
	d.ground = c.terrain.store.duplicate()       # the samples themselves are never changed, only replaced
	d.burns = [c.terrain._burns.duplicate(), c.terrain._marks.duplicate()]
	var houses := []
	for b: City.Building in c.buildings.real:
		var s: Structure = c.buildings.real[b]
		if Buildings.unhurt(s):
			continue
		var left := PackedInt32Array()
		var bare := PackedInt32Array()           # its window is broken
		for p in s.pieces:
			if is_instance_valid(p) and not p.released:
				left.append(p.number)
				if not p.glass and p.had_glass:
					bare.append(p.number)
		houses.append([b.seed, left, bare, s.broken_count, s.has_meta("burnt"), s.has_meta("half")])
	d.houses = houses
	d.sites = c.repair_sites()
	d.gas = _flat(c.utilities.segs, func(s): return not s.whole)
	d.cable = _flat(c.grid.segs, func(s): return not s.whole)
	d.boxes = _flat(c.grid.boxes.values(), func(b): return is_instance_valid(b) and not b.freeze)
	d.water = c.waters.map(func(w): return [_flat(w.segs, func(s): return s == null),
		w.pools.map(func(p): return [p.mesh.position, p.mesh.mesh.size, p.top, p.rate, p.floor, p.low]), w._tunnel_pool])
	d.scenery = _flat(c.scenery.items, func(i): return not i.standing())
	d.tubes = c.metro.lines.map(func(l):
		var out := []
		if l.breached:
			for i in l.rings.size():
				for part in l.rings[i].size():
					if l.rings[i][part] == null:
						out.append(Vector2i(i, part))
		return out)
	var halls := []
	for h in c.metro.halls.size():
		for g in c.metro.halls[h].groups.size():
			var q = c.metro.halls[h].groups[g]
			if q.split:
				var gone := _flat(q.parts, func(p): return p.gone)
				if not gone.is_empty():
					halls.append([h, g, gone])
	d.halls = halls
	d.rail = [_flat(c.railway.pillars, func(p): return p.body == null), _flat(c.railway.segs, func(g): return g.body == null), _flat(c.railway.stations, func(s): return s.stair == null)]
	d.road = _flat(c.highway.every_span(), func(s): return s.broken > 0.0)
	var jobs := []
	for n: Response.Incident in c.response.list:
		if n.phase != Response.DONE and not (n.holes.is_empty() and n.buildings.is_empty()):
			jobs.append([n.at, n.r, n.holes.duplicate(true), n.name, n.outside, n.buildings.map(func(b): return b.seed)])
	d.jobs = jobs
	return d

# ---------------------------------------------------------------- back into it

## What has to be known before anything stands.
static func before(c: Node3D, d: Dictionary) -> void:
	City.use(Builder.clean(d.get("plan", {})))
	c.city.hour = float(d.get("hour", 7.8))
	c.city.day = int(d.get("day", 0)) % 7
	c.city.speed = float(d.get("speed", 1.0))
	c._seed = int(d.get("seed", 0))
	var v: Array = d.get("view", [])
	if v.size() == 5:
		c.target = v[0]
		c.yaw = v[1]
		c.pitch = v[2]
		c.dist = v[3]
		c.weapon = v[4]

## Only the numbers that have a place in a list of `n`.
static func _within(list, n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in list:
		if i is int and i >= 0 and i < n:
			out.append(i)
	return out

static func put(c: Node3D, d: Dictionary) -> void:
	if not d.has("ground"):      # only a plan: everything in it is new
		return
	c.bombs = int(d.get("bombs", 0))
	c.terrain.restore(d.get("ground", {}), d.get("burns", [[], []]))
	for i in _within(d.get("scenery", []), c.scenery.items.size()):
		c.scenery.take_away(c.scenery.items[i])
	for h: Array in d.get("houses", []):
		if h[0] < 1 or h[0] > City.buildings.size():
			continue
		var b := City.buildings[int(h[0]) - 1]
		var s: Structure = c.buildings.promote(b)
		s.resume(h[1], h[2], h[3])
		if h[4]:
			s.set_meta("burnt", true)
		if h[5]:
			s.set_meta("half", true)
	for i in _within(d.get("gas", []), c.utilities.segs.size()):
		c.utilities.lose(i)
	for i in _within(d.get("cable", []), c.grid.segs.size()):
		c.grid.lose(i)
	var boxes: Array = c.grid.boxes.values()
	for i in _within(d.get("boxes", []), boxes.size()):
		if is_instance_valid(boxes[i]):
			boxes[i].freeze = false
	c.grid.refresh()
	var w: Array = d.get("water", [])
	for i in mini(w.size(), c.waters.size()):
		c.waters[i].resume(w[i])
	var t: Array = d.get("tubes", [])
	for i in mini(t.size(), c.metro.lines.size()):
		c.metro.lines[i].resume(t[i])
	c.metro.resume(d.get("halls", []))
	c.railway.resume(d.get("rail", [[], [], []]))
	c.highway.resume(_within(d.get("road", []), c.highway.every_span().size()))
	for q: Array in d.get("jobs", []):
		c.response.resume(q)
	for q: Array in d.get("sites", []):
		c.response.repair.resume(q)
	c._show_lamps()
