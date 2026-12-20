extends Node3D
## Wreck Sandbox — vertical slice.
## Modes (user args after `--`):  (none) play  |  --demo  scripted showcase  |  --bench=N  perf test
## Example: godot --path . -- --bench=4 --seconds=12 --out=/tmp/bench.json

const BALL_MASS := 40.0
const HEAVY_MASS := 25.0
const MAX_FREE_BALLS := 12

var structures: Array[Structure] = []
var crane: Crane
var fx: Fx
var cam: Camera3D
var yaw := deg_to_rad(32.0)
var pitch := deg_to_rad(-20.0)
var dist := 50.0
var target := Vector3(3.0, 9.0, 0.0)
var shake := 0.0
var hud: Label
var help: Label
var help_visible := true

var mode := "play"
var t := 0.0
var _clicks: Array = []
var _free_balls: Array = []
var _puffs_frame := 0
var _orbiting := false

var bench_n := 1
var bench_seconds := 12.0
var bench_out := ""
var _bench_log: Array = []
var _bench_acc := 0.0
var _bench_frames := 0
var _bench_frame_ms := 0.0
var _bench_worst_ms := 0.0
var _bench_fired := false
var _demo_events := {}
var _shots: Array = []   # [[time, path], ...] from --shot=path@time

func _ready() -> void:
	_parse_args()
	add_child(Town.new())
	fx = Fx.new()
	add_child(fx)
	if mode == "bench":
		var side := ceili(sqrt(bench_n))
		for i in bench_n:
			var gx := i % side
			var gz := i / side
			_spawn_structure(Vector3((gx - (side - 1) * 0.5) * 26.0, 0, (gz - (side - 1) * 0.5) * 26.0))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		dist = 50.0 + side * 14.0
	else:
		_spawn_structure(Vector3.ZERO)
	crane = Crane.new()
	crane.position = Vector3(19.0, 0.0, -1.5)
	crane.luff = deg_to_rad(68.0)
	crane.rope = 12.0
	add_child(crane)
	_new_ball()
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 600.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	_build_hud()

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--demo":
			mode = "demo"
		elif a.begins_with("--bench"):
			mode = "bench"
			bench_n = int(a.get_slice("=", 1)) if "=" in a else 1
		elif a.begins_with("--seconds="):
			bench_seconds = float(a.get_slice("=", 1))
		elif a.begins_with("--shot="):
			var v := a.get_slice("=", 1)
			_shots.append([float(v.get_slice("@", 1)), v.get_slice("@", 0)])
		elif a.begins_with("--quit-after="):
			get_tree().create_timer(float(a.get_slice("=", 1)), true, false, true).timeout.connect(get_tree().quit)
		elif a.begins_with("--out="):
			bench_out = a.get_slice("=", 1)

func _spawn_structure(pos: Vector3) -> Structure:
	var s := Structure.new()
	s.position = pos
	add_child(s)
	structures.append(s)
	s.piece_released.connect(func(p: Piece):
		if _puffs_frame < 2 and randf() < 0.25:
			_puffs_frame += 1
			fx.puff(p.global_position, 0.8, 5))
	s.piece_crushed.connect(func(p: Piece):
		if _puffs_frame < 3:
			_puffs_frame += 1
			fx.puff(p.global_position, 1.6, 8)
			shake = maxf(shake, 0.35))
	return s

func _new_ball() -> void:
	var b := WreckBall.new()
	b.radius = 1.1
	b.mass = BALL_MASS
	add_child(b)
	b.global_position = crane.hook_position() - Vector3(0, crane.rope, 0)
	b.smashed.connect(_on_smash)
	crane.attach(b)

func _on_smash(point: Vector3, strength: float) -> void:
	if strength > 150.0:
		shake = maxf(shake, clampf(strength / 900.0, 0.15, 0.8))
		if _puffs_frame < 3:
			_puffs_frame += 1
			fx.puff(point, 1.2, 8)

# ---------------------------------------------------------------- tools

func release_or_new_ball() -> void:
	if crane.ball:
		var b: WreckBall = crane.ball
		crane.release()
		_track_free(b)
	else:
		_new_ball()

func _track_free(b: RigidBody3D) -> void:
	_free_balls.append(b)
	while _free_balls.size() > MAX_FREE_BALLS:
		var old = _free_balls.pop_front()
		if is_instance_valid(old):
			old.queue_free()

func throw_heavy(at: Vector3, from := Vector3.INF) -> void:
	if from == Vector3.INF:
		# launch from just below/right of the camera so the ball never fills the screen
		from = cam.global_position + (at - cam.global_position).normalized() * 9.0 - cam.global_basis.y * 2.5 + cam.global_basis.x * 2.0
	var b := WreckBall.new()
	b.radius = 0.8
	b.mass = HEAVY_MASS
	add_child(b)
	b.global_position = from
	var d := at - from
	var tt := d.length() / 40.0
	b.linear_velocity = d / tt + Vector3(0, 4.9 * tt, 0)
	b.smashed.connect(_on_smash)
	_track_free(b)

func place_tnt(at: Vector3) -> void:
	var tnt := RigidBody3D.new()
	tnt.mass = 1.0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.5, 0.7, 0.5)
	cs.shape = bs
	tnt.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("tnt", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.5, 0.7, 0.5), Color(0.85, 0.15, 0.12))
		MeshUtil.add_box(st, Vector3(0, 0.05, 0), Vector3(0.52, 0.18, 0.52), Color(0.95, 0.9, 0.8))
		MeshUtil.add_box(st, Vector3(0, 0.45, 0), Vector3(0.06, 0.25, 0.06), Color(0.2, 0.2, 0.2)))
	tnt.add_child(mi)
	add_child(tnt)
	tnt.global_position = at + Vector3(0, 0.4, 0)
	var tw := create_tween().set_loops(6)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.25, 0.1)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.1)
	get_tree().create_timer(1.2, true, true).timeout.connect(func():
		if is_instance_valid(tnt):
			var p := tnt.global_position
			tnt.queue_free()
			detonate(p, 2600.0, 3.2))

func detonate(p: Vector3, power: float, radius: float) -> void:
	for s in structures:
		s.explode(p, power, radius)
	for b in _free_balls + ([crane.ball] if crane.ball else []):
		if is_instance_valid(b):
			var off: Vector3 = b.global_position - p
			if off.length() < radius * 2.0:
				b.apply_central_impulse(off.normalized() * power * 0.02)
	fx.explosion(p, radius)
	shake = maxf(shake, 0.9)

func reset() -> void:
	get_tree().reload_current_scene()

# ---------------------------------------------------------------- input

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_R:
				reset()
			KEY_Z:
				if e.ctrl_pressed or e.meta_pressed:
					reset()
			KEY_SPACE:
				release_or_new_ball()
			KEY_H, KEY_F1:
				help_visible = not help_visible
				help.visible = help_visible
			KEY_ESCAPE:
				get_tree().quit()
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_MIDDLE or (e.button_index == MOUSE_BUTTON_LEFT and e.alt_pressed):
			_orbiting = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_clicks.append([e.position, "ball"])
		elif e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			_clicks.append([e.position, "tnt"])
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(15.0, dist * 0.92)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(160.0, dist * 1.08)
	elif e is InputEventMouseMotion and _orbiting:
		yaw -= e.relative.x * 0.005
		pitch = clampf(pitch - e.relative.y * 0.004, deg_to_rad(-75), deg_to_rad(-3))

func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

func _physics_process(dt: float) -> void:
	t += dt
	_puffs_frame = 0
	if mode == "play":
		crane.in_slew = _key(KEY_A) - _key(KEY_D)
		crane.in_luff = _key(KEY_W) - _key(KEY_S)
		crane.in_hoist = _key(KEY_E) - _key(KEY_Q)
		crane.pump = _key(KEY_SHIFT)
	elif mode == "demo":
		_demo_step()
	elif mode == "bench":
		_bench_step()
	for c in _clicks:
		var from := cam.project_ray_origin(c[0])
		var dir := cam.project_ray_normal(c[0])
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 400.0)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var at: Vector3 = hit.position if hit else from + dir * 40.0
		if c[1] == "ball":
			throw_heavy(at)
		elif hit:
			place_tnt(at)
	_clicks.clear()

func _process(dt: float) -> void:
	if mode == "play":
		yaw += (_key(KEY_LEFT) - _key(KEY_RIGHT)) * dt * 1.2
		pitch = clampf(pitch + (_key(KEY_UP) - _key(KEY_DOWN)) * dt * 0.8, deg_to_rad(-75), deg_to_rad(-3))
	elif mode == "demo":
		yaw = deg_to_rad(26.0 + t * 1.6)
	var off := Vector3(0, 0, dist).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	shake = move_toward(shake, 0.0, dt * 1.8)
	var jit := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * shake * 0.9
	cam.global_position = target + off + jit
	cam.look_at(target + jit * 0.3)
	_update_hud(dt)
	for sh in _shots:
		if t >= sh[0] and sh.size() == 2:
			sh.append(true)
			get_viewport().get_texture().get_image().save_png(sh[1])

# ---------------------------------------------------------------- HUD

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var ls := LabelSettings.new()
	ls.font_size = 26
	ls.outline_size = 8
	ls.outline_color = Color(0.1, 0.15, 0.25, 0.85)
	hud = Label.new()
	hud.label_settings = ls
	hud.position = Vector2(24, 18)
	layer.add_child(hud)
	var hs := LabelSettings.new()
	hs.font_size = 17
	hs.outline_size = 6
	hs.outline_color = Color(0.1, 0.15, 0.25, 0.8)
	help = Label.new()
	help.label_settings = hs
	help.text = "CRANE  A/D turn · W/S boom up/down · Q/E rope up/down · hold SHIFT to swing harder · SPACE let go / new ball\nMOUSE  left click throw heavy ball · right click plant TNT · middle-drag (or Alt+drag) orbit · wheel zoom · arrows orbit\nR or Ctrl+Z reset · H hide help"
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_left = 24
	help.offset_top = -86
	layer.add_child(help)
	if mode != "play":
		help.visible = false

func _update_hud(_dt: float) -> void:
	var broken := 0
	var total := 0
	var bk := [0, 0, 0]
	var tk := [0, 0, 0]
	var blocks := 0
	for s in structures:
		broken += s.broken_count
		total += s.links.size()
		blocks += s.pieces.size()
		for k in 3:
			bk[k] += s.broken_by_kind[k]
			tk[k] += s.link_total[k]
	var active := 0
	for s in structures:
		active += s.moving_count()
	hud.text = "LINKS BROKEN  %d / %d\ncolumns %d/%d   slabs %d/%d   walls %d/%d\n%d fps   %d moving bodies   %d blocks" % [
		broken, total, bk[0], tk[0], bk[1], tk[1], bk[2], tk[2],
		Engine.get_frames_per_second(), active, blocks]
	if Engine.get_write_movie_path() != "":
		hud.text = hud.text.replace("%d fps   " % Engine.get_frames_per_second(), "")

# ---------------------------------------------------------------- demo (scripted showcase for recording)

func _once(key: String, at: float) -> bool:
	if t >= at and not _demo_events.has(key):
		_demo_events[key] = true
		return true
	return false

func _demo_step() -> void:
	# swing 1: pull the boom back, then lunge it toward the building
	crane.in_luff = 0.0
	crane.in_slew = 0.0
	crane.in_hoist = 0.0
	crane.pump = 0.0
	if t < 1.0:
		crane.in_luff = 1.0
	elif t < 2.6:
		crane.in_luff = -1.0
	elif t < 3.6:
		crane.in_luff = 1.0
	elif t < 5.2:
		crane.in_luff = -1.0
		crane.in_hoist = 1.0
		crane.pump = 1.0
	elif t < 6.2:
		crane.pump = 1.0
	if _once("let_go", 6.4):
		release_or_new_ball()
	if _once("tnt", 8.6):
		var s := structures[0]
		for c in s.columns_by_storey[0]:
			if c.position.x > 1.0:
				place_tnt(s.to_global(c.position) + Vector3(0.7, -1.2, 0))
	if _once("throw1", 13.0):
		throw_heavy(Vector3(-2, 8, 0), Vector3(-30, 22, 25))
	if _once("throw2", 14.2):
		throw_heavy(Vector3(-1, 4, -1), Vector3(-28, 18, -20))
	if _once("newball", 11.0):
		release_or_new_ball()

# ---------------------------------------------------------------- bench

func _bench_step() -> void:
	if not _bench_fired and t > 1.5:
		_bench_fired = true
		for s in structures:
			for c in s.columns_by_storey[0]:
				s.explode(s.to_global(c.position), 2600.0, 2.0)
	if t > bench_seconds:
		_bench_finish()

func _bench_finish() -> void:
	set_physics_process(false)
	var total_blocks := 0
	for s in structures:
		total_blocks += s.pieces.size()
	var fps_list: Array = _bench_log.map(func(r): return r.fps)
	var res := {
		"buildings": bench_n, "blocks": total_blocks,
		"links": structures.reduce(func(a, s): return a + s.links.size(), 0),
		"min_fps": fps_list.min() if fps_list.size() else 0, "avg_fps": (fps_list.reduce(func(a, b): return a + b, 0.0) / maxf(1, fps_list.size())),
		"worst_frame_ms": _bench_worst_ms, "log": _bench_log,
		"renderer": RenderingServer.get_video_adapter_name(), "headless": DisplayServer.get_name() == "headless",
	}
	var txt := JSON.stringify(res, "  ")
	print("BENCH ", JSON.stringify({"buildings": bench_n, "blocks": total_blocks, "min_fps": res.min_fps, "avg_fps": res.avg_fps, "worst_frame_ms": _bench_worst_ms}))
	if bench_out != "":
		var f := FileAccess.open(bench_out, FileAccess.WRITE)
		f.store_string(txt)
		f.close()
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PROCESS and mode == "bench" and t > 0.5:
		var dt := get_process_delta_time()
		_bench_acc += dt
		_bench_frames += 1
		_bench_frame_ms += dt * 1000.0
		_bench_worst_ms = maxf(_bench_worst_ms, dt * 1000.0) if t > 1.0 else _bench_worst_ms
		if _bench_acc >= 0.5:
			var active := 0
			for s in structures:
				active += s.moving_count()
			_bench_log.append({"t": snappedf(t, 0.01), "fps": snappedf(_bench_frames / _bench_acc, 0.1),
				"frame_ms": snappedf(_bench_frame_ms / _bench_frames, 0.01),
				"physics_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
				"active_bodies": active})
			_bench_acc = 0.0
			_bench_frames = 0
			_bench_frame_ms = 0.0
