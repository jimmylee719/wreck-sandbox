class_name Fx
extends Node3D
## Cheap one-shot effects: dust puffs and explosion flashes. Capped so big collapses stay at 60 fps.

const MAX_PUFFS := 40
var _dust_mat: StandardMaterial3D
var _puff_mesh: SphereMesh
var _chip_mesh: BoxMesh
var _chip_mat: StandardMaterial3D
var _live := 0
const MAX_GLASS := 24
var _glass_live := 0
var _shard_mesh: ArrayMesh
var _glass_proc: ParticleProcessMaterial

func _ready() -> void:
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.albedo_color = Color(0.86, 0.86, 0.84, 0.75)
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.roughness = 1.0
	_dust_mat.vertex_color_use_as_albedo = true
	_chip_mesh = BoxMesh.new()
	_chip_mesh.size = Vector3(0.18, 0.12, 0.14)
	_chip_mat = StandardMaterial3D.new()
	_chip_mat.vertex_color_use_as_albedo = true
	_chip_mat.roughness = 0.9
	_build_glass()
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
	p.gravity = Vector3(0, -Matter.G, 0)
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

func _build_glass() -> void:
	# a thin triangular sliver; transparent, shiny and faintly glowing so it sparkles on a phone screen
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.78, 0.92, 1.0, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.metallic = 0.6
	mat.roughness = 0.06
	mat.metallic_specular = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.8, 1.0)
	mat.emission_energy_multiplier = 1.3
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [Vector3(-0.13, -0.09, 0), Vector3(0.15, -0.05, 0), Vector3(-0.02, 0.17, 0)]
	for side in [0.012, -0.012]:
		for v in pts:
			st.set_normal(Vector3(0, 0, signf(side)))
			st.add_vertex(v + Vector3(0, 0, side))
	st.set_material(mat)
	_shard_mesh = st.commit()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.direction = Vector3(0, 0.35, 1)   # emitter's +Z points out of the wall
	pm.spread = 42.0
	pm.gravity = Vector3(0, -Matter.G, 0)
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 6.5
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.angular_velocity_min = -900.0
	pm.angular_velocity_max = 900.0
	pm.damping_min = 0.2
	pm.damping_max = 0.8
	pm.scale_min = 0.9
	pm.scale_max = 2.2
	pm.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	pm.collision_friction = 0.8
	pm.collision_bounce = 0.18
	pm.collision_use_scale = true
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.75, Color(1, 1, 1, 1))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_glass_proc = pm
	# the street: shards land and glitter on it instead of falling through
	var floor_box := GPUParticlesCollisionBox3D.new()
	floor_box.size = Vector3(400, 2, 400)
	floor_box.position = Vector3(0, -1.0, 0)
	add_child(floor_box)

## A window bursting: glass slivers spray out of the frame, bounce and glitter on the ground.
## `out_dir` points out of the wall, `across` along it; `size` is the pane (width, height).
func glass(pos: Vector3, out_dir: Vector3, across: Vector3, size: Vector2, power := 1.0) -> void:
	if _glass_live >= MAX_GLASS:
		return
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = int(clampf(22.0 + 16.0 * power, 22.0, 48.0))
	p.lifetime = 3.2
	p.explosiveness = 0.95
	p.randomness = 0.4
	p.fixed_fps = 0
	p.draw_pass_1 = _shard_mesh
	var pm: ParticleProcessMaterial = _glass_proc.duplicate()
	pm.emission_box_extents = Vector3(size.x * 0.5, size.y * 0.5, 0.05)
	pm.initial_velocity_min = 1.5 + power
	pm.initial_velocity_max = 4.0 + power * 3.0
	p.process_material = pm
	p.collision_base_size = 0.04
	p.visibility_aabb = AABB(Vector3(-25, -40, -25), Vector3(50, 60, 50))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	var z := out_dir.normalized()
	var x := across.normalized()
	var y := z.cross(x).normalized()
	if y.y < 0.0:
		y = -y
		x = -x
	p.global_transform = Transform3D(Basis(x, y, z), pos + z * 0.15)
	p.emitting = true
	_glass_live += 1
	get_tree().create_timer(p.lifetime + 0.3).timeout.connect(func():
		_glass_live = maxi(0, _glass_live - 1)
		if is_instance_valid(p):
			p.queue_free())

## dark 0 day .. 1 night: after dark the fireball lights up the street around it, and for longer.
func explosion(pos: Vector3, radius: float, dark := 0.0, smoke := true) -> void:
	# a cluster of rolling lobes, each cooling from white-hot to soot
	var tw := create_tween().set_parallel()
	for i in 6:
		var lobe := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 28
		sm.rings = 16
		var fire := ShaderMaterial.new()
		fire.shader = load("res://scripts/fireball.gdshader")
		fire.set_shader_parameter("seed", i * 2.37)
		sm.material = fire
		lobe.mesh = sm
		lobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lobe)
		lobe.set_meta("blast", tw.get_instance_id())
		lobe.global_position = pos
		lobe.scale = Vector3.ONE * 0.3
		var a := i / 6.0 * TAU + randf_range(-0.3, 0.3)
		var out := Vector3(cos(a) * 0.65, randf_range(0.2, 0.9), sin(a) * 0.65) * radius
		var life := randf_range(0.5, 0.75)
		tw.tween_property(lobe, "global_position", pos + out, life).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_property(lobe, "scale", Vector3.ONE * radius * randf_range(0.42, 0.62), life).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(v: float): fire.set_shader_parameter("age", v), 0.0, 1.15, life)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = lerpf(12.0, 8.0, dark)
	light.omni_range = radius * lerpf(4.0, 16.0, dark)
	add_child(light)
	light.set_meta("blast", tw.get_instance_id())
	light.global_position = pos + Vector3.UP * lerpf(1.0, 5.0, dark)     # higher up it reaches the road
	tw.tween_property(light, "light_energy", 0.0, lerpf(0.45, 1.5, dark)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_callback(func():
		for c in get_children():
			if is_instance_valid(c) and c.has_meta("blast") and c.get_meta("blast") == tw.get_instance_id():
				c.queue_free())
	if smoke:
		puff(pos, radius * 0.7, 14, true)

func clear() -> void:
	for c in get_children():
		if not c is GPUParticlesCollisionBox3D:
			c.queue_free()
	_live = 0
	_glass_live = 0
