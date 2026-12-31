class_name Profile
## What belongs to the player and not to one city (D01, D04): the settings, the missions done, what has been unlocked and what
## the child wears. One small text file; tests and recordings (Saves.on false) work with the plain defaults and write nothing.

const FILE := "user://player.cfg"
const SETTINGS := {"effects": 0.8, "music": 0.5, "shake": 1.0, "quality": 1, "full": false, "lang": "", "replay": true}

static var file := FILE
static var settings := SETTINGS.duplicate()
static var stars := {}           # mission -> how many (1 .. 3)
static var best := {}            # mission -> what it was measured by (shots or seconds)
static var wear := "cap"
static var seen_opening := false
static var _read := false

static func load_() -> void:
	if _read or not Saves.on:
		return
	_read = true
	var f := ConfigFile.new()
	if f.load(file) != OK and f.load(file + ".old") != OK:
		return
	for k: String in SETTINGS:
		var v = f.get_value("settings", k, SETTINGS[k])
		if typeof(v) == typeof(SETTINGS[k]) or v is float and SETTINGS[k] is int:
			settings[k] = v
	stars = _numbers(f.get_value("progress", "stars", {}))
	best = _numbers(f.get_value("progress", "best", {}))
	wear = str(f.get_value("progress", "wear", "cap"))
	seen_opening = f.get_value("progress", "opening", false) == true
	if settings.lang != "":
		Lang.zh = settings.lang == "zh"

static func _numbers(d) -> Dictionary:
	var out := {}
	if d is Dictionary:
		for k in d:
			if d[k] is int or d[k] is float: out[str(k)] = d[k]
	return out

static func save() -> void:
	if not Saves.on:
		return
	var f := ConfigFile.new()
	for k: String in settings:
		f.set_value("settings", k, settings[k])
	f.set_value("progress", "stars", stars)
	f.set_value("progress", "best", best)
	f.set_value("progress", "wear", wear)
	f.set_value("progress", "opening", seen_opening)
	if f.save(file + ".new") != OK:
		return
	if FileAccess.file_exists(file):
		DirAccess.rename_absolute(file, file + ".old")
	DirAccess.rename_absolute(file + ".new", file)

static func total() -> int:
	return stars.values().reduce(func(n, s): return n + int(s), 0)

## Three stars stay three stars. True: better than ever.
static func won(id: String, n: int, by: float) -> bool:
	var better: bool = not best.has(id) or by < best[id]
	if better:
		best[id] = by
	stars[id] = maxi(int(stars.get(id, 0)), n)
	save()
	return better

## For tests: as on the first day.
static func forget() -> void:
	settings = SETTINGS.duplicate()
	stars = {}
	best = {}
	wear = "cap"
	seen_opening = false
	_read = false
