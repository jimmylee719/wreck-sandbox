extends SceneTree
## The coast motorway (C36).
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_highway.gd -- --part=1
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func fresh(hour: float) -> Node:
	var c: Node = load("res://crossing.tscn").instantiate()
	c.city.hour = hour
	root.add_child(c)
	current_scene = c
	for i in 8: await physics_frame
	c.city.speed = 0.0
	return c

func _initialize() -> void:
	create_timer(300.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	seed(4)
	var args := OS.get_cmdline_user_args()
	if not "--part=2" in args: await flow()
	if current_scene: current_scene.free()
	if not "--part=1" in args: await gap()
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func flow() -> void:
	var c := await fresh(8.5)
	var h: Highway = c.highway
	for r in h.ramps:
		check("ramp %s %d joins it" % ["on" if r.on else "off", r.way], (r.pts[-1] if r.on else r.pts[0]).distance_to(Highway.at_line(r.join) + Traffic.right(Vector3(0, 0, r.way)) * Highway.OUTER) < 0.6, "%.1f m" % (r.pts[-1] if r.on else r.pts[0]).distance_to(Highway.at_line(r.join) + Traffic.right(Vector3(0, 0, r.way)) * Highway.OUTER))
	var hits := {}
	var jumps := 0
	var before := {}
	var still := 0
	var fast := 0.0
	var most := 0
	for i in 60 * 130:
		await physics_frame
		most = maxi(most, h.riders.size())
		for a in h.riders.size():
			var r := h.riders[a]
			if before.has(r) and before[r].distance_to(r.pos) > 1.0:
				jumps += 1
				print("JUMP ", r.kind, before[r], r.pos)
			before[r] = r.pos
			fast = maxf(fast, r.v)
			if i % 10 == 0:
				if r.v < 0.1: still += 1
				for b in range(a + 1, h.riders.size()):
					var o := h.riders[b]
					var rel := o.pos - r.pos
					if rel.length() < 14.0 and absf(rel.dot(Traffic.right(r.dir))) < 1.7 and absf(rel.dot(r.dir)) < r.half + o.half - 0.4 and absf(rel.y) < 2.0:
						hits["%s %s" % [r.get_instance_id(), o.get_instance_id()]] = "%s %s lat %.1f>%.1f ramp %s v %.0f / %s lat %.1f>%.1f ramp %s v %.0f rel %.1f" % [r.pos.round(), r.kind, r.lat, r.want, r.ramp != null, r.v, o.kind, o.lat, o.want, o.ramp != null, o.v, rel.dot(r.dir)]
	check("the road is busy", most > 18, "%d at once" % most)
	check("cars drive the whole way", h.through > 15, "%d" % h.through)
	check("some come up from the city", h.merged > 0, "%d" % h.merged)
	check("and some leave for it", h.left > 0, "%d" % h.left)
	check("nobody drives into another", hits.is_empty(), "%d %s" % [hits.size(), hits.values().slice(0, 5)])
	check("none of them jumps", jumps == 0, "%d" % jumps)
	check("they are fast, and it flows", fast > 18.0 and still < 400, "%.0f m/s, %d standing" % [fast, still])

func gap() -> void:
	var c := await fresh(12.0)
	var h: Highway = c.highway
	for i in 60 * 20: await physics_frame
	c.detonate(Vector3(312, 1, 30), 6.0)
	for i in 90: await physics_frame
	var broken := h.spans.filter(func(s): return s.broken > 0.0)
	check("a bomb takes a piece out", broken.size() >= 1 and broken.size() < 6, "%d" % broken.size())
	var over := 0
	for i in 60 * 34:
		await physics_frame
		for r in h.riders:
			if h._on_hole(r) and r.ramp == null: over += 1
	check("nobody drives over the gap", over == 0, "%d" % over)
	check("they wait in front of it", h.riders.any(func(r): return r.v < 0.5 and r.ramp == null), "%d %s" % [h.riders.size(), h.riders.map(func(r): return [int(r.s), int(r.way), snappedf(r.v, 0.1), int(minf(r.gap, 999.0))])])
	for s in broken: s.broken = 238.0
	for i in 60 * (8 + 9 * broken.size()): await physics_frame
	check("it is put back", h.spans.all(func(s): return s.broken == 0.0), "%d" % h.mended)
	var t := h.through
	for i in 60 * 35: await physics_frame
	check("and the traffic flows again", h.through > t, "%d" % (h.through - t))
