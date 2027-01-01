extends SceneTree
## Nothing stays up in the air: what loses its footing comes down, also after it had come to rest.
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_fall.gd -- --part=1
## 1 single buildings on a plain · 2 and 3 the lower half blown out of the buildings of the city
var fails := 0
var c: Node

func check(what: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, info])
	if not ok: fails += 1

func secs(s: float) -> void:
	for i in int(s * 60): await physics_frame

func _initialize() -> void:
	create_timer(1700.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(3)
	var args := OS.get_cmdline_user_args()
	if "--part=2" in args: await city(1, 2)
	elif "--part=3" in args: await city(4, 1)
	else: await plain()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)

## Groups of blocks at rest that nothing holds up: [[pieces], ...]
static func hanging(s: Structure) -> Array:
	var space := s.get_world_3d().direct_space_state
	var near := {}
	var held := {}
	var todo: Array = []
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = 0xFFFFFFFF
	for p in s.pieces:
		if not is_instance_valid(p) or p.collision_layer == 0: continue
		if p.released and not p.freeze and not p.sleeping:
			held[p] = true; todo.append(p); continue      # still moving: no verdict
		near[p] = []
		var cs: CollisionShape3D = p.get_child(0)
		var b := BoxShape3D.new()
		b.size = (cs.shape as BoxShape3D).size + Vector3.ONE * 0.24
		q.shape = b
		q.transform = cs.global_transform
		q.exclude = [p.get_rid()]
		for h in space.intersect_shape(q, 32):
			var o: Object = h.collider
			if o is Piece and o.structure == s: near[p].append(o)
			elif not held.has(p): held[p] = true; todo.append(p)
		for l in p.links:
			if not l.broken and l.b == null and not held.has(p): held[p] = true; todo.append(p)
			elif not l.broken and l.b != null: near[p].append(l.other(p))
	var back := {}
	for p in near:
		for o in near[p]:
			if not back.has(o): back[o] = []
			back[o].append(p)
	while not todo.is_empty():
		var p = todo.pop_back()
		for o in near.get(p, []) + back.get(p, []):
			if near.has(o) and not held.has(o): held[o] = true; todo.append(o)
	var out := []
	var seen := {}
	for p in near:
		if held.has(p) or seen.has(p): continue
		var g := [p]; seen[p] = true
		var i := 0
		while i < g.size():
			for o in near[g[i]] + back.get(g[i], []):
				if near.has(o) and not seen.has(o) and not held.has(o): seen[o] = true; g.append(o)
			i += 1
		out.append(g)
	return out

func put(kind: int, d: Array) -> Structure:
	var s := Structure.new()
	s.works = kind
	s.bays_x = d[0]; s.bays_z = d[1]; s.floors = d[2]; s.bay = d[3]; s.storey = d[4]
	s.home_seed = 1
	s.use = CityLife.HOME
	root.add_child(s)
	return s

func cut(p: Piece) -> void:
	for l in p.links: p.structure._break(l)

func plain() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(600, 2, 600)
	cs.position.y = -1
	ground.add_child(cs)
	root.add_child(ground)
	await process_frame
	# rubble that is carted away from under what came to rest on it
	for kind: int in [Works.RC, Works.STEEL]:
		var s := put(kind, [4, 3, 6, 3.0, 3.0])
		await secs(0.2)
		for p: Piece in s.columns_by_storey[0]: cut(p)
		await secs(14.0)
		var high: Array = s.pieces.filter(func(p): return p.released and p.global_position.y > 2.5)
		var taken := 0
		for p in s.pieces:
			if p.released and p.global_position.y < 2.0:
				p.freeze = true
				p.visible = false
				p.collision_layer = 0
				p.collision_mask = 0
				taken += 1
		check("%s: there is a heap, and its foot is taken away" % Works.NAMES[kind], high.size() > 5 and taken > 5, "%d above, %d taken" % [high.size(), taken])
		await secs(16.0)
		var up := hanging(s)
		check("%s: what lay on top comes down" % Works.NAMES[kind], up.is_empty(), "%d groups in the air" % up.size())
		s.queue_free()
		await secs(0.2)
	# scaffolding does not hold up a building
	var s := put(Works.SITE, [4, 3, 8, 3.4, 3.3])
	await secs(0.2)
	for p: Piece in s.columns_by_storey[1] + s.columns_by_storey[2]:
		if not p.part.apart: cut(p)
	await secs(14.0)
	var left: int = s.pieces.filter(func(p): return not p.released and p.level > 2 and p.kind == Structure.SLAB and not p.part.apart).size()
	check("site: the upper floors do not hang from the scaffold", left == 0, "%d left" % left)
	check("site: nothing in the air", hanging(s).is_empty())

func city(sd: int, turns: int) -> void:
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	for i in 8: await physics_frame
	c.response.enabled = false
	seed(sd)
	var by := {}
	for b in City.buildings:
		if not by.has(b.works): by[b.works] = []
		by[b.works].append(b)
	for k in by:
		var found := []
		var hurt := 0
		for t in mini(turns, by[k].size()):
			var b: City.Building = by[k][(sd * 7 + t * 13) % by[k].size()]
			var out := b.out if b.out != Vector3.ZERO else Vector3.FORWARD
			var half: float = absf(out.x) * b.size().x * 0.5 + absf(out.z) * b.size().z * 0.5
			var s: Structure = c.buildings.promote(b)
			await secs(0.3)
			for w in [[Arsenal.BIG, 1.5, 0.2], [Arsenal.MISSILE, 0.0, b.size().y * 0.3], [Arsenal.BIG, -half, 0.2]]:
				c.arsenal.fire(w[0], b.pos + out * (half + w[1]) + Vector3(0, w[2], 0), out, -out)
				await secs(3.0)
				while c.terrain.busy() or c.reacting > 0 or not c.arsenal.falling.is_empty(): await physics_frame
				await secs(8.0)
				for i in 3:          # it may have come to rest just now: then it is found a moment later
					if hanging(s).is_empty(): break
					await secs(4.0)
				for g in hanging(s): found.append([g.size(), g[0].global_position.round()])
			hurt += s.broken_count
		check("%s: its lower half is gone and nothing hangs in the air" % Works.NAMES[k], found.is_empty() and hurt > 0, "%d joints broken %s" % [hurt, found])
