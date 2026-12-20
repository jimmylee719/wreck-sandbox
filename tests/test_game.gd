extends SceneTree
## Game-level checks: crane ball, let go, TNT, reset.  godot --headless --path . --script res://tests/test_game.gd
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok:
		fails += 1

func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	for i in 30: await physics_frame
	var main: Node = current_scene
	check("crane holds a ball", main.crane.ball != null and main.crane.ball.attached)
	var b: WreckBall = main.crane.ball
	var rope_ok := absf(b.global_position.distance_to(main.crane.hook_position()) - main.crane.rope) < 0.2
	check("ball hangs at rope length", rope_ok, "d=%.2f rope=%.2f" % [b.global_position.distance_to(main.crane.hook_position()), main.crane.rope])
	main.release_or_new_ball()
	check("space lets go", not b.attached and main.crane.ball == null)
	main.release_or_new_ball()
	check("space again gives a new ball", main.crane.ball != null)
	var s: Structure = main.structures[0]
	main.detonate(s.to_global(s.columns_by_storey[0][0].position), 2600.0, 3.2)
	for i in 20: await physics_frame
	check("TNT breaks links", s.broken_count > 0, "broken=%d" % s.broken_count)
	main.reset()
	for i in 10: await physics_frame
	var m2: Node = current_scene
	check("reset rebuilds the building", m2 != main and m2.structures[0].broken_count == 0 and m2.structures[0].pieces.size() == 266)
	quit(1 if fails > 0 else 0)
