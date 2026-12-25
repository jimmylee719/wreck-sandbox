extends Node3D
## Wreck Sandbox — vertical slice.
## Modes (user args after `--`):  (none) play  |  --demo  scripted showcase  |  --bench=N  perf test
##   --build-demo --build-part=A02 [--build-title=...] --demo-length=19.5   town assembling (loops)
## Example: godot --path . res://main.tscn -- --bench=4 --seconds=12 --out=/tmp/bench.json

const BALL_MASS := 70.0     # crane ball: a real wrecking ball outweighs the wall it hits many times over
const HEAVY_MASS := 25.0
const MAX_FREE_BALLS := 12
const CRANE_POS := Vector3(9.0, 0.0, -22.0)   # 1.3 m clear of the parked car in front of it
const CRANE_REACH := 21.0      # crane centre -> hook, horizontal: the hook hangs abreast of the +x wall (z = -1)

var structures: Array[Structure] = []
var town: Town
var crane: Crane
var fx: Fx
var cam: Camera3D
var yaw := deg_to_rad(32.0)
var pitch := deg_to_rad(-20.0)
var dist := 50.0
var target := Vector3(3.0, 9.0, 0.0)
var trauma := 0.0             # camera shake = trauma^2, decays in real time
var shake_strength := 1.0     # K cycles 100% / 50% / 0%
var _shake_t := 0.0
var _hit_stop_id := 0
var _fov_kick := 0.0
var sfx: Sfx
var _engine: AudioStreamPlayer3D
var _ball_fast := false
var _night_to := 0.0          # N: day / night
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
var demo_len := 0.0            # >0: loopable release demo of this many seconds (ends with a rewind)
var hud_mode := "full"         # full | links
var rt := 0.0                  # real seconds since start (demo schedule; immune to hit-stop)
var _rec: Array = []           # per physics frame: [transforms, crane pose, broken counts]
var _rec_nodes: Array = []
var _rewinding := false
var vertical := false
var clean := false
var stats_out := ""
var _max_moving := 0
var _shots: Array = []   # [[time, path], ...] from --shot=path@time
var build_part := "A02"        # ROADMAP item the build recording assembles
var build_title := ""
var _stills: Array = []        # --build-stills=3,9.5=/dir   jump to these clip times, save a png each, quit
var stills_dir := ""
var _still_wait := 0
var _build: Array = []         # [[node, final global transform, start 0..1, drop height, spin axis], ...]
var _build_prev := 0.0
var _build_town := 0           # every tagged piece in the town (today's included)
var _build_shown := 0
var _build_yaw0 := 0.0
var _build_dist := [50.0, 50.0]   # camera distance at the loop point / with everything built
var _build_others: Array = []  # [[node, global AABB], ...] town pieces that may block the orbiting camera

func _ready() -> void:
	Engine.time_scale = 1.0
	_parse_args()
	town = Town.new()
	add_child(town)
	if mode != "build":
		town.island.merge()
		town.beach.merge()
		town.coast_road.merge()
		town.floor_mi.visible = false   # under the sea
	fx = Fx.new()
	add_child(fx)
	sfx = Sfx.new()
	add_child(sfx)
	town.coast_road.lamp_on.connect(func(p: Vector3): sfx.play("lamp_on", p, 2.0, 0.85, 0.05, 0.15))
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
		for p in structures[0].pieces:
			Town.tag(p, "A02")
	crane = Crane.new()
	# parked behind and to the right of the tower, boom alongside its +x wall: slewing swings the ball
	# sideways into that wall (the usual way a crawler crane works a wrecking ball)
	crane.position = CRANE_POS
	crane.slew = PI
	crane.luff = acos((CRANE_REACH - 1.6) / crane.boom_len)
	crane.rope = 9.5
	add_child(crane)
	_engine = sfx.make_loop("crane_diesel_idle", crane.upper, -14.0)
	sfx.make_loop("ambience_wind_loop", self, -24.0)
	_new_ball()
	Town.tag(crane, "A03")
	Town.tag(crane.ball, "A03")
	if mode == "demo" and demo_len > 0.0:
		# first frame already moving: ball starts pulled back on its rope, swinging toward the building
		var h := crane.hook_position()
		var b := crane.ball
		var a0 := 0.95
		b.global_position = h + Vector3(sin(a0), -cos(a0), 0) * crane.rope
		b.linear_velocity = Vector3(-cos(a0), -sin(a0), 0) * 3.0   # tangent: already swinging toward the wall
		_rec_nodes.append_array(structures[0].pieces)
		_rec_nodes.append(b)
		for c in town.get_children():
			if c is RigidBody3D:
				_rec_nodes.append(c)   # parked cars get knocked around too
		_rec_nodes.append_array(town.coast_road.bodies)
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.3
	cam.far = 4000.0     # the sea runs to the horizon
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if vertical:
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		dist = 40.0
		target = Vector3(3.0, 9.5, 0.0)
	add_child(cam)
	_build_hud()
	if mode == "build":
		_build_setup()
	if clean:
		hud.visible = false
		help.visible = false
	if hud_mode == "links":
		help.visible = false
		hud.label_settings.font_size = 44 if vertical else 34
		hud.position = Vector2(40, 60) if vertical else Vector2(32, 24)

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--demo":
			mode = "demo"
		elif a.begins_with("--demo-length="):
			mode = "demo"
			demo_len = float(a.get_slice("=", 1))
		elif a.begins_with("--hud="):
			hud_mode = a.get_slice("=", 1)
		elif a == "--vertical":
			vertical = true
		elif a == "--clean":
			clean = true
		elif a.begins_with("--stats-out="):
			stats_out = a.get_slice("=", 1)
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
		elif a.begins_with("--build-part="):
			build_part = a.get_slice("=", 1)
		elif a.begins_with("--build-title="):
			build_title = a.get_slice("=", 1)
		elif a.begins_with("--build-stills="):
			_stills = Array(a.get_slice("=", 1).split_floats(","))
			stills_dir = a.get_slice("=", 2)
	if "--build-demo" in OS.get_cmdline_user_args():
		mode = "build"
		if demo_len <= 0.0:
			demo_len = 19.5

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
		sfx.play("concrete_break", p.global_position, -4.0, 0.8, 0.09))
	s.window_shattered.connect(func(pos: Vector3, out_dir: Vector3, across: Vector3, size: Vector2, power: float):
		fx.glass(pos, out_dir, across, size, power)
		sfx.play("glass_shatter", pos, linear_to_db(clampf(power, 0.3, 1.0)) - 3.0, randf_range(0.95, 1.12), 0.07))
	s.debris_impact.connect(func(pos: Vector3, j: float):
		var v := clampf(linear_to_db(clampf(j / 400.0, 0.05, 1.0)), -22.0, 0.0)
		sfx.play("debris_fall", pos, v, 1.15 - clampf(j / 2000.0, 0.0, 0.35), 0.07, 0.15))
	s.group_landed.connect(func(pos: Vector3, speed: float, n: int):
		var big := clampf(n / 120.0 * speed / 7.0, 0.2, 1.0)
		sfx.play("collapse_rumble", pos, linear_to_db(big) + 2.0, 1.0, 1.6, 0.05)
		sfx.play("concrete_break", pos, 0.0, 0.7, 0.05)
		add_trauma(0.25 + big * 0.6)
		if n > 40:
			hit_stop(0.06)
		for i in 3:
			fx.puff(pos + Vector3(randf_range(-4, 4), 0, randf_range(-3, 3)), 2.4 * big + 0.8, 12, true))
	return s

func _new_ball() -> void:
	var b := WreckBall.new()
	b.radius = 1.1
	b.mass = BALL_MASS
	add_child(b)
	b.global_position = crane.hook_position() - Vector3(0, crane.rope, 0)
	b.smashed.connect(_on_smash)
	b.thudded.connect(_on_thud)
	crane.attach(b)

func _on_smash(point: Vector3, strength: float, broke: bool) -> void:
	var k := clampf(strength / 900.0, 0.1, 1.0)
	sfx.play("ball_hit_concrete", point, linear_to_db(k) + 3.0, 1.08 - k * 0.15, 0.1)
	if broke:
		sfx.play("concrete_break", point, linear_to_db(k), 1.0, 0.08)
		fx.chips(point, point - target, int(8 + k * 14), 5.0 + k * 6.0)
	if strength > 150.0:
		add_trauma(clampf(strength / 1600.0, 0.12, 0.55))
		if _puffs_frame < 3:
			_puffs_frame += 1
			fx.puff(point, 1.2, 8)
	if broke and strength > 500.0:
		hit_stop(0.05)

func _on_thud(point: Vector3, strength: float) -> void:
	if strength > 200.0:
		var k := clampf(strength / 1200.0, 0.1, 1.0)
		sfx.play("ball_drop_ground", point, linear_to_db(k) + 1.0, 1.0, 0.15)
		add_trauma(k * 0.3)

# ---------------------------------------------------------------- feel

func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

## Brief slow-motion on big impacts. Only the newest call restores time (overlapping hits).
func hit_stop(duration := 0.06, slow := 0.08) -> void:
	if mode == "bench" or Engine.time_scale < 1.0:
		return
	_hit_stop_id += 1
	var my_id := _hit_stop_id
	Engine.time_scale = slow
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_id == _hit_stop_id:
		Engine.time_scale = 1.0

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
	b.thudded.connect(_on_thud)
	sfx.play("heavy_whoosh", from, -2.0, 1.25, 0.1)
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
	mi.scale = Vector3.ONE * 1.5
	tnt.add_child(mi)
	if town.night > 0.3:
		var led := OmniLight3D.new()      # the charge blinks red in the dark
		led.light_color = Color(1.0, 0.12, 0.08)
		led.omni_range = 4.5
		led.position.y = 1.0
		tnt.add_child(led)
		var bl := led.create_tween().set_loops(6)
		bl.tween_property(led, "light_energy", 6.0, 0.1).from(0.5)
		bl.tween_property(led, "light_energy", 0.5, 0.1)
	add_child(tnt)
	tnt.global_position = at + Vector3(0, 0.4, 0)
	var tw := create_tween().set_loops(6)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.9, 0.1)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.5, 0.1)
	sfx.play("fuse_burning", at, -4.0, 1.0, 0.05, 0.05)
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
	town.beach.blast(p, power)
	fx.explosion(p, radius, town.night)
	fx.chips(p, Vector3.UP, 24, 11.0)
	sfx.play("explosion", p, 4.0, 1.0, 0.12)
	add_trauma(0.85)
	_fov_kick = 6.0
	hit_stop(0.09)

func reset() -> void:
	Engine.time_scale = 1.0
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
			KEY_K:
				shake_strength = 0.5 if shake_strength == 1.0 else (0.0 if shake_strength == 0.5 else 1.0)
			KEY_N:
				_night_to = 1.0 - _night_to
			KEY_M:
				sfx.set_muted(not sfx.muted)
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
		crane.swing = _key(KEY_SHIFT)
	elif mode == "demo" and demo_len > 0.0:
		_loop_demo_physics()
	elif mode == "demo":
		_demo_step()
	elif mode == "bench":
		_bench_step()
	_crane_audio()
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
		if town.night != _night_to:
			var n := move_toward(town.night, _night_to, dt / 3.0)
			town.set_night(n, clampf(n * 1.6 - 0.6, 0.0, 1.0))
	elif mode == "demo" and demo_len > 0.0:
		# real clock: frame count when recording (movie time), wall clock when played live
		if _f0 < 0:
			_f0 = Engine.get_process_frames()
			_us0 = Time.get_ticks_usec()
		if Engine.get_write_movie_path() != "":
			rt = (Engine.get_process_frames() - _f0) / 60.0
		else:
			rt = (Time.get_ticks_usec() - _us0) / 1_000_000.0
		yaw = deg_to_rad(34.0 + 10.0 * sin(TAU * rt / demo_len))   # periodic: last frame == first frame
		dist = 40.0 + 7.0 * smoothstep(3.0, 8.0, rt) * (1.0 - smoothstep(demo_len - 2.2, demo_len - 0.1, rt))
		_loop_demo_process()
		# daylight is back 0.25 s before the end: the sky's reflected light needs a few frames to follow
		var back := 1.0 - smoothstep(demo_len - REWIND, demo_len - 0.25, rt)
		town.set_night(smoothstep(0.5, 2.6, rt) * back, clampf((rt - 1.7) / 1.5, 0.0, 1.0) * back)
	elif mode == "demo":
		yaw = deg_to_rad(26.0 + t * 1.6)
	elif mode == "build":
		if _f0 < 0:
			_f0 = Engine.get_process_frames()
			_us0 = Time.get_ticks_usec()
		if Engine.get_write_movie_path() != "":
			rt = (Engine.get_process_frames() - _f0) / 60.0
		else:
			rt = (Time.get_ticks_usec() - _us0) / 1_000_000.0
		if not _stills.is_empty():
			_build_still()
		_build_process()
	town.island.set_clock(rt if demo_len > 0.0 else t)
	town.beach.set_clock(rt if demo_len > 0.0 else t)
	town.coast_road.set_clock(rt if demo_len > 0.0 else t)
	var off := Vector3(0, 0, dist).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	cam.global_position = target + off
	cam.look_at(target)
	# trauma shake: summed sines (smooth, not per-frame noise), decays in real time so it keeps
	# settling during hit-stop
	var real_dt := dt / maxf(Engine.time_scale, 0.0001)
	trauma = maxf(trauma - 1.1 * real_dt, 0.0)
	var shk := trauma * trauma * shake_strength
	_shake_t += real_dt * 28.0
	if shk > 0.0:
		var b := cam.global_basis
		cam.global_position += b.x * sin(_shake_t * 1.7) * shk * 1.1 + b.y * sin(_shake_t * 2.3 + 1.0) * shk * 0.8
		cam.rotate_object_local(Vector3.FORWARD, sin(_shake_t * 1.1) * shk * 0.035)
	_fov_kick = move_toward(_fov_kick, 0.0, real_dt * 18.0)
	cam.fov = (40.0 if vertical else 50.0) - _fov_kick * shake_strength
	_update_hud(dt)
	if stats_out != "":
		var mv := 0
		for st in structures:
			mv += st.moving_count()
		_max_moving = maxi(_max_moving, mv)
	for sh in _shots:
		if t >= sh[0] and sh.size() == 2:
			sh.append(true)
			get_viewport().get_texture().get_image().save_png(sh[1])

func _crane_audio() -> void:
	if _engine:
		var work := clampf(absf(crane._slew_v) * 4.0 + absf(crane._luff_v) * 8.0 + absf(crane._hoist_v) * 0.3, 0.0, 1.0)
		_engine.volume_db = lerpf(_engine.volume_db, -14.0 + work * 9.0, 0.08)
		_engine.pitch_scale = lerpf(_engine.pitch_scale, 0.92 + work * 0.25, 0.08)
	var b := crane.ball
	if b and is_instance_valid(b):
		var sp := b.linear_velocity.length()
		if sp > 7.0 and not _ball_fast:
			_ball_fast = true
			sfx.play("heavy_whoosh", b.global_position, linear_to_db(clampf(sp / 14.0, 0.3, 1.0)), 0.9, 0.8)
			if randf() < 0.6:
				sfx.play("cable_creak", crane.hook_position(), -6.0, 1.0, 2.0, 0.12)
		elif sp < 5.0:
			_ball_fast = false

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
	help.text = "CRANE  A/D turn · W/S boom up/down · Q/E rope up/down · hold SHIFT to swing the ball (slews in time with it) · SPACE let go / new ball\nMOUSE  left click throw heavy ball · right click plant TNT · middle-drag (or Alt+drag) orbit · wheel zoom · arrows orbit\nR or Ctrl+Z reset · N day / night · K camera shake 100/50/0% · M mute · H hide help"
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
	if mode == "build":
		hud.text = "TOWN PIECES  %d" % _build_shown
		return
	if hud_mode == "links":
		hud.text = "LINKS BROKEN  %d / %d" % [_shown_broken if _rewinding else broken, total]
		return
	hud.text = "LINKS BROKEN  %d / %d\ncolumns %d/%d   slabs %d/%d   walls %d/%d\n%d fps   %d moving bodies   %d blocks" % [
		broken, total, bk[0], tk[0], bk[1], tk[1], bk[2], tk[2],
		Engine.get_frames_per_second(), active, blocks]
	if Engine.get_write_movie_path() != "":
		hud.text = hud.text.replace("%d fps   " % Engine.get_frames_per_second(), "")

# ---------------------------------------------------------------- demo (scripted showcase for recording)

# ---------------------------------------------------------------- loopable release demo
# Timeline is relative to the end: the climax (blast + collapse) fills the last ~5 s, then a
# 0.6 s rewind (the game's Ctrl+Z, played backwards) returns every block to frame 0.

var _shown_broken := 0
var _f0 := -1
var _us0 := 0
const REWIND := 0.6

func _loop_events() -> Dictionary:
	var e := demo_len - REWIND
	return {"blast": e - 5.2, "tnt": e - 6.4, "throw1": demo_len * 0.205, "throw2": demo_len * 0.36, "throw3": demo_len * 0.515}

func _loop_demo_physics() -> void:
	if _rewinding:
		return
	var ev := _loop_events()
	crane.in_slew = 0.0
	crane.in_luff = 0.0
	crane.in_hoist = 0.0
	if rt < ev.tnt - 4.0:
		# operator keeps the ball swinging into the wall: small slews in time with the pendulum
		crane.swing = 1.0
	else:
		# then swings the boom clear (away from the wall and up) before the charges go off
		crane.swing = 0.0
		crane.in_slew = clampf((PI + 0.75 - crane.slew) * 2.0, -0.6, 0.6)   # unhurried, so the ball doesn't fly about
		crane.in_luff = clampf((deg_to_rad(60.0) - crane.luff) * 4.0, -1.0, 1.0)
	if _once("throw1", ev.throw1):
		throw_heavy(Vector3(-1, 15, 1), Vector3(-30, 26, 25))
	if _once("throw2", ev.throw2):
		throw_heavy(Vector3(-2, 9, -1), Vector3(-28, 20, -22))
	if _once("throw3", ev.throw3):
		throw_heavy(Vector3(-1, 12, 3), Vector3(-26, 22, 28))
	if _once("tnt", ev.tnt):
		var st := structures[0]
		for c in st.columns_by_storey[0]:
			if c.position.x > -2.0:     # 9 of the 12 columns: the tower comes down floor by floor
				place_tnt(st.to_global(c.position) + Vector3(0, -1.2, 0.7))
	# record this tick (state before the step); new balls join the list
	for b in _free_balls:
		if is_instance_valid(b) and not _rec_nodes.has(b):
			_rec_nodes.append(b)
	var tr: Array = []
	for n in _rec_nodes:
		tr.append(n.global_transform if is_instance_valid(n) else Transform3D())
	_rec.append([tr, [crane.slew, crane.luff, crane.rope], structures[0].broken_count, structures[0].windows_broken])

func _loop_demo_process() -> void:
	var e := demo_len - REWIND
	if rt >= e and not _rewinding and _rec.size() > 1:
		_start_rewind()
	if _rewinding:
		var u := clampf((rt - e) / (REWIND - 1.0 / 60.0), 0.0, 1.0)
		u = u * u * (3.0 - 2.0 * u)
		town.beach.relax(1.0 - u)
		var idx := int(round((1.0 - u) * (_rec.size() - 1)))
		var fr: Array = _rec[idx]
		var tr: Array = fr[0]
		for i in _rec_nodes.size():
			var n = _rec_nodes[i]
			if not is_instance_valid(n):
				continue
			if i < tr.size():
				n.visible = true
				n.global_transform = tr[i]
				n.reset_physics_interpolation()
			else:
				n.visible = false
		crane.slew = fr[1][0]
		crane.luff = fr[1][1]
		crane.rope = fr[1][2]
		crane._apply_pose()
		crane.reset_physics_interpolation()
		_shown_broken = fr[2]
		structures[0].restore_windows(fr[3])
		trauma = 0.0
		if rt >= demo_len - 0.5 / 60.0:
			get_tree().quit()

func _start_rewind() -> void:
	_rewinding = true
	Engine.time_scale = 1.0
	_hit_stop_id += 1
	set_physics_process(false)
	for st in structures:
		st.set_physics_process(false)
		for p in st.pieces:
			p.freeze = true
			for c in p.get_children():
				if c is MeshInstance3D:
					c.scale = Vector3.ONE
	for n in _rec_nodes:
		if is_instance_valid(n) and n is RigidBody3D:
			n.freeze = true
	crane.set_physics_process(false)
	# nothing is simulated any more: show every pose as it is set, so the rope meets the boom and the ball
	crane.live_ends = true
	for n in _rec_nodes + [crane]:
		if is_instance_valid(n):
			n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fx.clear()
	sfx.play("heavy_whoosh", target, 0.0, 1.7, 0.0, 0.0)

func _once(key: String, at: float) -> bool:
	if (rt if demo_len > 0.0 else t) >= at and not _demo_events.has(key):
		_demo_events[key] = true
		return true
	return false

func _demo_step() -> void:
	# swing the ball into the wall by slewing in time with it, then let go of it
	crane.in_luff = 0.0
	crane.in_slew = 0.0
	crane.in_hoist = 0.0
	crane.swing = 1.0 if t < 6.0 else 0.0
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

# ---------------------------------------------------------------- build recording
# The town so far stands still while one ROADMAP item's pieces drop into place, floor by floor,
# as the camera makes one full circle. At the end the new part quickly un-builds (a rewind), so
# the last frame matches frame 1 and the clip loops. Physics is off: nothing moves by itself.

const BUILD_START := 0.35      # the first piece falls right after the loop point
const BUILD_END := 0.82        # share of the clip when the last piece lands
const BUILD_DUR := 0.55        # seconds one piece takes to fall into place

func build_pieces(part: String) -> Array:
	return get_tree().get_nodes_in_group("build_piece").filter(func(n): return n.get_meta("build_part", "") == part)

func _build_setup() -> void:
	PhysicsServer3D.set_active(false)
	set_physics_process(false)
	crane.set_physics_process(false)
	for st in structures:
		st.set_physics_process(false)
	_build_town = get_tree().get_nodes_in_group("build_piece").size()
	var nodes := build_pieces(build_part)
	var center := Vector3.ZERO
	for n in nodes:
		center += n.global_position
	center /= maxf(1.0, nodes.size())
	# assembly order: bottom to top, then around the centre (each floor grows like a ring)
	nodes.sort_custom(func(a, b):
		if a.has_meta("build_at") and b.has_meta("build_at"):
			return a.get_meta("build_at") < b.get_meta("build_at")
		if a.has_meta("build_order") and b.has_meta("build_order"):
			return a.get_meta("build_order") < b.get_meta("build_order")
		var ka: float = snappedf(a.global_position.y, 1.5) * 100.0 + fposmod(atan2(a.global_position.z - center.z, a.global_position.x - center.x), TAU)
		var kb: float = snappedf(b.global_position.y, 1.5) * 100.0 + fposmod(atan2(b.global_position.z - center.z, b.global_position.x - center.x), TAU)
		return ka < kb)
	var ext := 0.0
	var top := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var first := 0     # pieces with the same build_order move together
	for i in nodes.size():
		var n: Node3D = nodes[i]
		if i == 0 or not n.has_meta("build_order") or n.get_meta("build_order") != nodes[first].get_meta("build_order", INF):
			first = i
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if n is RigidBody3D:
			n.freeze = true
		var x := float(first) / maxf(1.0, nodes.size() - 1)
		var axis := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)).normalized()
		_build.append([n, n.global_transform, pow(x, 0.92), n.get_meta("build_drop", rng.randf_range(7.0, 12.0)), axis, n.get_meta("build_spin", 1.2), n.get_meta("build_grow", false)])
		if n.has_meta("build_at"):
			_build[-1][2] = n.get_meta("build_at")     # its own moment on the build clock
		ext = maxf(ext, Vector2(n.global_position.x - center.x, n.global_position.z - center.z).length())
		top = maxf(top, n.global_position.y)
	# frame the new part; the camera circles it once
	target = Vector3(center.x, clampf(top * 0.45, 3.0, 12.0), center.z)
	dist = clampf(maxf(ext * 2.4, top * 1.9) + 14.0, 28.0, 70.0)
	pitch = deg_to_rad(-24.0)
	_build_yaw0 = deg_to_rad(34.0)
	_build_dist = [dist, dist]
	if build_part == "A06":
		# the whole island has to fit: start over the town, pull back as the sea spreads, come back in
		target = Vector3(0, 0, 0)
		pitch = deg_to_rad(-31.0)
		_build_dist = [95.0, 178.0]
		town.sun.directional_shadow_max_distance = 330.0
	if build_part == "A07":
		# circle the main beach; the finished beach is shown from the sea, with the town behind it
		target = Beach.at(deg_to_rad(Beach.BEACH_A), 5.0) + Vector3(0, 2.5, 0)
		pitch = deg_to_rad(-21.0)
		_build_dist = [44.0, 58.0]
		_build_yaw0 = deg_to_rad(279.0)
		town.sun.directional_shadow_max_distance = 220.0
	if build_part == "A08":
		# fly along with the paving crew, then rise for the lights (see _build_process)
		pitch = deg_to_rad(-27.0)
		_build_yaw0 = PI / 2 - deg_to_rad(CoastRoad.START_A + 9.0)
		town.sun.directional_shadow_max_distance = 260.0
	for n in get_tree().get_nodes_in_group("build_piece"):
		if n.get_meta("build_part", "") in [build_part, "A06"] or not n is Node3D:   # never holes in the island
			continue
		var mis: Array = ([n] if n is MeshInstance3D else []) + n.get_children().filter(func(c): return c is MeshInstance3D)
		if not mis.is_empty():
			var bb: AABB = n.get_meta("hide_box", mis[0].global_transform * mis[0].get_aabb())
			if maxf(bb.size.x, bb.size.z) < 30.0:   # never hide ground-sized pieces (roads, lawn)
				_build_others.append([n, bb])
	_build_apply(0.0)

## Build clock 0..1 at real time `at`: hold, assemble, hold, quick un-build, hold on frame 1.
func build_clock(at: float) -> float:
	var t0 := BUILD_START
	var t1 := demo_len * BUILD_END
	var r1 := demo_len - 3.0 / 60.0
	var r0 := r1 - 1.0
	if at < t0:
		return 0.0
	if at < t1:
		return (at - t0) / (t1 - t0)
	if at < r0:
		return 1.0
	if at < r1:
		var u := (at - r0) / (r1 - r0)
		return 1.0 - u * u * (3.0 - 2.0 * u)
	return 0.0

func _build_apply(b: float) -> void:
	var d := BUILD_DUR / maxf(0.1, demo_len * BUILD_END - BUILD_START)   # one piece's share of the clock
	var placed := 0
	var landed := Vector3.INF
	for e in _build:
		var n: Node3D = e[0]
		var start: float = e[2] * (1.0 - d)
		var u := 1.0 if b >= 1.0 else clampf((b - start) / d, 0.0, 1.0)
		if u <= 0.0:
			n.visible = false
			continue
		n.visible = true
		var prev_u := clampf((_build_prev - start) / d, 0.0, 1.0)
		if u >= 1.0:
			placed += 1
			if prev_u < 1.0 and b > _build_prev:
				landed = n.global_position
		# ease-out with a small overshoot: the piece drops, lands, settles
		var c1 := 1.3
		var k := 1.0 + (c1 + 1.0) * pow(u - 1.0, 3) + c1 * pow(u - 1.0, 2)
		var fin: Transform3D = e[1]
		var xf := fin
		xf.origin += Vector3(0, e[3], 0) * (1.0 - k)
		xf.basis = Basis(e[4], (1.0 - minf(k, 1.0)) * e[5]) * fin.basis
		if e[6]:
			xf.basis = xf.basis.scaled(Vector3(maxf(k, 0.02), 1.0, maxf(k, 0.02)))
		n.global_transform = xf
	if landed != Vector3.INF:
		sfx.play("debris_fall", landed, -16.0, 1.25, 0.07, 0.15)
	if b < _build_prev and _build_prev >= 1.0:
		sfx.play("heavy_whoosh", target, 0.0, 1.7, 0.0, 0.0)
	_build_prev = b
	_build_shown = _build_town - _build.size() + placed

## Quick look without recording the whole clip: the build clip only depends on its clock.
func _build_still() -> void:
	rt = _stills[0]
	_still_wait += 1
	if _still_wait == 6:
		get_viewport().get_texture().get_image().save_png("%s/build_%05.2f.png" % [stills_dir, rt])
		_still_wait = 0
		_stills.pop_front()
		if _stills.is_empty():
			get_tree().quit()

func _build_process() -> void:
	var r1 := demo_len - 3.0 / 60.0
	yaw = _build_yaw0 + TAU * clampf(rt / r1, 0.0, 1.0)
	dist = lerpf(_build_dist[0], _build_dist[1], smoothstep(0.5, demo_len * 0.6, rt) * (1.0 - smoothstep(r1 - 3.2, r1, rt)))
	if build_part == "A08":
		var up := smoothstep(7.5, 12.5, rt) * (1.0 - smoothstep(r1 - 1.7, r1, rt))
		target = Vector3(sin(yaw), 0, cos(yaw)) * lerpf(50.0, 14.0, up) + Vector3(0, lerpf(5.0, 7.0, up), 0)
		dist = lerpf(46.0, 88.0, up)
		var back := 1.0 - smoothstep(r1 - 1.0, r1 - 0.25, rt)
		town.set_night(smoothstep(10.0, 12.6, rt) * back, clampf((rt - 11.2) / 4.2, 0.0, 1.0) * back)
		if _once("closed", 10.0):      # the last slab closes the ring
			sfx.play("ball_drop_ground", target, 4.0, 0.9)
			add_trauma(0.4)
	# hide town pieces the camera passes through or right next to (they would fill the frame)
	var eye := target + Vector3(0, 0, dist).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	for o in _build_others:
		var bb: AABB = o[1].grow(10.0)
		o[0].visible = not (eye.x > bb.position.x and eye.x < bb.end.x and eye.z > bb.position.z and eye.z < bb.end.z)
	_build_apply(build_clock(rt))
	if rt >= demo_len - 0.5 / 60.0:
		get_tree().quit()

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

func _exit_tree() -> void:
	if stats_out == "" or structures.is_empty():
		return
	if mode == "build":
		var bf := FileAccess.open(stats_out, FileAccess.WRITE)
		bf.store_string(JSON.stringify({"seconds": snappedf(rt, 0.01), "part": build_part,
			"pieces_added": _build.size(), "town_pieces": _build_town}, "  "))
		bf.close()
		return
	var s := structures[0]
	var f := FileAccess.open(stats_out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"seconds": snappedf(t, 0.01), "links_total": s.links.size(),
		"links_broken": s.broken_count, "broken_by_kind": {"column": s.broken_by_kind[0], "slab": s.broken_by_kind[1], "wall": s.broken_by_kind[2]},
		"blocks": s.pieces.size(), "max_moving_bodies": _max_moving}, "  "))
	f.close()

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
