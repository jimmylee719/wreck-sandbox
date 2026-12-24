extends Node3D
## C01–C04: one street crossing, from the rooftops down to the bedrock. Drop bombs on it.
##   godot --path . res://crossing.tscn
## For recordings and tests (after `--`):  --drop=x,z,size@t   --shot=/path.png@t   --cam=yaw,pitch,dist,x,y,z
##   --quit-after=s   --clean   --stats

const SIZES := [4.0, 7.0, 11.0]
const NAMES := ["small bomb", "big bomb", "bunker buster"]
const TOWERS := [      # x, z, bays x, bays z, floors, wall, stripe
	[15.2, 15.2, 3, 3, 3, Color(0.86, 0.85, 0.83), Color(0.36, 0.44, 0.52)],
	[-15.2, 15.2, 3, 3, 5, Color(0.88, 0.56, 0.36), Color(0.72, 0.36, 0.20)],
	[-15.2, -15.2, 3, 3, 8, Color(0.84, 0.83, 0.81), Color(0.86, 0.38, 0.22)],
	[15.2, -15.2, 3, 3, 9, Color(0.90, 0.80, 0.58), Color(0.62, 0.46, 0.28)],
	[15.2, -29.0, 3, 2, 7, Color(0.74, 0.80, 0.84), Color(0.28, 0.40, 0.52)],
	[-29.5, 15.2, 2, 3, 7, Color(0.82, 0.82, 0.82), Color(0.30, 0.50, 0.46)]]

const TREES := [-27.0, -15.5, 15.5, 36.0]      # along the pavement: clear of the corners
const BARK := Color(0.42, 0.30, 0.20)

var terrain: DigTerrain
var subway: Subway
var water: WaterMain
var grid: PowerGrid
var lamps: Array = []                  # [{body, head, light, power, at}]
var night := 0.0                       # 0 day .. 1 night
var _night_to := 0.0
var _sky: ProceduralSkyMaterial
var _env: Environment
var _facade: ShaderMaterial
var _lamp_on := StandardMaterial3D.new()
var _lamp_off := StandardMaterial3D.new()
var towers: Array[Structure] = []
var props: Array[RigidBody3D] = []     # cars, lamps, trees: fixed ones let go when the ground under them goes
var traffic: Traffic
var people: People
var blocks: Array[Rect2] = []          # scenery buildings near the site
var fx: Fx
var blast_fx: BlastFx
var sfx: Sfx
var cam: Camera3D
var hud: Label
var help: Label
var sun: DirectionalLight3D

var size_i := 1
var bombs := 0
var reacting := 0                # blasts whose effects are still being worked out
var cost := [0, 0, 0, 0]
var t := 0.0
var yaw := deg_to_rad(12.0)
var pitch := deg_to_rad(-38.0)
var dist := 44.0
var target := Vector3(0, 1.0, 0)
var trauma := 0.0
var shake_strength := 1.0
var slow := false
var _shake_t := 0.0
var _stop_id := 0
var _stopping := false
var _orbiting := false
var _clicks: Array = []
var _drops: Array = []
var _shots: Array = []
var _stats := false
var _clean := false
var _quit_at := INF
var _frames := 0
var _slowest: Array = []
var _acc := 0.0
var _train_sound: AudioStreamPlayer3D
var _jet_sound: AudioStreamPlayer3D
var _loose: Array[RigidBody3D] = []     # tunnel and pipe bits

func _ready() -> void:
	Engine.time_scale = 1.0
	_parse_args()
	_light()
	terrain = DigTerrain.new()
	add_child(terrain)
	for d in TOWERS:
		var w: float = d[2] * 3.0 + 1.0
		var l: float = d[3] * 3.0 + 1.0
		terrain.no_rim.append(Rect2(d[0] - w * 0.5, d[1] - l * 0.5, w, l))
	terrain.setup([Subway.void_box()] as Array[AABB])
	terrain.carved.connect(_on_carved)
	_city()
	subway = Subway.new()
	add_child(subway)
	water = WaterMain.new()
	add_child(water)
	grid = PowerGrid.new()
	add_child(grid)
	grid.setup(func() -> RigidBody3D:
		var b := _body(6.0, true)
		_solid(b, Vector3(0.95, 1.5, 1.7), Vector3(0, 0.8, 0))
		return b)
	_lamp_off.albedo_color = Color(0.95, 0.93, 0.85)
	_lamp_on.albedo_color = Color(1.0, 0.86, 0.6)
	_lamp_on.emission_enabled = true
	_lamp_on.emission = Color(1.0, 0.78, 0.45)
	_lamp_on.emission_energy_multiplier = 3.0
	fx = Fx.new()
	add_child(fx)
	for c in fx.get_children():      # glass must be able to fall into the holes
		if c is GPUParticlesCollisionBox3D:
			c.queue_free()
	blast_fx = BlastFx.new()
	add_child(blast_fx)
	water.mist = blast_fx.puff_mesh
	for r in SIZES:
		blast_fx.prepare(r)
	sfx = Sfx.new()
	add_child(sfx)
	sfx.make_loop("ambience_wind_loop", self, -24.0)
	for d in TOWERS:
		_tower(d)
	_street_things()
	traffic = Traffic.new()
	traffic.terrain = terrain
	traffic.make_car = _car
	add_child(traffic)
	traffic.setup(26, func() -> RigidBody3D:
		var b := _body(4.0, true)
		_solid(b, Vector3(0.3, 5.8, 0.3), Vector3(0, 2.9, 0))
		_solid(b, Vector3(0.62, 1.7, 0.36), Vector3(-3.5, 5.3, 0))
		return b)
	people = People.new()
	people.terrain = terrain
	people.towers = towers
	people.blocks = blocks
	people.traffic = traffic
	add_child(people)
	people.setup()
	traffic.people = people
	traffic.honk.connect(func(p: Vector3): sfx.play("car_horn", p, -8.0, 1.0, 0.5, 0.15))
	traffic.screech.connect(func(p: Vector3): sfx.play("tyre_screech", p, -6.0, 1.0, 0.25, 0.12))
	people.scream.connect(func(p: Vector3): sfx.play("scream", p, -10.0, 1.05, 0.35, 0.22))
	sfx.make_loop("city_street", self, -20.0)
	_wire_up()
	grid.spark.connect(func(p: Vector3): sfx.play("spark_zap", p, -6.0, 1.0, 0.12, 0.2))
	grid.went_dark.connect(func(p: Vector3, _w: String): sfx.play("power_down", p, -8.0, 0.8, 2.0, 0.05))
	set_night(_night_to)
	subway.derailed.connect(func(p: Vector3, _s: float):
		sfx.play("collapse_rumble", p, 2.0, 1.25, 0.5)
		add_trauma(0.3))
	water.burst.connect(func(p: Vector3):
		if _jet_sound == null:
			_jet_sound = sfx.make_loop("water_jet_loop", water, 0.0) as AudioStreamPlayer3D
		_jet_sound.position = p)
	_train_sound = AudioStreamPlayer3D.new()
	_train_sound.stream = sfx.clip("train_pass")
	_train_sound.unit_size = 24.0
	subway.cars[1].add_child(_train_sound)
	subway.passing.connect(func():
		_train_sound.volume_db = -3.0 if subway.breached else -13.0      # muffled while it is underground
		_train_sound.play())
	subway.derailed.connect(func(_p: Vector3, _s: float): _train_sound.stop())
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.3
	cam.far = 1500.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	_build_hud()

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--drop="):
			var p := v.get_slice("@", 0).split_floats(",")
			_drops.append([float(v.get_slice("@", 1)), Vector3(p[0], 0, p[1]), int(p[2])])
		elif a.begins_with("--shot="):
			_shots.append([float(v.get_slice("@", 1)), v.get_slice("@", 0)])
		elif a.begins_with("--cam="):
			var p := v.split_floats(",")
			yaw = deg_to_rad(p[0])
			pitch = deg_to_rad(p[1])
			dist = p[2]
			target = Vector3(p[3], p[4], p[5])
		elif a.begins_with("--quit-after="):
			_quit_at = float(v)
		elif a == "--night":
			_night_to = 1.0
		elif a == "--clean":
			_clean = true
		elif a == "--stats":
			_stats = true
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

# ---------------------------------------------------------------- the place

func _light() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.27, 0.50, 0.84)
	sm.sky_horizon_color = Color(0.76, 0.84, 0.92)
	sm.ground_horizon_color = sm.sky_horizon_color
	sm.ground_bottom_color = Color(0.5, 0.52, 0.55)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	env.adjustment_contrast = 1.08
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.84, 0.92)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_env = env
	_sky = sm
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-57, -34, 0)
	sun.light_energy = 1.15
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.directional_shadow_max_distance = 130.0
	add_child(sun)

## The rest of the city: streets and blocks around the site, scenery only.
func _city() -> void:
	var edge := DigTerrain.HALF - 0.5
	var far := 900.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var body := StaticBody3D.new()
	for r in [[-far, -far, far, -edge], [-far, edge, far, far], [-far, -edge, -edge, edge], [edge, -edge, far, edge]]:
		var a := Vector3(r[0], 0, r[1])
		var b := Vector3(r[2], 0, r[1])
		var c := Vector3(r[2], 0, r[3])
		var d := Vector3(r[0], 0, r[3])
		for v in [a, b, c, a, c, d]:
			st.add_vertex(v)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(r[2] - r[0], 1.5, r[3] - r[1])
		cs.shape = bs
		cs.position = Vector3((r[0] + r[2]) * 0.5, -0.75, (r[1] + r[3]) * 0.5)
		body.add_child(cs)
	add_child(body)
	st.set_material(terrain.mat)
	var ground := MeshInstance3D.new()
	ground.mesh = st.commit()
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bt := SurfaceTool.new()
	bt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := [Color(0.80, 0.79, 0.77), Color(0.84, 0.58, 0.42), Color(0.70, 0.76, 0.80), Color(0.88, 0.80, 0.64), Color(0.62, 0.64, 0.68)]
	for gx in range(-5, 5):
		for gz in range(-5, 5):
			for i in 3:
				for k in 3:
					var c := Vector3(gx * 68.0 + 18.0 + i * 16.0, 0, gz * 68.0 + 18.0 + k * 16.0)
					if absf(c.x) < 47.0 and absf(c.z) < 47.0:
						continue
					if rng.randf() < 0.12:
						continue
					var h := 3.0 * rng.randi_range(4, 11) + (18.0 if rng.randf() < 0.15 else 0.0)
					var s := Vector3(rng.randf_range(9.5, 13.5), h, rng.randf_range(9.5, 13.5))
					var col: Color = cols[rng.randi() % cols.size()]
					if maxf(absf(c.x), absf(c.z)) < 130.0:
						blocks.append(Rect2(c.x - s.x * 0.5 - 0.5, c.z - s.z * 0.5 - 0.5, s.x + 1.0, s.z + 1.0))
					MeshUtil.add_box(bt, c + Vector3(0, h * 0.5, 0), s, col)
					MeshUtil.add_box(bt, c + Vector3(rng.randf_range(-2, 2), h + 0.9, rng.randf_range(-2, 2)), Vector3(3.5, 1.8, 3.0), col.darkened(0.25))
	var fm := ShaderMaterial.new()
	fm.shader = load("res://scripts/facade.gdshader")
	fm.set_shader_parameter("power", Vector3.ONE)
	_facade = fm
	bt.set_material(fm)
	var blocks := MeshInstance3D.new()
	blocks.mesh = bt.commit()
	add_child(blocks)

func _tower(d: Array) -> void:
	var s := Structure.new()
	s.bays_x = d[2]
	s.bays_z = d[3]
	s.floors = d[4]
	s.wall_col = d[5]
	s.stripe_col = d[6]
	s.position = Vector3(d[0], 0, d[1])
	add_child(s)
	towers.append(s)
	s.piece_crushed.connect(func(p: Piece):
		fx.puff(p.global_position, 1.5, 6)
		sfx.play("concrete_break", p.global_position, -4.0, 0.8, 0.09))
	s.window_shattered.connect(func(pos: Vector3, out_dir: Vector3, across: Vector3, sz: Vector2, power: float):
		fx.glass(pos, out_dir, across, sz, power)
		sfx.play("glass_shatter", pos, linear_to_db(clampf(power, 0.3, 1.0)) - 3.0, 1.0, 0.07))
	s.debris_impact.connect(func(pos: Vector3, j: float):
		sfx.play("debris_fall", pos, clampf(linear_to_db(clampf(j / 400.0, 0.05, 1.0)), -22.0, 0.0), 1.0, 0.07, 0.15))
	s.group_landed.connect(func(pos: Vector3, speed: float, n: int):
		var big := clampf(n / 120.0 * speed / 7.0, 0.2, 1.0)
		sfx.play("collapse_rumble", pos, linear_to_db(big) + 2.0, 1.0, 1.2, 0.05)
		add_trauma(0.2 + big * 0.5)
		for i in 3:
			fx.puff(pos + Vector3(randf_range(-4, 4), 0, randf_range(-3, 3)), 2.4 * big + 0.8, 12, true))

func _street_things() -> void:
	for sx: float in [-1.0, 1.0]:
		for i in 4:
			_lamp(Vector3(6.2 * sx, 0, 11.0 * (i - 1.5) * 1.9), 0.0 if sx < 0 else PI)
			if i in [0, 3]:
				_lamp(Vector3(11.0 * (i - 1.5) * 1.9, 0, 6.2 * sx), -PI * 0.5 if sx > 0 else PI * 0.5)
			_tree(Vector3(8.2 * sx, 0, TREES[i]), i + (4 if sx > 0 else 0))
			_tree(Vector3(TREES[i], 0, 8.2 * sx), i + (12 if sx > 0 else 8))

func _body(mass: float, fixed: bool) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = mass
	if fixed:
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true
	add_child(b)
	props.append(b)
	return b

func _solid(b: Node3D, size: Vector3, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = at
	b.add_child(cs)

func _car(p: Vector3, a: float, col: Color) -> RigidBody3D:
	var b := _body(5.0, false)
	_solid(b, Vector3(1.85, 0.8, 4.3), Vector3(0, 0.62, 0))
	_solid(b, Vector3(1.5, 0.6, 2.2), Vector3(0, 1.25, 0.1))
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("sedan_%s" % col.to_html(), func(st: SurfaceTool):
		var g := Color(0.13, 0.17, 0.22)
		# side outline (z, y), extruded across: bonnet, windscreen, roof, boot
		_extrude(st, [Vector2(-2.15, 0.35), Vector2(2.15, 0.35), Vector2(2.15, 0.82), Vector2(1.95, 0.95), Vector2(-0.95, 1.02), Vector2(-2.0, 0.92), Vector2(-2.15, 0.75)], 0.92, 0.92, col)
		_extrude(st, [Vector2(-1.0, 1.0), Vector2(1.75, 0.94), Vector2(1.1, 1.50), Vector2(-0.35, 1.52)], 0.86, 0.70, g)
		_extrude(st, [Vector2(-0.38, 1.50), Vector2(1.12, 1.48), Vector2(1.05, 1.57), Vector2(-0.3, 1.59)], 0.70, 0.68, col)
		for z: float in [-1.35, 1.3]:
			for x: float in [-0.86, 0.86]:
				for k in 8:
					var a0 := k / 8.0 * TAU
					MeshUtil.add_box(st, Vector3(x, 0.34, z), Vector3(0.24, 0.26, 0.66), Color(0.09, 0.09, 0.10), Basis(Vector3.RIGHT, a0 * 0.5))
				MeshUtil.add_box(st, Vector3(x * 1.13, 0.34, z), Vector3(0.05, 0.3, 0.3), Color(0.6, 0.62, 0.64))
		for x: float in [-0.65, 0.65]:
			MeshUtil.add_box(st, Vector3(x, 0.68, -2.15), Vector3(0.36, 0.16, 0.06), Color(1.0, 0.97, 0.85, 0.0))      # glows at night
			MeshUtil.add_box(st, Vector3(x, 0.72, 2.15), Vector3(0.36, 0.14, 0.06), Color(0.75, 0.08, 0.06)))
	b.add_child(mi)
	b.position = p
	b.rotation.y = a
	b.set_meta("driven", true)
	var l := SpotLight3D.new()
	l.name = "Beam"
	l.position = Vector3(0, 0.75, -2.2)
	l.rotation.x = -0.16
	l.light_color = Color(1.0, 0.93, 0.78)
	l.light_energy = 5.0
	l.spot_range = 17.0
	l.spot_angle = 26.0
	l.light_specular = 0.2
	l.visible = traffic != null and traffic.headlights
	b.add_child(l)
	return b

## Side outline extruded along x; the top edge can be narrower (w1) than the bottom (w0).
static func _extrude(st: SurfaceTool, pts: Array, w0: float, w1: float, col: Color) -> void:
	var lo := INF
	var hi := -INF
	for p in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var l := []
	var r := []
	for p in pts:
		var w := lerpf(w0, w1, (p.y - lo) / maxf(hi - lo, 0.01))
		l.append(Vector3(-w, p.y, p.x))
		r.append(Vector3(w, p.y, p.x))
	var c := Vector3(0, (lo + hi) * 0.5, 0)
	var n := pts.size()
	for i in n:
		var j := (i + 1) % n
		var mid: Vector3 = (l[i] + r[j]) * 0.5 - c
		BlastFx._face(st, [l[i], l[j], r[j]], mid, col)
		BlastFx._face(st, [l[i], r[j], r[i]], mid, col)
	for i in range(1, n - 1):
		BlastFx._face(st, [l[0], l[i], l[i + 1]], Vector3.LEFT, col)
		BlastFx._face(st, [r[0], r[i], r[i + 1]], Vector3.RIGHT, col)

func _lamp(p: Vector3, a: float) -> void:
	var b := _body(3.0, true)
	_solid(b, Vector3(0.3, 6.4, 0.3), Vector3(0, 3.2, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("lamp", func(st: SurfaceTool):
		var c := Color(0.20, 0.22, 0.25)
		MeshUtil.add_box(st, Vector3(0, 0.25, 0), Vector3(0.36, 0.5, 0.36), c)
		MeshUtil.add_box(st, Vector3(0, 3.2, 0), Vector3(0.16, 6.4, 0.16), c)
		MeshUtil.add_box(st, Vector3(0.9, 6.35, 0), Vector3(1.9, 0.12, 0.12), c)
		MeshUtil.add_box(st, Vector3(0, -0.6, 0), Vector3(0.5, 1.2, 0.5), Color(0.62, 0.61, 0.59)))   # footing in the ground
	b.add_child(mi)
	b.position = p
	b.rotation.y = a
	var head := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.1, 0.28)
	head.mesh = bm
	head.position = Vector3(1.7, 6.28, 0)
	head.material_override = _lamp_off
	b.add_child(head)
	var l := SpotLight3D.new()
	l.position = Vector3(1.7, 6.2, 0)
	l.rotation.x = -PI * 0.5
	l.light_color = Color(1.0, 0.80, 0.52)
	l.light_energy = 14.0
	l.spot_range = 15.0
	l.spot_angle = 60.0
	l.spot_angle_attenuation = 1.1
	l.light_specular = 0.3
	l.visible = false
	b.add_child(l)
	lamps.append({"body": b, "head": head, "light": l, "power": true, "at": randf_range(0.45, 0.75)})

## Street lamps burn while it is dark, they have electricity and they still stand.
func _show_lamps() -> void:
	for l in lamps:
		if not is_instance_valid(l.body):
			continue
		var on: bool = night > l.at and l.power and l.body.freeze
		if on != l.light.visible:
			l.light.visible = on
			l.head.material_override = _lamp_on if on else _lamp_off

## A root (or a branch of one): a few tapering pieces that dive away from the trunk.
static func _root(st: SurfaceTool, rng: RandomNumberGenerator, from: Vector3, a: float, dive: float, thick: float, len: float, forks: int) -> void:
	var at := from
	var n := 3
	for i in n:
		var l := len / n
		var dir := Vector3(cos(a) * cos(dive), -sin(dive), sin(a) * cos(dive))
		var w := thick * (1.0 - i * 0.27)
		var side := dir.cross(Vector3.UP).normalized()
		MeshUtil.add_box(st, at + dir * l * 0.5, Vector3(w, w, l + w * 0.5), BARK.lightened(0.10 + 0.05 * i), Basis(side, dir.cross(side) * -1.0, -dir).orthonormalized())
		at += dir * l
		if forks > 0 and i < n - 1:
			_root(st, rng, at, a + rng.randf_range(0.5, 1.0) * (1.0 if i % 2 == 0 else -1.0), dive + rng.randf_range(-0.15, 0.5), w * 0.6, len * rng.randf_range(0.4, 0.6), 0)
		a += rng.randf_range(-0.35, 0.35)
		dive = clampf(dive + rng.randf_range(-0.05, 0.35), 0.1, 1.35)

func _tree(p: Vector3, i: int) -> void:
	var b := _body(6.0, true)
	b.set_meta("tree", true)
	_solid(b, Vector3(0.4, 3.4, 0.4), Vector3(0, 1.75, 0))
	_solid(b, Vector3(1.8, 1.6, 1.8), Vector3(0, 4.0, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("tree_roots_%d" % (i % 3), func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = i % 3 + 2
		MeshUtil.add_box(st, Vector3(0, 1.4, 0), Vector3(0.32, 3.0, 0.32), BARK)
		for k in 6:
			var c: Color = [Color(0.27, 0.52, 0.24), Color(0.34, 0.60, 0.27), Color(0.22, 0.46, 0.22)][k % 3]
			var o := Vector3(rng.randf_range(-0.75, 0.75), 3.3 + k * 0.32, rng.randf_range(-0.75, 0.75))
			MeshUtil.add_box(st, o, Vector3.ONE * rng.randf_range(1.2, 1.9), c, Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())))
		# the earth the roots hold on to, and the roots themselves: they reach out under the pavement,
		# so a hole dug next to a tree cuts through them
		var ring := []
		for k in 8:
			var a := k / 8.0 * TAU + rng.randf_range(-0.2, 0.2)
			ring.append(Vector2(cos(a), sin(a)) * rng.randf_range(0.75, 1.0))
		var earth := Color(0.36, 0.24, 0.16)
		BlastFx._prism(st, ring, -0.12, -0.55, earth, 1.08, 0.8)
		BlastFx._prism(st, ring, -0.55, -1.15, earth.darkened(0.12), 0.5, 1.08)
		for k in 7:
			_root(st, rng, Vector3(0, -0.3, 0), k / 7.0 * TAU + rng.randf_range(-0.25, 0.25), rng.randf_range(0.18, 0.6), 0.2, rng.randf_range(2.0, 3.0), 1)
		_root(st, rng, Vector3(0, -0.8, 0), rng.randf() * TAU, 1.3, 0.18, 1.5, 1))
	b.add_child(mi)
	b.position = p
	b.rotation.y = i * 1.3

## How well the soil still holds a tree: x = share of its roots in solid ground, and the side that is gone.
func _root_hold(p: Vector3) -> Array:
	var held := 0
	var gone := Vector3.ZERO
	for k in 8:
		var o := Vector3(cos(k / 8.0 * TAU), 0, sin(k / 8.0 * TAU)) * 1.7
		if terrain.solid_at(p + o + Vector3(0, -1.0, 0)):
			held += 1
		else:
			gone += o
	if not terrain.solid_at(p + Vector3(0, -1.0, 0)):
		held = 0
	return [held / 8.0, gone.normalized()]

## The tree comes out with its roots and a ball of earth; clods drop off and a pit stays behind.
func _uproot(b: RigidBody3D, lean: Vector3) -> void:
	var at := b.global_position
	b.freeze = false
	if terrain.solid_at(at + Vector3(0, -1, 0)):
		terrain.carve(at + Vector3(0, -0.2, 0), 1.5, true)
	if lean != Vector3.ZERO:
		b.angular_velocity = Vector3.UP.cross(lean) * 1.1
	fx.puff(at + Vector3(0, 0.3, 0), 1.3, 8)
	for k in 5:
		var c := blast_fx._chunk(Vector3.ONE * randf_range(0.3, 0.6), 2, false)
		var a := randf() * TAU
		c.position = at + Vector3(cos(a) * 1.3, 0.5, sin(a) * 1.3)
		c.linear_velocity = Vector3(cos(a) * 2.0, randf_range(2.0, 5.0), sin(a) * 2.0)
	sfx.play("wood_crack", at, -4.0, 1.0, 0.25, 0.12)
	# the ball of earth starts to bump into things once it is out of its hole
	get_tree().create_timer(0.6, false, true).timeout.connect(func():
		if is_instance_valid(b):
			var cs := CollisionShape3D.new()
			var sh := SphereShape3D.new()
			sh.radius = 0.75
			cs.shape = sh
			cs.position = Vector3(0, -0.5, 0)
			b.add_child(cs))

# ---------------------------------------------------------------- electricity, day and night

func _wire_up() -> void:
	for l in lamps:
		grid.connect_load("lamp", l.body.position, PowerGrid.district(l.body.position), func(on: bool):
			l.power = on
			_show_lamps())
	for s in towers:
		var mine := {"on": true}
		grid.connect_load("tower", s.position, PowerGrid.district(s.position), func(on: bool):
			if on == mine.on:
				return
			mine.on = on
			for p in s.pieces:
				if is_instance_valid(p) and p.home and not p.released:
					_piece_power(p, on))
		s.piece_released.connect(func(p: Piece):      # a wall that has come off has no electricity
			if p.home:
				_piece_power(p, false))
	grid.connect_load("signals", Vector3(0, 5, 0), "cross", func(on: bool): traffic.powered = on)
	for k in 3:
		var side: String = ["north", "east", "south"][k]
		var at: Vector3 = [Vector3(0, 0, -60), Vector3(60, 0, 0), Vector3(0, 0, 60)][k]
		grid.connect_load(side, at, side, func(on: bool):
			var v: Vector3 = _facade.get_shader_parameter("power")
			v[k] = 1.0 if on else 0.0
			_facade.set_shader_parameter("power", v))

func _piece_power(p: Piece, on: bool) -> void:
	for c in p.get_children():
		if c is MeshInstance3D:
			c.material_override = null if on else MeshUtil.dark_material()

## 0 day .. 1 night
func set_night(n: float) -> void:
	night = n
	var dusk := 4.0 * n * (1.0 - n)
	_sky.sky_top_color = Color(0.27, 0.50, 0.84).lerp(Color(0.035, 0.06, 0.16), n)
	_sky.sky_horizon_color = Color(0.76, 0.84, 0.92).lerp(Color(0.14, 0.20, 0.37), n).lerp(Color(1.0, 0.56, 0.36), dusk * 0.7)
	_sky.ground_horizon_color = _sky.sky_horizon_color
	_sky.ground_bottom_color = Color(0.5, 0.52, 0.55).lerp(Color(0.04, 0.06, 0.12), n)
	_env.fog_light_color = _sky.sky_horizon_color
	_env.ambient_light_energy = lerpf(0.42, 1.5, n)
	_env.glow_intensity = lerpf(0.3, 0.7, n)
	sun.light_color = Color(1.0, 0.96, 0.88).lerp(Color(0.50, 0.64, 1.0), n).lerp(Color(1.0, 0.60, 0.36), dusk * 0.8)
	sun.light_energy = lerpf(1.15, 0.32, n)
	RenderingServer.global_shader_parameter_set("night", n)
	blast_fx.set_night(n)
	_show_lamps()
	traffic.headlights = n > 0.4

# ---------------------------------------------------------------- bombs

func ground_kind(p: Vector3) -> int:
	var near := minf(absf(p.x), absf(p.z))
	return 0 if near < 5.4 else (1 if near < 9.2 else 2)

func drop(at: Vector3, i: int) -> void:
	var r: float = SIZES[i]
	var b := MeshInstance3D.new()
	b.mesh = MeshUtil.cached("bomb", func(st: SurfaceTool):
		_extrude(st, [Vector2(-1.0, -0.35), Vector2(0.7, -0.35), Vector2(1.2, 0.0), Vector2(0.7, 0.35), Vector2(-1.0, 0.35)], 0.35, 0.35, Color(0.22, 0.26, 0.24))
		MeshUtil.add_box(st, Vector3(0, 0, 0.3), Vector3(0.74, 0.74, 0.22), Color(0.92, 0.72, 0.16))
		for a: float in [0.0, PI * 0.5]:
			MeshUtil.add_box(st, Vector3(0, 0, -1.2), Vector3(1.1, 0.06, 0.6), Color(0.22, 0.26, 0.24), Basis(Vector3.BACK, a)))
	b.scale = Vector3.ONE * (0.6 + r * 0.12)
	b.rotation.x = PI * 0.5          # nose down
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(b)
	b.position = at + Vector3(0, 60, 0)
	sfx.play("heavy_whoosh", at, 0.0, 0.7, 0.05)
	var tw := create_tween()
	tw.tween_property(b, "position", at + Vector3(0, 0.6, 0), 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		b.queue_free()
		detonate(at, r))

func detonate(p: Vector3, r: float) -> void:
	bombs += 1
	terrain.carve(p, r)
	fx.explosion(p + Vector3.UP * r * 0.15, r * 0.75, night, false)
	blast_fx.ground_blast(p, r)
	sfx.play("explosion", p, 5.0, 1.1 - r * 0.035, 0.05)
	if r > 5.0:
		sfx.play("collapse_rumble", p, 0.0, 0.85, 0.3)
	add_trauma(0.45 + r * 0.05)
	hit_stop(0.06 + r * 0.006)

## The hole is there: now everything on it, in it and around it reacts. Spread over a few ticks,
## so that a big blast does not freeze the picture.
func _on_carved(c: Vector3, r: float) -> void:
	reacting += 1
	var t0 := Time.get_ticks_usec()
	traffic.blast(c, r)
	people.blast(c, r)
	_loose.append_array(subway.blast(c, r))
	_loose.append_array(water.blast(c, r, subway.breached, terrain.solid_at))
	_loose.append_array(grid.blast(c, r, terrain.solid_at))
	while _loose.size() > 150:
		var old: RigidBody3D = _loose.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	cost[0] = Time.get_ticks_usec() - t0
	await get_tree().physics_frame
	t0 = Time.get_ticks_usec()
	for s in towers:
		var near := Vector2(maxf(absf(c.x - s.position.x) - s.bays_x * 1.5, 0.0), maxf(absf(c.z - s.position.z) - s.bays_z * 1.5, 0.0)).length()
		if near > r * 3.2:
			continue
		if near < r * 1.7:
			s.explode(c, 520.0 * r, r * 1.6)
			await get_tree().physics_frame
		s.undermine(terrain.solid_at, c, r)
		for p in s.pieces:       # the pressure wave takes the windows
			if p.glass and is_instance_valid(p):
				var d := p.global_position.distance_to(c) / r
				if d < 3.0 and randf() < 1.25 - d * 0.4:
					s.shatter_window(p, clampf(1.5 - d * 0.4, 0.3, 1.2))
	cost[1] = Time.get_ticks_usec() - t0
	await get_tree().physics_frame
	t0 = Time.get_ticks_usec()
	for b in props:
		if not is_instance_valid(b):
			continue
		var off := b.global_position - c
		var d := off.length()
		var held := terrain.solid_at(b.global_position + Vector3(0, -1.0, 0))
		if b.freeze and b.has_meta("tree"):
			var h := _root_hold(b.global_position)
			if d < r * 1.15 or h[0] < 0.55:
				_uproot(b, h[1])
		elif b.freeze and (d < r * 1.25 or not held):
			b.freeze = false
			b.position.y += 0.05
		if b.freeze or d > r * 2.6:
			continue
		b.sleeping = false
		var f := pow(maxf(0.0, 1.0 - d / (r * 2.2)), 1.3)
		if f > 0.0:
			var out := Vector3(off.x, 0, off.z).normalized()
			b.apply_central_impulse((out * 0.7 + Vector3.UP) * b.mass * f * (7.0 + r * 1.2))
			b.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * b.mass * f * 9.0)
	for b in blast_fx.chunks + _loose:
		if is_instance_valid(b) and b.global_position.distance_to(c) < r * 1.8:
			b.sleeping = false
			b.apply_central_impulse((b.global_position - c).normalized() * b.mass * 5.0)
	grid.refresh()      # a transformer box may have gone over
	_show_lamps()
	cost[2] = Time.get_ticks_usec() - t0
	await get_tree().physics_frame
	t0 = Time.get_ticks_usec()
	if c.y < r * 0.5:      # a bomb on a roof throws no road about
		blast_fx.rubble(c, r, ground_kind, terrain.solid_at)
	cost[3] = Time.get_ticks_usec() - t0
	reacting -= 1
	if _stats:
		print("blast r=%.0f  tunnel+pipe %.1f  towers %.1f  cars+trees %.1f  rubble %.1f ms" % [r, cost[0] / 1000.0, cost[1] / 1000.0, cost[2] / 1000.0, cost[3] / 1000.0])

func add_trauma(a: float) -> void:
	trauma = minf(1.0, trauma + a)

func hit_stop(d: float) -> void:
	_stop_id += 1
	var id := _stop_id
	_stopping = true
	Engine.time_scale = 0.06
	get_tree().create_timer(d, true, false, true).timeout.connect(func():
		if id == _stop_id:
			_stopping = false
			Engine.time_scale = 0.2 if slow else 1.0)

# ---------------------------------------------------------------- input, camera, HUD

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1, KEY_2, KEY_3:
				size_i = e.physical_keycode - KEY_1
			KEY_R:
				Engine.time_scale = 1.0
				get_tree().reload_current_scene()
			KEY_N:
				_night_to = 1.0 - _night_to
			KEY_SPACE:
				slow = not slow
				if not _stopping:
					Engine.time_scale = 0.2 if slow else 1.0
			KEY_K:
				shake_strength = 0.5 if shake_strength == 1.0 else (0.0 if shake_strength == 0.5 else 1.0)
			KEY_M:
				sfx.set_muted(not sfx.muted)
			KEY_H:
				help.visible = not help.visible
			KEY_ESCAPE:
				get_tree().quit()
	elif e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_orbiting = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_clicks.append(e.position)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(10.0, dist * 0.92)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(140.0, dist * 1.08)
	elif e is InputEventMouseMotion and _orbiting:
		yaw -= e.relative.x * 0.005
		pitch = clampf(pitch - e.relative.y * 0.004, deg_to_rad(-85), deg_to_rad(-8))

func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

## Things falling into the water splash.
func _splashes(dt: float) -> void:
	if water.pools.is_empty():
		return
	var lists: Array = [props, blast_fx.chunks, _loose, subway.cars]
	for s in towers:
		lists.append(s.dynamic)
	for l in lists:
		for b in l:
			if is_instance_valid(b) and not b.freeze and not b.sleeping and water.dip(b, dt):
				sfx.play("water_splash", b.global_position, -4.0, clampf(1.25 - b.mass * 0.012, 0.6, 1.2), 0.09, 0.12)

func _physics_process(dt: float) -> void:
	t += dt
	_splashes(dt)
	if _jet_sound:      # quieter as the pressure drops
		var age: float = INF
		for j in water.jets:
			age = minf(age, j[4])
		_jet_sound.volume_db = lerpf(0.0, -12.0, smoothstep(2.0, 7.0, age)) if age < INF else -60.0
	for d in _drops:
		if t >= d[0] and d.size() == 3:
			d.append(true)
			drop(d[1], d[2])
	for c: Vector2 in _clicks:
		var from := cam.project_ray_origin(c)
		var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(c) * 500.0)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			drop(hit.position, size_i)
	_clicks.clear()

func _process(dt: float) -> void:
	if t >= _quit_at:
		get_tree().quit()
	var real_dt := dt / maxf(Engine.time_scale, 0.0001)
	if night != _night_to:
		set_night(move_toward(night, _night_to, real_dt / 3.0))
	yaw += (_key(KEY_LEFT) - _key(KEY_RIGHT)) * real_dt * 1.2
	pitch = clampf(pitch + (_key(KEY_DOWN) - _key(KEY_UP)) * real_dt * 0.8, deg_to_rad(-85), deg_to_rad(-8))
	var move := Vector3(_key(KEY_D) - _key(KEY_A), 0, _key(KEY_S) - _key(KEY_W)).rotated(Vector3.UP, yaw)
	target += move * real_dt * dist * 0.6
	target.x = clampf(target.x, -38, 38)
	target.z = clampf(target.z, -38, 38)
	cam.global_position = target + Vector3(0, 0, dist).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	cam.look_at(target)
	trauma = maxf(trauma - 0.9 * real_dt, 0.0)
	var shk := trauma * trauma * shake_strength
	_shake_t += real_dt * 28.0
	if shk > 0.0:
		var b := cam.global_basis
		cam.global_position += b.x * sin(_shake_t * 1.7) * shk * 1.2 + b.y * sin(_shake_t * 2.3 + 1.0) * shk * 0.9
		cam.rotate_object_local(Vector3.FORWARD, sin(_shake_t * 1.1) * shk * 0.03)
	_acc -= real_dt
	if _acc <= 0.0:
		_acc = 0.2
		hud.text = "%s%s\n%d fps" % [NAMES[size_i].to_upper(), "   SLOW MOTION" if slow else "", Engine.get_frames_per_second()]
	if _stats and t > 1.0:
		_frames += 1
		_slowest.append([snappedf(real_dt * 1000.0, 0.1), snappedf(t, 0.01), snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1), snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1), Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)])
	for s in _shots:
		if t >= s[0] and s.size() == 2:
			s.append(true)
			get_viewport().get_texture().get_image().save_png(s[1])

func _exit_tree() -> void:
	if _stats and _slowest.size() > 0:
		var ms := _slowest.map(func(a): return a[0])
		var avg: float = ms.reduce(func(a, b): return a + b, 0.0) / ms.size()
		_slowest.sort_custom(func(a, b): return a[0] > b[0])
		print("STATS avg %.2f ms (%.0f fps)  slowest [ms, at s, physics ms, process ms, moving]: %s  lost pieces %s" % [avg, 1000.0 / avg, _slowest.slice(0, 6), towers.map(func(s): return s.fallen_out)])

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
	help.text = "LEFT CLICK drop a bomb · 1 / 2 / 3 bomb size · SPACE slow motion · N day / night · R start over\nW A S D move · right-drag or arrows look around · wheel zoom · K camera shake · M mute · H hide help"
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_left = 24
	help.offset_top = -66
	layer.add_child(help)
	hud.visible = not _clean
	help.visible = not _clean
