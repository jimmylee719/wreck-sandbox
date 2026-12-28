extends SceneTree
## A street is repaired with real machines, in the real order (C35).
##   godot --headless --path . --script res://tests/test_roads.gd -- --part=1
var fails := 0
var c: Node
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok: fails += 1

func _initialize() -> void:
	create_timer(450.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	for i in 8: await physics_frame
	c.city.speed = 4.0
	c.target = Vector3(68, 0, 30)
	c.detonate(Vector3(68, 0, 30), 7.0)
	var r: Response = c.response
	var kinds := {}
	var steps := []
	var moved := {}
	var was := {}
	var jump := 0.0
	var trace := []
	var who := ""
	var inside := 0
	var tips := 0
	var spot := ""
	var where := {}
	var p: Roadworks.Patch
	var order := true
	var most := {"pressed": 0, "paved": 0, "rolled": 0}
	var step := -1
	for i in 60 * 420:
		await physics_frame
		if r.list.is_empty():
			if c.t > 30.0: break
			continue
		var n: Response.Incident = r.list[0]
		if n.phase != Response.REPAIR: continue
		if n.step != step:
			step = n.step
			steps.append("%d@%.0f" % [step, c.t])
		if i % 120 == 0 and n.step in [2, 4] and r.repair._jobs.has(n):
			var j: Dictionary = r.repair._jobs[n]
			trace.append("%.0f step %d layer %d tips %d push %s round %.1f late %.0f wait %.0f | %s" % [c.t, n.step, j.layer, j.get("tips", 0), j.get("push", "-"), j.get("round", 0.0), j.get("late", 0.0), n.wait, n.units.filter(func(u): return u.plant != null or u.kind in ["dumper", "digger"]).map(func(u): return "%s %d (%.0f,%.0f) st%.0f g%.0f b%.0f" % [u.kind, u.state, u.pos.x, u.pos.z, u.stuck, u.give, u.bend_for])])
		if r.repair._jobs.has(n): tips = maxi(tips, r.repair._jobs[n].get("tips", 0))
		for u in n.units:
			if u.kind == "dozer" and spot == "" and u.state == Squad.STAND: spot = "%s at step %d" % [u.pos.round(), n.step]
			if u.plant and u.state == Squad.STAND:
				kinds[u.kind] = true
				if was.has(u):
					var d: float = was[u].distance_to(u.pos)
					moved[u.kind] = moved.get(u.kind, 0.0) + d
					if d > jump:
						jump = d
						if d > 0.6: print("  JUMP %.2f %s state %d %s from %s dir %s trail %d s %.1f of %.1f off %s give %.1f bend %.1f" % [d, u.kind, u.state, u.pos, was.get(u), u.dir, u.trail.size(), u.s, u.way[-1] if u.way.size() else 0.0, u.off, u.give, u.bend_for])
						who = u.kind
				was[u] = u.pos
				if City.building_at(u.pos.x, u.pos.z, 0.3) != null:
					inside += 1
					where[u.kind] = "%s step %d" % [u.pos.round(), step]
		if r.repair._jobs.has(n) and r.repair._jobs[n].patch:
			p = r.repair._jobs[n].patch
			for k in p.lo.size():
				if p.paved[k] > p.pressed[k] + 0.6 or p.rolled[k] > p.paved[k] + 0.6:
					if order: print("order: strip %d  %.1f %.1f %.1f  to %.1f" % [k, p.pressed[k], p.paved[k], p.rolled[k], p.hi[k]])
					order = false
				most.pressed = maxi(most.pressed, k + 1 if p.pressed[k] >= p.hi[k] else 0)
				most.paved = maxi(most.paved, k + 1 if p.paved[k] >= p.hi[k] else 0)
				most.rolled = maxi(most.rolled, k + 1 if p.rolled[k] >= p.hi[k] else 0)
	if tips < 3 or most.rolled < 4: print("\n".join(trace))
	print("tips ", tips, "  dozer ", spot)
	print("steps ", steps, "  moved ", moved)
	check("all the machines came", ["digger", "dozer", "roller", "paver", "marker"].all(func(k): return kinds.has(k)), str(kinds.keys()))
	check("each of them did something", ["dozer", "roller", "paver", "marker"].all(func(k): return moved.get(k, 0.0) > 15.0), str(moved))
	check("the dozer pushes the earth in", tips >= 3, "%d times" % tips)
	check("none of them jumps", jump < 0.6, "%.2f m in a tick, %s" % [jump, who])
	check("none stands in a house", inside == 0, "%d %s" % [inside, where])
	check("the street was laid strip by strip", p != null and most.paved == p.lo.size() and most.rolled == p.lo.size(), "%s of %d" % [most, p.lo.size() if p else 0])
	check("stone before asphalt before the roller", order)
	check("then it is open again", r.list.is_empty() and r.repair.roads.get_child_count() == 0)
	check("and everybody has gone home", c.response.squad.units.all(func(u): return u.job == null))
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)
