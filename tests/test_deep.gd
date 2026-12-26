extends SceneTree
## Bombs on the same spot, again and again: the hole gets deeper and wider, down to the lava, and what stood around it goes in.
##   godot --headless --path . --script res://tests/test_deep.gd
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func bottom(c: Node, p: Vector3) -> float:
	var y := 2.0
	while y > -70.0 and not c.terrain.solid_at(Vector3(p.x, y, p.z)):
		y -= 1.0
	return y

func width(c: Node, p: Vector3) -> float:
	var w := 0.0
	while w < 60.0 and not c.terrain.solid_at(Vector3(p.x + w, -1.0, p.z)):
		w += 1.0
	return w

func _initialize() -> void:
	create_timer(250.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	change_scene_to_file("res://crossing.tscn")
	while current_scene == null or not current_scene.is_node_ready(): await process_frame
	var c := current_scene
	for i in 8: await physics_frame
	c.response.enabled = false
	var at := Vector3(100, 0, 0)
	var deep := [0.0]
	var worst := 0.0
	var wide: float
	for i in 14:
		c.detonate(Vector3(at.x, bottom(c, at) + 0.5, at.z), 7.0)
		for k in 100: await physics_frame
		while c.terrain.busy() or c.reacting > 0: await physics_frame
		worst = maxf(worst, c.terrain.last_job_ms)
		deep.append(bottom(c, at))
		if i == 1: wide = width(c, at)
	print("      ", deep.map(func(d): return int(d)), "  width %.0f -> %.0f  slowest job %.0f ms  apply %.1f ms" % [wide, width(c, at), worst, c.terrain.last_apply_ms])
	var steady := true
	for i in range(1, 8):
		steady = steady and deep[i] < deep[i - 1] - 1.5
	check("every bomb digs further down", steady)
	check("past the metro, into the rock and to the lava", deep[-1] <= DigTerrain.Y0 + 3 and c._lavas.size() == 1, str(deep[-1]))
	check("the hole gets wider as the sides slide in", width(c, at) > wide + 3.0)
	check("never through the bottom of the world", c.terrain.solid_at(Vector3(at.x, DigTerrain.Y0, at.z)))
	for i in 240: await physics_frame
	var lost: int = c.blast_fx.chunks.filter(func(b): return is_instance_valid(b) and b.global_position.y < DigTerrain.Y0 - 3).size()
	check("nothing falls out of the world", lost == 0, str(lost))
	c.terrain.fill(at, 60.0, 0.0)
	while c.terrain.busy(): await process_frame
	await physics_frame
	check("the hole can be filled up again", c.terrain.solid_at(at + Vector3(0, -1, 0)) and c.terrain.solid_at(at + Vector3(0, -40, 0)))
	print("%s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)
