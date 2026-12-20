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
# player / demo inputs, -1..1
var in_slew := 0.0
var in_luff := 0.0
var in_hoist := 0.0
var pump := 0.0

var _slew_v := 0.0
var _luff_v := 0.0
var _hook_prev := Vector3.ZERO
var upper: Node3D
var boom: Node3D
var tip: Marker3D
var ball: WreckBall
var rope_mesh: MeshInstance3D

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
	rope_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.045
	cyl.height = 1.0
	cyl.radial_segments = 6
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.1, 0.1, 0.1)
	cyl.material = rm
	rope_mesh.mesh = cyl
	rope_mesh.top_level = true
	rope_mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # placed every frame from interpolated ends
	add_child(rope_mesh)
	_apply_pose()
	_hook_prev = tip.global_position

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
		ball.pump = 0.0
		ball = null

func _physics_process(dt: float) -> void:
	_slew_v = move_toward(_slew_v, in_slew * 0.55, 1.4 * dt)
	_luff_v = move_toward(_luff_v, in_luff * 0.45, 1.6 * dt)
	slew += _slew_v * dt
	var nl := clampf(luff + _luff_v * dt, deg_to_rad(28), deg_to_rad(78))
	if nl != luff + _luff_v * dt:
		_luff_v = 0.0
	luff = nl
	rope = clampf(rope + in_hoist * 4.0 * dt, 3.0, 20.0)
	_apply_pose()
	var h := hook_position()
	var hv := (h - _hook_prev) / dt
	_hook_prev = h
	if ball and is_instance_valid(ball):
		ball.hook = h
		ball.hook_vel = hv
		ball.rope_len = rope
		ball.pump = pump

func _process(_dt: float) -> void:
	if ball and is_instance_valid(ball):
		rope_mesh.visible = true
		# before the first physics tick the interpolated transforms are not set yet: use the live ones
		var live := Engine.get_physics_frames() < 2
		var a := (tip.global_transform if live else tip.get_global_transform_interpolated()).origin + Vector3(0, -0.7, 0)
		var bt := ball.global_transform if live else ball.get_global_transform_interpolated()
		var b := bt.origin + bt.basis * Vector3(0, ball.radius + 0.3, 0)
		var d := b - a
		var len := d.length()
		if len > 0.01:
			var y := d / len
			var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
			var z := x.cross(y)
			rope_mesh.global_transform = Transform3D(Basis(x, y * len, z), (a + b) * 0.5)
	else:
		rope_mesh.visible = false
