class_name Fx
extends Node3D
## Cheap one-shot effects: dust puffs and explosion flashes. Capped so big collapses stay at 60 fps.

const MAX_PUFFS := 40
var _dust_mat: StandardMaterial3D
var _fire_mat: StandardMaterial3D
var _puff_mesh: SphereMesh
var _chip_mesh: BoxMesh
var _chip_mat: StandardMaterial3D
var _live := 0

func _ready() -> void:
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.albedo_color = Color(0.86, 0.86, 0.84, 0.75)
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.roughness = 1.0
	_dust_mat.vertex_color_use_as_albedo = true
	_fire_mat = StandardMaterial3D.new()
	_fire_mat.albedo_color = Color(1.0, 0.62, 0.2)
	_fire_mat.emission_enabled = true
	_fire_mat.emission = Color(1.0, 0.5, 0.1)
	_fire_mat.emission_energy_multiplier = 4.0
	_fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_chip_mesh = BoxMesh.new()
	_chip_mesh.size = Vector3(0.18, 0.12, 0.14)
	_chip_mat = StandardMaterial3D.new()
	_chip_mat.vertex_color_use_as_albedo = true
	_chip_mat.roughness = 0.9
	_puff_mesh = SphereMesh.new()
	_puff_mesh.radius = 0.5
	_puff_mesh.height = 1.0
	_puff_mesh.radial_segments = 8
	_puff_mesh.rings = 4

func puff(pos: Vector3, size := 1.0, amount := 8, force := false) -> void:
	if _live >= MAX_PUFFS and not force:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 1.6
	p.explosiveness = 0.9
	p.mesh = _puff_mesh
	p.material_override = _dust_mat
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.6 * size
	p.initial_velocity_max = 2.2 * size
	p.gravity = Vector3(0, 0.25, 0)
	p.damping_min = 1.5
	p.damping_max = 2.5
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.4 * size
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 1.3))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.85))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = grad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = pos
	p.emitting = true
	_live += 1
	get_tree().create_timer(p.lifetime + 0.2).timeout.connect(func():
		_live = maxi(0, _live - 1)
		if is_instance_valid(p):
			p.queue_free())

## Small concrete chips flying off a hit (white, red-orange and window-blue bits).
func chips(pos: Vector3, dir: Vector3, amount := 10, speed := 6.0) -> void:
	if _live >= MAX_PUFFS:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 1.4
	p.explosiveness = 1.0
	p.mesh = _chip_mesh
	p.material_override = _chip_mat
	p.direction = (dir.normalized() + Vector3.UP * 0.6).normalized() if dir != Vector3.ZERO else Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -14, 0)
	p.angular_velocity_min = -720
	p.angular_velocity_max = 720
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	var g := Gradient.new()
	g.set_color(0, Color(0.93, 0.94, 0.95))
	g.set_color(1, Color(0.86, 0.38, 0.22))
	g.add_point(0.75, Color(0.36, 0.62, 0.88))
	p.color_initial_ramp = g
	add_child(p)
	p.global_position = pos
	p.emitting = true
	_live += 1
	get_tree().create_timer(p.lifetime + 0.2).timeout.connect(func():
		_live = maxi(0, _live - 1)
		if is_instance_valid(p):
			p.queue_free())

func explosion(pos: Vector3, radius: float) -> void:
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.material = _fire_mat
	ball.mesh = sm
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	ball.global_position = pos
	ball.scale = Vector3.ONE * 0.3
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 12.0
	light.omni_range = radius * 4.0
	add_child(light)
	light.global_position = pos + Vector3.UP
	var tw := create_tween().set_parallel()
	tw.tween_property(ball, "scale", Vector3.ONE * radius * 0.9, 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_property(light, "light_energy", 0.0, 0.45)
	tw.chain().tween_property(ball, "scale", Vector3.ONE * 0.01, 0.15)
	tw.chain().tween_callback(func():
		if is_instance_valid(ball):
			ball.queue_free()
		if is_instance_valid(light):
			light.queue_free())
	puff(pos, radius * 0.7, 14, true)

func clear() -> void:
	for c in get_children():
		c.queue_free()
	_live = 0
