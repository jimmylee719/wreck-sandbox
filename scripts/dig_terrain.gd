class_name DigTerrain
extends Node3D
## Ground you can blow holes in. A grid of samples says how far each point is inside solid ground
## (> 0 solid, <= 0 air); the surface between them is rebuilt as flat-shaded triangles (surface nets)
## in square chunks. Carving and meshing run on a worker thread, so a blast does not freeze the game.
## What the ground is made of (asphalt, gravel, soil, clay, rock) is painted by depth in soil.gdshader.

signal carved(center: Vector3, radius: float)   # the new hole is in place (mesh and collision)

const HALF := 40                 # the site reaches from -HALF to +HALF metres
const N := HALF * 2 + 1          # samples per side, 1 m apart
const Y0 := -20                  # lowest sample
const NY := 24                   # samples from Y0 up to +3
const CHUNK := 16
const CHUNKS := HALF * 2 / CHUNK
const ROCK_Y := -11.0            # below this blasts dig less
const DEPTH := 0.78              # craters are a little wider than deep

var field := PackedFloat32Array()
var mat: ShaderMaterial
var no_rim: Array[Rect2] = []    # building plots: no soil is piled up here
var last_job_ms := 0.0
var last_apply_ms := 0.0
var _chunks: Array = []          # [[MeshInstance3D, CollisionShape3D], ...]
var _queue: Array = []           # [[center, radius], ...]
var _job := {}
var _task := -1
var _noise := FastNoiseLite.new()
var _burns: Array[Vector4] = []

static func idx(i: int, j: int, k: int) -> int:
	return i + N * (k + N * j)

## `voids`: boxes that are hollow from the start (the subway tunnel).
func setup(voids: Array[AABB]) -> void:
	_noise.seed = 11
	_noise.frequency = 0.16
	mat = ShaderMaterial.new()
	mat.shader = load("res://scripts/soil.gdshader")
	field.resize(N * N * NY)
	for j in NY:
		var y := float(j + Y0)
		var layer := PackedFloat32Array()
		layer.resize(N * N)
		layer.fill(-y)
		for b in voids:
			var c := b.get_center()
			var h := b.size * 0.5
			var dy := absf(y - c.y) - h.y
			for k in N:
				var dz := absf(k - HALF - c.z) - h.z
				if dz > 1.5:
					continue
				for i in N:
					var d := maxf(maxf(absf(i - HALF - c.x) - h.x, dy), dz)
					if d < layer[i + N * k]:
						layer[i + N * k] = d
		for n in N * N:
			field[N * N * j + n] = layer[n]
	var body := StaticBody3D.new()
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	body.physics_material_override = pm
	add_child(body)
	for cz in CHUNKS:
		for cx in CHUNKS:
			var mi := MeshInstance3D.new()
			add_child(mi)
			var cs := CollisionShape3D.new()
			body.add_child(cs)
			_chunks.append([mi, cs])
			_apply(cx + CHUNKS * cz, mesh_chunk(field, cx, cz))

func solid_at(p: Vector3) -> bool:
	var i := roundi(p.x) + HALF
	var j := roundi(p.y) - Y0
	var k := roundi(p.z) + HALF
	if i < 0 or k < 0 or i >= N or k >= N or j < 0:
		return true
	if j >= NY:
		return false
	return field[idx(i, j, k)] > 0.0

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
		field = _job.field
		for c in _job.out:
			_apply(c, _job.out[c])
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
		_job = {"field": field, "cuts": _queue.duplicate(), "out": {}, "ms": 0.0}
		_queue.clear()
		_task = WorkerThreadPool.add_task(_work.bind(_job), true, "dig")

func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

func _work(job: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var f: PackedFloat32Array = job.field
	job.field = null
	var dirty := {}
	for c in job.cuts:
		f = _cut(f, c[0], c[1], dirty)
	for c in dirty:
		job.out[c] = mesh_chunk(f, c % CHUNKS, c / CHUNKS)
	job.field = f
	job.ms = (Time.get_ticks_usec() - t0) / 1000.0

func _cut(f: PackedFloat32Array, c: Vector3, r: float, dirty: Dictionary) -> PackedFloat32Array:
	var reach := r * 1.75
	# the outermost samples stay solid, so the hole always has a wall at the edge of the site
	var i0 := clampi(floori(c.x - reach) + HALF, 1, N - 2)
	var i1 := clampi(ceili(c.x + reach) + HALF, 1, N - 2)
	var k0 := clampi(floori(c.z - reach) + HALF, 1, N - 2)
	var k1 := clampi(ceili(c.z + reach) + HALF, 1, N - 2)
	for k in range(k0, k1 + 1):
		var z := float(k - HALF)
		for i in range(i0, i1 + 1):
			var x := float(i - HALF)
			var h := Vector2(x - c.x, z - c.z).length()
			if h < r * 1.35:
				for j in range(1, NY):
					var y := float(j + Y0)
					var rr := r * (1.0 if y > ROCK_Y else 0.8)
					var dy := (y - c.y) / DEPTH
					if absf(dy) > rr * 1.3:
						continue
					var ay := absf(dy)
					# steeper than a ball: near-upright walls that show the layers, flat bottom
					var d := pow(h * h * h + ay * ay * ay, 0.3333) - rr * (1.0 + 0.34 * _noise.get_noise_3d(x, y * 1.6, z))
					var n := idx(i, j, k)
					if d < f[n]:
						f[n] = d
			# soil thrown out of the hole lies around it in a few heaps
			if c.y < 1.5 and h > r * 0.85 and h < reach:
				var u := (h - r * 0.85) / (reach - r * 0.85)
				var hgt := r * 0.3 * sin(PI * pow(u, 0.6)) * (_noise.get_noise_2d(x * 1.7, z * 1.7 + 50.0) - 0.02)
				if hgt > 0.2 and f[idx(i, -1 - Y0, k)] > 0.0 and not _on_plot(x, z):
					for j in range(-Y0, NY):
						var n := idx(i, j, k)
						f[n] = maxf(f[n], hgt - float(j + Y0))
	for cz in range((k0 - 1) / CHUNK, mini(k1 / CHUNK, CHUNKS - 1) + 1):
		for cx in range((i0 - 1) / CHUNK, mini(i1 / CHUNK, CHUNKS - 1) + 1):
			dirty[cx + CHUNKS * cz] = true
	return f

func _on_plot(x: float, z: float) -> bool:
	for r in no_rim:
		if r.has_point(Vector2(x, z)):
			return true
	return false

func _apply(c: int, verts: Array) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts[0]
	a[Mesh.ARRAY_NORMAL] = verts[1]
	var m := ArrayMesh.new()
	if verts[0].size() > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, mat)
	_chunks[c][0].mesh = m
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(verts[0])
	_chunks[c][1].shape = sh

const CORNER := [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0),
	Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1)]
const EDGES := [0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7]

## Triangles of one chunk: [vertices, normals].
static func mesh_chunk(f: PackedFloat32Array, cx: int, cz: int) -> Array:
	var x0 := cx * CHUNK - 1      # one row of cells before the chunk, to join its neighbour
	var z0 := cz * CHUNK - 1
	const W := CHUNK + 1
	var at := PackedVector3Array()          # surface point of every cell the surface passes through
	at.resize(W * W * (NY - 1))
	var layer := N * N
	for j in NY - 1:
		for w in W:
			var k := z0 + w
			if k < 0:
				continue
			var row := N * (k + N * j)
			for u in W:
				var i := x0 + u
				if i < 0:
					continue
				var n := row + i
				var v0 := f[n]; var v1 := f[n + 1]
				var v2 := f[n + layer]; var v3 := f[n + layer + 1]
				var v4 := f[n + N]; var v5 := f[n + N + 1]
				var v6 := f[n + layer + N]; var v7 := f[n + layer + N + 1]
				var s := int(v0 > 0.0) + int(v1 > 0.0) + int(v2 > 0.0) + int(v3 > 0.0) \
					+ int(v4 > 0.0) + int(v5 > 0.0) + int(v6 > 0.0) + int(v7 > 0.0)
				if s == 0 or s == 8:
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
				at[u + W * (w + W * j)] = sum / cnt + Vector3(i - HALF, j + Y0, k - HALF)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	const DU := 1
	const DW := W
	const DJ := W * W
	for j in range(1, NY - 1):
		for w in range(1, W):
			var k := z0 + w
			for u in range(1, W):
				var i := x0 + u
				var n := i + N * (k + N * j)
				var s := f[n] > 0.0
				var q := u + W * (w + W * j)
				# an edge of the grid that leaves the ground gets a quad between its four cells
				if s != (f[n + 1] > 0.0) and i > 0 and k > 0:
					_quad(vs, ns, at[q - DJ - DW], at[q - DW], at[q], at[q - DJ], Vector3(1 if s else -1, 0, 0))
				if s != (f[n + layer] > 0.0) and i > 0 and k > 0:
					_quad(vs, ns, at[q - DU - DW], at[q - DW], at[q], at[q - DU], Vector3(0, 1 if s else -1, 0))
				if s != (f[n + N] > 0.0) and i > 0 and k > 0:
					_quad(vs, ns, at[q - DU - DJ], at[q - DJ], at[q], at[q - DU], Vector3(0, 0, 1 if s else -1))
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
