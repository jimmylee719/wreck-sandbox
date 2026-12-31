class_name DigTerrain
extends Node3D
## Ground you can blow holes in, all over the island. It is divided into square chunks. A chunk nobody has
## touched is one flat piece (or a coarse slope on the beach) and costs next to nothing. The first hole in
## it turns it into a grid of samples that say how far each point is inside solid ground (> 0 solid,
## <= 0 air); the surface between them is rebuilt as flat-shaded triangles (surface nets). Carving and
## meshing run on a worker thread, so a blast does not freeze the game.
## All heights in here are measured from the land before anybody dug (Land.height): the samples of a mountain look
## like those of a street, and the hills are only added when the triangles are made.
## What the ground is made of (asphalt, gravel, soil, clay, rock) is painted by depth in soil.gdshader.

signal carved(center: Vector3, radius: float)   # the new hole is in place (mesh and collision)
signal slumped(center: Vector3, radius: float)  # the sides of a deep hole have slid in: it is this wide at the top now

const CHUNK := 16                # metres (and samples) along the side of a chunk
const HALF := 1216               # chunks cover -HALF..HALF
const W := HALF * 2 / CHUNK      # chunks per side
const Y0 := -60                  # lowest sample
const NY := 64                   # samples from Y0 up to +3
const REGION := 4                # untouched chunks are drawn 4 x 4 at a time
const ROCK_Y := -11.0            # below this blasts dig less
const LAVA := -54.0              # below this the rock glows
const DEPTH := 0.78              # craters are a little wider than deep
const PAD := CHUNK + 2           # a chunk with one row of its neighbours on each side

var mat: ShaderMaterial
var last_job_ms := 0.0
var last_apply_ms := 0.0
var store := {}                  # chunk -> samples, only where somebody has dug
static var voids := {}           # chunk -> hollow boxes from the start (tunnels, stations)
static var _solid_chunk := PackedFloat32Array()      # what most chunks look like before the first hole
var _dug := {}                   # chunk -> [MeshInstance3D, CollisionShape3D]
var _open := {}                  # chunks where the way into a station opens the ground
var _regions := {}               # Vector2i -> [MeshInstance3D, StaticBody3D]
var _queue: Array = []           # [[center, radius, quiet], ...]
var _job := {}
var _task := -1
var _noise := FastNoiseLite.new()
var _burns: Array[Vector4] = []
var _marks: Array[Vector4] = []  # to each of them: how far the road is cracked, a number of its own, which way it is drawn out, how much
var last_how := {}               # what kind of blast made the hole `carved` is telling about

var _cover: ImageTexture

## The fields have changed: Land.cover_map.
func repaint() -> void:
	_cover.update(Land.cover_map)

func setup(hollow: Array[AABB]) -> void:
	voids = {}
	var open := {}               # chunks where such a box opens the surface
	for b in hollow:
		var lo := chunk_of(b.position.x - 3.0, b.position.z - 3.0)
		var hi := chunk_of(b.end.x + 3.0, b.end.z + 3.0)
		for cx in range(lo.x, hi.x + 1):
			for cz in range(lo.y, hi.y + 1):
				var c := Vector2i(cx, cz)
				if not voids.has(c):
					voids[c] = []
				voids[c].append(b)
				if b.end.y > 0.0:
					open[c] = true
	_noise.seed = 11
	_noise.frequency = 0.16
	mat = ShaderMaterial.new()
	mat.shader = load("res://scripts/soil.gdshader")
	var parks := PackedVector2Array()
	for p in City.PARKS:
		parks.append(Vector2(p) * City.BLOCK + Vector2.ONE * City.BLOCK * 0.5)
	mat.set_shader_parameter("parks", parks)
	mat.set_shader_parameter("road_tex", ImageTexture.create_from_image(Land.road_map))
	_cover = ImageTexture.create_from_image(Land.cover_map)
	mat.set_shader_parameter("cover_tex", _cover)
	mat.set_shader_parameter("shore_tex", ImageTexture.create_from_image(Land.shore_map))
	mat.set_shader_parameter("slope_tex", ImageTexture.create_from_image(Land.slope_map))
	mat.set_shader_parameter("glow_tex", ImageTexture.create_from_image(_lamp_light()))
	_solid_chunk.resize(CHUNK * CHUNK * NY)
	for j in NY:
		for n in CHUNK * CHUNK:
			_solid_chunk[CHUNK * CHUNK * j + n] = -float(j + Y0)
	_open = open
	for c in open:
		_apply(c, mesh_chunk({}, c))
	const R := W / REGION
	var made := []
	made.resize(R * R)
	var task := WorkerThreadPool.add_group_task(func(n: int): made[n] = _region(Vector2i(n / R, n % R)), R * R)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for n in R * R:
		_draw_region(Vector2i(n / R, n % R), made[n])
	# the sea floor further out
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3000, 20, 3000)
	cs.shape = bs
	cs.position.y = Y0 - 11.0
	body.add_child(cs)
	add_child(body)

static func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x + HALF) / CHUNK), floori((z + HALF) / CHUNK))

## Solid ground before anybody dug?
static func _virgin(p: Vector3) -> bool:
	if p.y >= -0.001:
		return false
	for b: AABB in voids.get(chunk_of(roundf(p.x), roundf(p.z)), []):
		if b.has_point(p):
			return false
	return true

func solid_at(p: Vector3) -> bool:
	var i := roundi(p.x) + HALF
	var j := roundi(p.y - City.height(p.x, p.z)) - Y0
	var k := roundi(p.z) + HALF
	if j < 0:
		return true
	if j >= NY:
		return false
	var c: Variant = store.get(Vector2i(i >> 4, k >> 4))
	if c == null:
		return _virgin(Vector3(i - HALF, j + Y0, k - HALF))
	return c[(i & 15) + CHUNK * ((k & 15) + CHUNK * j)] > 0.0

## Has anybody dug near here?
func dug_at(p: Vector3) -> bool:
	return store.has(chunk_of(p.x, p.z))

func busy() -> bool:
	return _task != -1 or not _queue.is_empty()

## `quiet`: no blast, just earth that comes away (nothing reacts to it, no soot).
## `how`: what made it. "shape": dish (goes off on touching the ground), funnel (goes off below it), burrow (deep down, the
## road stays on top for a moment), gouge (comes in low), scorch (burns, hardly digs); "along": the way it was flying.
func carve(center: Vector3, radius: float, quiet := false, how := {}) -> void:
	if not quiet:
		how = how.duplicate()
		how.seed = randi() % 1000
	_queue.append([center, radius, quiet, null, null, how])

## How far a blast reaches each way round (1: as far as its radius): the ground never gives way the same on all sides.
const ROUND := 64
static func lobes(n: int, rough: float) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = n * 7919 + 17
	var waves := []
	for k: Array in [[1, 0.09], [2, 0.13], [3, 0.12], [5, 0.08], [8, 0.05], [13, 0.035]]:
		waves.append([k[0], k[1] * rough * rng.randf_range(0.5, 1.2), rng.randf() * TAU])
	var out := PackedFloat32Array()
	for i in ROUND:
		var v := 1.0
		for w in waves:
			v += w[1] * cos(i * TAU / ROUND * w[0] + w[2])
		out.append(clampf(v, 0.62, 1.34))
	return out

static func _lobe(l: PackedFloat32Array, a: float) -> float:
	var u := fposmod(a / TAU, 1.0) * ROUND
	var i := int(u)
	return lerpf(l[i % ROUND], l[(i + 1) % ROUND], u - i)

## Metres from `c` to the edge of the hole that way, a metre below the street.
func edge(c: Vector3, a: float, most: float) -> float:
	var d := Vector3(cos(a), 0, sin(a))
	var h := 0.5
	while h < most:
		var p := c + d * h
		if solid_at(Vector3(p.x, City.height(p.x, p.z) - 1.0, p.z)):
			break
		h += 0.5
	return h

## Puts the ground back as it was, up to height `level` (below the street), within `radius`. At 0 the street is whole again.
func fill(center: Vector3, radius: float, level: float) -> void:
	_queue.append([center, radius, true, level])

## How wide the hole gets at height `y` when the sides above `bottom` slide in: rock stands steep, soil does not.
static func funnel(y: float, bottom: float, r: float) -> float:
	return r + maxf(minf(y, ROCK_Y) - bottom, 0.0) * 0.2 + maxf(y - maxf(bottom, ROCK_Y), 0.0) * 0.55

## The sides of a hole whose floor is at `center` slide in.
func slump(center: Vector3, r: float) -> void:
	var top := center.y - City.height(center.x, center.z)
	_queue.append([center, funnel(0.0, top, r), true, 0.0, r])

## The soot of old blasts is gone from here.
func scrub(c: Vector3, r: float) -> void:
	for i in range(_burns.size() - 1, -1, -1):
		if Vector2(_burns[i].x - c.x, _burns[i].z - c.z).length() <= r:
			_burns.remove_at(i)
			_marks.remove_at(i)
	_show_burns()

func _show_burns() -> void:
	var b := _burns.duplicate()
	while b.size() < 16:
		b.append(Vector4(0, 999, 0, 1))
	var m := _marks.duplicate()
	m.resize(16)
	mat.set_shader_parameter("burn", b)
	mat.set_shader_parameter("burn_mark", m)

## All the holes at once, as they were when the city was saved.
func restore(holes: Dictionary, soot: Array) -> void:
	store = holes.duplicate()
	var all := store.keys()
	var made := []
	made.resize(all.size())
	if not all.is_empty():
		var task := WorkerThreadPool.add_group_task(func(n: int): made[n] = mesh_chunk(store, all[n]), all.size())
		WorkerThreadPool.wait_for_group_task_completion(task)
	var regions := {}
	for n in all.size():
		regions[Vector2i(all[n].x / REGION, all[n].y / REGION)] = true
		_apply(all[n], made[n])
	for r in regions:
		_draw_region(r)
	_burns.assign(soot[0])
	_marks.assign(soot[1])
	_show_burns()

func _process(_dt: float) -> void:
	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		var t0 := Time.get_ticks_usec()
		store = _job.store
		var regions := {}
		for c in _job.out:
			if not _dug.has(c):
				regions[Vector2i(c.x / REGION, c.y / REGION)] = true
			_apply(c, _job.out[c])
		for c in _job.whole:         # nothing left of the hole: flat ground like before
			if _dug.has(c):
				_dug[c][0].queue_free()
				_dug[c][1].get_parent().queue_free()
				_dug.erase(c)
				regions[Vector2i(c.x / REGION, c.y / REGION)] = true
		for r in regions:
			_draw_region(r)
		last_job_ms = _job.ms
		last_apply_ms = (Time.get_ticks_usec() - t0) / 1000.0
		var cuts: Array = _job.cuts
		_job = {}
		for c in cuts:
			if c.size() == 5:
				slumped.emit(Vector3(c[0].x, City.height(c[0].x, c[0].z), c[0].z), c[1])
			if c[2]:
				continue
			last_how = c[5]
			var way: Vector3 = last_how.get("along", Vector3.ZERO)
			_burns.append(Vector4(c[0].x, c[0].y, c[0].z, c[1] * last_how.get("soot", 1.0)))
			_marks.append(Vector4(last_how.get("crack", 1.0), last_how.seed, atan2(way.z, way.x), last_how.get("stretch", 1.0)))
			if _burns.size() > 16:
				_burns.pop_front()
				_marks.pop_front()
			_show_burns()
			carved.emit(c[0], c[1])
	if _task == -1 and not _queue.is_empty():
		_job = {"store": store.duplicate(), "cuts": _queue.duplicate(), "out": {}, "whole": [], "ms": 0.0}
		_queue.clear()
		_task = WorkerThreadPool.add_task(_work.bind(_job), true, "dig")

## Where the street lamps outside the city shine: painted on the ground when they are far away.
static func _lamp_light() -> Image:
	var img := Image.create_empty(Land.FINE, Land.FINE, false, Image.FORMAT_R8)
	for l in Outskirts.lamps:
		var p: Vector3 = l[0] + Vector3(1.7, 0, 0).rotated(Vector3.UP, l[1])
		var u := int((p.x + Land.HALF) * 0.5)
		var v := int((p.z + Land.HALF) * 0.5)
		for i in range(u - 5, u + 6):
			for k in range(v - 5, v + 6):
				var d := Vector2(i * 2.0 + 1.0 - Land.HALF - p.x, k * 2.0 + 1.0 - Land.HALF - p.z).length_squared()
				img.set_pixel(i, k, Color(maxf(img.get_pixel(i, k).r, exp(-d / 26.0)), 0, 0))
	return img

func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

# ---------------------------------------------------------------- untouched ground

## The triangles of the untouched chunks of a region: [vertices, normals, those that need a collider, flat chunks]
func _region(r: Vector2i) -> Array:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var slopes := PackedVector3Array()
	var flat: Array[Vector2i] = []
	for cx in range(r.x * REGION, mini((r.x + 1) * REGION, W)):
		for cz in range(r.y * REGION, mini((r.y + 1) * REGION, W)):
			var c := Vector2i(cx, cz)
			if _dug.has(c):
				continue
			var x := float(cx * CHUNK - HALF) - 0.5
			var z := float(cz * CHUNK - HALF) - 0.5
			if City.shore(x + 8.0, z + 8.0) > City.SLOPE + 14.0:
				continue
			if _level(c):
				flat.append(c)
				for v in [Vector3(x, 0, z), Vector3(x + CHUNK, 0, z), Vector3(x + CHUNK, 0, z + CHUNK), Vector3(x, 0, z), Vector3(x + CHUNK, 0, z + CHUNK), Vector3(x, 0, z + CHUNK)]:
					vs.append(v)
					ns.append(Vector3.UP)
			else:
				const S := 4.0
				var q := PackedVector3Array()
				for i in 5:
					for k in 5:
						q.append(Vector3(x + i * S, City.height(x + i * S, z + k * S), z + k * S))
				for i in 4:
					for k in 4:
						var a := q[i * 5 + k]
						var b := q[i * 5 + 5 + k]
						var d := q[i * 5 + 6 + k]
						var e := q[i * 5 + 1 + k]
						var n1 := (d - a).cross(b - a).normalized()
						var n2 := (e - a).cross(d - a).normalized()
						vs.append_array([a, b, d, a, d, e])
						ns.append_array([n1, n1, n1, n2, n2, n2])
						slopes.append_array([a, b, d, a, d, e])
	return [vs, ns, slopes, flat]

## One mesh and one body for the untouched chunks of a region.
func _draw_region(r: Vector2i, made: Array = []) -> void:
	if _regions.has(r):
		for n in _regions[r]:
			n.queue_free()
		_regions.erase(r)
	if made.is_empty():
		made = _region(r)
	if made[0].is_empty():
		return
	var slopes: PackedVector3Array = made[2]
	var flat: Array[Vector2i] = made[3]
	var body := StaticBody3D.new()
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	body.physics_material_override = pm
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = made[0]
	a[Mesh.ARRAY_NORMAL] = made[1]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if flat.size() == REGION * REGION:
		_box(body, Vector3(r.x * REGION * CHUNK - HALF - 0.5, 0, r.y * REGION * CHUNK - HALF - 0.5), REGION * CHUNK)
	else:
		for c in flat:
			_box(body, Vector3(c.x * CHUNK - HALF - 0.5, 0, c.y * CHUNK - HALF - 0.5), CHUNK)
	if slopes.size() > 0:
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(slopes)
		cs.shape = sh
		body.add_child(cs)
	add_child(body)
	_regions[r] = [mi, body]

static func _box(body: StaticBody3D, corner: Vector3, side: float) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(side, 1.5, side)
	cs.shape = bs
	cs.position = corner + Vector3(side * 0.5, -0.75, side * 0.5)
	body.add_child(cs)

# ---------------------------------------------------------------- digging (worker thread)

static func _fresh_chunk(c: Vector2i) -> PackedFloat32Array:
	var x0 := c.x * CHUNK - HALF
	var z0 := c.y * CHUNK - HALF
	var f := _solid_chunk.duplicate()
	for b: AABB in voids.get(c, []):
		var m := b.get_center()
		var h := b.size * 0.5
		for j in range(maxi(floori(m.y - h.y) - Y0 - 4, 0), mini(ceili(m.y + h.y) - Y0 + 5, NY)):
			var dy := absf(j + Y0 - m.y) - h.y
			for k in CHUNK:
				var dz := absf(z0 + k - m.z) - h.z
				for i in CHUNK:
					var n := i + CHUNK * (k + CHUNK * j)
					f[n] = minf(f[n], maxf(maxf(absf(x0 + i - m.x) - h.x, dy), dz))
	return f

static func _samples(s: Dictionary, c: Vector2i) -> PackedFloat32Array:
	return s[c] if s.has(c) else _fresh_chunk(c)

func _work(job: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var s: Dictionary = job.store
	var dirty := {}
	for c in job.cuts:
		if c.size() == 4:
			_put_back(s, c[0], c[1], c[3], dirty)
		elif c.size() == 5:
			_slide(s, c[0], c[1], c[4], dirty)
		else:
			_cut(s, c[0], c[1], c[5], dirty)
	for c: Vector2i in dirty.keys():
		if not s.has(c):
			s[c] = _fresh_chunk(c)
	for c: Vector2i in dirty.keys():      # whole again, and so is everything around it?
		if _open.has(c) or not s.has(c) or s[c] != _fresh_chunk(c):
			continue
		var clean := true
		for n in 9:
			var o := c + Vector2i(n % 3 - 1, n / 3 - 1)
			clean = clean and (not s.has(o) or s[o] == _fresh_chunk(o))
		if clean:
			job.whole.append(c)
	for c in job.whole:
		s.erase(c)
		dirty.erase(c)
	for c in dirty:
		job.out[c] = mesh_chunk(s, c)
	job.ms = (Time.get_ticks_usec() - t0) / 1000.0

func _put_back(s: Dictionary, at: Vector3, r: float, level: float, dirty: Dictionary) -> void:
	var lo := chunk_of(at.x - r, at.z - r)
	var hi := chunk_of(at.x + r, at.z + r)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var id := Vector2i(cx, cz)
			if not s.has(id):
				continue
			var f: PackedFloat32Array = s[id].duplicate()
			var old := _fresh_chunk(id)
			for k in CHUNK:
				for i in CHUNK:
					if Vector2(cx * CHUNK - HALF + i - at.x, cz * CHUNK - HALF + k - at.z).length() > r:
						continue
					var col := i + CHUNK * k
					for j in NY:
						var n := col + CHUNK * CHUNK * j
						f[n] = old[n] if level >= 0.0 else maxf(f[n], minf(old[n], level - float(j + Y0)))
			s[id] = f
			for a in range(-1, 2):
				for b in range(-1, 2):
					if s.has(id + Vector2i(a, b)) or _dug.has(id + Vector2i(a, b)):
						dirty[id + Vector2i(a, b)] = true

func _cut(s: Dictionary, at: Vector3, r: float, how: Dictionary, dirty: Dictionary) -> void:
	var c := at - Vector3(0, City.height(at.x, at.z), 0)
	var shape: String = how.get("shape", "")
	var plain := not how.has("seed")         # a dug hole, not a blast
	var way: Vector3 = how.get("along", Vector3.RIGHT)
	var ax := Vector2(way.x, way.z).normalized()
	var stretch: float = how.get("stretch", 1.0)
	var ring := lobes(how.get("seed", 0), 0.0 if plain else (1.0 if shape != "scorch" else 1.8))
	if not plain and shape != "scorch":
		_break_out(s, c, r, ring)
	var fling := lobes(how.get("seed", 0) + 1, 4.0)      # the earth flies out in tongues
	var off: float = how.get("seed", 0) * 13.0
	var reach := r * 1.75 * maxf(stretch, 1.0)
	var lim := HALF - CHUNK
	var x0 := clampi(floori(c.x - reach), -lim, lim)
	var x1 := clampi(ceili(c.x + reach), -lim, lim)
	var z0 := clampi(floori(c.z - reach), -lim, lim)
	var z1 := clampi(ceili(c.z + reach), -lim, lim)
	var c0 := chunk_of(x0, z0)
	var c1 := chunk_of(x1, z1)
	var cave := c.y - r * 0.56               # burrow: the middle of the hollow
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var id := Vector2i(cx, cz)
			var f := _samples(s, id)
			var changed := false
			var ox := cx * CHUNK - HALF
			var oz := cz * CHUNK - HALF
			for k in range(maxi(z0 - oz, 0), mini(z1 - oz, CHUNK - 1) + 1):
				var z := float(oz + k)
				for i in range(maxi(x0 - ox, 0), mini(x1 - ox, CHUNK - 1) + 1):
					var x := float(ox + i)
					var q := Vector2(x - c.x, z - c.z)
					var fore := q.dot(ax)
					if stretch != 1.0:       # drawn out along the way it flew
						q = ax * fore / stretch + ax.orthogonal() * q.dot(ax.orthogonal()) * sqrt(stretch)
					var h := q.length()
					var a := q.angle()
					var lobe := _lobe(ring, a)
					var col := i + CHUNK * k
					if h < r * 1.5:
						changed = true
						for j in range(1, NY):
							var y := float(j + Y0)
							# the slab of the road breaks in plates, earth gives way easily, clay less, rock splits in steps
							var soft := 1.0
							if not plain:
								if y > -1.0:
									soft = 1.02 + 0.22 * _noise.get_noise_3d(floorf(x / 2.0) * 9.0, off, floorf(z / 2.0) * 9.0)
								elif y < -5.6 and y > ROCK_Y:
									soft = 0.95
							if y <= ROCK_Y:
								soft = 0.8 if plain else 0.8 + 0.16 * _noise.get_noise_3d(floorf(x / 2.0) * 7.0, floorf(y / 2.5) * 6.0 + off, floorf(z / 2.0) * 7.0)
							var rr := r * soft * lobe
							var d := INF
							match shape:
								"dish", "funnel":
									var deep := r * (0.52 if shape == "dish" else 1.0)
									var t := (c.y - y) / deep
									if t > 1.3 or -t * deep > r:
										continue
									var w := rr * (1.12 if shape == "dish" else 1.0) * pow(maxf(1.0 - t, 0.0), 0.5 if shape == "dish" else 0.72) if t > 0.0 else rr
									d = maxf((h - w * (1.0 + 0.22 * _noise.get_noise_3d(x + off, y * 1.6, z))) * 0.8, (c.y - deep) - y)
								"burrow":
									if absf(y - cave) < r * 0.95:
										var v := absf(y - cave) / 0.82
										d = pow(h * h * h + v * v * v, 0.3333) - rr * 0.66 * (1.0 + 0.3 * _noise.get_noise_3d(x + off, y * 1.6, z))
									if y > cave and y < c.y + r:      # and the way it came in
										d = minf(d, h - r * 0.2 * (1.0 + 0.5 * _noise.get_noise_3d(x, y * 2.0 + off, z)))
								"gouge":      # shallow where it comes in, deepest where it stops
									var deep := r * 0.62 * clampf(0.62 + fore / (r * stretch) * 0.45, 0.2, 1.0)
									var t := (c.y - y) / deep
									if t > 1.4 or -t * deep > r * 0.8:
										continue
									d = maxf((h - rr * sqrt(maxf(1.0 - t, 0.0)) * (1.0 + 0.2 * _noise.get_noise_3d(x + off, y * 1.6, z)) if t > 0.0 else h - rr) * 0.8, (c.y - deep) - y)
								"scorch":     # the asphalt burns off in patches
									if y > c.y + 1.5 or y < c.y - 2.5:
										continue
									d = maxf(h - rr, c.y - 0.45 * clampf(0.6 + 1.6 * _noise.get_noise_2d(x * 1.5 + off, z * 1.5), 0.0, 1.0) - y)
								_:
									var ay := absf((y - c.y) / DEPTH)
									if ay > r * 1.3:
										continue
									# steeper than a ball: near-upright walls that show the layers, flat bottom
									d = pow(h * h * h + ay * ay * ay, 0.3333) - rr * (1.0 + 0.34 * _noise.get_noise_3d(x, y * 1.6, z))
							var n := col + CHUNK * CHUNK * j
							if d < f[n]:
								f[n] = d
					# soil thrown out of the hole lies around it in a few heaps
					if c.y < 1.5 and shape != "scorch" and shape != "burrow" and h > r * 0.85 and h < r * 1.75:
						var u := (h - r * 0.85) / (r * 0.9)
						var much := 0.3 if plain else 0.3 * (_lobe(fling, a) if shape != "gouge" else clampf(0.7 + fore / r * 0.6, 0.1, 1.7))
						var hgt := r * much * sin(PI * pow(u, 0.6)) * (_noise.get_noise_2d(x * 1.7 + off, z * 1.7 + 50.0) - 0.02)
						if hgt > 0.2 and f[col + CHUNK * CHUNK * (-1 - Y0)] > 0.0 and City.building_at(x, z, 0.3) == null:
							changed = true
							for j in range(-Y0 - 6, NY):
								var n := col + CHUNK * CHUNK * j
								f[n] = maxf(f[n], hgt - float(j + Y0))
			if changed:
				s[id] = f
				for a in range(-1, 2):      # neighbours share the edge, their skin changes too
					for b in range(-1, 2):
						var e := id + Vector2i(a, b)
						if dirty.has(e):
							continue
						if (a == 0 or (x0 - ox <= 1 if a < 0 else x1 - ox >= CHUNK - 2)) and (b == 0 or (z0 - oz <= 1 if b < 0 else z1 - oz >= CHUNK - 2)):
							dirty[e] = true

## A blast takes the easy way out: where only a thin wall is left to the next hole, it goes through.
func _break_out(s: Dictionary, c: Vector3, r: float, ring: PackedFloat32Array) -> void:
	var seen := {}
	var y := clampi(roundi(minf(c.y - r * 0.25, -1.0)) - Y0, 0, NY - 1)
	for i in ROUND:
		var a := i * TAU / ROUND
		var from := -1.0
		for k in range(int(r * 0.6), int(r * 1.3) + 2):
			var x := roundi(c.x + cos(a) * k) + HALF
			var z := roundi(c.z + sin(a) * k) + HALF
			var id := Vector2i(x >> 4, z >> 4)
			if not s.has(id):                # nobody has dug there: no hole to break into
				break
			if not seen.has(id): seen[id] = s[id]
			var solid: bool = seen[id][(x & 15) + CHUNK * ((z & 15) + CHUNK * y)] > 0.0
			if solid and from < 0.0:
				from = k
			elif not solid and from >= 0.0:
				if k - from < r * 0.6:
					ring[i] = maxf(ring[i], minf((k + 0.8) / r, 1.38))
				break

func _slide(s: Dictionary, at: Vector3, wide: float, r: float, dirty: Dictionary) -> void:
	var bottom := at.y - City.height(at.x, at.z)
	var reach := wide * 1.4 + 1.0
	var ring := lobes(int(absf(at.x * 3.0) + absf(at.z * 7.0)), 1.0)
	var c0 := chunk_of(maxf(at.x - reach, CHUNK - HALF), maxf(at.z - reach, CHUNK - HALF))
	var c1 := chunk_of(minf(at.x + reach, HALF - CHUNK - 1), minf(at.z + reach, HALF - CHUNK - 1))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var id := Vector2i(cx, cz)
			var f := _samples(s, id)
			var changed := false
			for k in CHUNK:
				for i in CHUNK:
					var x := float(cx * CHUNK - HALF + i)
					var z := float(cz * CHUNK - HALF + k)
					var h := Vector2(x - at.x, z - at.z).length()
					if h > reach:
						continue
					var lobe := _lobe(ring, atan2(z - at.z, x - at.x))
					for j in range(maxi(ceili(bottom) - Y0, 1), NY):
						var y := float(j + Y0)
						# in ledges, not as smooth as a cone
						var w := funnel(y, bottom, r) * lobe * (1.0 + 0.2 * _noise.get_noise_3d(x, floorf(y / 2.5) * 5.0, z))
						var n := i + CHUNK * (k + CHUNK * j)
						if (h - w) * 0.9 < f[n]:
							f[n] = (h - w) * 0.9
							changed = true
			if changed:
				s[id] = f
				for a in range(-1, 2):
					for b in range(-1, 2):
						dirty[id + Vector2i(a, b)] = true

func _apply(c: Vector2i, verts: Array) -> void:
	if not _dug.has(c):
		var node := MeshInstance3D.new()
		add_child(node)
		var body := StaticBody3D.new()
		var pm := PhysicsMaterial.new()
		pm.friction = 0.9
		body.physics_material_override = pm
		var cs := CollisionShape3D.new()
		body.add_child(cs)
		add_child(body)
		_dug[c] = [node, cs]
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts[0]
	a[Mesh.ARRAY_NORMAL] = verts[1]
	a[Mesh.ARRAY_TEX_UV] = verts[2]
	var m := ArrayMesh.new()
	if verts[0].size() > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, mat)
	_dug[c][0].mesh = m
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(verts[0])
	_dug[c][1].shape = sh

const CORNER := [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0),
	Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1)]
const EDGES := [0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7]

## The samples of a chunk and of the rows around it, PAD x PAD x NY.
static func _padded(s: Dictionary, c: Vector2i) -> PackedFloat32Array:
	var f := PackedFloat32Array()
	var near := []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			near.append(_samples(s, c + Vector2i(dx, dz)))
	for j in NY:
		for k in range(-1, CHUNK + 1):
			var row := 0 if k < 0 else (2 if k == CHUNK else 1)
			var n := CHUNK * ((k & 15) + CHUNK * j)
			f.append(near[row * 3][n + CHUNK - 1])
			f.append_array(near[row * 3 + 1].slice(n, n + CHUNK))
			f.append(near[row * 3 + 2][n])
	return f

static func _solid_layer(f: PackedFloat32Array, j: int) -> bool:
	for n in range(PAD * PAD * j, PAD * PAD * (j + 1)):
		if f[n] <= 0.0:
			return false
	return true

## Is all of this chunk, edges included, at height 0?
static func _level(c: Vector2i) -> bool:
	var x := c.x * CHUNK - HALF - 0.5
	var z := c.y * CHUNK - HALF - 0.5
	if maxf(maxf(absf(x), absf(x + CHUNK)), maxf(absf(z), absf(z + CHUNK))) < City.FLAT:
		return true
	for i in 5:
		for k in 5:
			if City.height(x + i * 4.0, z + k * 4.0) != 0.0:
				return false
	return true

## Triangles of one chunk: [vertices, normals, how far below the untouched land].
static func mesh_chunk(s: Dictionary, c: Vector2i) -> Array:
	var f := _padded(s, c)
	var ox := c.x * CHUNK - HALF - 1
	var oz := c.y * CHUNK - HALF - 1
	const V := CHUNK + 1
	var at := PackedVector3Array()          # surface point of every cell the surface passes through
	at.resize(V * V * (NY - 1))
	const LAYER := PAD * PAD
	var low := 1                            # nothing but solid ground below this layer
	while low < NY - 2 and _solid_layer(f, low):
		low += 1
	low -= 1
	for j in range(low, NY - 1):
		for w in V:
			var row := PAD * (w + PAD * j)
			for u in V:
				var n := row + u
				var v0 := f[n]; var v1 := f[n + 1]
				var v2 := f[n + LAYER]; var v3 := f[n + LAYER + 1]
				var v4 := f[n + PAD]; var v5 := f[n + PAD + 1]
				var v6 := f[n + LAYER + PAD]; var v7 := f[n + LAYER + PAD + 1]
				var inside := int(v0 > 0.0) + int(v1 > 0.0) + int(v2 > 0.0) + int(v3 > 0.0) \
					+ int(v4 > 0.0) + int(v5 > 0.0) + int(v6 > 0.0) + int(v7 > 0.0)
				if inside == 0 or inside == 8:
					continue
				var v := [v0, v1, v2, v3, v4, v5, v6, v7]
				var sum := Vector3.ZERO
				var cnt := 0
				for e in 12:
					var a: int = EDGES[e * 2]
					var b: int = EDGES[e * 2 + 1]
					var va: float = v[a]
					var vb: float = v[b]
					if (va > 0.0) != (vb > 0.0):
						sum += Vector3(CORNER[a]).lerp(Vector3(CORNER[b]), va / (va - vb))
						cnt += 1
				at[u + V * (w + V * j)] = sum / cnt + Vector3(ox + u, j + Y0, oz + w)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	const DU := 1
	const DW := V
	const DJ := V * V
	for j in range(maxi(low, 1), NY - 1):
		for w in range(1, V):
			for u in range(1, V):
				var n := u + PAD * (w + PAD * j)
				var in_ground := f[n] > 0.0
				var q := u + V * (w + V * j)
				# an edge of the grid that leaves the ground gets a quad between its four cells
				if in_ground != (f[n + 1] > 0.0):
					_quad(vs, ns, at[q - DJ - DW], at[q - DW], at[q], at[q - DJ], Vector3(1 if in_ground else -1, 0, 0))
				if in_ground != (f[n + LAYER] > 0.0):
					_quad(vs, ns, at[q - DU - DW], at[q - DW], at[q], at[q - DU], Vector3(0, 1 if in_ground else -1, 0))
				if in_ground != (f[n + PAD] > 0.0):
					_quad(vs, ns, at[q - DU - DJ], at[q - DJ], at[q], at[q - DU], Vector3(0, 0, 1 if in_ground else -1))
	var deep := PackedVector2Array()
	deep.resize(vs.size())
	for i in vs.size():
		deep[i] = Vector2(vs[i].y, 0)
	if not _level(c) or not _level(c + Vector2i(1, 0)) or not _level(c + Vector2i(0, 1)) or not _level(c - Vector2i(1, 0)) or not _level(c - Vector2i(0, 1)):
		for i in vs.size():
			vs[i].y += City.height(vs[i].x, vs[i].z)
		for i in range(0, vs.size(), 3):
			var n := (vs[i + 2] - vs[i]).cross(vs[i + 1] - vs[i]).normalized()
			ns[i] = n
			ns[i + 1] = n
			ns[i + 2] = n
	return [vs, ns, deep]

static func _quad(vs: PackedVector3Array, ns: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	# clockwise seen from the air side
	if (c - a).cross(d - b).dot(out) > 0.0:
		var t := b
		b = d
		d = t
	var n1 := (c - a).cross(b - a).normalized()
	var n2 := (d - a).cross(c - a).normalized()
	vs.append(a); vs.append(b); vs.append(c)
	vs.append(a); vs.append(c); vs.append(d)
	ns.append(n1); ns.append(n1); ns.append(n1)
	ns.append(n2); ns.append(n2); ns.append(n2)
