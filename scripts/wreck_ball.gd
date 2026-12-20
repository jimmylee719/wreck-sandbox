class_name WreckBall
extends RigidBody3D
## Wrecking ball (hung from the crane by a rope) or a free heavy ball.
## Damages building links on impact and keeps most of its momentum when it smashes through.

signal smashed(point: Vector3, strength: float, broke: bool)
signal thudded(point: Vector3, strength: float)   # hit the ground or a loose block

@export var radius := 1.1
var attached := false
var hook := Vector3.ZERO
var hook_vel := Vector3.ZERO
var rope_len := 9.0
var pump := 0.0          # 0..1, adds energy along the swing (player holds Shift)
var _prev_v := Vector3.ZERO
var _cool := 0.0

const HIT_MIN := 40.0    # impulse below this is ignored (resting contact)

func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = true
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.1
	mat.friction = 0.6
	physics_material_override = mat
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = radius
	cs.shape = sp
	add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 20
	sm.rings = 10
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.08, 0.08, 0.09)
	m.metallic = 0.35
	m.roughness = 0.35
	sm.material = m
	mi.mesh = sm
	add_child(mi)
	var lug := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.12
	tm.outer_radius = 0.26
	tm.material = m
	lug.mesh = tm
	lug.rotation.z = PI / 2
	lug.position.y = radius + 0.15
	add_child(lug)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var smashed_through := false
	_cool -= state.step
	var best_j := 0.0
	var best_pt := Vector3.ZERO
	var best_piece := false
	for i in state.get_contact_count():
		var obj := state.get_contact_collider_object(i)
		var n := state.get_contact_local_normal(i)
		var j := mass * absf(_prev_v.dot(n))
		var pt := state.get_contact_collider_position(i)
		if obj is Piece and not obj.released:
			if j > HIT_MIN:
				if obj.structure.hit(pt, j, 2.2, obj, _prev_v) and not obj.ball_hit:
					obj.ball_hit = true
					smashed_through = true
				if j > best_j:
					best_j = j; best_pt = pt; best_piece = true
		elif j > best_j and j > HIT_MIN:
			best_j = j; best_pt = pt; best_piece = false
	if best_j > 0.0 and _cool <= 0.0:
		_cool = 0.12
		if best_piece:
			smashed.emit(best_pt, best_j, smashed_through)
		else:
			thudded.emit(best_pt, best_j)
	if smashed_through:
		state.linear_velocity = _prev_v * 0.8
	if attached:
		var d := state.transform.origin - hook
		var dist := d.length()
		if dist > rope_len and dist > 0.001:
			var n := d / dist
			var t := state.transform
			t.origin = hook + n * rope_len
			state.transform = t
			var rel := state.linear_velocity - hook_vel
			var vr := rel.dot(n)
			if vr > 0.0:
				state.linear_velocity -= n * vr
		if pump > 0.0:
			var h := state.linear_velocity
			h.y = 0.0
			if h.length() > 0.4:
				state.apply_central_force(h.normalized() * mass * 7.0 * pump)
	_prev_v = state.linear_velocity
