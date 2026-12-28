extends SceneTree
## Houses go up piece by piece, hung on a crane, and can be blown up half built (C35).
##   godot --headless --path . --script res://tests/test_build.gd -- --part=1
var fails := 0
var c: Node
var r: Response

func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok: fails += 1

func _initialize() -> void:
	create_timer(420.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	var part := "1"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.trim_prefix("--part=")
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	r = c.response
	for i in 8: await physics_frame
	if part == "1": await whole([Works.RC, Works.STEEL, Works.BRICK])
	elif part == "4": await whole([Works.CORE, Works.TIMBER])
	elif part == "2": await half(Works.STEEL)
	else: await half(Works.RC)
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func pick(how: int) -> City.Building:
	var best: City.Building
	for b in City.buildings:
		if b.works == how and b.out != Vector3.ZERO and b.floors >= (1 if how == Works.TIMBER else 3) and (best == null or b.floors < best.floors):
			best = b
	return best

## Breaks it and has it built again at once.
func site(b: City.Building) -> Repair.Site:
	var s: Structure = c.buildings.promote(b)
	for i in 3: await physics_frame
	s.explode(b.pos + Vector3(0, 2, 0), 5000.0, 9.0)
	for i in 30: await physics_frame
	r.repair._start(b)
	for q in r.repair.sites:
		if q.b == b: return q
	return null

func whole(kinds: Array) -> void:
	for how in kinds:
		var name: String = Works.NAMES[how] if "NAMES" in Works else str(how)
		var b := pick(how)
		if b == null:
			print("none of kind ", how)
			continue
		var q: Repair.Site = await site(b)
		check("%s: a site is opened" % name, q != null and q.asm != null)
		if q == null or q.asm == null: continue
		var a := q.asm
		var total := a.s.pieces.size()
		var t0: float = c.t
		var level := 0
		var order := true
		var hung := 0
		var far := 0.0
		var stray := 0
		var through := 0
		var roof := 0.0
		var last := -1
		while is_instance_valid(a) and not a.done and c.t - t0 < 400.0:
			await physics_frame
			if not is_instance_valid(a) or a.i >= a.lifts.size(): break
			var l := a.lifts[a.i]
			if a.i != last:
				last = a.i
				if not l.pieces[0].role in [Works.SKIN, Works.GEAR]:
					if l.level < level: order = false
					level = l.level
				for p in l.pieces:
					if p.visible and a.t == 0.0 and a._away.has(p): stray += 1
			if a.t == 0.0:
				roof = 0.0
				for p in a.s.pieces:
					if p.kind == Structure.SLAB and not a._away.has(p): roof = maxf(roof, p.global_position.y)
			var h: Vector3 = a._hook.global_position
			if h.y < roof - 0.5 and b.rect(-0.3).has_point(Vector2(h.x, h.z)): through += 1
			if not l.pour and a.t > 0.2 and a.t < 0.45:
				hung += 1
				for p in l.pieces: far = maxf(far, p.global_position.distance_to(a._hook.global_position) - p.half.length())
		var took: float = c.t - t0
		check("%s: from the bottom to the top" % name, order and level >= b.floors - 2, "to storey %d" % level)
		check("%s: every load hangs on the hook" % name, hung > 50 and far < 7.0, "%d ticks, at most %.1f m away" % [hung, far])
		check("%s: no piece in the air before its turn" % name, stray == 0, "%d" % stray)
		check("%s: the hook never goes through a floor" % name, through == 0, "%d ticks" % through)
		check("%s: finished in good time" % name, took < 240.0, "%d pieces, %d loads, %.0f s" % [total, last + 1, took])
		for i in 60 * 20:
			await physics_frame
			if not c.buildings.site.has(b): break
		check("%s: and it is a house again" % name, not c.buildings.site.has(b) and not c.buildings.real.has(b) and not is_instance_valid(a))

func half(which: int) -> void:
	for how in [which]:
		var b := pick(how)
		var q: Repair.Site = await site(b)
		var a := q.asm
		var total := a.s.pieces.size()
		while is_instance_valid(a) and a.share() < 0.5: await physics_frame
		var there := total - a._away.size()
		var top := 0.0
		for p in a.s.pieces:
			if not a._away.has(p): top = maxf(top, p.global_position.y)
		c.detonate(b.pos + b.out * (b.size().length() * 0.3), 6.0)
		for i in 5: await physics_frame
		var s: Structure = c.buildings.real.get(b)
		check("%d: the half-built house is a real one now" % how, s != null and s.pieces.size() <= there and s.pieces.size() > 0, "%d of %d pieces were there" % [there, total])
		check("%d: nobody builds there any more" % how, not c.buildings.site.has(b) and not r.repair.sites.any(func(x): return x.b == b))
		if s == null: continue
		for i in 60 * 8: await physics_frame
		var loose := s.pieces.filter(func(p): return is_instance_valid(p) and p.released).size()
		check("%d: it comes down" % how, loose > 5 or s.pieces.size() < there * 0.8, "%d pieces fell, it was %.0f m high" % [loose, top])
		var again := false
		c.city.speed = 4.0
		var t0: float = c.t
		var said := ""
		for i in 60 * 400:
			await physics_frame
			if i % 60 == 0:
				var now := str(r.list.map(func(n): return [n.phase, n.step, n.buildings.size()]))
				if now != said:
					said = now
					print("%.0f s  %s  sites %d" % [c.t - t0, now, r.repair.sites.size()])
			if i % 3600 == 3599 and not r.list.is_empty() and r.list[0].phase == Response.RESCUE:
				var n: Response.Incident = r.list[0]
				print("  still rescuing at %.0f: burning %d missing %d hurt %d stuck %d quiet %.0f age %.0f hopeless %.0f there %s | %s" % [c.t - t0, r.fires.near(n.at, Response.RADIUS).size(), n.missing, r.hurt(n).size(), r._stuck(n).size(), n.quiet, n.age, n.hopeless, n.there, n.units.map(func(u): return "%s %d (%.0f,%.0f) v%.1f st%.0f asked%d %s" % [u.kind, u.state, u.pos.x, u.pos.z, u.v, u.stuck, u.asked, u.why])])
				print("  at ", n.at, " fires ", r.fires.near(n.at, Response.RADIUS).map(func(q): return q.at if "at" in q else q))
			if c.buildings.site.has(b): again = true
			if again and not c.buildings.site.has(b): break
		check("%d: the builders come back and finish it" % how, again and not c.buildings.site.has(b) and (not c.buildings.real.has(b) or Buildings.unhurt(c.buildings.real[b])))
