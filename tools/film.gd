extends SceneTree
## Directs the films of a release; nobody touches the keys. Used by record_release.sh:
##   godot --path . --write-movie out.avi --script res://tools/film.gd -- --clean --quit-after=99 --film=short
## Prints "CUT <from> <length>": the part of the recording to keep (before it, the giant is still on its way).
## short: a giant takes the town apart (upright) · build: a house goes up, hung on a crane (upright) · wide: three shots for the store.
## To film something new, add a function here: call_up, fire and shoot are all it takes.

var c: Node
var film := "short"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--film="): film = a.trim_prefix("--film=")
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	c.city.hour = 9.5
	for i in 30: await process_frame
	match film:
		"build": await build()
		"wide": await wide()
		_: await giant()
	print("FILM %s" % JSON.stringify({"film": film, "blocks_broken": c.towers.reduce(func(n, s): return n + (s.broken_count if is_instance_valid(s) else 0), 0), "buildings_hit": c.towers.size()}))
	quit()

func cut(length: float) -> void:
	print("CUT %.3f %.3f" % [Engine.get_process_frames() / 60.0, length])

func fire(what: int, at: Vector3) -> void:
	c.use(what, c.arsenal.surface(at), Vector3.UP, Vector3(0, 0, -1))

## The camera for `secs`: [yaw, pitch (degrees), distance] glides from `a` to `b`; `what` says where it looks.
func shoot(secs: float, a: Array, b: Array, what: Callable, doing := {}) -> void:
	var n := int(secs * 60.0)
	var done := {}
	var look: Vector3 = what.call()
	for i in n:
		var k := smoothstep(0.0, 1.0, float(i) / n)
		look = look.lerp(what.call(), 0.06)
		c._chase = null
		c.yaw = deg_to_rad(lerpf(a[0], b[0], k))
		c.pitch = deg_to_rad(lerpf(a[1], b[1], k))
		c.dist = lerpf(a[2], b[2], k)
		c.target = look
		c._lift = look.y
		for t in doing:
			if i >= t * 60.0 and not done.has(t):
				done[t] = true
				doing[t].call()
		await process_frame

func awake(b: Beast, most: float) -> void:
	for i in int(most * 60.0):
		if b.seen(): return
		await process_frame

func giant() -> void:
	var b: Beast = c.bestiary.call_up(Bestiary.LAVA, Vector3(40, 0, 40))
	c.target = Vector3(40, 0, 40)
	c.dist = 170.0
	await awake(b, 20.0)
	cut(20.0)
	await shoot(20.0, [20, -22, 85], [75, -27, 105], func(): return b.middle() + Vector3(0, 6, 0),
		{9.0: func(): fire(Arsenal.MISSILE, b.middle() + Vector3(38, 0, 10)), 14.0: func(): fire(Arsenal.BIG, b.middle() + Vector3(-40, 0, 25))})

## How many houses stand between the camera and `b`, seen from `turn` degrees.
func hidden(b: City.Building, turn: float, pitch: float, far: float) -> int:
	var mid := b.pos + Vector3(0, b.floors * b.storey * 0.35, 0)
	var eye := mid + Vector3(0, 0, far).rotated(Vector3.RIGHT, deg_to_rad(pitch)).rotated(Vector3.UP, deg_to_rad(turn))
	var n := 0
	for o in City.buildings:
		if o == b or o.pos.distance_to(b.pos) > far + 40.0: continue
		for k in 24:
			var q := mid.lerp(eye, k / 24.0)
			if q.y < o.pos.y + o.floors * o.storey + 2.0 and o.rect(3.0).has_point(Vector2(q.x, q.z)):
				n += 1
				break
	return n

func build() -> void:
	var at: City.Building
	var turn := 0.0
	var least := INF
	for b in City.buildings:      # a house of middling height that nothing stands in front of
		if not b.works in [Works.STEEL, Works.RC] or b.floors < 5 or b.floors > 10 or b.out == Vector3.ZERO: continue
		for y in range(0, 360, 15):
			var far := b.floors * b.storey * 1.5 + 45.0
			var n := 0.0
			for d in [-20, -10, 0, 10, 20]: n += hidden(b, y + d, -24.0, far)
			n += b.pos.length() * 0.0005 - b.floors * 0.05
			if n < least:
				least = n
				at = b
				turn = y
	var high: float = at.floors * at.storey
	c.target = at.pos
	c.dist = 90.0
	for i in 30: await process_frame
	c.response.repair.resume([City.buildings.find(at) + 1, 0])
	c.city.speed = 12.0
	cut(20.0)
	await shoot(20.0, [turn - 20, -22, high * 1.4 + 40], [turn + 20, -26, high * 1.5 + 50], func(): return at.pos + Vector3(0, high * 0.5, 0))
	print("built %.0f %%" % (100.0 * (c.response.repair.sites.back().asm.share() if not c.response.repair.sites.is_empty() else 1.0)))

func wide() -> void:
	var b: Beast = c.bestiary.call_up(Bestiary.LAVA, Vector3(-60, 0, -60))
	c.target = Vector3(70, 0, 60)
	c.dist = 300.0
	await awake(b, 20.0)
	cut(30.0)
	await shoot(10.0, [35, -20, 190], [15, -17, 130], func(): return Vector3(95, 12, 30),
		{0.5: func(): fire(Arsenal.RAID, Vector3(95, 0, 30)), 1.5: func(): fire(Arsenal.MISSILE, Vector3(100, 0, 35)), 4.0: func(): fire(Arsenal.BIG, Vector3(90, 0, 40))})
	await shoot(11.0, [-30, -24, 90], [15, -26, 110], func(): return b.middle() + Vector3(0, 6, 0))
	await shoot(9.0, [60, -22, 150], [40, -19, 115], func(): return Vector3(0, 12, 170), {1.0: func(): fire(Arsenal.HOLE, Vector3(10, 0, 170)), 5.5: func(): fire(Arsenal.BIG, Vector3(-20, 0, 190))})
