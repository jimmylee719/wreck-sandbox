extends Node3D
## C01–C09, C13, C14: a city district on an island, from the rooftops down to the bedrock. Drop bombs on it.
##   godot --path . res://crossing.tscn
## For recordings and tests (after `--`):  --drop=x,z,size@t   --shot=/path.png@t   --cam=yaw,pitch,dist,x,y,z
##   --fire=weapon,x,z@t   --quit-after=s   --clean   --stats   --follow=s (goes to the monster then)

const SIZES := [4.0, 7.0, 11.0]
const BARK := Color(0.42, 0.30, 0.20)

var terrain: DigTerrain
var metro: Metro
var utilities: Utilities
var water: WaterMain                   # under the middle street
var skyway: Skyway
var pranks: Mischief
var hero: Hero                        # the player's own child (C39)
var forces: Forces                    # how loose things land, float and sink (C49)
var waters: Array[WaterMain] = []      # one per east-west street
var grid: PowerGrid
var buildings: Buildings
var scenery: Scenery
var lamps: Array = []                  # [{item, light, power, at, on}]
var _heads: MultiMesh                  # the lit heads of the street lamps
var _dark := Image.create(10, 10, false, Image.FORMAT_L8)      # which blocks have electricity, for the ground shader
var _dark_tex: ImageTexture
var _sea: ShaderMaterial
var night := 0.0                       # 0 day .. 1 night
var _night_to := 0.0
var city := CityLife.new()             # the clock and everybody's plans
var _sky: ProceduralSkyMaterial
var _env: Environment
var _lamp_on := StandardMaterial3D.new()
var towers: Array[Structure] = []
var props: Array[RigidBody3D] = []     # cars, lamps, trees: fixed ones let go when the ground under them goes
var traffic: Traffic
var people: People
var railway: Railway
var park: Park
var fx: Fx
var blast_fx: BlastFx
var sfx: Sfx
var cam: Camera3D
var menu: Menu
var arsenal: Arsenal
var fires: Fires
var response: Response
var war: War                          # the army against beasts and swarms
var might: Might                      # blows, throws and landings of whoever is stronger than a man
var depths: Depths                    # what sleeps below
var tv := false                  # looking through the camera of the news helicopter
var _pick := false               # the next click looks into a building instead of bombing it
var _asked: Array = []                 # where the player pointed to look into a building
var _open: Structure                   # the one without its skin
var _open_at := Vector3.INF            # for pictures
var sun: DirectionalLight3D

var weapon := Arsenal.BIG
var bombs := 0
var reacting := 0                # blasts whose effects are still being worked out
var cost := [0, 0, 0, 0]
var t := 0.0
var yaw := deg_to_rad(12.0)
var pitch := deg_to_rad(-38.0)
var dist := 44.0
var target := Vector3(0, 1.0, 0)
var trauma := 0.0
const WAVE_LOOP := 19.5           # seconds until the sea repeats exactly
const SHAKE := 0.4               # more than this makes people dizzy
var shake_strength := 1.0
var slow := false
var _shake_t := 0.0
var _wind := 0.0
var _orbiting := false
var _clicks: Array = []
var _drops: Array = []
var _fire: Array = []
var _shots: Array = []
var _stats := false
var _clean := false
var bestiary: Bestiary
var volcano: Volcano
var trifles: Trifles
var events: Events
var daily: Daily
var cycles: Cycles
var herd: Animals
var farm: Farm
var zoo: Zoo
var aquarium: Aquarium
var outlet: Outlet
var curbside: Curbside
var bank: Bank
var facades: Facades
var highway: Highway
var buses: Buses
var toys: Toys
var missions: Missions
var front: Front
var music: Music
var recorder: Recorder
var opening: Opening
var pad := false                 # the last thing the player touched was a gamepad
var _seed := 0                    # where the beasts sleep: 0 somewhere else every time
var _wakes: Array = []
var _alone := false              # nobody comes to help (for tests of the destruction itself)
var _peel := 0                   # layers of the street taken off to look inside
var _quit_at := INF
var _frames := 0
var _slowest: Array = []
var _acc := 0.0
var _seen := -1
var _wild := 0                   # monsters that were loose at that time
var _follow := INF               # test: press "scene" at this time
var _train_sounds: Array[AudioStreamPlayer3D] = []
var _rail_sounds: Array[AudioStreamPlayer3D] = []
var _jet_sound: AudioStreamPlayer3D
var _river_mat: ShaderMaterial
var country: Country
var airport: Airport
var parachutes: Parachutes
var _lift := 0.0                  # how far above the ground the camera looks
var _loose: Array[RigidBody3D] = []     # tunnel and pipe bits
var _things: Array[RigidBody3D] = []    # furniture
var _spills := 0
var _spill_tick := 0
var _lavas: Array[OmniLight3D] = []

func _ready() -> void:
	Engine.time_scale = 1.0
	Saves.begin()
	Sfx.buses()
	get_tree().auto_accept_quit = false
	_parse_args()
	var saved := Saves.pending
	Saves.pending = {}
	if not saved.is_empty():
		Saves.before(self, saved)
	Missions.before(self)
	if _seed == 0:
		_seed = randi_range(1, 1 << 30)
	_light()
	City.plan()
	Highway.plan()
	add_child(city)
	city.setup()
	_night_to = city.night()
	terrain = DigTerrain.new()
	add_child(terrain)
	terrain.setup(Metro.plan_voids())
	terrain.carved.connect(_on_carved)
	terrain.slumped.connect(_on_slumped)
	_dark.fill(Color.WHITE)
	_dark_tex = ImageTexture.create_from_image(_dark)
	terrain.mat.set_shader_parameter("power_tex", _dark_tex)
	_ocean()
	metro = Metro.new()
	metro.ground = terrain.mat
	metro.peel = _peel
	add_child(metro)
	metro.setup()
	utilities = Utilities.new()
	add_child(utilities)
	utilities.ignited.connect(func(p: Vector3): sfx.play("explosion", p, -4.0, 1.5, 0.4))
	for k in range(-City.R, City.R + 1):
		var w := WaterMain.new()
		w.position.z = k * City.BLOCK
		add_child(w)
		waters.append(w)
	water = waters[City.R]
	grid = PowerGrid.new()
	add_child(grid)
	grid.setup(func() -> RigidBody3D:
		var b := _body(6.0, true)
		_solid(b, Vector3(0.95, 1.5, 1.7), Vector3(0, 0.8, 0))
		return b)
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
	forces = Forces.new()
	add_child(forces)
	forces.setup(self)
	might = Might.new()
	add_child(might)
	might.setup(self)
	for w in waters:
		w.mist = blast_fx.puff_mesh
	for r in SIZES:
		blast_fx.prepare(r)
	fires = Fires.new()
	fires.terrain = terrain
	add_child(fires)
	sfx = Sfx.new()
	add_child(sfx)
	sfx.make_loop("ambience_wind_loop", self, -24.0)
	buildings = Buildings.new()
	add_child(buildings)
	buildings.life = city
	buildings.built.connect(_on_built)
	buildings.relit.connect(_tower_power)
	buildings.setup(towers)
	var poles := _street_things()
	traffic = Traffic.new()
	traffic.terrain = terrain
	traffic.make_car = _car
	add_child(traffic)
	traffic.life = city
	country = Country.new()
	country.life = city
	country.traffic = traffic
	country.terrain = terrain
	country.buildings = buildings
	country.make_car = _car
	traffic.country = country
	country.setup()
	add_child(country)
	traffic.setup(170, poles)
	railway = Railway.new()
	railway.buildings = buildings
	railway.traffic = traffic
	add_child(railway)
	railway.setup()
	park = Park.new()
	park.life = city
	park.buildings = buildings
	park.terrain = terrain
	park.traffic = traffic
	park.railway = railway
	park.scenery = scenery
	add_child(park)
	people = People.new()
	people.park = park
	park.people = people
	people.life = city
	people.buildings = buildings
	people.railway = railway
	people.metro = metro
	people.terrain = terrain
	people.traffic = traffic
	add_child(people)
	daily = Daily.new()
	daily.life = city
	daily.people = people
	daily.terrain = terrain
	daily.buildings = buildings
	daily.scenery = scenery
	daily.sfx = sfx
	people.daily = daily
	add_child(daily)
	daily.setup()
	traffic.daily = daily
	park.setup()
	people.setup()
	traffic.people = people
	country.people = people
	cycles = Cycles.new()
	cycles.traffic = traffic
	cycles.people = people
	cycles.life = city
	cycles.terrain = terrain
	cycles.daily = daily
	add_child(cycles)
	cycles.setup()
	traffic.cycles = cycles
	curbside = Curbside.new()
	curbside.scene = self
	add_child(curbside)
	curbside.setup()
	highway = Highway.new()
	highway.scene = self
	highway.traffic = traffic
	add_child(highway)
	highway.setup()
	traffic.highway = highway
	facades = Facades.new()
	facades.scene = self
	add_child(facades)
	facades.setup()
	skyway = Skyway.new()
	skyway.scene = self
	add_child(skyway)
	skyway.setup()
	bank = Bank.new()
	bank.scene = self
	add_child(bank)
	bank.setup()
	buses = Buses.new()
	buses.traffic = traffic
	buses.people = people
	buses.life = city
	add_child(buses)
	buses.setup()
	traffic.buses = buses
	herd = Animals.new()
	herd.scene = self
	add_child(herd)
	farm = Farm.new()
	farm.scene = self
	farm.herd = herd
	add_child(farm)
	farm.setup()
	zoo = Zoo.new()
	zoo.scene = self
	zoo.herd = herd
	add_child(zoo)
	zoo.setup()
	aquarium = Aquarium.new()
	aquarium.scene = self
	add_child(aquarium)
	aquarium.setup()
	outlet = Outlet.new()
	outlet.scene = self
	add_child(outlet)
	outlet.setup()
	herd.start()
	country.herd = herd
	people.fright.connect(herd.scare)
	traffic.honk.connect(func(p: Vector3): sfx.play("car_horn", p, -8.0, 1.0, 0.5, 0.15))
	traffic.screech.connect(func(p: Vector3): sfx.play("tyre_screech", p, -6.0, 1.0, 0.25, 0.12))
	people.splash.connect(func(p: Vector3): _sea_splash(p, 0.7))
	park.shriek.connect(func(p: Vector3): sfx.play("scream", p, -14.0, 1.15, 1.2, 0.2))
	park.freed.connect(func(what: String, p: Vector3):
		sfx.play("cable_creak", p, 4.0, 0.6 if what == "wheel" else 0.9, 0.1)
		sfx.play("concrete_break", p, 0.0, 0.7, 0.1))
	park.crash.connect(func(p: Vector3, power: float):
		fx.puff(p, clampf(power * 0.25, 0.8, 3.0), 10, power > 6.0)
		sfx.play("concrete_break", p, clampf(power - 6.0, -8.0, 3.0), 0.75, 0.1)
		if power > 5.0:
			sfx.play("collapse_rumble", p, 1.0, 0.9, 0.4)
			add_trauma(clampf(power * 0.05, 0.2, 0.7) * clampf(140.0 / maxf(p.distance_to(cam.global_position), 1.0), 0.15, 1.0)))
	people.scream.connect(func(p: Vector3): sfx.play("scream", p, -10.0, 1.05, 0.35, 0.22))
	sfx.make_loop("city_street", self, -20.0)
	for tr in railway.trains:
		var rs := AudioStreamPlayer3D.new()
		rs.bus = &"World"
		rs.stream = sfx.clip("train_pass")
		rs.unit_size = 22.0
		rs.pitch_scale = 1.18
		rs.volume_db = -7.0
		tr.cars[1].add_child(rs)
		_rail_sounds.append(rs)
	railway.passing.connect(func(tr: Railway.Train): _rail_sounds[tr.index].play())
	railway.chime.connect(func(p: Vector3):
		if p.distance_to(target) < 160.0:
			sfx.play("door_chime", p, -8.0, 1.0, 1.0, 0.0))
	railway.derailed.connect(func(tr: Railway.Train):
		_rail_sounds[tr.index].stop()
		sfx.play("collapse_rumble", tr.cars[0].global_position, 2.0, 1.3, 0.4))
	railway.fell.connect(func(p: Vector3, size: float):
		fx.puff(p, 2.6 * size, 14)
		sfx.play("concrete_break", p, 2.0, 0.8, 0.1)
		if size > 0.8:
			sfx.play("collapse_rumble", p, 0.0, 1.1, 0.4)
			add_trauma(0.35 * clampf(120.0 / maxf(p.distance_to(cam.global_position), 1.0), 0.2, 1.0)))
	airport = Airport.new()
	airport.life = city
	airport.terrain = terrain
	airport.buildings = buildings
	airport.fires = fires
	airport.fx = fx
	airport.sfx = sfx
	airport.props = props
	airport.crash = detonate
	airport.jump = func(at: Vector3, n: int, v: Vector3): parachutes.drop(at, n, v)
	airport.out = func(at: Vector3, from: Vector3, n: int): response._out_of(at, from, n)
	add_child(airport)
	airport.setup()
	airport.splash.connect(_sea_splash)
	_wire_up()
	grid.spark.connect(func(p: Vector3): sfx.play("spark_zap", p, -6.0, 1.0, 0.12, 0.2))
	grid.went_dark.connect(func(p: Vector3, _w: String): sfx.play("power_down", p, -8.0, 0.8, 2.0, 0.05))
	set_night(_night_to)
	metro.collapsed.connect(func(p: Vector3):
		sfx.play("collapse_rumble", p, 1.0, 1.0, 0.4)
		fx.puff(p + Vector3(0, 2, 0), 3.0, 16)
		add_trauma(0.3))
	metro.closed.connect(func(h: Metro.Hall): people.forget(h))
	metro.opened.connect(func(_t: Railway.Train, s: Metro.Stop):
		if s.hall.shown and s.far(target) < 90.0:
			sfx.play("door_chime", Vector3(0, Metro.PLATFORM + 2.0, s.hall.z), -8.0, 1.12, 1.0, 0.0))
	metro.derailed.connect(func(p: Vector3, _s: float):
		sfx.play("collapse_rumble", p, 2.0, 1.25, 0.5)
		add_trauma(0.3))
	for w in waters:
		w.burst.connect(func(p: Vector3):
			if _jet_sound == null:
				_jet_sound = sfx.make_loop("water_jet_loop", self, 0.0) as AudioStreamPlayer3D
			_jet_sound.position = p)
	for tr in metro.trains:
		var ps := AudioStreamPlayer3D.new()
		ps.bus = &"World"
		ps.stream = sfx.clip("train_pass")
		ps.unit_size = 24.0
		tr.cars[1].add_child(ps)
		_train_sounds.append(ps)
	metro.passing.connect(func(k: int):
		_train_sounds[k].volume_db = -3.0 if metro.open_near(target, 20.0) else -13.0      # muffled while it is underground
		_train_sounds[k].play())
	metro.derailed.connect(func(_p: Vector3, _s: float):
		for k in metro.trains.size():
			if not metro.trains[k].running:
				_train_sounds[k].stop())
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.3
	cam.far = 9000.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	arsenal = Arsenal.new()
	arsenal.scene = self
	add_child(arsenal)
	arsenal.setup()
	response = Response.new()
	response.scene = self
	response.fires = fires
	response.people = people
	response.traffic = traffic
	response.terrain = terrain
	response.buildings = buildings
	response.arsenal = arsenal
	response.enabled = not _alone
	add_child(response)
	response.setup()
	parachutes = Parachutes.new()
	parachutes.scene = self
	add_child(parachutes)
	parachutes.setup()
	traffic.wrecked = func(at: Vector3): response._out_of(at + Vector3(1.6, 0, 1.6), at, 1)
	war = War.new()
	war.scene = self
	war.enabled = not _alone
	add_child(war)
	war.setup()
	depths = Depths.new()
	depths.scene = self
	add_child(depths)
	depths.setup(_seed)
	depths.woken.connect(war.add)
	events = Events.new()
	events.scene = self
	add_child(events)
	toys = Toys.new()
	toys.scene = self
	add_child(toys)
	trifles = Trifles.new()
	trifles.scene = self
	add_child(trifles)
	volcano = Volcano.new()
	volcano.scene = self
	add_child(volcano)
	volcano.setup()
	bestiary = Bestiary.new()
	bestiary.scene = self
	add_child(bestiary)
	_build_menu()
	missions = Missions.new()
	add_child(missions)
	missions.setup(self)
	front = Front.new()
	add_child(front)
	front.setup(self)
	recorder = Recorder.new()
	add_child(recorder)
	recorder.setup(self)
	music = Music.new()
	add_child(music)
	music.setup(self)
	menu.locked.connect(func(i: int):
		sfx.play("boing", cam.global_position, -8.0, 1.3)
		front.toast(Lang.f("%s: win stars in the missions first", [Lang.t(Arsenal.LIST[i][0])])))
	if not saved.is_empty():
		Saves.put(self, saved)
	if _open_at < Vector3.INF:
		look_into(City.nearest(_open_at))
	if _peel > 0:
		look_below(_peel)
	if Saves.on and missions.on.is_empty():
		if not Profile.seen_opening:
			opening = Opening.new()
			add_child(opening)
			opening.begin(self)
		elif not Saves.straight:
			front.show_title()
	Saves.straight = false

## Houses the crane is busy with: [building, lifts done].
func repair_sites() -> Array:
	var out := []
	for s in response.repair.sites:
		if s.new and s.asm:
			out.append([s.b.seed, s.asm.i])
	return out

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--drop="):
			var p := v.get_slice("@", 0).split_floats(",")
			_drops.append([float(v.get_slice("@", 1)), Vector3(p[0], Park.DECK if Park.on_deck(p[0], p[1]) else 0.0, p[1]), int(p[2])])
		elif a.begins_with("--fire="):       # weapon,x,z@t
			var p := v.get_slice("@", 0).split_floats(",")
			_fire.append([float(v.get_slice("@", 1)), int(p[0]), Vector3(p[1], 0, p[2])])
		elif a.begins_with("--shot="):
			_shots.append([float(v.get_slice("@", 1)), v.get_slice("@", 0)])
		elif a.begins_with("--cam="):
			var p := v.split_floats(",")
			yaw = deg_to_rad(p[0])
			pitch = deg_to_rad(p[1])
			dist = p[2]
			target = Vector3(p[3], p[4], p[5])
			_lift = p[4]
		elif a.begins_with("--quit-after="):
			_quit_at = float(v)
		elif a == "--night":
			city.hour = 21.0
		elif a.begins_with("--time="):
			city.hour = float(v)
		elif a.begins_with("--day="):
			city.day = int(v)
		elif a.begins_with("--open="):
			_open_at = Vector3(v.split_floats(",")[0], 0, v.split_floats(",")[1])
		elif a.begins_with("--peel="):
			_peel = int(v)
		elif a.begins_with("--seed="):
			_seed = int(v)
		elif a.begins_with("--wake="):       # which,x,z@t
			var p := v.get_slice("@", 0).split_floats(",")
			_wakes.append([float(v.get_slice("@", 1)), int(p[0]), Vector3(p[1], 0, p[2])])
		elif a == "--alone":
			_alone = true
		elif a.begins_with("--speed="):
			city.speed = float(v)
		elif a == "--tv":
			tv = true
		elif a == "--clean":
			_clean = true
		elif a.begins_with("--follow="):
			_follow = float(a.get_slice("=", 1))
		elif a == "--stats":
			_stats = true
			RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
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
	sm.ground_curve = 0.2        # no grey line between sea and sky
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
	env.fog_density = 0.00016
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

## The sea: fine squares along the coast, coarse ones further out, a frame up to the horizon. It reaches a little way
## under the land, so that a hole blown into the beach fills up.
func _ocean() -> void:
	_sea = ShaderMaterial.new()
	_sea.shader = load("res://scripts/water.gdshader")
	_sea.set_shader_parameter("noise_tex", MeshUtil.noise())
	_sea.set_shader_parameter("deep", Color(0.05, 0.40, 0.60))
	const S := 32.0
	const M := 38                # squares from the middle to the edge
	var squares := []
	squares.resize(M * 2)
	var task := WorkerThreadPool.add_group_task(func(i: int):
		var vs := PackedVector3Array()
		var uv := PackedVector2Array()
		for k in M * 2:
			var x := (i - M) * S
			var z := (k - M) * S
			var d := Land.shore(x + S * 0.5, z + S * 0.5)
			if d < -48.0:
				continue
			var n := 4 if d < 290.0 else 1
			for a in n:
				for b in n:
					var q := [Vector2(a, b), Vector2(a + 1, b), Vector2(a + 1, b + 1), Vector2(a, b), Vector2(a + 1, b + 1), Vector2(a, b + 1)]
					for c: Vector2 in q:
						var p := Vector2(x, z) + c * S / n
						vs.append(Vector3(p.x, City.SEA_Y, p.y))
						var out := Land.shore(p.x, p.y)
						if Land.quay(p.x, p.y) < out + 1.0:
							out += 36.0      # deep water at the quay, no surf
						uv.append(Vector2(maxf(out, 4.0), 0))
		squares[i] = [vs, uv]
	, M * 2)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	for s in squares:
		a[Mesh.ARRAY_VERTEX].append_array(s[0])
		a[Mesh.ARRAY_TEX_UV].append_array(s[1])
	const O := M * S
	const FAR := 9500.0
	for r: Rect2 in [Rect2(-FAR, -FAR, FAR * 2, FAR - O), Rect2(-FAR, O, FAR * 2, FAR - O), Rect2(-FAR, -O, FAR - O, O * 2), Rect2(O, -O, FAR - O, O * 2)]:
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var p := r.position + r.size * c
			a[Mesh.ARRAY_VERTEX].append(Vector3(p.x, City.SEA_Y, p.y))
			a[Mesh.ARRAY_TEX_UV].append(Vector2(600, 0))
	var up := PackedVector3Array()
	up.resize(a[Mesh.ARRAY_VERTEX].size())
	up.fill(Vector3.UP)
	a[Mesh.ARRAY_NORMAL] = up
	_water(a, _sea)
	_river_mat = ShaderMaterial.new()
	_river_mat.shader = load("res://scripts/river.gdshader")
	_river_mat.set_shader_parameter("noise_tex", MeshUtil.noise())
	_water(Land.river_mesh(), _river_mat)

func _water(a: Array, mat: Material) -> void:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## A breakable building has taken the place of a painted one.
func _on_built(s: Structure) -> void:
	if s.works == Works.TANK:    # full of fuel: the first plate that comes off sets it alight, and that hits the next tank
		s.piece_released.connect(func(_p: Piece):
			var at := s.position
			await get_tree().create_timer(randf_range(0.35, 1.1), false, true).timeout
			detonate(at + Vector3(0, 0.4, 0), 6.0)
		, CONNECT_ONE_SHOT)
	s.touched.connect(func(b: Node, force: float):
		if b.has_meta("rail"):
			railway.hit(b, force))
	s.piece_released.connect(func(p: Piece):      # a wall that has come off has no electricity
		if p.home:
			s.unbale()
			_piece_power(p, false))
	var b: City.Building = City.buildings[s.home_seed - 1]
	_tower_power(s, buildings.share(b))
	s.spilled.connect(_spill)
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
		add_trauma((0.2 + big * 0.5) * clampf(160.0 / maxf(pos.distance_to(cam.global_position), 1.0), 0.2, 1.0))
		traffic.watch_out(pos, 26.0)
		scenery.ensure(pos, 18.0)
		for i in 3:
			fx.puff(pos + Vector3(randf_range(-4, 4), 0, randf_range(-3, 3)), 2.4 * big + 0.8, 12, true))

## Sofas, desks and shelves fly out of a broken room. Only so many at a time.
func _spill(at: Transform3D, room: int, push: Vector3) -> void:
	if Engine.get_physics_frames() != _spill_tick:
		_spill_tick = Engine.get_physics_frames()
		_spills = 0
	for i in Rooms.things(room).size():
		if _spills >= 10:
			return
		_spills += 1
		var t := Rooms.thing(room, i)
		var b := RigidBody3D.new()
		_solid(b, (t[1] as Vector3).max(Vector3.ONE * 0.1) * 0.94, Vector3.ZERO)
		Matter.make(b, "furniture")
		var mi := MeshInstance3D.new()
		mi.mesh = t[0]
		b.add_child(mi)
		add_child(b)
		b.global_transform = at * Transform3D(Basis.IDENTITY, t[2] + Vector3(0, 0.05, 0))
		b.linear_velocity = push.limit_length(14.0) + Vector3(randf_range(-2, 2), randf_range(0, 3), randf_range(-2, 2))
		b.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
		_things.append(b)
	while _things.size() > 110:
		var old: RigidBody3D = _things.pop_front()
		if is_instance_valid(old):
			old.queue_free()

## Street lamps, traffic lights and trees. Returns the traffic lights for the traffic: [item, crossing, direction].
func _street_things() -> Array:
	scenery = Scenery.new()
	add_child(scenery)
	scenery.make = _real
	scenery.add_mesh("lamp", _lamp_mesh())
	scenery.add_mesh("signal", _signal_mesh())
	var wind := ShaderMaterial.new()
	wind.shader = load("res://scripts/palm.gdshader")
	for v in 3:
		scenery.add_mesh("tree%d" % v, _tree_mesh(v), null, _tree_mesh(v, false))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part in Palms.palm_parts(v):
			st.append_from(part[0], 0, Transform3D(Basis.IDENTITY, part[1]))
		scenery.add_mesh("palm%d" % v, st.commit(), wind)
	scenery.add_mesh("pine", _pine_mesh(), null, _pine_mesh(false))
	for v in 3:                  # the ones in the hills hold on with roots that go deeper
		scenery.add_mesh("wood%d" % v, _tree_mesh(v, true, true), null, _tree_mesh(v, false))
	for w in Land.woods:
		scenery.add("tree", "pine" if w[2] == 0 else "wood%d" % (w[2] - 1), w[0], w[0].x * 1.7, w[1])
	for c in WorksOut.BOXES.size():
		scenery.add_mesh("box%d" % c, MeshUtil.cached("box%d" % c, func(st: SurfaceTool): Works.boxes_into(st, _boxes(WorksOut.box(WorksOut.BOXES[c])), Color.WHITE, Color.WHITE)), null,
			MeshUtil.cached("box_far%d" % c, func(st: SurfaceTool): MeshUtil.add_box(st, Vector3.ZERO, Vector3(6.05, 2.5, 2.42), WorksOut.BOXES[c].darkened(0.05))))
	for b in Outskirts.boxes:
		scenery.add("box", "box%d" % b[2], b[0], b[1])
	for k in 6:
		scenery.add_mesh("fence%d" % k, _fence_mesh(k))
	for f in Outskirts.fences:
		scenery.add("fence", "fence%d" % f[2], f[0], f[1])
	Daily.plan(city.use)
	var props_ := Daily.props()
	Farm.props(props_)
	Zoo.props(props_)
	Outlet.props(props_)
	Aquarium.props(props_)
	for k in props_:
		scenery.add_mesh(k, MeshUtil.cached("prop_" + k, props_[k]))
	for q in Daily.things + Farm.things + Zoo.things + Outlet.things + Aquarium.things:
		scenery.add(q[0], q[1], q[2], q[3])
	for l in City.lamps + Outskirts.lamps:
		if Metro.blocked(l[0].x, l[0].z, 0.4):
			continue
		var item := scenery.add("lamp", "lamp", l[0], l[1])
		var li := SpotLight3D.new()
		li.transform = Scenery.xform(item) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(1.7, 6.2, 0))
		li.light_color = Color(1.0, 0.80, 0.52)
		li.light_energy = 14.0
		li.spot_range = 15.0
		li.spot_angle = 60.0
		li.spot_angle_attenuation = 1.1
		li.light_specular = 0.3
		li.distance_fade_enabled = true      # further away the ground shader paints the light
		li.distance_fade_begin = 95.0
		li.distance_fade_length = 40.0
		li.visible = false
		add_child(li)
		lamps.append({"item": item, "light": li, "power": true, "at": randf_range(0.45, 0.75), "on": false})
	var bm := BoxMesh.new()
	bm.size = Vector3(0.74, 0.13, 0.32)
	bm.material = _lamp_on
	_heads = MultiMesh.new()
	_heads.transform_format = MultiMesh.TRANSFORM_3D
	_heads.mesh = bm
	_heads.instance_count = lamps.size()
	var mi := MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.multimesh = _heads
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	for i in lamps.size():
		_heads.set_instance_transform(i, HIDDEN)
	var i := 0
	for p in City.street_trees + City.park_trees + Outskirts.trees:
		i += 1
		if Metro.blocked(p.x, p.z, 0.8):
			continue
		scenery.add("tree", "tree%d" % (i % 3), p, i * 1.3)
	for p in City.palms:
		i += 1
		scenery.add("palm", "palm%d" % (i % 3), p - Vector3(0, 0.1, 0), i * 2.1, 0.85 + (i % 7) * 0.045)
	var poles := []
	for c in Traffic.corners():
		var d: Vector3 = c[1]
		poles.append([scenery.add("signal", "signal", c[0] + d * 12.6 + Traffic.right(d) * 6.3, atan2(-d.x, -d.z)), c[0], d])
	scenery.finish()
	return poles

const HIDDEN := Transform3D(Basis(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001)), Vector3(0, -90, 0))

## The body of a street lamp, tree... once a blast comes near.
func _real(i: Scenery.Item) -> RigidBody3D:
	var b := _body(1.0, true)
	match i.kind:
		"lamp":
			_solid(b, Vector3(0.3, 6.4, 0.3), Vector3(0, 3.2, 0))
		"signal":
			_solid(b, Vector3(0.3, 5.8, 0.3), Vector3(0, 2.9, 0))
			_solid(b, Vector3(0.62, 1.7, 0.36), Vector3(-3.5, 5.3, 0))
		"box":
			_solid(b, Vector3(6.0, 2.5, 2.4), Vector3.ZERO)
		"prop":
			if i.mesh in ["shelter", "swing"] or i.mesh.begins_with("stall"):
				_solid(b, Vector3(3.2, 0.15, 1.2), Vector3(0, 2.4, 0))
				for x: float in [-1.6, 1.6]:
					_solid(b, Vector3(0.15, 2.3, 0.8), Vector3(x, 1.15, 0))
			else:
				var box := (scenery._meshes[i.mesh] as Mesh).get_aabb()
				_solid(b, box.size * Vector3(0.9, 0.95, 0.9), box.get_center())
		"fence":
			_solid(b, Vector3(3.9, 1.0, 0.2), Vector3(0, 0.55, 0))
		"tree":
			b.set_meta("tree", true)
			_solid(b, Vector3(0.4, 3.4, 0.4), Vector3(0, 1.75, 0))
			_solid(b, Vector3(1.8, 1.6, 1.8), Vector3(0, 4.0, 0))
		"palm":
			var top := Palms.trunk_point(int(i.mesh.right(1)), 1.0) * i.size
			_solid(b, Vector3(0.45, top.y * 0.5, 0.45), top * 0.25)
			_solid(b, Vector3(0.45, top.y * 0.5, 0.45), Vector3(top.x * 0.6, top.y * 0.75, 0))
	Matter.make(b, {"tree": "tree", "palm": "wood", "box": "sheet", "fence": "stone" if i.mesh in ["fence0", "fence5"] else "wood", "prop": "wood"}.get(i.kind, "steel"), clampf(Matter.of(b).volume * 0.35, 0.08, 2.5) if i.kind == "prop" else 0.0)
	return b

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
	var kind := Fleet.any_kind()
	var b := _body(5.0, false)
	for s in Fleet.SHAPE.get(kind, Fleet.SHAPE.sedan):
		_solid(b, s[0], s[1])
	Matter.make(b, "bike" if kind in ["moto", "scooter"] else ("lorry" if kind in ["semi", "bus", "garbage", "armored", "parcel"] else "car"), Matter.LOAD.get(kind, 1.5))
	var mi := MeshInstance3D.new()
	mi.name = "Look"
	mi.mesh = Fleet.civil(kind, col)
	b.set_meta("kind", kind)
	b.set_meta("col", col)
	mi.visibility_range_end = 620.0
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
	l.distance_fade_enabled = true
	l.distance_fade_begin = 110.0
	l.distance_fade_length = 40.0
	l.visible = traffic != null and traffic.headlights
	b.add_child(l)
	return b

static func _boxes(list: Array) -> Works.Part:
	var p := Works.Part.new()
	p.boxes = list
	return p

## A piece of garden fence, along X: a wall with a rail, a hedge, boards.
func _fence_mesh(kind: int) -> ArrayMesh:
	return MeshUtil.cached("fence%d" % kind, func(st: SurfaceTool):
		var l := Outskirts.SEG
		match kind:
			0:
				MeshUtil.add_box(st, Vector3(0, 0.3, 0), Vector3(l, 0.6, 0.2), Color(0.90, 0.88, 0.82))
				MeshUtil.add_box(st, Vector3(0, 1.05, 0), Vector3(l, 0.07, 0.07), Color(0.25, 0.28, 0.32))
				for k in 8:
					MeshUtil.add_box(st, Vector3((k - 3.5) * l / 8.0, 0.82, 0), Vector3(0.05, 0.46, 0.05), Color(0.25, 0.28, 0.32))
			1:
				MeshUtil.add_box(st, Vector3(0, 0.6, 0), Vector3(l, 1.2, 0.7), Color(0.22, 0.46, 0.22))
				MeshUtil.add_box(st, Vector3(l * 0.2, 0.72, 0), Vector3(l * 0.45, 1.16, 0.8), Color(0.27, 0.52, 0.25))
			2:
				for k in 8:
					MeshUtil.add_box(st, Vector3((k - 3.5) * l / 8.0, 0.55, 0), Vector3(l / 8.0 - 0.1, 1.1 + 0.05 * (k % 2), 0.06), Color(0.93, 0.92, 0.88) if k % 2 == 0 else Color(0.87, 0.86, 0.82))
				for y: float in [0.3, 0.85]:
					MeshUtil.add_box(st, Vector3(0, y, 0.06), Vector3(l, 0.1, 0.06), Color(0.80, 0.78, 0.74))
			3:                   # along the edge of the pier
				for k in 3:
					MeshUtil.add_box(st, Vector3((k - 1) * l * 0.5, 0.55, 0), Vector3(0.14, 1.1, 0.14), Color(0.95, 0.95, 0.92))
				for y: float in [0.4, 0.75]:
					MeshUtil.add_box(st, Vector3(0, y, 0), Vector3(l, 0.07, 0.07), Color(0.95, 0.95, 0.92))
				MeshUtil.add_box(st, Vector3(0, 1.12, 0), Vector3(l + 0.06, 0.1, 0.2), WorksPark.TEAL)
			4:                   # round a meadow
				for k in 3:
					MeshUtil.add_box(st, Vector3((k - 1) * l * 0.5, 0.62, 0), Vector3(0.15, 1.25, 0.15), Color(0.50, 0.34, 0.21))
				for y: float in [0.42, 0.76, 1.08]:
					MeshUtil.add_box(st, Vector3(0, y, 0.03), Vector3(l, 0.13, 0.06), Color(0.62, 0.44, 0.28))
			5:                   # round an enclosure in the zoo
				MeshUtil.add_box(st, Vector3(0, 0.28, 0), Vector3(l + 0.04, 0.56, 0.36), Color(0.66, 0.62, 0.55))
				MeshUtil.add_box(st, Vector3(0, 0.60, 0), Vector3(l + 0.06, 0.09, 0.46), Color(0.78, 0.74, 0.66))
				for k in 7:
					MeshUtil.add_box(st, Vector3((k - 3) * l / 7.0, 0.95, 0), Vector3(0.07, 0.66, 0.07), Color(0.20, 0.40, 0.30))
				MeshUtil.add_box(st, Vector3(0, 1.30, 0), Vector3(l + 0.04, 0.09, 0.13), Color(0.24, 0.46, 0.34))
	)

func _lamp_mesh() -> ArrayMesh:
	return MeshUtil.cached("lamp", func(st: SurfaceTool):
		var c := Color(0.20, 0.22, 0.25)
		MeshUtil.add_box(st, Vector3(0, 0.25, 0), Vector3(0.36, 0.5, 0.36), c)
		MeshUtil.add_box(st, Vector3(0, 3.2, 0), Vector3(0.16, 6.4, 0.16), c)
		MeshUtil.add_box(st, Vector3(0.9, 6.35, 0), Vector3(1.9, 0.12, 0.12), c)
		MeshUtil.add_box(st, Vector3(1.7, 6.28, 0), Vector3(0.7, 0.1, 0.28), Color(0.95, 0.93, 0.85))
		MeshUtil.add_box(st, Vector3(0, -0.6, 0), Vector3(0.5, 1.2, 0.5), Color(0.62, 0.61, 0.59)))   # footing in the ground

func _signal_mesh() -> ArrayMesh:
	return MeshUtil.cached("signal", func(st: SurfaceTool):
		var c := Color(0.20, 0.22, 0.25)
		MeshUtil.add_box(st, Vector3(0, 0.25, 0), Vector3(0.4, 0.5, 0.4), c)
		MeshUtil.add_box(st, Vector3(0, 2.9, 0), Vector3(0.18, 5.8, 0.18), c)
		MeshUtil.add_box(st, Vector3(-1.9, 5.7, 0), Vector3(3.9, 0.14, 0.14), c)
		MeshUtil.add_box(st, Vector3(-3.5, 5.3, 0), Vector3(0.62, 1.7, 0.36), Color(0.11, 0.12, 0.13))
		MeshUtil.add_box(st, Vector3(0, 2.62, 0.18), Vector3(0.44, 0.44, 0.22), Color(0.11, 0.12, 0.13))      # walk / don't walk
		MeshUtil.add_box(st, Vector3(0, 1.15, 0.12), Vector3(0.14, 0.22, 0.08), Color(0.92, 0.72, 0.12))
		for k in 3:              # unlit; Traffic draws the lit one over it
			MeshUtil.add_box(st, Vector3(-3.5, 4.78 + k * 0.52, 0.16), Vector3(0.34, 0.34, 0.1), [Color(0.04, 0.24, 0.10), Color(0.26, 0.18, 0.03), Color(0.26, 0.05, 0.04)][k])
		MeshUtil.add_box(st, Vector3(0, -0.6, 0), Vector3(0.5, 1.2, 0.5), Color(0.62, 0.61, 0.59)))

## Street lamps burn while it is dark, they have electricity and they still stand.
func _show_lamps() -> void:
	for i in lamps.size():
		var l: Dictionary = lamps[i]
		var on: bool = night > l.at and l.power and l.item.standing()
		if on != l.on:
			l.on = on
			l.light.visible = on
			_heads.set_instance_transform(i, Scenery.xform(l.item) * Transform3D(Basis.IDENTITY, Vector3(1.7, 6.28, 0)) if on else HIDDEN)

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

func _tree_mesh(i: int, roots := true, hill := false) -> ArrayMesh:
	return MeshUtil.cached("tree_%s_%d" % ["hill" if hill else "roots" if roots else "far", i % 3], func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = i % 3 + 2
		MeshUtil.add_box(st, Vector3(0, 1.4, 0), Vector3(0.32, 3.0, 0.32), BARK)
		for k in 6:
			var c: Color = [Color(0.27, 0.52, 0.24), Color(0.34, 0.60, 0.27), Color(0.22, 0.46, 0.22)][k % 3]
			var o := Vector3(rng.randf_range(-0.75, 0.75), 3.3 + k * 0.32, rng.randf_range(-0.75, 0.75))
			MeshUtil.add_box(st, o, Vector3.ONE * rng.randf_range(1.2, 1.9), c, Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())))
		if roots:
			_earth(st, rng, hill))

func _pine_mesh(roots := true) -> ArrayMesh:
	return MeshUtil.cached("pine_%s" % ("roots" if roots else "far"), func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		MeshUtil.add_box(st, Vector3(0, 1.0, 0), Vector3(0.34, 2.2, 0.34), BARK.darkened(0.15))
		for k in 4:              # tiers of branches, smaller towards the top
			var ring := []
			for q in 6:
				ring.append(Vector2(cos(q / 6.0 * TAU + k), sin(q / 6.0 * TAU + k)) * (1.75 - k * 0.37))
			BlastFx._prism(st, ring, 3.3 + k * 1.15, 1.5 + k * 1.15, [Color(0.13, 0.34, 0.21), Color(0.16, 0.39, 0.23), Color(0.19, 0.44, 0.25), Color(0.23, 0.49, 0.28)][k], 1.0, 0.12)
		if roots:
			_earth(st, rng, true))

## The earth the roots of a tree hold on to, and the roots themselves.
static func _earth(st: SurfaceTool, rng: RandomNumberGenerator, hill := false) -> void:
	# they reach out under the pavement,
	# so a hole dug next to a tree cuts through them
	var ring := []
	for k in 8:
		var a := k / 8.0 * TAU + rng.randf_range(-0.2, 0.2)
		ring.append(Vector2(cos(a), sin(a)) * rng.randf_range(0.75, 1.0))
	var earth := Color(0.36, 0.24, 0.16)
	var y := -0.85 if hill else 0.0      # on a slope the ground falls away on one side: everything sits deeper
	if hill:
		MeshUtil.add_box(st, Vector3(0, -0.5, 0), Vector3(0.36, 1.1, 0.36), BARK)
	BlastFx._prism(st, ring, y - 0.12, y - 0.55, earth, 1.08, 0.8)
	BlastFx._prism(st, ring, y - 0.55, y - 1.15, earth.darkened(0.12), 0.5, 1.08)
	for k in 7:
		_root(st, rng, Vector3(0, y - 0.3, 0), k / 7.0 * TAU + rng.randf_range(-0.25, 0.25), rng.randf_range(0.7, 1.0) if hill else rng.randf_range(0.18, 0.6), 0.2, rng.randf_range(2.0, 3.0), 1)
	_root(st, rng, Vector3(0, y - 0.8, 0), rng.randf() * TAU, 1.3, 0.18, 1.5, 1)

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
	var by_block := {}
	for l in lamps:
		var b := City.block_of(l.item.at.x, l.item.at.z)
		b = Vector2i(clampi(b.x, -City.R, City.R - 1), clampi(b.y, -City.R, City.R - 1))
		if not by_block.has(b):
			by_block[b] = []
		by_block[b].append(l)
	for bx in range(-City.R, City.R):
		for bz in range(-City.R, City.R):
			var id := Vector2i(bx, bz)
			var mine := {"on": true}
			grid.connect_load("block", Vector3(bx + 0.5, 0.1, bz + 0.5) * City.BLOCK, PowerGrid.box_name(id), func(on: bool):
				if on == mine.on:
					return
				mine.on = on
				for l in by_block.get(id, []):
					l.power = on
				_show_lamps()
				_dark.set_pixel(bx + 5, bz + 5, Color.WHITE if on else Color.BLACK)
				_dark_tex.update(_dark)
				for b: City.Building in City.by_block.get(id, []):
					buildings.set_lit(b, on))
	for i in range(-City.R, City.R + 1):
		for k in range(-City.R, City.R + 1):
			var at := Vector3(i, 0, k) * City.BLOCK
			var row := maxi(k, 1 - City.R)
			var run := "cross" if at == Vector3.ZERO else (("w%d" if i <= 0 else "e%d") % row if row != 0 else ("feed" if i < 0 else "east"))
			grid.connect_load("signals", at + Vector3(0, 5, 0), run, func(on: bool):
				if on:
					traffic.dark.erase(at)
				else:
					traffic.dark[at] = true)
	grid.connect_load("railway", Vector3(Railway.X, 8, 0), "cross", func(on: bool): railway.set_power(0, on))
	grid.connect_load("railway", Vector3(-Railway.X, 8, 0), "feed", func(on: bool): railway.set_power(1, on))
	grid.connect_load("park", Vector3(280, 1, 0), "east", func(on: bool):
		park.set_power(on)
		for b in City.buildings.slice(City.in_town_count):
			if b.works >= Works.PIER:
				buildings.set_lit(b, on))
	grid.connect_load("metro", Vector3(0, -5, 6), "cross", func(on: bool): metro.set_power(on))
	for side in ["north", "east", "south"]:      # only to ask whether the electricity still gets there
		grid.connect_load(side, Vector3.ZERO, side, func(_on: bool): pass)

## A light burns behind this share of a building's windows (0: no electricity).
func _tower_power(s: Structure, share: float) -> void:
	for p in s.pieces:
		if is_instance_valid(p) and p.home and not p.released and p.lit != (p.rank < share):
			s.unbale()
			_piece_power(p, not p.lit)

func _piece_power(p: Piece, on: bool) -> void:
	p.lit = on
	for c in p.get_children():
		if c is MeshInstance3D and not c.has_meta("door"):
			c.material_override = null if on else MeshUtil.dark_material()

## The sun rises over the sea in the east and sets in the west; at night the moon stands still.
func _sun() -> void:
	var up := clampf((city.hour - 5.6) / 13.4, 0.0, 1.0)
	if night > 0.5:
		sun.rotation_degrees = Vector3(-52, -34, 0)
	else:
		sun.rotation_degrees = Vector3(-(20.0 + 40.0 * sin(up * PI)), lerpf(75.0, -75.0, up), 0)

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
	sun.light_energy = lerpf(1.15, 0.12, smoothstep(0.0, 0.5, n)) if n < 0.5 else lerpf(0.12, 0.32, smoothstep(0.5, 1.0, n))
	RenderingServer.global_shader_parameter_set("night", n)
	blast_fx.set_night(n)
	_show_lamps()
	traffic.headlights = n > 0.4

# ---------------------------------------------------------------- bombs

func drop(at: Vector3, i: int) -> void:
	arsenal.fall(at, 0.6 + SIZES[i] * 0.12, SIZES[i], Callable(), 60.0, true, Arsenal.buster_mesh() if i == Arsenal.BUNKER else null, Arsenal.how(i))

## Something heavy comes down here: cars and tanks are flattened, trees and lamps go over, people are thrown aside.
func trample(c: Vector3, r: float) -> void:
	war.trample(c, r)
	response.squad.blast(c, r * 0.7)
	for i in range(traffic.cars.size() - 1, -1, -1):
		if not traffic.cars[i].waiting and traffic.cars[i].pos.distance_to(c) < r + 1.5:
			traffic._wreck(i, Vector3.ZERO)
	for i in range(country.cars.size() - 1, -1, -1):
		if country.cars[i].pos.distance_to(c) < r + 1.5:
			country._wreck(country.cars[i])
	for p in people.list:
		if p.state not in [People.AWAY, People.ABOARD, People.IDLE, People.FLY, People.CARRIED] and p.pos.distance_to(c) < r + 1.0 and absf(p.floor_y - c.y) < 4.0:
			var out := (p.pos - c).normalized()
			p.fear = c
			people._throw(p, (out + Vector3(0, 0.8, 0)) * randf_range(5.0, 9.0))
			p.harm = not p.duty and randf() < 0.35
	scenery.ensure(c, r + 2.0)
	for b in props:
		if is_instance_valid(b) and b.freeze and b.global_position.distance_to(c) < r + 1.5:
			var out := (b.global_position - c).normalized()
			if b.has_meta("tree"):
				_uproot(b, out)
			else:
				b.freeze = false
				Matter.push(b, out + Vector3(0, 0.4, 0), 5.0)

## `how`: what kind of blast it is (Arsenal.HOW).
func detonate(p: Vector3, r: float, how := {}) -> void:
	bombs += 1
	war.blast(p, r)
	for k in int(r * 0.9):       # it goes through the rubble that lies there and into the ground
		if terrain.solid_at(p - Vector3(0, k + 1.0, 0)):
			p.y -= k
			break
	terrain.carve(p, r, false, how)
	var deep := maxf(City.height(p.x, p.z) - p.y, 0.0)
	var loud := 0.0
	match how.get("shape", ""):
		"scorch":                # no earth flies: a cloud of fire rolls on the way it was falling
			var way: Vector3 = how.get("along", Vector3.ZERO)
			var room := _room(p + Vector3(0, 1.5, 0), way, 9.0)
			for k in 3:
				get_tree().create_timer(k * 0.09, false, true).timeout.connect(func():
					fx.explosion(p + way * minf(k * 3.2, maxf(room - 2.0, 0.0)) + Vector3(0, 1.2, 0), minf(3.6, _narrow(p, 5.0) * 0.8), night, false))
			loud = -3.0
		"burrow":                # muffled: a jet out of the small hole it made; the rest happens below
			fx.explosion(p + Vector3.UP, r * 0.28, night, false)
			blast_fx.ground_blast(p, r * 0.4, deep)
			loud = -4.0
		_:
			fx.explosion(p + Vector3.UP * r * 0.15, r * 0.75, night, false)
			blast_fx.ground_blast(p, r, deep)
	sfx.play("explosion", p, 5.0 + loud, 1.1 - r * 0.035, 0.05)
	if r > 5.0:
		sfx.play("collapse_rumble", p, 0.0, 0.85, 0.3)
	add_trauma((0.45 + r * 0.05) * clampf(160.0 / maxf(p.distance_to(cam.global_position), 1.0), 0.15, 1.0))

## Metres of air from `p` that way.
func _room(p: Vector3, way: Vector3, most: float) -> float:
	var h := 0.5
	while h < most and not terrain.solid_at(p + way * h):
		h += 0.5
	return h

## ... on the side where there is least of it.
func _narrow(p: Vector3, most: float) -> float:
	for i in 8:
		most = minf(most, _room(p + Vector3(0, 1.5, 0), Vector3(cos(i * PI / 4), 0, sin(i * PI / 4)), most))
	return maxf(most, 1.5)

## Is there ground (or the deck of the pier) at `p`?
func _firm(p: Vector3) -> bool:
	return park.solid(p)

func _sea_splash(p: Vector3, power: float) -> void:
	waters[0].splash(Vector3(p.x, City.SEA_Y, p.z), power)
	sfx.play("water_splash", p, -5.0 + power * 3.0, clampf(1.3 - power * 0.3, 0.6, 1.2), 0.09, 0.12)

## The hole is there: now everything on it, in it and around it reacts. Spread over a few ticks,
## so that a big blast does not freeze the picture.
func _on_carved(c: Vector3, r: float) -> void:
	var how := terrain.last_how
	var shape: String = how.get("shape", "")
	var force: float = how.get("force", 1.0)
	depths.dug(c, r)
	reacting += 1
	var t0 := Time.get_ticks_usec()
	scenery.ensure(c, r * 2.6 + 14.0)
	# first the houses, one a tick (all at once would stop the picture), and only then whoever has to do with them: people,
	# cars and the fire brigade have to find them as they will be
	for b in buildings.missing(c, r):
		if not buildings.site.has(b):
			buildings.promote(b)
			await get_tree().physics_frame
	t0 = Time.get_ticks_usec()
	traffic.blast(c, r)
	cycles.blast(c, r)
	bank.blast(c, r)
	highway.blast(c, r)
	skyway.blast(c, r)
	country.blast(c, r)
	herd.blast(c, r)
	farm.blast(c, r)
	aquarium.blast(c, r)
	outlet.blast(c, r)
	for h in metro.halls:        # a bomb that opens a station finds it full of people
		if r * DigTerrain.DEPTH - c.y > -Metro.ROOF - 0.5 and absf(c.x) < r + 6.0 and c.z > h.z - 30.0 - r and c.z < h.z + 60.0 + r:
			people.fill(h)
	people.blast(c, r)
	railway.blast(c, r, terrain.solid_at)
	park.blast(c, r)
	airport.blast(c, r)
	_loose.append_array(metro.blast(c, r))
	_loose.append_array(utilities.blast(c, r, terrain.solid_at))
	for w in waters:
		_loose.append_array(w.blast(c, r, metro.open_near(c, 5.0), terrain.solid_at))
	_loose.append_array(grid.blast(c, r, terrain.solid_at))
	response.report(c, r)
	while _loose.size() > 150:
		var old: RigidBody3D = _loose.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	cost[0] = Time.get_ticks_usec() - t0
	await get_tree().physics_frame
	t0 = Time.get_ticks_usec()
	var since := t0
	for tower in towers.duplicate():
		if Time.get_ticks_usec() - since > 5000:      # enough for one tick
			await get_tree().physics_frame
			since = Time.get_ticks_usec()
		if not is_instance_valid(tower):
			continue
		var s: Structure = tower
		var near := s.reach(c)
		if near > r * Buildings.REACH:
			continue
		if near < r * 1.7:
			if shape == "gouge":     # a rocket spends itself straight ahead: in through the wall and on through the rooms
				s.explode(c, 420.0 * r, r * 1.2)
				for k in range(1, 4):
					s.hit(c + how.along * r * 0.55 * k, 420.0 * r * (1.0 - k * 0.2), r * 0.7, null, how.along)
			else:
				s.explode(c, 520.0 * r * force, r * 1.6)
			await get_tree().physics_frame
			since = Time.get_ticks_usec()
			if not is_instance_valid(s):
				continue
		s.undermine(_firm, c, r)
		for p in s.pieces:       # the pressure wave takes the windows
			if p.glass and is_instance_valid(p):
				var d := p.global_position.distance_to(c) / r
				if d < Buildings.REACH and randf() < (1.25 - d * 0.4) * force:
					s.shatter_window(p, clampf(1.5 - d * 0.4, 0.3, 1.2))
	cost[1] = Time.get_ticks_usec() - t0
	await get_tree().physics_frame
	t0 = Time.get_ticks_usec()
	for b in props:
		if not is_instance_valid(b):
			continue
		var off := b.global_position - c
		var d := off.length()
		var held := _firm(b.global_position + Vector3(0, -1.0, 0))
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
		var f := pow(maxf(0.0, 1.0 - d / (r * 2.2)), 1.3) * force
		if f > 0.0:
			var out := Vector3(off.x, 0, off.z).normalized()
			Matter.push(b, out * 0.7 + Vector3.UP, f * (7.0 + r * 1.2), f * 4.0)
	for b in blast_fx.chunks + _loose + _things:
		if is_instance_valid(b) and b.global_position.distance_to(c) < r * 1.8:
			Matter.push(b, (b.global_position - c).normalized(), 5.0)
	_set_alight(c, r)
	grid.refresh()      # a transformer box may have gone over
	_show_lamps()
	cost[2] = Time.get_ticks_usec() - t0
	await get_tree().physics_frame
	t0 = Time.get_ticks_usec()
	var deep := City.height(c.x, c.z) - c.y
	var rim := func(a: float) -> float: return terrain.edge(c, a, r * 1.6)
	if shape == "scorch":
		pass
	elif shape == "burrow":      # the road hangs over the hollow for a moment, then it goes down
		if deep < 3.5: blast_fx.rubble(c, r * 0.45, City.ground_kind, terrain.solid_at, func(_a): return r * 0.3)
		for k in 45: await get_tree().physics_frame
		_cave_in(c - Vector3(0, r * 0.45, 0), r * 0.62)
	elif deep > 3.5:                                        # down in a hole: stones, and a little later the sides come in
		blast_fx.grind(c, r)
		blast_fx.stones(c, r, deep)
		_cave_in(c, r)
	elif c.y < r * 0.5 and Land.shore(c.x, c.z) < 2.0:    # a bomb on a roof or on the pier throws no road about
		blast_fx.rubble(c, r, City.ground_kind, terrain.solid_at, rim)
	cost[3] = Time.get_ticks_usec() - t0
	reacting -= 1
	if _stats:
		print("blast r=%.0f  tunnel+pipe %.1f  towers %.1f  cars+trees %.1f  rubble %.1f ms" % [r, cost[0] / 1000.0, cost[1] / 1000.0, cost[2] / 1000.0, cost[3] / 1000.0])

## The sides of a hole that has been bombed deeper slide in with the same blast: nothing gives way later out of the blue.
func _cave_in(c: Vector3, r: float) -> void:
	sfx.play("debris_fall", c, 2.0, 0.6, 0.3)
	sfx.play("collapse_rumble", c, 3.0, 0.7, 0.3)
	add_trauma(0.3 * clampf(120.0 / maxf(c.distance_to(cam.global_position), 1.0), 0.1, 1.0))
	terrain.slump(c - Vector3(0, r * 0.3, 0), r * 0.75)
	var deep := c.y - City.height(c.x, c.z) - r * DigTerrain.DEPTH
	if deep < DigTerrain.LAVA + 3.0:
		_lava(Vector3(c.x, City.height(c.x, c.z) + DigTerrain.Y0 + 2.0, c.z), r)

## The bottom has reached the hot rock: it lights the shaft from below, spits and smokes.
func _lava(p: Vector3, r: float) -> void:
	fx.explosion(p, r * 0.8, night, false)
	if _lavas.any(func(l): return l.position.distance_to(p) < 14.0):
		return
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.42, 0.12)
	l.light_energy = 7.0
	l.omni_range = 46.0
	l.position = p + Vector3(0, 9, 0)
	add_child(l)
	_lavas.append(l)
	response.say(Lang.f("Lava under %s!", [Lang.place(p)]), "boom", 6.0)

func _lava_tick(dt: float) -> void:
	for l: OmniLight3D in _lavas.duplicate():
		if terrain.solid_at(l.position):      # filled up again
			_lavas.erase(l)
			l.queue_free()
			continue
		l.light_energy = 6.0 + 1.6 * sin(t * 3.1) + 0.9 * sin(t * 7.7)
		if randf() < dt * 1.5:
			fx.puff(l.position + Vector3(randf_range(-4, 4), -8, randf_range(-4, 4)), 1.6, 5, true)
	if _lavas.is_empty() or Engine.get_physics_frames() % 6 != 0:
		return
	for p in _spat.keys():       # up the middle of the shaft, and over the edge once they are outside
		var from: Vector3 = _spat[p][0]
		if p.body == null or t - _spat[p][1] > 6.0:
			_spat.erase(p)
		elif p.body.global_position.y > 2.0:
			var a := randf() * TAU
			p.body.linear_velocity += Vector3(cos(a), 0, sin(a)) * 7.0
			_spat.erase(p)
		else:
			var q: Vector3 = p.body.global_position
			p.body.linear_velocity = Vector3((from.x - q.x) * 1.5, maxf(p.body.linear_velocity.y, minf(sqrt(20.0 * (8.0 - q.y)), 39.0)), (from.z - q.z) * 1.5)
	for p in people.list:        # it spits people out again
		if p.body and p.body.global_position.y < DigTerrain.Y0 + 6.0:
			var q: Vector3 = p.body.global_position
			for l: OmniLight3D in _lavas:
				if Vector2(q.x - l.position.x, q.z - l.position.z).length() < 26.0:
					p.body.linear_velocity = Vector3(0, 39, 0)
					_spat[p] = [l.position, t]
					p.time = 0.0
					fx.puff(q, 2.0, 12, true)
					sfx.play("water_splash", q, 2.0, 0.7, 0.1)
					geysers += 1
					break
	for b in blast_fx.chunks + _loose + _things + props:      # what falls in melts
		if is_instance_valid(b) and not b.freeze and b.global_position.y < DigTerrain.Y0 + 4.5 and _lavas.any(func(l): return l.position.distance_to(b.global_position) < 24.0):
			fx.puff(b.global_position, 0.9, 6, true)
			b.global_position.y -= 0.25
			b.freeze = b.global_position.y < DigTerrain.Y0
			b.visible = not b.freeze

## The hole has become wider at the top: what stood there loses the ground under it.
func _on_slumped(c: Vector3, r: float) -> void:
	reacting += 1
	scenery.ensure(c, r + 6.0)
	buildings.ensure(c, r / Buildings.REACH + 2.0)
	traffic.blast(c, r * 0.55)
	country.blast(c, r * 0.55)
	people.blast(c, r * 0.5)
	railway.blast(c, r * 0.8, terrain.solid_at)
	_loose.append_array(metro.blast(c, r))
	_loose.append_array(utilities.blast(c, r, terrain.solid_at))
	for w in waters:
		_loose.append_array(w.blast(c, r, metro.open_near(c, 5.0), terrain.solid_at, true))
	_loose.append_array(grid.blast(c, r, terrain.solid_at))
	response.widen(c, r)
	await get_tree().physics_frame
	for s: Structure in towers.duplicate():
		if is_instance_valid(s) and s.reach(c) < r * 1.2 + 2.0:
			s.undermine(_firm, c, r)
			await get_tree().physics_frame
	for b in props:
		if is_instance_valid(b) and b.freeze and b.global_position.distance_to(c) < r * 1.4 and not _firm(b.global_position + Vector3(0, -1.0, 0)):
			if b.has_meta("tree"):
				_uproot(b, (c - b.global_position).normalized())
			else:
				b.freeze = false
	for b in blast_fx.chunks + _loose + _things + props:
		if is_instance_valid(b) and b.global_position.distance_to(c) < r * 1.6:
			b.sleeping = false
	for i in 7:
		var a := i * 0.9
		fx.puff(c + Vector3(cos(a), 0, sin(a)) * r * 0.8 + Vector3(0, -2, 0), 2.6, 9)
	grid.refresh()
	_show_lamps()
	reacting -= 1

## Takes the street (1), the roof of the station (2) and the ticket hall (3) off the nearest metro station.
func look_below(n: int) -> void:
	metro.peel = n
	metro.look(target, scenery, utilities)
	var cut := metro.cut()
	terrain.mat.set_shader_parameter("cut", cut)
	utilities.visible = n < 2
	grid.visible = n < 2
	if n > 0:
		grid.reveal(Vector3(0, 0, (cut.y + cut.z) * 0.5), (cut.z - cut.y) * 0.5, 9.0)
	traffic.cut = cut
	for s in traffic.signals:
		s.shown = -2
	for w in waters:
		w.visible = n < 2 or w.position.z < cut.y or w.position.z > cut.z
		if n > 0 and w.position.z > cut.y and w.position.z < cut.z:
			w.reveal(11.0)
	_show_lamps()

## The building the pointer is on, or else the one nearest to it.
func _building_under(at: Vector2) -> City.Building:
	var from := cam.project_ray_origin(at)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(at) * 4000.0))
	if hit and hit.collider is Piece:
		return City.buildings[hit.collider.structure.home_seed - 1]
	if hit and hit.collider.has_meta("building"):
		return hit.collider.get_meta("building")
	return City.nearest(hit.position if hit else target)

## Takes the walls and the glass off a building; asked for the same one again, puts them back.
func look_into(b: City.Building) -> void:
	var old := _open
	if is_instance_valid(_open):
		_open.look(false)
	_open = null
	buildings.hold = null
	if b == null or (is_instance_valid(old) and buildings.real.get(b) == old):
		return
	buildings.hold = b
	_open = buildings.promote(b)
	_open.look(true)

## Cars and people that go by over the hole one looks into are not drawn.
func _clear_street() -> void:
	var cut := metro.cut()
	var over := func(p: Vector3, m: float) -> int:
		return 0 if absf(p.x) < cut.x + m and p.z > cut.y - m and p.z < cut.z + m else 1
	for p in people.list:
		p.node.layers = over.call(p.pos, 0.3) if p.floor_y > (Metro.HALL - 1.0 if metro.peel == 3 else -0.5) else 1
	for c in traffic.cars:
		if is_instance_valid(c.body):
			var on: int = over.call(c.body.global_position, 1.5)
			for m in c.body.get_children():
				if m is MeshInstance3D:
					m.layers = on

func add_trauma(a: float) -> void:
	trauma = minf(1.0, trauma + a)

var _tick_from := 0              # when the first tick of this picture began
var _ticks := 0
var _tick_ms := 5.0              # what a tick costs

## The clock of the island goes with the clock on the wall: a picture that took long is followed by as many ticks as were
## missed. Only when the ticks alone would take longer than the time they stand for is there no catching up.
func _keep_time() -> void:
	if _ticks > 0:
		_tick_ms = lerpf(_tick_ms, (Time.get_ticks_usec() - _tick_from) / 1000.0 / _ticks, 0.08)
		_ticks = 0
	Engine.max_physics_steps_per_frame = clampi(int(70.0 / maxf(_tick_ms, 1.0)), 2, 6)

# ---------------------------------------------------------------- input, camera, HUD

func _unhandled_input(e: InputEvent) -> void:
	if _quit_at < INF:           # a scripted run: nobody is playing, stray clicks do not count
		return
	if e is InputEventJoypadButton or e is InputEventJoypadMotion and absf(e.axis_value) > 0.5: pad = true
	elif e is InputEventMouse and (not e is InputEventMouseMotion or e.relative.length() > 2.0) or e is InputEventKey: pad = false
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
		escape()
		return
	if hero.takes(e):
		return
	if e is InputEventJoypadButton and e.pressed:
		_pad_button(e.button_index)
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				menu.pick(posmod(e.physical_keycode - KEY_1, 10))
				weapon = menu.weapon
			KEY_TAB:
				menu.turn()
				weapon = menu.weapon
			KEY_B:
				_asked.append(get_viewport().get_mouse_position())
			KEY_H:
				menu.visible = not menu.visible
			KEY_ESCAPE:
				escape()
			_:
				if KEYS.has(e.physical_keycode):
					do(KEYS[e.physical_keycode])
	elif e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_orbiting = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_clicks.append(e.position)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(10.0, dist * 0.92)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(1300.0, dist * 1.08)
	elif e is InputEventMouseMotion and _orbiting:
		yaw -= e.relative.x * 0.005
		pitch = clampf(pitch - e.relative.y * 0.004, deg_to_rad(-85), deg_to_rad(-8))

func escape() -> void:
	if is_instance_valid(opening) and not opening.is_queued_for_deletion(): opening.skip()
	else: front.pause()

func _pad_button(b: JoyButton) -> void:
	match b:
		JOY_BUTTON_A: _clicks.append(get_viewport().get_visible_rect().size * 0.5)
		JOY_BUTTON_B: _asked.append(get_viewport().get_visible_rect().size * 0.5)
		JOY_BUTTON_X: do("blow")
		JOY_BUTTON_Y:
			menu.turn()
			weapon = menu.weapon
		JOY_BUTTON_RIGHT_SHOULDER: menu.step(1)
		JOY_BUTTON_LEFT_SHOULDER: menu.step(-1)
		JOY_BUTTON_DPAD_UP: do("scene")
		JOY_BUTTON_DPAD_DOWN: do("below")
		JOY_BUTTON_DPAD_LEFT: do("slow")
		JOY_BUTTON_DPAD_RIGHT: do("day")
		JOY_BUTTON_RIGHT_STICK: do("clock")
		JOY_BUTTON_LEFT_STICK: do("tv")

## The sticks move the eye of the hand in the sky; the triggers bring it nearer and take it away. What the stick wants to go.
func _sticks(real_dt: float) -> Vector2:
	if hero.on or front.busy() or _quit_at < INF: return Vector2.ZERO
	var go := Vector2.ZERO
	for i in Input.get_connected_joypads():
		var l := Vector2(Input.get_joy_axis(i, JOY_AXIS_LEFT_X), Input.get_joy_axis(i, JOY_AXIS_LEFT_Y))
		var r := Vector2(Input.get_joy_axis(i, JOY_AXIS_RIGHT_X), Input.get_joy_axis(i, JOY_AXIS_RIGHT_Y))
		var z := Input.get_joy_axis(i, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(i, JOY_AXIS_TRIGGER_RIGHT)
		if l.length() > 0.18: go = l
		if r.length() > 0.18:
			yaw -= r.x * real_dt * 1.8
			pitch = clampf(pitch - r.y * real_dt * 1.2, deg_to_rad(-85), deg_to_rad(-8))
		if absf(z) > 0.1: dist = clampf(dist * (1.0 + z * real_dt * 1.3), 10.0, 1300.0)
	return go

const KEYS := {KEY_ESCAPE: "pause", KEY_O: "photo", KEY_L: "replay", KEY_R: "reset", KEY_N: "day", KEY_T: "clock", KEY_V: "below", KEY_SPACE: "slow", KEY_K: "shake", KEY_M: "mute", KEY_F: "blow", KEY_C: "tv", KEY_G: "scene"}

## A button of the menu, or its key.
func do(what: String) -> void:
	match what:
		"pause":
			escape()
		"photo":
			if not front.busy(): front.push(Share.page.bind(front, Share.CAMERA))
		"replay":
			if not front.busy() and recorder.on: front.push(Share.page.bind(front, Share.REPLAY))
		"hero":
			hero.toggle()
		"reset":
			Engine.time_scale = 1.0
			get_tree().paused = false
			Saves.straight = true
			if not missions.on.is_empty():
				Missions.wanted = missions.on.id
			elif Saves.on:       # the old city can be fetched back
				keep_now()
				Saves.copy(Saves.AUTO, Saves.LAST)
				Saves.forget(Saves.AUTO)
			get_tree().reload_current_scene()
		"day":
			if city.night() < 0.5:
				city.hour = 20.5
			else:
				if city.hour > 12.0:
					city.day = (city.day + 1) % 7
				city.hour = 7.5
		"clock":
			city.speed = {1.0: 10.0, 10.0: 0.0}.get(city.speed, 1.0)
		"below":
			look_below((metro.peel + 1) % 4)
		"inside":
			if is_instance_valid(_open):
				look_into(null)
			else:
				_pick = not _pick
		"slow":
			slow = not slow
			Engine.time_scale = 0.2 if slow else 1.0
		"shake":
			shake_strength = 0.5 if shake_strength > 0.5 else (0.0 if shake_strength > 0.0 else 1.0)
			Profile.settings.shake = shake_strength
		"mute":
			sfx.set_muted(not sfx.muted)
		"blow":
			arsenal.blow()
		"tv":
			tv = not tv and response.heli != null
		"scene":                 # to the monster that is loose, then to the last disaster, and to the one before with the next click
			var list := []
			list.append_array(depths.beasts.filter(func(b): return is_instance_valid(b) and b.seen()))
			if is_instance_valid(events.swarm) and events.swarm.alive():
				list.append(events.swarm)
			var loose := list.size()
			for k in response.list.size():
				list.append(response.list[-1 - k])
			if not list.is_empty():
				if loose > _wild:        # a new one: straight to it
					_seen = -1
				_wild = loose
				_seen = (_seen + 1) % list.size()
				_chase = null
				if _seen < loose:
					_chase = list[_seen]
					pitch = minf(pitch, deg_to_rad(-60))      # over the roofs
					dist = clampf(dist, 70.0, 130.0)
				else:
					target = list[_seen].at
					dist = clampf(dist, 45.0, 95.0)
				_lift = 1.0

var geysers := 0                 # people the lava has spat out
var _spat := {}                  # who is on the way up: [where the lava is, since when]
var _chase: Node3D               # the camera goes along with it until the player moves away

func _key(k: Key) -> float:
	return 1.0 if _quit_at == INF and not hero.on and Input.is_physical_key_pressed(k) else 0.0

## Things falling into the water splash.
func _splashes(dt: float) -> void:
	var wet: Array[WaterMain] = waters.filter(func(w): return not w.pools.is_empty())
	var sea := towers.any(func(s): return s._calm < 0.5 and not s.dynamic.is_empty() and Land.shore(s.position.x, s.position.z) > -40.0)
	if wet.is_empty() and not sea:
		return
	var lists: Array = [] if wet.is_empty() else [props, blast_fx.chunks, _loose, _things, railway.loose, park.loose]
	for tr in metro.trains:
		lists.append(tr.cars)
	for tr in railway.trains:
		lists.append(tr.cars)
	var many := lists.size()
	for s in towers:
		if s._calm < 0.5 and not s.dynamic.is_empty() and (sea and Land.shore(s.position.x, s.position.z) > -40.0 or not wet.is_empty()):
			lists.append(s.dynamic)
	for i in lists.size():
		var l: Array = lists[i]
		var by := 1 if i < many else 2      # the blocks of falling buildings are looked at in turns
		for k in range(Engine.get_physics_frames() % by, l.size(), by):
			var b = l[k]
			if not is_instance_valid(b) or b.freeze or b.sleeping:
				continue
			if sea:
				var p: Vector3 = b.global_position
				var v: Vector3 = b.linear_velocity
				if v.y < -2.5 and p.y < City.SEA_Y and p.y - v.y * dt * by >= City.SEA_Y and Land.shore(p.x, p.z) > 4.0:
					b.linear_velocity = v * 0.5
					_sea_splash(p, clampf(-v.y / 9.0 * pow(b.mass, 0.25), 0.5, 3.0))
					forces.watch(b, true)
					continue
			if wet.any(func(w): return w.dip(b, dt * by)):
				sfx.play("water_splash", b.global_position, -4.0, clampf(1.25 - b.mass * 0.012, 0.6, 1.2), 0.09, 0.12)

func _physics_process(dt: float) -> void:
	t += dt
	if _ticks == 0:
		_tick_from = Time.get_ticks_usec()
	_ticks += 1
	_splashes(dt)
	_lava_tick(dt)
	if _jet_sound:      # quieter as the pressure drops
		var age: float = INF
		for w in waters:
			for j in w.jets:
				age = minf(age, j[4])
		_jet_sound.volume_db = lerpf(0.0, -12.0, smoothstep(2.0, 7.0, age)) if age < INF else -60.0
	for d in _drops:
		if t >= d[0] and d.size() == 3:
			d.append(true)
			drop(d[1], d[2])
	for w in _wakes:
		if t >= w[0] and w.size() == 3:
			w.append(true)
			depths.wake_one(w[1], w[2])
	for f in _fire:
		if t >= f[0] and f.size() == 3:
			f.append(true)
			use(f[1], arsenal.surface(f[2]), Vector3.UP, Vector3(sin(yaw), 0, cos(yaw)) * -1.0)
	for c: Vector2 in _clicks:
		var from := cam.project_ray_origin(c)
		var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(c) * 4000.0)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit:
			continue
		if _pick:
			_pick = false
			look_into(_building_under(c))
		else:
			use(weapon, hit.position, hit.normal, cam.project_ray_normal(c))
	_clicks.clear()
	for c: Vector2 in _asked:
		look_into(_building_under(c))
	_asked.clear()

## What was chosen in the menu happens at `at`.
func use(w: int, at: Vector3, out: Vector3, along: Vector3) -> void:
	if w >= Menu.MONSTER: bestiary.call_up(w - Menu.MONSTER, at)
	elif w >= Menu.EVENT: events.start(w - Menu.EVENT, at)
	else: arsenal.fire(w, at, out, along)

## The camera goes along with a giant until the player moves away.
func follow(b: Node3D) -> void:
	_chase = b
	pitch = clampf(pitch, deg_to_rad(-42), deg_to_rad(-20))
	dist = clampf(dist, 130.0, 210.0)
	_lift = 14.0

func _process(dt: float) -> void:
	_keep_time()
	if t >= _quit_at:
		get_tree().quit()
	var real_dt := dt / maxf(Engine.time_scale, 0.0001)
	_night_to = city.night()
	railway.service = city.trains_run()
	metro.service = railway.service
	_sun()
	if night != _night_to:
		set_night(move_toward(night, _night_to, real_dt / 3.0))
	yaw += (_key(KEY_LEFT) - _key(KEY_RIGHT)) * real_dt * 1.2
	pitch = clampf(pitch + (_key(KEY_DOWN) - _key(KEY_UP)) * real_dt * 0.8, deg_to_rad(-85), deg_to_rad(-8))
	var push := _sticks(real_dt)
	var move := Vector3(_key(KEY_D) - _key(KEY_A) + push.x, 0, _key(KEY_S) - _key(KEY_W) + push.y).rotated(Vector3.UP, yaw)
	menu.aim(pad and not hero.on and not front.busy())
	if t >= _follow:
		_follow = INF
		do("scene")
	if move != Vector3.ZERO or not is_instance_valid(_chase) or _chase is Beast and not _chase.seen() or _chase is Swarm and not _chase.alive():
		_chase = null
	if _chase:
		var m: Vector3 = _chase.middle()
		var w := 1.0 - exp(-1.6 * real_dt)
		target.x = lerpf(target.x, m.x, w)
		target.z = lerpf(target.z, m.z, w)
	target += move * real_dt * dist * 0.6
	if hero.on:
		target = hero.global_position
		dist = 40.0
	target.x = clampf(target.x, -1000, 1010)
	target.z = clampf(target.z, -920, 740)
	var ground := maxf(City.height(target.x, target.z), 0.0)
	target.y = lerpf(target.y, ground + _lift, 1.0 if _quit_at < INF else 1.0 - exp(-4.0 * real_dt))
	people.focus = target
	metro.focus = target
	airport.focus = target
	if metro.peel > 0:
		_clear_street()
	railway.focus = target
	railway.show_night(night)
	sun.directional_shadow_max_distance = clampf(dist * 2.6, 130.0, 1500.0)
	_env.fog_density = 0.00016 * clampf(330.0 / dist, 0.25, 1.0)
	_wind += real_dt
	RenderingServer.global_shader_parameter_set("wind_phase", fposmod(_wind / WAVE_LOOP, 1.0))
	_sea.set_shader_parameter("phase", fposmod(_wind / WAVE_LOOP, 1.0))
	_river_mat.set_shader_parameter("at", fposmod(_wind, 256.0))
	cam.global_position = target + Vector3(0, 0, dist).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	cam.global_position.y = maxf(cam.global_position.y, City.height(cam.global_position.x, cam.global_position.z) + 2.5)      # not inside a hill
	cam.look_at(target)
	if hero.on:
		hero.film(cam, real_dt)
	if tv and response.heli:
		var n: Response.Incident = response.list.back() if not response.list.is_empty() else null
		cam.global_position = response.heli.global_transform * Vector3(0, -1.6, -2.2)
		cam.look_at(n.at + Vector3(0, 4, 0) if n else target)
		cam.fov = 38.0
		if n:
			target = target.lerp(n.at, 0.05)
	else:
		if tv and _quit_at == INF:
			tv = false
		cam.fov = hero.fov if hero.on else 50.0
	trauma = maxf(trauma - 0.9 * real_dt, 0.0)
	var shk := trauma * trauma * shake_strength * SHAKE
	_shake_t += real_dt * 28.0
	if shk > 0.0:
		var b := cam.global_basis
		cam.global_position += b.x * sin(_shake_t * 1.7) * shk * 1.2 + b.y * sin(_shake_t * 2.3 + 1.0) * shk * 0.9
		cam.rotate_object_local(Vector3.FORWARD, sin(_shake_t * 1.1) * shk * 0.03)
	fires.focus = target
	fires.night = night
	_keep(real_dt)
	_acc -= real_dt
	if _acc <= 0.0:
		_acc = 0.2
		_show_menu()
	if _stats and t > 1.0:
		_frames += 1
		_slowest.append([snappedf(real_dt * 1000.0, 0.1), snappedf(t, 0.01), snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1), snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1), Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)])
		if _frames % 240 == 0:
			var last := _slowest.slice(-240)
			var mid := func(k: int): return last.reduce(func(n, q): return n + q[k], 0.0) / 240.0
			var live := [0, 0, 0, 0, 0]      # blocks awake, joints, buildings drawn in one go, their draws, other things awake
			for q in towers:
				live[0] += q.moving_count()
				live[1] += q.find_children("", "Joint3D", false, false).size()
				live[2] += 0 if q._bales.is_empty() else 1
				live[3] += q._bales.size()
			for b in props + _loose + _things + blast_fx.chunks:
				live[4] += 1 if is_instance_valid(b) and not b.freeze and not b.sleeping else 0
			print("  awake %d  joints %d  bales %d (%d draws)  others awake %d  gpu %.1f ms  cpu draw %.1f ms" % (live + [RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())]))
			print("  %5.1f s  %5.1f fps  physics %5.1f ms  process %5.1f ms  moving %d  draws %d  tris %dk  real %d  blocks %d  loose %d" % [t, 1000.0 / mid.call(0), mid.call(2), mid.call(3), int(mid.call(4)),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000), towers.size(), towers.reduce(func(n, q): return n + (q.pieces.size() if is_instance_valid(q) else 0), 0), props.size() + _loose.size() + _things.size() + blast_fx.chunks.size()])
	for s in _shots:
		if t >= s[0] and s.size() == 2:
			s.append(true)
			get_viewport().get_texture().get_image().save_png(s[1])

# ---------------------------------------------------------------- the city is kept (D01)

const KEEP_EVERY := 45.0
var _keep_in := KEEP_EVERY

## Nothing is on its way that would be cut in half: no bomb in the air, no blast half worked out, no earth sliding.
func quiet() -> bool:
	return reacting == 0 and not terrain.busy() and arsenal.falling.is_empty()

func _keep(real_dt: float) -> void:
	if not Saves.on or not missions.on.is_empty():      # the city of a mission is only borrowed
		return
	_keep_in -= real_dt
	if _keep_in <= 0.0 and quiet() and Saves.idle():
		_keep_in = KEEP_EVERY
		Saves.write(Saves.AUTO, Saves.take(self))

func keep_now() -> void:
	if Saves.on and is_node_ready() and missions.on.is_empty():
		Saves.write(Saves.AUTO, Saves.take(self), true)
		_keep_in = KEEP_EVERY

func leave() -> void:
	keep_now()
	Saves.settle()
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		leave()
	elif what == NOTIFICATION_APPLICATION_PAUSED:      # a phone puts the game away: it may never come back
		keep_now()

func _exit_tree() -> void:
	if _stats and _slowest.size() > 0:
		var ms := _slowest.map(func(a): return a[0])
		var avg: float = ms.reduce(func(a, b): return a + b, 0.0) / ms.size()
		_slowest.sort_custom(func(a, b): return a[0] > b[0])
		print("STATS avg %.2f ms (%.0f fps)  slowest [ms, at s, physics ms, process ms, moving]: %s" % [avg, 1000.0 / avg, _slowest.slice(0, 6)])
		var last := _slowest.filter(func(a): return a[1] > t - 2.0).map(func(a): return a[0])
		print("  bombs %d  real buildings %d of %d  blocks %d  last 2 s %.1f fps" % [bombs, towers.size(), City.buildings.size(), towers.reduce(func(a, s): return a + s.pieces.size(), 0), 1000.0 * last.size() / maxf(last.reduce(func(a, b): return a + b, 0.0), 0.001)])

func _build_menu() -> void:
	hero = Hero.new()
	add_child(hero)
	menu = Menu.new()
	menu.weapon = weapon
	add_child(menu)
	hero.setup(self)
	pranks = Mischief.new()
	add_child(pranks)
	pranks.setup(self)
	people.pranks = pranks
	menu.visible = not _clean
	menu.chosen.connect(func(i: int):
		weapon = i
		sfx.play("ui_click", cam.global_position, -8.0))
	menu.pressed.connect(func(what: String):
		sfx.play("ui_click", cam.global_position, -8.0)
		do(what))
	arsenal.placed.connect(menu.charges)
	response.news.connect(menu.headline)

func _show_menu() -> void:
	var who := city.census()
	menu.clock.text = "%s %02d:%02d  %s%s" % [Lang.t(CityLife.DAYS[city.day]), int(city.hour), int(fposmod(city.hour, 1.0) * 60.0), Lang.t(city.part()), {10.0: "  ×10", 0.0: "  ⏸"}.get(city.speed, "")]
	menu.who.text = "%s %d · %s %d · %s %d · %s %d      %d fps" % [Lang.t("asleep"), who[0], Lang.t("at home"), who[1], Lang.t("at work"), who[2], Lang.t("on the way"), who[3], Engine.get_frames_per_second()]
	menu.mark("day", night > 0.5)
	menu.mark("clock", city.speed != 1.0)
	menu.mark("slow", slow)
	menu.mark("below", metro.peel > 0)
	menu.mark("inside", _pick or is_instance_valid(_open))
	menu.status(response.level, response.numbers())
	var foe: Node3D = war.threats[0] if not war.threats.is_empty() else null
	if foe:
		menu.boss(Lang.t(foe.name_key), foe.health / foe.most)
	else:
		menu.boss("", 0.0)
	menu.mark("tv", tv)
	menu.mark("hero", hero.on)
	menu.mark("shake", shake_strength > 0.0)
	menu.mark("mute", not sfx.muted)

## After a blast something always burns: a broken flat, a wrecked car.
func _set_alight(c: Vector3, r: float) -> void:
	var left := int(r * 0.5)
	for s in towers:
		if not is_instance_valid(s) or s.reach(c) > r * 1.6 or s.broken_count < 6:
			continue
		var near := s.pieces.filter(func(p): return is_instance_valid(p) and not p.released and p.kind == 1 and p.global_position.distance_to(c) < r * 2.6 and p.global_position.distance_to(c) > r * 0.8)
		for i in mini(left, 3):
			if near.is_empty():
				break
			var p: Piece = near.pick_random()
			ignite(p.global_position + Vector3(0, 0.2, 0), p, randf_range(0.7, 1.3))
			left -= 1
	for w in traffic.wrecks:
		if is_instance_valid(w) and w.global_position.distance_to(c) < r * 2.5 and randf() < 0.35 and left > 0:
			left -= 1
			ignite(w.global_position + Vector3(0, 0.9, 0), w, 0.8)

## Burning stuff is flung `r` metres around `at`, in `n` lumps, more of it the way `along`. Each one flies until it hits
## something: walls and the sides of a hole stop it, and on a slope it runs down to the bottom.
func burn(at: Vector3, r: float, n: int, along := Vector3.ZERO) -> void:
	var space := get_world_3d().direct_space_state
	for i in n:
		var a := i * 2.4
		var p := at + Vector3(0, 0.9, 0)
		var v := (Vector3(cos(a), 0, sin(a)) * pow((i + 0.3) / n, 0.75) + along * randf_range(-0.2, 0.7)) * r * 0.75 + Vector3(0, randf_range(3.0, 7.0), 0)
		var runs := 0
		for k in 45:
			var q := p + v * 0.1
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, q))
			v.y -= Matter.G * 0.1
			if not hit:
				p = q
				continue
			var up: float = hit.normal.y
			if up < 0.82 and runs < 14 and not (hit.collider is Piece and randf() < 0.5):      # too steep to stay there
				runs += 1
				p = hit.position + hit.normal * 0.25
				v = v.slide(hit.normal) * 0.4 + Vector3(hit.normal.x, 0, hit.normal.z) * 0.6
				continue
			var f := ignite(hit.position, hit.collider, randf_range(0.8, 1.5))
			if f:                # it splashes and is alight at once; where much of it runs together it burns higher
				f.most = minf(f.most + 0.15, 2.0)
				f.size = maxf(f.size, f.most * 0.6)
			break

## Sets fire to one thing. Buildings burn longer than a car.
func ignite(p: Vector3, on: Object, size: float) -> Fires.Fire:
	var b: City.Building = null
	if on is Piece:
		b = City.buildings[on.structure.home_seed - 1]
		on.structure.set_meta("burnt", true)
	elif on and on.has_meta("building"):
		b = on.get_meta("building")
		buildings.promote(b).set_meta("burnt", true)
		on = null
	return fires.light(p, size, randf_range(110.0, 170.0) if b else randf_range(35.0, 60.0), on as RigidBody3D, b)
