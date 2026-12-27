class_name Hero
extends CharacterBody3D
## The player's own child on the island (C39): runs, jumps, swims, climbs over kerbs and rubble, drives whatever has wheels.
## P changes between the child and the hand from the sky. Everybody else sees the child: cars brake, a blast bowls it over.
## Nothing worse than a plaster ever happens.

signal moved_in(kind: String)

const WALK := 3.4
const RUN := 8.2
const LEAP := 6.6
const PULL := 15.0
const TALL := 1.5
const FACE := -0.135
const FLEET := ["sedan", "police", "fire", "moto", "bicycle", "bus", "tractor", "digger", "dozer", "semi", "scooter", "ambulance", "combine", "roller"]
const NAMES := {"sedan": "Car", "suv": "Jeep", "van": "Van", "post": "Mail van", "parcel": "Parcel van", "armored": "Money van", "garbage": "Dustcart", "bus": "Bus", "semi": "Big lorry", "moto": "Motorbike", "scooter": "Scooter",
	"bicycle": "Bicycle", "ebike": "Electric bike", "fire": "Fire engine", "police": "Police car", "ambulance": "Ambulance", "tractor": "Tractor", "combine": "Combine harvester", "digger": "Digger", "dozer": "Bulldozer", "roller": "Road roller"}
enum { FEET, SWIM, TUMBLE, RISE, RIDE }

var scene: Node3D
var on := false                  # the player is the child just now
var out := false                 # is on the island at all
var state := FEET
var puppet := false              # a test holds the strings
var stick := Vector2.ZERO        # x right, y ahead
var run := false
var jump := false
var tool := false
var yaw := 0.0
var pitch := -0.25
var ghost: People.Person         # what the others see of it
var car: Drive
var left: Array[RigidBody3D] = []      # cars it got out of
var called: RigidBody3D
var pick := 0
var jumps := 0
var rides := 0
var falls := 0
var patched := 0                 # times in hospital
var dug := 0
var driver: People.Person        # somebody who lent the car

var _look: MeshInstance3D
var _arm: Squad.Unit             # the digger's
var _digging := -1.0
var _phase := 0.0
var _time := 0.0
var _fall := 0.0                 # how fast it came down
var _air := 0.0
var _spin := Vector3.ZERO
var _face := 0.0                 # where it looks
var _idle := 9.0                 # seconds since the mouse moved
var _far := 5.2
var _hud: CanvasLayer
var _say: Label
var _help: Label
var _gauge: Label
var _dark: ColorRect
var _motor: Node
var _old := []                   # how the hand from the sky was looking
var _near := {}                  # what one can get into here
var _tick := 0
var _told := 0.0
var _wave := 0.0

func setup(s: Node3D) -> void:
	scene = s
	collision_layer = 1
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.45
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = TALL
	cs.shape = cap
	cs.position.y = TALL * 0.5
	add_child(cs)
	_look = MeshInstance3D.new()
	_look.mesh = scene.people._mesh
	_look.scale = Vector3.ONE * 0.88
	add_child(_look)
	_look.set_instance_shader_parameter("shirt", Color(1.0, 0.80, 0.16))
	_look.set_instance_shader_parameter("trousers", Color(0.16, 0.36, 0.78))
	_look.set_instance_shader_parameter("skin", Color(0.95, 0.76, 0.60))
	_look.set_instance_shader_parameter("hair", Color(0.30, 0.17, 0.09))
	var kit := MeshInstance3D.new()      # a cap with its peak, a satchel
	kit.mesh = MeshUtil.cached("hero_kit", func(st: SurfaceTool):
		var red := Color(0.92, 0.20, 0.18)
		var top: float = scene.people._mesh.get_aabb().end.y
		MeshUtil.add_box(st, Vector3(0, top + 0.02, 0.0), Vector3(0.36, 0.14, 0.36), red)
		MeshUtil.add_box(st, Vector3(0, top - 0.03, -0.27), Vector3(0.34, 0.04, 0.22), red.darkened(0.15))
		MeshUtil.add_box(st, Vector3(0, top + 0.10, 0.0), Vector3(0.07, 0.04, 0.07), Color.WHITE)
		MeshUtil.add_box(st, Vector3(0, 1.10, 0.24), Vector3(0.38, 0.44, 0.20), Color(0.13, 0.66, 0.60))
		MeshUtil.add_box(st, Vector3(0, 1.02, 0.36), Vector3(0.26, 0.20, 0.06), Color(0.10, 0.52, 0.48))
		for x: float in [-0.08, 0.08]:      # eyes and a smile
			MeshUtil.add_box(st, Vector3(x, top - 0.15, FACE - 0.005), Vector3(0.05, 0.07, 0.02), Color(0.10, 0.10, 0.14))
			MeshUtil.add_box(st, Vector3(x * 0.9, top - 0.255, FACE - 0.005), Vector3(0.035, 0.025, 0.02), Color(0.62, 0.20, 0.18))
		MeshUtil.add_box(st, Vector3(0, top - 0.272, FACE - 0.005), Vector3(0.12, 0.025, 0.02), Color(0.62, 0.20, 0.18))
		for x: float in [-0.13, 0.13]:
			MeshUtil.add_box(st, Vector3(x, 1.12, -0.13), Vector3(0.06, 0.42, 0.03), Color(0.10, 0.52, 0.48)))
	kit.material_override = MeshUtil.material()
	_look.add_child(kit)
	var two: Array = scene.people.hire(2)
	ghost = two[0]
	driver = two[1]
	driver.node.set_instance_shader_parameter("shirt", Color(0.35, 0.55, 0.85))
	driver.node.set_instance_shader_parameter("trousers", Color(0.25, 0.25, 0.30))
	visible = false
	process_mode = Node.PROCESS_MODE_INHERIT
	set_physics_process(false)
	_build_hud()

# ---------------------------------------------------------------- the child or the hand from the sky

func toggle() -> void:
	if on: leave()
	else: enter()

## Down to the ground, near to where the player was looking.
func enter() -> void:
	if on: return
	var at: Vector3 = scene.target
	_old = [scene.dist, scene.pitch]
	if not out or global_position.distance_to(Vector3(at.x, global_position.y, at.z)) > 60.0:
		if car: get_out()
		_set_down(free_spot(at))
	out = true
	on = true
	visible = true
	set_physics_process(true)
	yaw = scene.yaw
	_face = yaw
	pitch = -0.25
	_told = 14.0
	scene.tv = false
	scene._chase = null
	if not _scripted(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_hud.visible = scene.menu.visible
	scene.menu.hero(true)

func leave() -> void:
	if not on: return
	on = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	scene.target = global_position
	scene.yaw = yaw
	scene.pitch = _old[1]
	scene.dist = clampf(_old[0], 45.0, 140.0)
	stick = Vector2.ZERO
	run = false
	jump = false
	tool = false
	_hud.visible = false
	scene.menu.hero(false)

func _set_down(p: Vector3) -> void:
	global_position = p
	velocity = Vector3.ZERO
	state = FEET
	_look.transform = Transform3D(Basis().scaled(Vector3.ONE * 0.88), Vector3.ZERO)
	_fall = 0.0
	reset_physics_interpolation()

## A place with firm ground and room around it, as near as can be.
func free_spot(c: Vector3) -> Vector3:
	for k in 220:
		var a := k * 2.4
		var r := sqrt(k) * 2.2
		var p := Vector3(c.x + cos(a) * r, 0, c.z + sin(a) * r)
		var h := City.height(p.x, p.z)
		if City.building_at(p.x, p.z, 1.2) or Land.shore(p.x, p.z) > -2.0 or Land.near_river(p.x, p.z) < 4.0 or Railway.blocked(p.x, p.z, 1.0) or Metro.blocked(p.x, p.z, 1.0):
			continue
		if City.in_streets(p.x, p.z) and City.ground_kind(p) == 0:      # not in the middle of the road
			continue
		if not scene.terrain.solid_at(Vector3(p.x, h - 0.8, p.z)):
			continue
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 7.0, p.z), Vector3(p.x, h - 1.0, p.z))
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.position.y < h + 0.5:
			return hit.position + Vector3(0, 0.05, 0)
	return Vector3(c.x, City.height(c.x, c.z) + 1.0, c.z)

# ---------------------------------------------------------------- keys, mouse, gamepad

func _scripted() -> bool:
	return puppet or scene._quit_at < INF or DisplayServer.get_name() == "headless"

## True: this one was for the child.
func takes(e: InputEvent) -> bool:
	if e is InputEventKey and e.physical_keycode == KEY_P or e is InputEventJoypadButton and e.button_index == JOY_BUTTON_BACK:
		if e.pressed and not e.is_echo(): toggle()
		return true
	if not on: return false
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or scene._orbiting:
			turn(e.relative * 0.0032)
			return true
		return false
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else: tool = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: _far = maxf(_far * 0.9, 2.6)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _far = minf(_far * 1.1, 14.0)
		return true
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_A: jump = true
			JOY_BUTTON_Y: use()
			JOY_BUTTON_X: hoot()
			JOY_BUTTON_DPAD_UP: call_one()
			JOY_BUTTON_DPAD_RIGHT: choose(1)
			JOY_BUTTON_DPAD_LEFT: choose(-1)
		return true
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_SPACE: jump = true
			KEY_E: use()
			KEY_Q: hoot()
			KEY_G: call_one()
			KEY_BRACKETRIGHT, KEY_X: choose(1)
			KEY_BRACKETLEFT, KEY_Z: choose(-1)
			KEY_ESCAPE: leave()
			KEY_N, KEY_T, KEY_K, KEY_M: return false
			KEY_H:
				_hud.visible = not _hud.visible
				return false
		return true
	return e is InputEventKey

func turn(by: Vector2) -> void:
	yaw = wrapf(yaw - by.x, -PI, PI)
	pitch = clampf(pitch - by.y, -1.25, 0.55)
	_idle = 0.0

func _read(dt: float) -> void:
	if not on:
		if not puppet: stick = Vector2.ZERO
		return
	if _scripted(): return
	var k := func(a: Key, b: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0
	stick = Vector2(k.call(KEY_D, KEY_RIGHT) - k.call(KEY_A, KEY_LEFT), k.call(KEY_W, KEY_UP) - k.call(KEY_S, KEY_DOWN))
	run = Input.is_physical_key_pressed(KEY_SHIFT)
	for pad in Input.get_connected_joypads():
		var l := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), -Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		var r := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		if l.length() > 0.2:
			stick = l
			run = run or l.length() > 0.9
		if r.length() > 0.15: turn(r * dt * 2.6)
		if state == RIDE:
			var g := Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)
			if absf(g) > 0.1: stick.y = g
		tool = tool or Input.is_joy_button_pressed(pad, JOY_BUTTON_RIGHT_SHOULDER)
	stick = stick.limit_length(1.0) if state != RIDE else stick.clampf(-1.0, 1.0)

# ---------------------------------------------------------------- on foot

func _physics_process(dt: float) -> void:
	_tick += 1
	_time += dt
	_read(dt)
	if _tick % 8 == 0 and on: _look_about()
	if ghost.body: _bowled()
	if state == RIDE:
		_drive(dt)
	else:
		_walk(dt)
	jump = false
	_be_seen()
	if driver.state == People.DUTY and driver.time > 14.0:      # goes on by bus
		if driver.pos.distance_to(global_position) > 45.0 or driver.time > 60.0:
			driver.state = People.IDLE
			driver.node.visible = false
		elif driver.act == "wave":
			driver.act = ""
			driver.goal = driver.pos + (driver.pos - global_position).slide(Vector3.UP).normalized() * 60.0
	for i in range(left.size() - 1, -1, -1):
		_rest(i)

func _walk(dt: float) -> void:
	var level: float = scene.forces.water_at(global_position + Vector3(0, 0.5, 0))
	var deep := level - global_position.y if level > -INF else 0.0
	var want := Vector3(stick.x, 0, -stick.y).rotated(Vector3.UP, yaw)
	match state:
		TUMBLE:
			_tumble(dt, deep)
			return
		RISE:
			velocity = Vector3(0, velocity.y - PULL * dt, 0)
			move_and_slide()
			_look.basis = _look.basis.orthonormalized().slerp(Basis(Vector3.UP, _face), minf(dt * 7.0, 1.0)).scaled(Vector3.ONE * 0.88)
			_look.position = _look.position.lerp(Vector3.ZERO, minf(dt * 7.0, 1.0))
			_show(0.0, 0.0)
			if _time > 0.8: state = FEET
			return
		FEET:
			if deep > 1.05: 
				state = SWIM
				scene._sea_splash(Vector3(global_position.x, level, global_position.z), clampf(-velocity.y / 9.0, 0.3, 1.6))
				_fall = 0.0
		SWIM:
			if deep < 0.85 and (is_on_floor() or deep <= 0.0):
				state = FEET
	if state == SWIM:
		var v := want * (5.0 if run else 2.8)
		velocity.x = move_toward(velocity.x, v.x, dt * 7.0)
		velocity.z = move_toward(velocity.z, v.z, dt * 7.0)
		velocity.y = lerpf(velocity.y, clampf((deep - 1.12) * 3.0, -3.0, 3.0), minf(dt * 5.0, 1.0))
		if jump: velocity.y = 6.4      # out onto the quay
		_step(want, dt)
		if want.length() > 0.1: _face = lerp_angle(_face, atan2(-want.x, -want.z), minf(dt * 6.0, 1.0))
		_phase += dt * (3.0 + velocity.length() * 1.6)
		_look.basis = _look.basis.orthonormalized().slerp(Basis(Vector3.UP, _face) * Basis(Vector3.RIGHT, -1.25 if want.length() > 0.1 else -0.25), minf(dt * 6.0, 1.0)).scaled(Vector3.ONE * 0.88)
		_look.position = _look.position.lerp(Vector3(0, 0.75 if want.length() > 0.1 else 0.0, 0), minf(dt * 5.0, 1.0))
		_show(0.8, 0.55 + 0.45 * sin(_phase) if want.length() > 0.1 else 0.25)
		return
	var floor_ := is_on_floor()
	var v := want * (RUN if run else WALK)
	if deep > 0.4: v *= 0.55         # wading
	var quick := 42.0 if floor_ else 13.0
	velocity.x = move_toward(velocity.x, v.x, dt * quick)
	velocity.z = move_toward(velocity.z, v.z, dt * quick)
	if floor_:
		_air = 0.0
	else:
		_air += dt
		velocity.y -= PULL * dt * (1.0 if velocity.y > 0.0 else 1.25)
	_fall = -velocity.y
	if jump and _air < 0.12 and velocity.y < 2.0:
		velocity.y = LEAP
		_air = 1.0
		jumps += 1
	_step(want, dt)
	if is_on_floor() and not floor_:
		_lands(_fall)
		if state != FEET: return
	if want.length() > 0.1: _face = lerp_angle(_face, atan2(-want.x, -want.z), minf(dt * 11.0, 1.0))
	var go := Vector2(velocity.x, velocity.z).length()
	_phase += go * dt * (2.7 if run else 3.6)
	_wave = maxf(_wave - dt, 0.0)
	_look.basis = Basis(Vector3.UP, _face) * Basis(Vector3.RIGHT, -clampf(go * 0.016, 0.0, 0.14)).scaled(Vector3.ONE * 0.88)
	_look.position = _look.position.lerp(Vector3.ZERO, minf(dt * 14.0, 1.0))
	if _air > 0.12: _show(0.7, 0.5)
	else: _show(clampf(go / RUN, 0.0, 1.0) * 1.15, 0.75 + 0.2 * sin(_time * 11.0) if _wave > 0.0 else 0.0)

## Moves; kerbs, steps and lumps up to its knees are no obstacle.
func _step(want: Vector3, dt: float) -> void:
	var was := velocity
	move_and_slide()
	for i in get_slide_collision_count():
		var h := get_slide_collision(i)
		var b := h.get_collider() as RigidBody3D
		if b == null or b.freeze: continue
		var hard := (b.linear_velocity - was).dot(h.get_normal())
		if b.linear_velocity.length() > 3.0 and hard > 4.0 and b.mass * hard > 1.2:      # that one came flying
			tumble((b.linear_velocity * 0.6).limit_length(14.0) + Vector3.UP * 3.0)
			return
		var push := -h.get_normal()
		push.y = 0.0
		b.apply_impulse(push * minf(b.mass, 0.25) * maxf(was.dot(push) - b.linear_velocity.dot(push), 0.0) * 0.5, h.get_position() - b.global_position)
	if want.length() > 0.1 and is_on_wall() and (is_on_floor() or state == SWIM):
		var up := Vector3(0, 0.48, 0)
		var on_ := want.normalized() * 0.22
		if get_wall_normal().dot(want) < -0.2 and not test_move(global_transform, up) and not test_move(global_transform.translated(up), on_):
			var x := global_transform.translated(up + on_)
			var c := KinematicCollision3D.new()
			if test_move(x, -up, c) and c.get_normal().y > 0.6:
				var rise := up.y + c.get_travel().y
				global_position += on_ + Vector3(0, rise + 0.01, 0)
				_look.position.y -= rise      # the eye does not see it jump
				velocity.x = was.x
				velocity.z = was.z

func _show(swing: float, arms: float, sit := 0.0) -> void:
	_look.set_instance_shader_parameter("pose", Vector4(_phase, swing, arms, sit))

func _lands(v: float) -> void:
	if v > 6.0: scene.fx.puff(global_position + Vector3(0, 0.1, 0), clampf(v * 0.06, 0.3, 1.2), 5)
	if v > 30.0: _patch_up("Ouch! The doctor has put a plaster on it. Off you go")
	elif v > 17.0: tumble(Vector3(velocity.x * 0.7, v * 0.28, velocity.z * 0.7))

# ---------------------------------------------------------------- bowled over

func tumble(v: Vector3) -> void:
	if state == RIDE: get_out()
	state = TUMBLE
	falls += 1
	_time = 0.0
	velocity = v.limit_length(32.0)
	_spin = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)).normalized() * clampf(v.length() * 0.9, 2.0, 11.0)

func _tumble(dt: float, deep: float) -> void:
	velocity.y -= PULL * dt
	var v := velocity
	move_and_slide()
	if get_slide_collision_count() > 0:
		var n := get_slide_collision(0).get_normal()
		if v.dot(n) < -31.0:
			_patch_up("Ouch! The doctor has put a plaster on it. Off you go")
			return
		velocity = v.bounce(n) * 0.38 if v.dot(n) < -2.5 else velocity * (1.0 - minf(dt * 4.0, 1.0))
		_spin *= 0.6 if v.dot(n) < -2.5 else 1.0 - minf(dt * 5.0, 1.0)
		if v.dot(n) < -3.5: scene.fx.puff(global_position, 0.6, 4)
	_look.position = Vector3(0, 0.62, 0) - _look.basis.y.normalized() * 0.75
	if _spin.length() > 0.01: _look.basis = (Basis(_spin.normalized(), _spin.length() * dt) * _look.basis.orthonormalized()).scaled(Vector3.ONE * 0.88)
	_phase += dt * 14.0
	_show(0.9, 0.6)
	if deep > 1.2:
		state = SWIM
		scene._sea_splash(global_position, 1.2)
	elif is_on_floor() and velocity.length() < 1.2 and _time > 0.7 or _time > 8.0:
		state = RISE
		_time = 0.0

## The others were bowled over just here: so is the child.
func _bowled() -> void:
	var v := ghost.body.linear_velocity
	ghost.body.queue_free()
	ghost.body = null
	ghost.state = People.HERO
	ghost.harm = false
	if state != RIDE and state != TUMBLE: tumble(v)

## Dark for a moment, and out of the hospital door it walks.
func _patch_up(why: String) -> void:
	patched += 1
	state = RISE
	_time = -0.6
	velocity = Vector3.ZERO
	var st: Dictionary = scene.response.hospital(global_position)
	var to: Vector3 = free_spot(st.at if not st.is_empty() else global_position)
	if _dark: _dark.color.a = 1.0
	_set_down(to)
	state = RISE
	_time = 0.0
	_tell(Lang.t(why), 6.0)

# ---------------------------------------------------------------- seen by the others

func _be_seen() -> void:
	if global_position.y < -58.0:      # nobody walks home from there
		if state == RIDE: get_out(true)
		_patch_up("The helicopter has pulled you out of the deep hole")
	if ghost.state != People.FLY: ghost.state = People.HERO
	ghost.node.visible = false
	ghost.pos = Vector3(global_position.x, 0, global_position.z)
	ghost.floor_y = global_position.y
	ghost.dir = Vector3(-sin(_face), 0, -cos(_face))
	if _tick % 3: return
	var ride := state == RIDE
	var way := velocity if not ride else car.body.linear_velocity
	way.y = 0.0
	var fast := way.length()
	for p: People.Person in scene.people.list:      # they step aside, or leap when something drives at them
		if p == ghost or p.state in [People.AWAY, People.ABOARD, People.IDLE, People.FLY, People.HURT] or absf(p.floor_y - global_position.y) > 1.5: continue
		var off := p.pos - ghost.pos
		var d := off.length()
		if d > (13.0 if ride else 1.0) or d < 0.01: continue
		if not ride:
			p.pos += off / d * 0.05
		elif fast > 2.0:
			var a := off.dot(way / fast)
			var side := off - way / fast * a
			if a > 0.0 and a < 2.5 + fast * 0.7 and side.length() < 2.4:
				p.pos += (side.normalized() if side.length() > 0.05 else Vector3(way.z, 0, -way.x) / fast) * 0.05 * clampf(fast, 4.0, 9.0) * 0.5
				p.phase += 0.5

# ---------------------------------------------------------------- in and out

## What stands near enough to get into.
func _look_about() -> void:
	_near = {}
	if state in [RIDE, TUMBLE, RISE]: return
	var best := 3.6
	var me := global_position
	var gap := func(b: Node3D, long: float) -> float:
		var q := b.global_transform.affine_inverse() * me
		return Vector2(maxf(absf(q.x) - 0.9, 0.0), maxf(absf(q.z) - long, 0.0)).length() + absf(q.y) * 0.5
	for b: RigidBody3D in left + ([called] if is_instance_valid(called) else []) + scene.traffic.wrecks:
		if is_instance_valid(b) and b.has_meta("kind") and Drive.KINDS.has(b.get_meta("kind")):
			var d: float = gap.call(b, Matter.of(b).long * 0.45)
			if d < best:
				best = d
				_near = {"body": b, "kind": b.get_meta("kind")}
	for c: Traffic.Car in scene.traffic.cars:
		if not c.waiting and c.v < 6.0 and c.body.global_position.distance_squared_to(me) < 100.0 and Drive.KINDS.has(c.kind):
			var d: float = gap.call(c.body, Matter.of(c.body).long * 0.45)
			if d < best:
				best = d
				_near = {"car": c, "kind": c.kind}
	for r in scene.cycles.rides:
		if r.out and r.walker == null and r.body.global_position.distance_squared_to(me) < 36.0:
			var d: float = gap.call(r.body, 0.8)
			if d < best:
				best = d
				_near = {"cycle": r, "kind": r.kind}
	for y in scene.farm.yards:
		for m in [y.tractor, y.combine]:
			if m and m.body == null and m.node.is_inside_tree() and m.pos.distance_squared_to(me) < 100.0:
				var d: float = gap.call(m.node, 2.4)
				if d < best:
					best = d
					_near = {"farm": m, "kind": "combine" if m.node.reel else "tractor"}

func use() -> void:
	if state == RIDE:
		if car.tipped() and car.body.linear_velocity.length() < 3.0: car.right_it()
		else: get_out()
		return
	_look_about()
	if _near.is_empty():
		_wave = 2.0              # hello!
		return
	var b: RigidBody3D
	if _near.has("body"):
		b = _near.body
		left.erase(b)
		scene.traffic.wrecks.erase(b)
	elif _near.has("car"):
		b = scene.traffic.lend(_near.car)
		_thanks(b)
	elif _near.has("cycle"):
		b = scene.cycles.lend(_near.cycle)
		_thanks(b)
	else:
		b = scene.farm.lend(_near.farm)
		_thanks(b)
	get_in(b, _near.kind)

## Whoever sat in it gets out, and waves.
func _thanks(b: RigidBody3D) -> void:
	var side := b.global_basis.x * (Matter.of(b).thin * 0.5 + 1.6)
	driver.state = People.DUTY
	driver.pos = (b.global_position + side) * Vector3(1, 0, 1)
	driver.floor_y = b.global_position.y
	driver.goal = driver.pos
	driver.look = b.global_position
	driver.act = "wave"
	driver.run = false
	driver.time = 0.0
	driver.node.position = driver.pos + Vector3(0, driver.floor_y, 0)
	driver.node.visible = true
	driver.node.reset_physics_interpolation()

func get_in(b: RigidBody3D, kind: String) -> void:
	b.remove_meta("driven")
	b.set_meta("kind", kind)
	b.set_meta("ours", true)
	if not scene.props.has(b): scene.props.append(b)
	car = Drive.new(b, kind)
	_arm = null
	var plant := b.get_node_or_null("Plant") as Plant
	if plant and kind == "digger":
		_arm = Squad.Unit.new()
		_arm.plant = plant
		_arm.turret = plant.turret
		Fleet.arm(_arm, 0.0, 4.6, 2.4)
	state = RIDE
	rides += 1
	_time = 0.0
	velocity = Vector3.ZERO
	(get_child(0) as CollisionShape3D).disabled = true
	var seat: Vector3 = car.row[4]
	visible = seat != Vector3.INF
	yaw = b.global_rotation.y
	_idle = 9.0
	_far = clampf(Matter.of(b).long * 1.35 + 2.4, 5.0, 15.0)
	var beam := b.get_node_or_null("Beam") as Light3D
	if beam: beam.visible = scene.traffic.headlights
	if _motor: _motor.queue_free()
	_motor = null
	if car.row[5] > 0.0: _motor = scene.sfx.make_loop("tractor_loop", b, -14.0)
	moved_in.emit(kind)
	_told = 9.0

func get_out(quick := false) -> void:
	if car == null: return
	var b := car.body
	var v := Vector3.ZERO
	(get_child(0) as CollisionShape3D).disabled = false
	if is_instance_valid(b):
		v = b.linear_velocity
		add_collision_exception_with(b)      # not wedged between the door and the seat
		var id := b.get_instance_id()
		get_tree().create_timer(1.0, false, true).timeout.connect(func():
			var again := instance_from_id(id) as RigidBody3D
			if again and not (car and car.body == again): remove_collision_exception_with(again))
		var x := b.global_transform
		var out_ := Vector3.ZERO
		var wide := 1.0
		for c in b.get_children():
			if c is CollisionShape3D: wide = maxf(wide, Matter.size_of(c.shape).x * 0.5)
		for way: Vector3 in [-x.basis.x, x.basis.x, x.basis.z, -x.basis.z, Vector3.UP]:      # the side with room
			var far := wide + 0.55 if absf(way.dot(x.basis.x)) > 0.9 else (Matter.of(b).long * 0.5 + 0.6 if way != Vector3.UP else 2.6)
			out_ = x.origin + way * far + Vector3(0, 0.35, 0)
			if not test_move(Transform3D(Basis(), out_), Vector3(0, 0.05, 0)): break
		global_position = out_
		b.can_sleep = true
		left.append(b)
		while left.size() > 5:
			var old: RigidBody3D = left.pop_front()
			if is_instance_valid(old) and old != called:
				scene.props.erase(old)
				old.queue_free()
	if _motor: _motor.queue_free()
	_motor = null
	car = null
	_arm = null
	_digging = -1.0
	visible = true
	state = FEET
	_far = 5.2
	_set_down(global_position)
	if v.length() > 9.0 and not quick: tumble(v * 0.7 + Vector3.UP * 2.5)      # out of a moving car: that rolls

## A car nobody sits in rolls to a stop and stays there.
func _rest(i: int) -> void:
	var b := left[i]
	if not is_instance_valid(b):
		left.remove_at(i)
		return
	if b.freeze: return
	var d: Drive = b.get_meta("drive") if b.has_meta("drive") else Drive.new(b, b.get_meta("kind"))
	b.set_meta("drive", d)
	if b.linear_velocity.length() < 0.25 and d.ground > 2 and b.global_basis.y.y > 0.8 and scene.forces.water_at(b.global_position) == -INF:
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true
	elif b.global_basis.y.y > 0.5 and scene.forces.water_at(b.global_position) == -INF:
		d.hand = true
		d.tick(get_physics_process_delta_time())

# ---------------------------------------------------------------- driving

func _drive(dt: float) -> void:
	if not is_instance_valid(car.body):
		car = null
		state = FEET
		(get_child(0) as CollisionShape3D).disabled = false
		visible = true
		return
	var b := car.body
	car.gas = stick.y
	car.steer = stick.x
	car.hand = jump or (not _scripted() and Input.is_physical_key_pressed(KEY_SPACE)) or run and puppet
	car.tick(dt)
	var x := b.global_transform
	velocity = Vector3.ZERO
	global_position = x.origin
	_face = b.global_rotation.y
	if visible:
		var seat: Vector3 = car.row[4]
		_phase = car.turned * 1.2 if car.kind in ["bicycle", "ebike"] else 0.0
		var lean := Basis(Vector3.BACK, clampf(car.angle * car.speed * 0.09, -0.5, 0.5))
		_look.global_transform = x * Transform3D(lean * Basis().scaled(Vector3.ONE * 0.88), lean * (seat - Vector3(0, 0.70, 0)))
		_show(0.35 if car.kind in ["bicycle", "ebike"] and absf(car.speed) > 0.5 else 0.0, 0.36, 0.75)
		var look := b.get_node_or_null("Look") as MeshInstance3D
		if look: look.basis = lean
	var plant := b.get_node_or_null("Plant") as Plant
	if plant:
		plant.roll(car.speed * dt, b.angular_velocity.y * dt * (0.5 if plant.track else 0.0))
		_work(plant, dt)
	if _motor: _motor.pitch_scale = clampf(car.row[5] * (0.55 + absf(car.speed) / car.row[0] * 0.9 + absf(car.gas) * 0.15), 0.3, 3.0)
	if scene.forces.water_at(x.origin + Vector3(0, 1.0, 0)) > x.origin.y + 1.3 and Matter.of(b).wet > 3.0:      # it is going down
		get_out(true)
		_tell(Lang.t("The car is sinking. Swim!"), 4.0)

## The digger digs, the dozer lowers its blade.
func _work(plant: Plant, dt: float) -> void:
	if car.kind == "dozer":
		var up := move_toward(plant.get_meta("up", 1.0), 0.0 if tool else 1.0, dt * 2.0)
		plant.set_meta("up", up)
		plant.blade(up)
		return
	if car.kind != "digger" or _arm == null: return
	if tool and _digging < 0.0: _digging = 0.0
	if _digging < 0.0: return
	var was := _digging
	_digging += dt / 2.2
	var t := _digging
	var down := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(0.5, 0.75, t))
	var swing := smoothstep(0.7, 0.85, t) * (1.0 - smoothstep(1.0, 1.25, t))
	Fleet.arm(_arm, swing * 1.4, lerpf(4.6, lerpf(6.0, 4.0, smoothstep(0.3, 0.5, t)), down), lerpf(2.4, -0.9, down))
	if was < 0.42 and t >= 0.42:
		var at := car.body.global_transform * Vector3(0, 0, -5.0)
		var h := City.height(at.x, at.z)
		var k := 0.0
		while k < 9.0 and not scene.terrain.solid_at(Vector3(at.x, h - k - 0.2, at.z)): k += 0.5      # deeper every time
		if k < 7.0 and City.building_at(at.x, at.z, 0.3) == null:
			scene.terrain.carve(Vector3(at.x, h - k + 0.2, at.z), 1.7, true)
			scene.response.dent(Vector3(at.x, h - k + 0.2, at.z), 1.7)
			scene.fx.puff(Vector3(at.x, h + 0.3, at.z), 1.1, 6)
			scene.sfx.play("debris_fall", at, -6.0, 1.0, 0.2)
			dug += 1
	if was < 0.95 and t >= 0.95 and dug > 0:      # tips it out at the side
		for n in 3:
			var c: RigidBody3D = scene.blast_fx._chunk(Vector3.ONE * randf_range(0.4, 0.7), 2, false)
			c.global_position = car.body.global_transform * Vector3(-4.0 + randf(), 2.2 + n * 0.4, -1.0 + randf())
	if t >= 1.3: _digging = -1.0

func hoot() -> void:
	if state != RIDE:
		_wave = 2.0
		return
	var bank: String = {"fire": "siren_fire", "police": "siren_police", "ambulance": "siren_ambulance"}.get(car.kind, "car_horn")
	if car.kind in ["bicycle", "ebike"]: scene.sfx.play("door_chime", global_position, -6.0, 1.9, 0.3)
	else: scene.sfx.play(bank, global_position, -2.0, clampf(1.5 - car.body.mass * 0.04, 0.6, 1.3), 0.4)

# ---------------------------------------------------------------- a car for the asking

func choose(k: int) -> void:
	pick = posmod(pick + k, FLEET.size())
	_tell("G  " + Lang.t(NAMES[FLEET[pick]]), 3.0)

## The chosen vehicle drops down in front of the child.
func call_one() -> RigidBody3D:
	if state == RIDE: get_out(true)
	if state != FEET: return null
	var ahead := Vector3(-sin(yaw), 0, -cos(yaw))
	var kind: String = FLEET[pick]
	var b := build(kind)
	var long := Matter.of(b).long
	var wide := 0.8              # it stands side on: its door is in front of the child
	for c in b.get_children():
		if c is CollisionShape3D: wide = maxf(wide, Matter.size_of(c.shape).x)
	var at := Vector3.INF
	for k in 16:                 # where there is room for it
		var q := global_position + ahead.rotated(Vector3.UP, [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 3.1][k % 8]) * (wide * 0.5 + 1.9 + (k / 8) * 4.0)
		var box := PhysicsShapeQueryParameters3D.new()
		var s := BoxShape3D.new()
		s.size = Vector3(wide + 0.4, 1.6, long + 0.4)
		box.shape = s
		box.exclude = [get_rid(), b.get_rid()]
		box.transform = Transform3D(Basis(Vector3.UP, yaw + PI * 0.5), Vector3(q.x, global_position.y + 1.5, q.z))
		if get_world_3d().direct_space_state.intersect_shape(box, 1).is_empty() and scene.terrain.solid_at(Vector3(q.x, global_position.y - 1.0, q.z)):
			at = q
			break
	if at == Vector3.INF:
		scene.props.erase(b)
		b.queue_free()
		_tell(Lang.t("There is no room for it here"), 3.0)
		return null
	if is_instance_valid(called) and called != b:
		left.erase(called)
		scene.props.erase(called)
		called.queue_free()
	called = b
	b.global_transform = Transform3D(Basis(Vector3.UP, yaw + PI * 0.5), at + Vector3(0, 1.6, 0))
	b.reset_physics_interpolation()
	left.append(b)
	scene.fx.puff(at + Vector3(0, 0.4, 0), 1.6, 10)
	scene.sfx.play("door_chime", at, -6.0, 1.3, 0.2)
	return b

func build(kind: String) -> RigidBody3D:
	var b: RigidBody3D
	var col := Color.from_hsv(randf(), 0.75, 0.95)
	if Fleet.SHAPE.has(kind):
		var was := Fleet.force
		Fleet.force = kind
		b = scene._car(Vector3(0, -40, 0), 0.0, col)
		Fleet.force = was
		b.remove_meta("driven")
		Fleet.rider_off(b)
	else:
		b = scene._body(1.0, false)
		var mi := MeshInstance3D.new()
		mi.name = "Look"
		if kind == "bicycle":
			scene._solid(b, Vector3(0.5, 0.9, 1.7), Vector3(0, 0.72, 0))
			mi.mesh = Fleet.civil(kind, col, false)
			Matter.make(b, "bike")
		else:
			var long: float = Squad.LONG.get(kind, 4.2 if kind == "tractor" else 5.6)
			var size := Vector3(1.85, 1.1, 4.4) if kind == "police" else Vector3(2.2, 2.0, long - 0.2)
			scene._solid(b, size, Vector3(0, 0.35 + size.y * 0.5, 0))
			Matter.make(b, "car" if kind == "police" else "lorry")
			if kind in Plant.KINDS or kind in ["tractor", "combine"]:
				var p: Plant = Plant.make(kind) if kind in Plant.KINDS else FarmMachine.build(kind, FarmMachine.GREEN if kind == "combine" else FarmMachine.RED)
				p.name = "Plant"
				b.add_child(p)
			else:
				mi.mesh = Fleet.mesh(kind)
		b.add_child(mi)
	b.set_meta("kind", kind)
	b.set_meta("ours", true)
	return b

# ---------------------------------------------------------------- the eye

func eye() -> Vector3:
	return get_global_transform_interpolated().origin + Vector3(0, 1.35 if state != RIDE else 1.7, 0)

## Behind the shoulder; comes nearer when something is in the way.
func film(cam: Camera3D, dt: float) -> void:
	_idle += dt
	if state == RIDE and _idle > 1.2 and absf(car.speed) > 2.0:      # swings round behind the car by itself
		var want := car.body.global_rotation.y + (PI if car.speed < -3.0 else 0.0)
		yaw = lerp_angle(yaw, want, 1.0 - exp(-2.6 * dt))
		pitch = lerpf(pitch, -0.24, 1.0 - exp(-1.5 * dt))
	var from := eye()
	var back := Vector3(0, 0, 1).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	var side := Vector3(0.35, 0, 0).rotated(Vector3.UP, yaw) if state != RIDE else Vector3.ZERO
	var q := PhysicsRayQueryParameters3D.create(from, from + side + back * (_far + 0.3))
	q.exclude = [get_rid()] + ([car.body.get_rid()] if car and is_instance_valid(car.body) else [])
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	var far := _far
	if h: far = clampf(from.distance_to(h.position) - 0.3, 0.6, _far)
	_near_eye = minf(far, lerpf(_near_eye, far, 1.0 - exp(-5.0 * dt)))
	cam.global_position = from + side + back * _near_eye
	cam.look_at(from + side - back * 4.0)
	_paint_hud(dt)

var _near_eye := 5.0

# ---------------------------------------------------------------- words on the screen

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 3
	_hud.visible = false
	add_child(_hud)
	var mk := func(size: int, y: float) -> Label:
		var l := Label.new()
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.offset_bottom = y
		l.offset_top = y
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.16, 0.9))
		l.add_theme_constant_override("outline_size", 8)
		_hud.add_child(l)
		return l
	_say = mk.call(28, -92.0)
	_help = mk.call(18, -30.0)
	_gauge = mk.call(34, -30.0)
	_gauge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_gauge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_gauge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_gauge.offset_right = -28
	_gauge.offset_bottom = -26
	_dark = ColorRect.new()
	_dark.color = Color(0.02, 0.03, 0.06, 0.0)
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_dark)

var _note := ""
var _note_for := 0.0
func _tell(s: String, long: float) -> void:
	_note = s
	_note_for = long

func _paint_hud(dt: float) -> void:
	_told = maxf(_told - dt, 0.0)
	_note_for = maxf(_note_for - dt, 0.0)
	_dark.color.a = maxf(_dark.color.a - dt * 1.1, 0.0)
	var s := ""
	if _note_for > 0.0: s = _note
	elif state == RIDE and car.tipped(): s = "E  " + Lang.t("Turn it over")
	elif state != RIDE and not _near.is_empty(): s = "E  " + Lang.t("Get in") + "  " + Lang.t(NAMES.get(_near.kind, "Car"))
	_say.text = s
	if _told <= 0.0: _help.text = ""
	elif state == RIDE: _help.text = Lang.t("W S drive   A D steer   Space handbrake   Q horn   E get out") + ("   " + Lang.t("Left button: work") if car.kind in ["digger", "dozer"] else "")
	else: _help.text = Lang.t("W A S D walk   Shift run   Space jump   E get in   G call a vehicle   Z X which one   P back to the sky")
	_gauge.text = "%d km/h" % roundi(absf(car.speed) * 3.6) if state == RIDE else ""
