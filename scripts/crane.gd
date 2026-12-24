class_name Crane
extends Node3D
## Yellow crawler crane with a lattice boom. Slew (turn), luff (boom up/down), hoist (rope length).
## The wrecking ball hangs on a rope (a distance constraint inside WreckBall).

const C_YELLOW := Color(0.98, 0.76, 0.12)
const C_DARK := Color(0.18, 0.19, 0.21)
const C_GREY := Color(0.55, 0.57, 0.6)
const C_GLASS := Color(0.45, 0.68, 0.85)

@export var boom_len := 26.0
var slew := PI * 0.5
var luff := deg_to_rad(52.0)
var rope := 9.0
# operator inputs, -1..1 (keys in play, a script in the demos)
var in_slew := 0.0
var in_luff := 0.0
var in_hoist := 0.0
var swing := 0.0       # 0..1 operator swings the ball: slews the boom back and forth in time with it

# A real crawler crane is slow and heavy: every motion ramps up and down (no instant speed), and
# nothing pushes the ball but the rope. To swing it, the operator slews the boom a little to one side
# and back, in time with the pendulum (period 2*pi*sqrt(L/g)), so each pass the ball swings wider.
const SLEW_MAX := 0.30       # rad/s  (~2.9 rpm, crawler cranes do 1.5-4 rpm)
const SLEW_ACC := 0.20       # rad/s^2
const LUFF_MAX := 0.10       # rad/s
const LUFF_ACC := 0.15       # rad/s^2
const LUFF_MIN := deg_to_rad(28.0)
const LUFF_TOP := deg_to_rad(78.0)
const HOIST_MAX := 2.0       # m/s
const HOIST_ACC := 3.0       # m/s^2
const SWING_GAIN := 1.3      # hook speed per metre the ball is out to the side (sets how fast the swing builds)
const SWING_HOOK_MAX := 3.5  # m/s, the operator's slew stays gentle
const CLEARANCE := 1.5       # m kept between the boom (tip block included) and any building
const BOOM_R := 0.7          # lattice half-diagonal
const TIP_R := 1.0           # boom head sheave block

var _slew_v := 0.0
var _luff_v := 0.0
var _hoist_v := 0.0
var _swing_home := NAN
var clearance := INF         # last measured gap between the boom and the nearest building
var _hook_prev := Vector3.ZERO
var live_ends := false       # draw the rope between the exact poses (rewind), not the interpolated ones
var upper: Node3D
var boom: Node3D
var tip: Marker3D
var ball: WreckBall
var rope_segs: Array[MeshInstance3D] = []

const PIVOT := Vector3(0, 2.6, -1.6)

func _ready() -> void:
	# crawler tracks
	var base := MeshInstance3D.new()
	base.mesh = MeshUtil.cached("crane_base", func(st: SurfaceTool):
		for sx in [-1.6, 1.6]:
			MeshUtil.add_box(st, Vector3(sx, 0.55, 0), Vector3(1.0, 1.1, 6.4), C_DARK)
			for zz in [-2.6, 0.0, 2.6]:
				MeshUtil.add_box(st, Vector3(sx * 1.32, 0.55, zz), Vector3(0.12, 0.6, 0.6), C_GREY)
		MeshUtil.add_box(st, Vector3(0, 1.25, 0), Vector3(2.4, 0.5, 3.2), C_DARK))
	add_child(base)
	upper = Node3D.new()
	upper.position.y = 1.5
	add_child(upper)
	var body := MeshInstance3D.new()
	body.mesh = MeshUtil.cached("crane_upper", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.7, 0.6), Vector3(3.0, 1.4, 4.6), C_YELLOW)
		MeshUtil.add_box(st, Vector3(0, 0.9, 3.1), Vector3(3.0, 1.8, 1.0), C_GREY)       # counterweight
		MeshUtil.add_box(st, Vector3(-1.0, 2.0, -0.9), Vector3(1.1, 1.6, 1.6), C_YELLOW) # cab
		MeshUtil.add_box(st, Vector3(-1.0, 2.15, -1.72), Vector3(0.9, 0.9, 0.05), C_GLASS)
		MeshUtil.add_box(st, Vector3(-1.56, 2.15, -0.9), Vector3(0.05, 0.9, 1.2), C_GLASS)
		MeshUtil.add_box(st, Vector3(0.6, 2.4, 0.8), Vector3(0.25, 2.6, 0.25), C_YELLOW)  # A-frame
		MeshUtil.add_box(st, Vector3(0, 0.9, -1.6), Vector3(1.6, 1.2, 0.6), C_DARK))
	upper.add_child(body)
	boom = Node3D.new()
	boom.position = PIVOT - Vector3(0, 1.5, 0)
	upper.add_child(boom)
	var lattice := MeshInstance3D.new()
	lattice.mesh = _lattice_mesh(boom_len)
	boom.add_child(lattice)
	tip = Marker3D.new()
	tip.position = Vector3(0, 0, -boom_len)
	boom.add_child(tip)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.1, 0.1, 0.1)
	rm.roughness = 0.6
	rope_segs = _cable(6, 0.045, rm)
	_apply_pose()
	_hook_prev = hook_position()

func _lattice_mesh(length: float) -> ArrayMesh:
	return MeshUtil.cached("lattice_%d" % int(length), func(st: SurfaceTool):
		var w := 0.9
		var seg := 1.6
		var n := int(length / seg)
		for cx in [-w, w]:
			for cy in [-w, w]:
				MeshUtil.add_box(st, Vector3(cx * 0.5, cy * 0.5, -length * 0.5), Vector3(0.14, 0.14, length), C_YELLOW)
		for i in n:
			var z0 := -i * seg
			var z1 := z0 - seg
			var zc := (z0 + z1) * 0.5
			# cross braces on the four sides (rotated thin boxes)
			for side in 4:
				var b := Basis()
				var c := Vector3.ZERO
				var dl := sqrt(seg * seg + w * w)
				var ang := atan2(w, seg) * (1 if i % 2 == 0 else -1)
				match side:
					0: c = Vector3(0, w * 0.5, zc); b = Basis(Vector3.UP, ang)
					1: c = Vector3(0, -w * 0.5, zc); b = Basis(Vector3.UP, -ang)
					2: c = Vector3(w * 0.5, 0, zc); b = Basis(Vector3.RIGHT, ang)
					3: c = Vector3(-w * 0.5, 0, zc); b = Basis(Vector3.RIGHT, -ang)
				MeshUtil.add_box(st, c, Vector3(0.07, 0.07, dl), C_YELLOW, b)
			MeshUtil.add_box(st, Vector3(0, w * 0.5, z0), Vector3(w, 0.07, 0.07), C_YELLOW)
			MeshUtil.add_box(st, Vector3(0, -w * 0.5, z0), Vector3(w, 0.07, 0.07), C_YELLOW)
		MeshUtil.add_box(st, Vector3(0, 0, -length), Vector3(1.2, 1.0, 0.8), C_YELLOW)
		MeshUtil.add_box(st, Vector3(0, -0.45, -length), Vector3(0.5, 0.5, 0.5), C_DARK))

func _cable(n: int, r: float, mat: Material) -> Array[MeshInstance3D]:
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 1
	cyl.material = mat
	var out: Array[MeshInstance3D] = []
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.top_level = true
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # placed every frame from interpolated ends
		mi.visible = false
		add_child(mi)
		out.append(mi)
	return out

## Lay a cable a -> b as straight pieces along a parabola: taut when slack is 0, sagging otherwise.
static func place_cable(segs: Array[MeshInstance3D], a: Vector3, b: Vector3, slack: float) -> void:
	var chord := a.distance_to(b)
	# a shallow catenary of length chord + slack sags about sqrt(3 * chord * slack / 8)
	var sag := minf(sqrt(maxf(slack, 0.0) * chord * 0.375), chord * 0.45)
	var n := segs.size()
	var prev := a
	for i in n:
		var s := float(i + 1) / n
		var p := a.lerp(b, s) + Vector3.DOWN * (4.0 * sag * s * (1.0 - s))
		p.y = maxf(p.y, 0.05)
		var d := p - prev
		var len := d.length()
		if len > 0.001:
			var y := d / len
			var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
			var z := x.cross(y)
			segs[i].global_transform = Transform3D(Basis(x, y * len, z), (prev + p) * 0.5)
			segs[i].visible = true
		else:
			segs[i].visible = false
		prev = p

func _apply_pose() -> void:
	upper.rotation.y = slew
	boom.rotation.x = luff

func hook_position() -> Vector3:
	return tip.global_position + Vector3(0, -0.7, 0)

func attach(b: WreckBall) -> void:
	ball = b
	b.attached = true
	b.rope_len = rope
	b.hook = hook_position()

func release() -> void:
	if ball:
		ball.attached = false
		ball = null

## Horizontal direction the hook moves when the crane slews (+slew), i.e. across the boom.
func swing_axis() -> Vector3:
	return global_transform.basis * Vector3(-cos(slew), 0, sin(slew))

## How far the ball is out to the side of the hook, along swing_axis (m).
func ball_offset() -> float:
	if not ball or not is_instance_valid(ball):
		return 0.0
	return (ball.global_position - hook_position()).dot(swing_axis())

func reach() -> float:
	return absf(boom.position.z) + boom_len * cos(luff)

# ---------------------------------------------------------------- anti-collision
# Like the zone limiter on a real crane: the boom (lattice + head) keeps CLEARANCE metres from every
# building. Motion toward an obstacle is braked early enough to stop smoothly at the limit.

func boom_points(s: float, l: float) -> PackedVector3Array:
	var xf := global_transform * Transform3D(Basis(Vector3.UP, s), Vector3(0, upper.position.y, 0))
	var base := xf * boom.position
	var dir := xf.basis * Vector3(0, sin(l), -cos(l))
	var pts := PackedVector3Array()
	var n := int(boom_len / 1.5)
	for i in n + 1:
		pts.append(base + dir * (boom_len * i / n))
	pts.append(base + dir * boom_len + xf.basis * Vector3(0, -0.45 * cos(l), -0.45 * sin(l)))   # sheave block below the head
	return pts

static func obstacles(tree: SceneTree) -> Array[AABB]:
	var out: Array[AABB] = []
	for n in tree.get_nodes_in_group("crane_obstacle"):
		if n.has_method("crane_obstacle_aabb"):
			var a: AABB = n.crane_obstacle_aabb()
			if a.size != Vector3.ZERO:
				out.append(a)
		elif n.has_meta("crane_aabb"):
			out.append(n.get_meta("crane_aabb"))
	return out

static func point_aabb_dist(p: Vector3, a: AABB) -> float:
	var e := a.end
	return Vector3(maxf(maxf(a.position.x - p.x, p.x - e.x), 0.0), maxf(maxf(a.position.y - p.y, p.y - e.y), 0.0),
		maxf(maxf(a.position.z - p.z, p.z - e.z), 0.0)).length()

## Gap between the boom surface and the nearest obstacle (negative = inside).
func boom_clearance(s: float, l: float, obs: Array[AABB]) -> float:
	var best := INF
	var pts := boom_points(s, l)
	var last := pts.size() - 1
	for i in pts.size():
		var r := TIP_R if i >= last - 1 else BOOM_R
		for a in obs:
			best = minf(best, point_aabb_dist(pts[i], a) - r)
	return best

## Brake an axis if carrying on would bring the boom within CLEARANCE. Returns the allowed target speed.
func _limit_axis(s: float, l: float, ds: float, dl: float, now: float, obs: Array[AABB]) -> bool:
	var c := boom_clearance(s + ds, l + dl, obs)
	return c >= CLEARANCE or c >= now

func _physics_process(dt: float) -> void:
	var obs := Crane.obstacles(get_tree())
	clearance = boom_clearance(slew, luff, obs)
	# look ahead by the braking distance (v^2 / 2a) plus two ticks: stop before the limit, not at it
	var want_s := in_slew * SLEW_MAX
	if swing > 0.0 and in_slew == 0.0 and ball and is_instance_valid(ball):
		# move the hook against the ball's side offset: hook speed -k*x makes the pendulum gain a little
		# energy every swing (negative damping), and the slew stays smooth because x is a sine
		if is_nan(_swing_home):
			_swing_home = slew
		var hook_v := clampf(-SWING_GAIN * ball_offset(), -SWING_HOOK_MAX, SWING_HOOK_MAX)
		want_s = clampf(hook_v / reach() - 0.25 * (slew - _swing_home), -SLEW_MAX, SLEW_MAX) * swing
	else:
		_swing_home = NAN
	var want_l := in_luff * LUFF_MAX
	if want_s != 0.0:
		var vs := maxf(absf(_slew_v), 0.05) * signf(want_s)
		var look := vs * absf(vs) / (2.0 * SLEW_ACC) + vs * dt * 2.0
		if not _limit_axis(slew, luff, look, 0.0, clearance, obs):
			want_s = 0.0
	if want_l != 0.0:
		var vl := maxf(absf(_luff_v), 0.05) * signf(want_l)
		var look := vl * absf(vl) / (2.0 * LUFF_ACC) + vl * dt * 2.0
		if not _limit_axis(slew, luff, 0.0, look, clearance, obs):
			want_l = 0.0
	_slew_v = move_toward(_slew_v, want_s, SLEW_ACC * dt)
	_luff_v = move_toward(_luff_v, want_l, LUFF_ACC * dt)
	# hard stop (only reached if something moved into the boom's way)
	if not _limit_axis(slew, luff, _slew_v * dt, 0.0, clearance, obs):
		_slew_v = 0.0
	if not _limit_axis(slew + _slew_v * dt, luff, 0.0, _luff_v * dt, clearance, obs):
		_luff_v = 0.0
	slew += _slew_v * dt
	var nl := clampf(luff + _luff_v * dt, LUFF_MIN, LUFF_TOP)
	if nl != luff + _luff_v * dt:
		_luff_v = 0.0
	luff = nl
	_hoist_v = move_toward(_hoist_v, in_hoist * HOIST_MAX, HOIST_ACC * dt)
	var nr := clampf(rope + _hoist_v * dt, 3.0, 20.0)
	if nr != rope + _hoist_v * dt:
		_hoist_v = 0.0
	rope = nr
	_apply_pose()
	var h := hook_position()
	var hv := (h - _hook_prev) / dt
	_hook_prev = h
	if ball and is_instance_valid(ball):
		ball.hook = h
		ball.hook_vel = hv
		ball.rope_len = rope

func _process(_dt: float) -> void:
	if ball and is_instance_valid(ball):
		# before the first physics tick the interpolated transforms are not set yet: use the live ones
		var live := live_ends or Engine.get_physics_frames() < 2
		var a := (tip.global_transform if live else tip.get_global_transform_interpolated()).origin + Vector3(0, -0.7, 0)
		var bt := ball.global_transform if live else ball.get_global_transform_interpolated()
		var b := bt.origin + bt.basis * Vector3(0, ball.radius + 0.3, 0)
		place_cable(rope_segs, a, b, maxf(rope - (bt.origin.distance_to(a)) - 0.02, 0.0))
	else:
		for m in rope_segs:
			m.visible = false
