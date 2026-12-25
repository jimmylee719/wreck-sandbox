extends SceneTree
## Every kind of construction (C22) stands by itself and comes down in its own way.
##   godot --headless --path . --script res://tests/test_works.gd
## Three parts that can run side by side: add `-- --part=1`, `2` or `3`.

const SIZE := {Works.CORE: [3, 3, 12, 3.0, 3.0], Works.TOWER: [3, 3, 13, 5.0, 7.2], Works.STEEL: [4, 3, 9, 3.0, 3.0], Works.BRICK: [4, 3, 3, 3.0, 3.2],
	Works.PRECAST: [4, 3, 8, 3.0, 3.0], Works.HALL: [4, 6, 1, 6.0, 8.6], Works.TIMBER: [5, 4, 1, 3.6, 5.4], Works.SITE: [4, 3, 8, 3.4, 3.3], Works.DECK: [3, 3, 4, 3.0, 3.0]}
var fails := 0
var ground: StaticBody3D

func check(what: String, ok: bool, note := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", what, "   (%s)" % note if note else ""])
	if not ok: fails += 1

func put(kind: int, at := Vector3.ZERO) -> Structure:
	var d: Array = SIZE[kind]
	var s := Structure.new()
	s.works = kind
	s.bays_x = d[0]; s.bays_z = d[1]; s.floors = d[2]; s.bay = d[3]; s.storey = d[4]
	s.home_seed = 1
	s.use = CityLife.HOME
	s.position = at
	root.add_child(s)
	return s

func wait(sec: float) -> void:
	for i in roundi(sec * 60): await physics_frame

func cut(p: Piece) -> void:
	for l in p.links: p.structure._break(l)

func up(s: Structure, ok: Callable) -> int:
	return s.pieces.filter(func(p): return not p.released and ok.call(p)).size()

func away(s: Structure) -> void:
	s.queue_free()
	await wait(0.1)

func _initialize() -> void:
	create_timer(110.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(4)
	ground = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(600, 2, 600)
	cs.shape = bs
	cs.position.y = -1
	ground.add_child(cs)
	root.add_child(ground)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var all := not (args.has("--part=1") or args.has("--part=2") or args.has("--part=3"))
	if all or "--part=1" in args: await standing()
	if all or "--part=2" in args: await frames()
	if all or "--part=3" in args: await walls()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)

func standing() -> void:
	var list := {}
	for k: int in SIZE:
		list[k] = put(k, Vector3(k * 45 - 200, 0, 0))
	await wait(1.5)
	for k: int in SIZE:
		var s: Structure = list[k]
		check("%s stands by itself" % Works.NAMES[k], s.dynamic.is_empty() and s.broken_count == 0 and s.pieces.size() < 760, "blocks=%d loose=%d" % [s.pieces.size(), s.dynamic.size()])
		var least: Array = s.pieces.filter(func(p): return p.need > 0 and p.rests.size() < p.need)
		check("%s: every part has enough to stand on" % Works.NAMES[k], least.is_empty(), str(least.slice(0, 3).map(func(p): return [p.level, p.position])))
		var mesh := Works.baked_mesh(Works.bake(s.plan))
		var real := AABB()
		for p in s.pieces:
			var a: AABB = p.transform * p.get_child(1).mesh.get_aabb()
			real = a if real.size == Vector3.ZERO else real.merge(a)
		var far := mesh.get_aabb()
		check("%s looks the same from afar" % Works.NAMES[k], absf(far.end.y - real.end.y) < 0.1 and absf(far.size.x - real.size.x) < 3.0, "%.1f / %.1f m, corners=%d" % [far.end.y, real.end.y, mesh.surface_get_array_len(0)])
		s.look(true)
		var bare := s.pieces.filter(func(p): return not p.visible).size()
		s.look(false)
		check("%s can be looked into" % Works.NAMES[k], (bare > 0 or k == Works.DECK) and s.pieces.all(func(p): return p.visible), "%d parts taken off" % bare)
		var rooms := s.pieces.filter(func(p): return p.room >= 0).size()
		check("%s has rooms where people live or work" % Works.NAMES[k], (rooms > 4) == (k in [Works.CORE, Works.TOWER, Works.STEEL, Works.BRICK, Works.PRECAST]), "%d" % rooms)

func frames() -> void:
	# glass tower: the floors come down, the core stays
	var s := put(Works.CORE)
	await wait(0.2)
	var top := s.standing_height()
	for p in s.pieces:
		if p.kind == Structure.COLUMN and p.level == 0: cut(p)
	await wait(9)
	var core := up(s, func(p): return p.part.core)
	check("core: its floors drop", up(s, func(p): return p.kind == Structure.SLAB and p.level < 11) < 6, "floors left=%d" % up(s, func(p): return p.kind == Structure.SLAB))
	check("core: the core is left standing", core >= 44 and s.standing_height() > top * 0.8, "core walls=%d of 48" % core)
	check("core: most of the glass is gone", s.windows_broken > s.window_total * 0.6, "%d of %d" % [s.windows_broken, s.window_total])
	await away(s)
	# steel: holds with one column missing, bends first when a whole side is gone
	s = put(Works.STEEL)
	await wait(0.2)
	cut(s.columns_by_storey[0][0])
	await wait(1)
	check("steel: one lost column is not the end", s.standing_height() > 20)
	for p: Piece in s.columns_by_storey[0]:
		if p.position.x < 1.0: cut(p)
	var roof: Piece = s.pieces.filter(func(p): return p.level == 8 and p.kind == Structure.SLAB)[0]
	var from := roof.position
	await wait(1.6)
	check("steel: it leans over while it still holds together", not roof.released and roof.position.distance_to(from) > 1.0, "%.1f m" % roof.position.distance_to(from))
	await wait(6)
	check("steel: then it goes", s.standing_height() < 12, "%.1f m" % s.standing_height())
	await away(s)
	# car park and building site
	s = put(Works.DECK)
	await wait(0.2)
	for p: Piece in s.columns_by_storey[1].slice(0, 12): cut(p)
	await wait(5)
	check("deck: the upper floors come down", up(s, func(p): return p.level >= 2 and p.kind == Structure.SLAB) == 0)
	await away(s)
	s = put(Works.SITE)
	await wait(0.2)
	cut(s.pieces.filter(func(p): return p.part.apart and p.kind == Structure.COLUMN)[1])
	await wait(5)
	check("site: the crane falls by itself", up(s, func(p): return p.part.apart and p.role == Works.GEAR and p.level == 8) == 0)
	check("site: the building behind it still stands", up(s, func(p): return p.kind == Structure.SLAB) > 80, "floors=%d of 96" % up(s, func(p): return p.kind == Structure.SLAB))

func walls() -> void:
	# brick: what stood on the wall falls, the house at the other end stays
	var s := put(Works.BRICK)
	await wait(0.2)
	for p in s.pieces:
		if p.level == 0 and p.role == Works.POST and p.kind == Structure.WALL and p.position.x < -5: cut(p)
	await wait(6)
	check("brick: the house loses its end", up(s, func(p): return p.kind == Structure.SLAB and p.position.x < -3.5) == 0)
	check("brick: the other end stands", up(s, func(p): return p.kind == Structure.SLAB and p.position.x > 1) > 8, "floors=%d" % up(s, func(p): return p.kind == Structure.SLAB and p.position.x > 1))
	await away(s)
	# panels: one lost panel high up takes the whole corner along
	s = put(Works.PRECAST)
	await wait(0.2)
	for p in s.pieces:
		if p.level == 5 and p.role == Works.POST and p.position.x < -5 and p.position.z < -2: cut(p)
	await wait(1.6)
	check("panels: everything above the lost one follows", up(s, func(p): return p.level >= 6 and p.role == Works.POST and p.position.x < -5 and p.position.z < -2) == 0)
	await wait(6)
	check("panels: what falls breaks the floors below", up(s, func(p): return p.level < 5 and p.kind == Structure.SLAB and p.position.x < -4 and p.position.z < -2) < 4, "left=%d of 5" % up(s, func(p): return p.level < 5 and p.kind == Structure.SLAB and p.position.x < -4 and p.position.z < -2))
	check("panels: the opposite corner stands", up(s, func(p): return p.kind == Structure.SLAB and p.position.x > 4 and p.position.z > 2) == 8)
	await away(s)
	# hall: one column takes one truss and the roof on it
	s = put(Works.HALL)
	await wait(0.2)
	cut(s.pieces.filter(func(p): return p.kind == Structure.COLUMN and p.position.x < 0)[3])
	await wait(4)
	var trusses := up(s, func(p): return p.kind == Structure.SLAB and p.mass > 7)
	check("hall: one column takes one truss along", trusses == 12, "halves left=%d of 14" % trusses)
	check("hall: the roof is open there and closed elsewhere", up(s, func(p): return p.kind == Structure.SLAB and p.mass < 7) == 16, "sheets=%d of 24" % up(s, func(p): return p.kind == Structure.SLAB and p.mass < 7))
	await away(s)
	# temple: the roof comes down in one piece
	s = put(Works.TIMBER)
	await wait(0.2)
	cut(s.pieces.filter(func(p): return p.kind == Structure.COLUMN)[8])
	await wait(1)
	check("temple: the roof does not mind one missing post", up(s, func(p): return p.level == 1 and p.kind == Structure.SLAB) == 28, "%d" % up(s, func(p): return p.level == 1 and p.kind == Structure.SLAB))
	for p in s.pieces:
		if p.kind == Structure.COLUMN: cut(p)
	await wait(1.2)
	var most := s.groups.reduce(func(m, g): return maxi(m, g.pieces.size()), 0) as int
	check("temple: the roof comes down as one", most > 20, "largest piece=%d parts" % most)
