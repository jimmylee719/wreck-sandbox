class_name DigTerrain
extends Node3D
## Ground you can blow holes in, all over the island. It is divided into square chunks. A chunk nobody has
## touched is one flat piece (or a coarse slope on the beach) and costs next to nothing. The first hole in
## it turns it into a grid of samples that say how far each point is inside solid ground (> 0 solid,
## <= 0 air); the surface between them is rebuilt as flat-shaded triangles (surface nets). Carving and
## meshing run on a worker thread, so a blast does not freeze the game.
## What the ground is made of (asphalt, gravel, soil, clay, rock) is painted by depth in soil.gdshader.

signal carved(center: Vector3, radius: float)   # the new hole is in place (mesh and collision)

const CHUNK := 16                # metres (and samples) along the side of a chunk
const HALF := 400                # chunks cover -HALF..HALF
const W := HALF * 2 / CHUNK      # chunks per side
const Y0 := -20                  # lowest sample
const NY := 24                   # samples from Y0 up to +3
const REGION := 4                # untouched chunks are drawn 4 x 4 at a time
const ROCK_Y := -11.0            # below this blasts dig less
const DEPTH := 0.78              # craters are a little wider than deep
const PAD := CHUNK + 2           # a chunk with one row of its neighbours on each side

var mat: ShaderMaterial
var last_job_ms := 0.0
var last_apply_ms := 0.0
var store := {}                  # chunk -> samples, only where somebody has dug
static var voids := {}           # chunk -> hollow boxes from the start (tunnels, stations)
static var _solid_chunk := PackedFloat32Array()      # what most chunks look like before the first hole
var _dug := {}                   # chunk -> [MeshInstance3D, CollisionShape3D]
var _regions := {}               # Vector2i -> [MeshInstance3D, StaticBody3D]
var _queue: Array = []           # [[center, radius, quiet], ...]
var _job := {}
var _task := -1
var _noise := FastNoiseLite.new()
var _burns: Array[Vector4] = []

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
	_solid_chunk.resize(CHUNK * CHUNK * NY)
	for j in NY:
		for n in CHUNK * CHUNK:
			_solid_chunk[CHUNK * CHUNK * j + n] = -float(j + Y0)
	for c in open:
		_apply(c, mesh_chunk({}, c))
	for rx in ceili(W / float(REGION)):
		for rz in ceili(W / float(REGION)):
			_draw_region(Vector2i(rx, rz))
	# the sea floor further out
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3000, 20, 3000)
	cs.shape = bs
	cs.position.y = -31.0
	body.add_child(cs)
	add_child(body)

static func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x + HALF) / CHUNK), floori((z + HALF) / CHUNK))

## Solid ground before anybody dug?
static func _virgin(p: Vector3) -> bool:
	if p.y >= City.height(p.x, p.z) - 0.001:
		return false
	for b: AABB in voids.get(chunk_of(roundf(p.x), roundf(p.z)), []):
		if b.has_point(p):
			return false
	return true

func solid_at(p: Vector3) -> bool:
	var i := roundi(p.x) + HALF
	var j := roundi(p.y) - Y0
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
func carve(center: Vector3, radius: float, quiet := false) -> void:
	_queue.append([center, radius, quiet])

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
		for r in regions:
			_draw_region(r)
		last_job_ms = _job.ms
		last_apply_ms = (Time.get_ticks_usec() - t0) / 1000.0
		var cuts: Array = _job.cuts
		_job = {}
		for c in cuts:
			if c[2]:
				continue
			_burns.append(Vector4(c[0].x, c[0].y, c[0].z, c[1]))
			if _burns.size() > 16:
				_burns.pop_front()
			var b := _burns.duplicate()
			while b.size() < 16:
				b.append(Vector4(0, 999, 0, 1))
			mat.set_shader_parameter("burn", b)
			carved.emit(c[0], c[1])
	if _task == -1 and not _queue.is_empty():
		_job = {"store": store.duplicate(), "cuts": _queue.duplicate(), "out": {}, "ms": 0.0}
		_queue.clear()
		_task = WorkerThreadPool.add_task(_work.bind(_job), true, "dig")

func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

# ---------------------------------------------------------------- untouched ground

## One mesh and one body for the untouched chunks of a region.
func _draw_region(r: Vector2i) -> void:
	if _regions.has(r):
		for n in _regions[r]:
			n.queue_free()
		_regions.erase(r)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var body := StaticBody3D.new()
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	body.physics_material_override = pm
	var slopes := PackedVector3Array()
	var flat: Array[Vector2i] = []
	for cx in range(r.x * REGION, mini((r.x + 1) * REGION, W)):
		for cz in range(r.y * REGION, mini((r.y + 1) * REGION, W)):
			var c := Vector2i(cx, cz)
			if _dug.has(c):
				continue
			var x := float(cx * CHUNK - HALF) - 0.5
			var z := float(cz * CHUNK - HALF) - 0.5
			if maxf(maxf(absf(x), absf(x + CHUNK)), maxf(absf(z), absf(z + CHUNK))) < City.FLAT:
				flat.append(c)
				for v in [Vector3(x, 0, z), Vector3(x + CHUNK, 0, z), Vector3(x + CHUNK, 0, z + CHUNK), Vector3(x, 0, z), Vector3(x + CHUNK, 0, z + CHUNK), Vector3(x, 0, z + CHUNK)]:
					vs.append(v)
					ns.append(Vector3.UP)
			elif City.shore(x + 8.0, z + 8.0) < City.SLOPE + 14.0:
				const S := 4.0
				for i in 4:
					for k in 4:
						var q := []
						for o in [[0, 0], [1, 0], [1, 1], [0, 1]]:
							var px: float = x + (i + o[0]) * S
							var pz: float = z + (k + o[1]) * S
							q.append(Vector3(px, City.height(px, pz), pz))
						for t in [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]:
							var n: Vector3 = (t[2] - t[0]).cross(t[1] - t[0]).normalized()
							for v in t:
								vs.append(v)
								ns.append(n)
								slopes.append(v)
	if vs.is_empty():
		body.free()
		return
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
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
	if maxi(maxi(absi(x0), absi(x0 + CHUNK)), maxi(absi(z0), absi(z0 + CHUNK))) >= City.FLAT:
		for k in CHUNK:
			for i in CHUNK:
				var h := City.height(x0 + i, z0 + k)
				for j in NY:
					f[i + CHUNK * (k + CHUNK * j)] += h
	for b: AABB in voids.get(c, []):
		var m := b.get_center()
		var h := b.size * 0.5
		for j in NY:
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
		_cut(s, c[0], c[1], dirty)
	for c in dirty:
		if not s.has(c):
			s[c] = _fresh_chunk(c)
	for c in dirty:
		job.out[c] = mesh_chunk(s, c)
	job.ms = (Time.get_ticks_usec() - t0) / 1000.0

func _cut(s: Dictionary, c: Vector3, r: float, dirty: Dictionary) -> void:
	var reach := r * 1.75
	var lim := HALF - CHUNK
	var x0 := clampi(floori(c.x - reach), -lim, lim)
	var x1 := clampi(ceili(c.x + reach), -lim, lim)
	var z0 := clampi(floori(c.z - reach), -lim, lim)
	var z1 := clampi(ceili(c.z + reach), -lim, lim)
	var c0 := chunk_of(x0, z0)
	var c1 := chunk_of(x1, z1)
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
					var h := Vector2(x - c.x, z - c.z).length()
					var col := i + CHUNK * k
					if h < r * 1.35:
						changed = true
						for j in range(1, NY):
							var y := float(j + Y0)
							var rr := r * (1.0 if y > ROCK_Y else 0.8)
							var dy := (y - c.y) / DEPTH
							if absf(dy) > rr * 1.3:
								continue
							var ay := absf(dy)
							# steeper than a ball: near-upright walls that show the layers, flat bottom
							var d := pow(h * h * h + ay * ay * ay, 0.3333) - rr * (1.0 + 0.34 * _noise.get_noise_3d(x, y * 1.6, z))
							var n := col + CHUNK * CHUNK * j
							if d < f[n]:
								f[n] = d
					# soil thrown out of the hole lies around it in a few heaps
					if c.y < 1.5 and h > r * 0.85 and h < reach:
						var u := (h - r * 0.85) / (reach - r * 0.85)
						var hgt := r * 0.3 * sin(PI * pow(u, 0.6)) * (_noise.get_noise_2d(x * 1.7, z * 1.7 + 50.0) - 0.02)
						if hgt > 0.2 and f[col + CHUNK * CHUNK * (-1 - Y0)] > 0.0 and City.building_at(x, z, 0.3) == null:
							changed = true
							var base := City.height(x, z)
							for j in range(-Y0 - 6, NY):
								var n := col + CHUNK * CHUNK * j
								f[n] = maxf(f[n], base + hgt - float(j + Y0))
			if changed:
				s[id] = f
				for a in range(-1, 2):      # neighbours share the edge, their skin changes too
					for b in range(-1, 2):
						var e := id + Vector2i(a, b)
						if dirty.has(e):
							continue
						if (a == 0 or (x0 - ox <= 1 if a < 0 else x1 - ox >= CHUNK - 2)) and (b == 0 or (z0 - oz <= 1 if b < 0 else z1 - oz >= CHUNK - 2)):
							dirty[e] = true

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

## Triangles of one chunk: [vertices, normals].
static func mesh_chunk(s: Dictionary, c: Vector2i) -> Array:
	var f := _padded(s, c)
	var ox := c.x * CHUNK - HALF - 1
	var oz := c.y * CHUNK - HALF - 1
	const V := CHUNK + 1
	var at := PackedVector3Array()          # surface point of every cell the surface passes through
	at.resize(V * V * (NY - 1))
	const LAYER := PAD * PAD
	for j in NY - 1:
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
	for j in range(1, NY - 1):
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
	return [vs, ns]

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
