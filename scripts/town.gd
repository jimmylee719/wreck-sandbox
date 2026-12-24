class_name Town
extends Node3D
## Bright low-poly town around the demolition plot: sky, sun, ground, roads, lawn, trees, cars.

const C_ROAD := Color(0.27, 0.32, 0.42)
const C_WALK := Color(0.58, 0.59, 0.60)
const C_LAWN := Color(0.36, 0.64, 0.32)
const C_LINE := Color(0.95, 0.95, 0.93)
const C_YLINE := Color(0.95, 0.78, 0.2)
const C_TRUNK := Color(0.45, 0.32, 0.22)
const C_LEAF := Color(0.30, 0.64, 0.30)
const C_LEAF2 := Color(0.38, 0.72, 0.34)

## Every visible piece of the town is tagged with the ROADMAP.md item that added it
## (group "build_piece", meta "build_part" = "A01" ...). The build recording
## (main.gd --build-demo) animates one item's pieces into place and counts all of them.
static func tag(n: Node, part: String) -> void:
	n.set_meta("build_part", part)
	n.add_to_group("build_piece")

var island: Island
var beach: Beach
var coast_road: CoastRoad
var night := 0.0              # 0 day .. 1 night
var _env: Environment
var _sky: ProceduralSkyMaterial
var floor_mi: MeshInstance3D
var sun: DirectionalLight3D

func _ready() -> void:
	_sky_and_sun()
	_ground()
	_props()
	coast_road = CoastRoad.new()
	add_child(coast_road)
	beach = Beach.new()
	add_child(beach)
	set_night(0.0, 0.0)

func _sky_and_sun() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.30, 0.52, 0.86)
	sm.sky_horizon_color = Color(0.72, 0.82, 0.93)
	sm.ground_horizon_color = Color(0.72, 0.82, 0.93)
	sm.ground_bottom_color = Color(0.45, 0.52, 0.6)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	_env = env
	_sky = sm
	sm.sky_cover = _stars()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.ambient_light_color = Color(0.95, 0.95, 1.0)
	env.ambient_light_sky_contribution = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.25
	env.adjustment_contrast = 1.08
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.fog_enabled = true
	env.fog_light_color = Color(0.70, 0.80, 0.92)
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.shadow_enabled = true
	sun.light_angular_distance = 1.2   # soft penumbra
	sun.shadow_blur = 1.4
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)

## n: 0 day .. 1 night, power: 0..1 how far the street lamps have come on.
func set_night(n: float, power: float) -> void:
	night = n
	var dusk := 4.0 * n * (1.0 - n)          # peaks half-way: a warm horizon while the sun goes
	_sky.sky_top_color = Color(0.30, 0.52, 0.86).lerp(Color(0.04, 0.07, 0.19), n)
	_sky.sky_horizon_color = Color(0.72, 0.82, 0.93).lerp(Color(0.20, 0.28, 0.50), n).lerp(Color(1.0, 0.55, 0.34), dusk * 0.7)
	_sky.ground_horizon_color = _sky.sky_horizon_color
	_sky.ground_bottom_color = Color(0.45, 0.52, 0.6).lerp(Color(0.04, 0.06, 0.12), n)
	_sky.sky_cover_modulate = Color(1, 1, 1, smoothstep(0.6, 1.0, n))
	_env.fog_light_color = _sky.sky_horizon_color.lerp(Color(0.70, 0.80, 0.92), 1.0 - n)     # the sea melts into the sky
	_env.ambient_light_color = Color(0.95, 0.95, 1.0).lerp(Color(0.46, 0.55, 0.85), n)
	_env.ambient_light_energy = lerpf(0.7, 0.75, n)
	_env.adjustment_saturation = lerpf(1.25, 1.05, n)
	_env.glow_intensity = lerpf(0.25, 0.7, n)
	sun.light_color = Color(1.0, 0.97, 0.92).lerp(Color(0.50, 0.64, 1.0), n).lerp(Color(1.0, 0.60, 0.36), dusk * 0.8)
	sun.light_energy = lerpf(1.35, 0.50, n)  # at night the same light is the moon
	RenderingServer.global_shader_parameter_set("night", n)
	coast_road.set_power(power)

static func _stars() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var img := Image.create(4096, 2048, false, Image.FORMAT_RGBA8)
	for i in 1400:
		var v := rng.randf_range(0.35, 1.0)
		var at := Vector2i(rng.randi_range(1, 4093), int(rng.randf_range(0.02, 0.47) * 2048))
		img.fill_rect(Rect2i(at, Vector2i(2, 2) if v > 0.8 else Vector2i(1, 1)), Color(v, v, v, 1.0))
	return ImageTexture.create_from_image(img)

## Street grid: two streets each way. Everything between them is lawn, pavement or the tower's plot.
const ROAD_X := [8.5, 19.0]     # |x| range of the two north-south streets
const ROAD_Z := [7.0, 18.5]     # |z| range of the two east-west streets
const WALK := 6.0               # pavement width on the outer side of a street

static func is_road(p: Vector3) -> bool:
	return (absf(p.x) > ROAD_X[0] and absf(p.x) < ROAD_X[1]) or (absf(p.z) > ROAD_Z[0] and absf(p.z) < ROAD_Z[1])

static func is_lawn(p: Vector3) -> bool:
	var ax := absf(p.x)
	var az := absf(p.z)
	if is_road(p) or (ax < ROAD_X[0] and az < ROAD_Z[0]):
		return false
	return not ((ax > ROAD_X[1] and ax < ROAD_X[1] + WALK) or (az > ROAD_Z[1] and az < ROAD_Z[1] + WALK))

func _ground() -> void:
	# the empty blueprint floor the island is built on; the sea covers it (A06)
	var sh := ShaderMaterial.new()
	sh.shader = load("res://scripts/ground.gdshader")
	floor_mi = MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(6000, 6000)
	fm.material = sh
	floor_mi.mesh = fm
	floor_mi.position.y = Island.SEABED_Y
	add_child(floor_mi)
	# flat land: a box for the town (steady for the physics); the beach around it is in island.gd
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(100, 4, 100)
	cs.shape = bs
	ground.add_child(cs)
	ground.position.y = -2.0
	add_child(ground)
	# asphalt slab in the island's outline, with a side wall down to the floor
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# one big square in the middle and a ring around it (a fan of thin triangles is slow to draw)
	var q := 48.0
	st.set_normal(Vector3.UP)
	for v in [Vector3(-q, 0, -q), Vector3(q, 0, -q), Vector3(q, 0, q), Vector3(-q, 0, -q), Vector3(q, 0, q), Vector3(-q, 0, q)]:
		st.add_vertex(v)
	var n := 120     # divisible by 8, so the square's corners are ring points
	for i in n:
		var a0 := float(i) / n * TAU
		var a1 := float(i + 1) / n * TAU
		var p0 := Vector3(cos(a0), 0, sin(a0)) * (Island.coast(a0) - 1.5)
		var p1 := Vector3(cos(a1), 0, sin(a1)) * (Island.coast(a1) - 1.5)
		var dn := Vector3(0, Island.SEABED_Y, 0)
		st.set_normal(Vector3.UP)
		var s0 := Vector3(cos(a0), 0, sin(a0)) * (q / maxf(absf(cos(a0)), absf(sin(a0))))
		var s1 := Vector3(cos(a1), 0, sin(a1)) * (q / maxf(absf(cos(a1)), absf(sin(a1))))
		for v in [s0, p0, p1, s0, p1, s1]:
			st.add_vertex(v)
		st.set_normal((p0 + p1).normalized())
		for v in [p0, p0 + dn, p1, p1, p0 + dn, p1 + dn]:
			st.add_vertex(v)
	var slab_mat := ShaderMaterial.new()
	slab_mat.shader = sh.shader
	slab_mat.set_shader_parameter("base_col", Color(0.21, 0.24, 0.30))
	slab_mat.set_shader_parameter("line_amount", 0.08)
	st.set_material(slab_mat)
	var slab := MeshInstance3D.new()
	slab.mesh = st.commit()
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(slab)
	# plot, pavements, road markings (visual only, a few cm high)
	var deco := MeshInstance3D.new()
	deco.mesh = MeshUtil.cached("town_ground", func(st2: SurfaceTool):
		MeshUtil.add_box(st2, Vector3(0, 0.03, 0), Vector3(17, 0.06, 14), C_WALK)
		MeshUtil.add_box(st2, Vector3(0, 0.05, 0), Vector3(15, 0.06, 12), C_LAWN)
		var wx: float = ROAD_X[1] + WALK * 0.5
		var wz: float = ROAD_Z[1] + WALK * 0.5
		var end := 58.0
		for sx in [-1, 1]:
			# pavements stop at the kerb: the streets run through
			MeshUtil.add_box(st2, Vector3(sx * wx, 0.03, 0), Vector3(WALK, 0.06, ROAD_Z[0] * 2.0), C_WALK)
			MeshUtil.add_box(st2, Vector3(0, 0.03, sx * wz), Vector3(ROAD_X[0] * 2.0, 0.06, WALK), C_WALK)
			for sz in [-1, 1]:
				MeshUtil.add_box(st2, Vector3(sx * wx, 0.03, sz * (ROAD_Z[1] + end) * 0.5), Vector3(WALK, 0.06, end - ROAD_Z[1]), C_WALK)
				var x0: float = ROAD_X[1] + WALK
				MeshUtil.add_box(st2, Vector3(sx * (x0 + end) * 0.5, 0.03, sz * wz), Vector3(end - x0, 0.06, WALK), C_WALK)
				# centre lines, with a gap at every crossing
				MeshUtil.add_box(st2, Vector3(sx * 13.75, 0.02, sz * (ROAD_Z[1] + end) * 0.5), Vector3(0.25, 0.04, end - ROAD_Z[1]), C_YLINE)
				MeshUtil.add_box(st2, Vector3(sx * (ROAD_X[1] + end) * 0.5, 0.02, sz * 12.75), Vector3(end - ROAD_X[1], 0.04, 0.25), C_YLINE)
			MeshUtil.add_box(st2, Vector3(sx * 13.75, 0.02, 0), Vector3(0.25, 0.04, ROAD_Z[0] * 2.0), C_YLINE)
			MeshUtil.add_box(st2, Vector3(0, 0.02, sx * 12.75), Vector3(ROAD_X[0] * 2.0, 0.04, 0.25), C_YLINE)
		# zebra crossings, kerb to kerb
		for i in 7:
			MeshUtil.add_box(st2, Vector3(-6.4, 0.025, 7.9 + i * 1.62), Vector3(3.0, 0.05, 0.8), C_LINE)
			MeshUtil.add_box(st2, Vector3(-9.35 - i * 1.48, 0.025, -4.8), Vector3(0.75, 0.05, 3.0), C_LINE))
	add_child(deco)
	tag(deco, "A01")
	island = Island.new()
	add_child(island)

const TREES := [Vector3(-6.5, 0, 5.2), Vector3(6.4, 0, 5.4), Vector3(-6.6, 0, -5.3), Vector3(-21, 0, 5),
		Vector3(-21, 0, -6), Vector3(22, 0, -4), Vector3(-7, 0, 21), Vector3(6, 0, 22), Vector3(-21, 0, 20),
		Vector3(21, 0, 22), Vector3(-30, 0, -22), Vector3(24, 0, -22)]
const BLOCKS := [[Vector3(-36, 0, 0), Vector3(9, 9, 10)], [Vector3(-34, 0, 31), Vector3(8, 6, 9)],
		[Vector3(2, 0, -38), Vector3(12, 12, 8)], [Vector3(-31, 0, -34), Vector3(8, 6, 8)],
		[Vector3(36, 0, -34), Vector3(9, 15, 9)], [Vector3(34, 0, 32), Vector3(9, 6, 9)]]

func _props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for p in TREES:
		_tree(p, rng.randf_range(0.8, 1.25))
	var cars := [[Vector3(-16.5, 0, 4), 0.0, Color(0.30, 0.70, 0.45)], [Vector3(-9, 0, 16.5), PI * 0.5, Color(0.86, 0.32, 0.3)],
		[Vector3(5, 0, -15.0), -PI * 0.5, Color(0.25, 0.6, 0.75)], [Vector3(-16.5, 0, -14), PI, Color(0.95, 0.85, 0.85)],
		[Vector3(16.5, 0, 16), 0.0, Color(0.3, 0.68, 0.5)]]
	for c in cars:
		_car(c[0], c[1], c[2])
	# distant blocks (decor, not destructible)
	for b in BLOCKS:
		_block(b[0], b[1])
	# clouds stand far out over the sea, all the way round
	for i in 14:
		var a := (i + rng.randf_range(-0.3, 0.3)) / 14.0 * TAU
		var r := rng.randf_range(420, 560)
		_cloud(Vector3(cos(a) * r, rng.randf_range(75, 150), sin(a) * r), rng, rng.randf_range(4.5, 7.5))

func _tree(p: Vector3, s: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("tree", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.9, 0), Vector3(0.35, 1.8, 0.35), C_TRUNK)
		MeshUtil.add_box(st, Vector3(0, 2.4, 0), Vector3(2.0, 1.5, 2.0), C_LEAF)
		MeshUtil.add_box(st, Vector3(0, 3.4, 0), Vector3(1.4, 1.0, 1.4), C_LEAF2, Basis(Vector3.UP, 0.6)))
	mi.position = p
	mi.scale = Vector3.ONE * s
	mi.rotation.y = p.x
	add_child(mi)
	tag(mi, "A04")
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.4, 3.0, 0.4) * s
	cs.shape = bs
	cs.position.y = 1.5 * s
	body.add_child(cs)
	body.position = p
	add_child(body)

func _car(p: Vector3, yaw: float, col: Color) -> void:
	var car := RigidBody3D.new()
	car.mass = 4.0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.9, 1.3, 4.0)
	cs.shape = bs
	cs.position.y = 0.75
	car.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("car_%s" % col.to_html(), func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.6, 0), Vector3(1.9, 0.7, 4.0), col)
		MeshUtil.add_box(st, Vector3(0, 1.2, -0.2), Vector3(1.6, 0.6, 2.0), col.lightened(0.15))
		MeshUtil.add_box(st, Vector3(0, 1.2, -0.2), Vector3(1.64, 0.42, 1.8), Color(0.35, 0.55, 0.7))
		for sx in [-0.85, 0.85]:
			for sz in [-1.3, 1.3]:
				MeshUtil.add_box(st, Vector3(sx, 0.32, sz), Vector3(0.3, 0.64, 0.64), Color(0.12, 0.12, 0.13)))
	car.add_child(mi)
	car.position = p
	car.rotation.y = yaw
	add_child(car)
	tag(car, "A04")

func _block(p: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("block_%s" % size, func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, size.y * 0.5, 0), size, Color(0.92, 0.93, 0.95))
		var fl := int(size.y / 3.0)
		for k in fl:
			MeshUtil.add_box(st, Vector3(0, k * 3.0 + 2.9, 0), Vector3(size.x + 0.1, 0.25, size.z + 0.1), Color(0.55, 0.72, 0.88) if k % 2 else Color(0.86, 0.4, 0.26))
			MeshUtil.add_box(st, Vector3(0, k * 3.0 + 1.6, 0), Vector3(size.x + 0.06, 1.1, size.z * 0.7), Color(0.45, 0.66, 0.86, 0.4 if k % 3 else 1.0))
			MeshUtil.add_box(st, Vector3(0, k * 3.0 + 1.6, 0), Vector3(size.x * 0.7, 1.1, size.z + 0.06), Color(0.45, 0.66, 0.86, 0.4 if k % 3 != 1 else 1.0)))
	body.add_child(mi)
	body.position = p
	body.add_to_group("crane_obstacle")
	body.set_meta("crane_aabb", AABB(p - Vector3(size.x * 0.5, 0, size.z * 0.5), size))
	add_child(body)
	tag(body, "A05")

func _cloud(p: Vector3, rng: RandomNumberGenerator, size: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1)
	mat.roughness = 1.0
	var root := Node3D.new()
	root.position = p
	root.scale = Vector3.ONE * size
	root.rotation.y = -atan2(p.z, p.x) + PI * 0.5
	for i in 5:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := rng.randf_range(2.2, 4.0)
		sm.radius = r
		sm.height = r * 1.6
		sm.radial_segments = 12
		sm.rings = 6
		sm.material = mat
		mi.mesh = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(i * 2.6 - 5.0, rng.randf_range(-0.6, 1.2), rng.randf_range(-1.2, 1.2))
		root.add_child(mi)
	add_child(root)
