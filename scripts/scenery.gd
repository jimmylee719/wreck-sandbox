class_name Scenery
extends Node3D
## Street lamps, traffic lights, trees and palms: thousands of them (C13). While nothing happens they are only
## drawn (all of a kind in one go) and have no body. Near a blast each becomes a real thing that can be
## knocked over; one that is left standing goes back to being only drawn.

class Item:
	var kind := ""
	var mesh := ""               # which multimesh
	var at := Vector3.ZERO
	var yaw := 0.0
	var size := 1.0
	var index := 0
	var group := Vector3i.ZERO
	var body: RigidBody3D
	var gone := false            # torn down and cleared away
	func standing() -> bool:
		return not gone and (body == null or (is_instance_valid(body) and body.freeze))

var items: Array[Item] = []
var make: Callable               # (item) -> RigidBody3D with its shapes, without a picture
var out: Array[Item] = []        # the ones that are real now
var _mm := {}                    # [number of the mesh, area] -> MultiMeshes: from close by, from far away
var _meshes := {}
var _mats := {}
var _far := {}                   # simpler meshes for a distance
const AREA := 204.0              # each area is drawn by itself, so what is off the screen costs nothing
const NEAR := 260.0
var _cells := {}                 # Vector2i -> Array[Item]
var _tick := 0

func add_mesh(name: String, mesh: Mesh, mat: Material = null, far: Mesh = null) -> void:
	if far:
		_far[name] = far
	_meshes[name] = mesh
	_mats[name] = mat

func add(kind: String, mesh: String, at: Vector3, yaw: float, size := 1.0) -> Item:
	var i := Item.new()
	i.kind = kind
	i.mesh = mesh
	i.at = at
	i.yaw = yaw
	i.size = size
	items.append(i)
	return i

func finish() -> void:
	var count := {}
	var names := _meshes.keys()
	for i in items:
		i.group = Vector3i(names.find(i.mesh), floori(i.at.x / AREA), floori(i.at.z / AREA))
		i.index = count.get(i.group, 0)
		count[i.group] = i.index + 1
		var c := City.block_of(i.at.x, i.at.z)
		if not _cells.has(c):
			_cells[c] = []
		_cells[c].append(i)
	for key: Vector3i in count:
		var name: String = names[key.x]
		var both := [_multi(name, _meshes[name], count[key])]
		if _far.has(name):
			both.append(_multi(name, _far[name], count[key]))
			both[0].visibility_range_end = NEAR
			both[1].visibility_range_begin = NEAR
		_mm[key] = both.map(func(mi): return mi.multimesh)
	for i in items:
		_draw(i, true)

func _multi(name: String, mesh: Mesh, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.multimesh = mm
	mi.material_override = _mats[name]
	add_child(mi)
	return mi

static func xform(i: Item) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, i.yaw).scaled(Vector3.ONE * i.size), i.at)

func _draw(i: Item, on: bool) -> void:
	for mm: MultiMesh in _mm[i.group]:
		mm.set_instance_transform(i.index, xform(i) if on else Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), i.at))

func near(c: Vector3, r: float) -> Array[Item]:
	var found: Array[Item] = []
	var lo := City.block_of(c.x - r, c.z - r)
	var hi := City.block_of(c.x + r, c.z + r)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for i: Item in _cells.get(Vector2i(x, z), []):
				if i.at.distance_to(c) < r:
					found.append(i)
	return found

## Makes everything within `r` of `c` real.
func ensure(c: Vector3, r: float) -> void:
	for i in near(c, r):
		if i.body == null and not i.gone:
			var b: RigidBody3D = make.call(i)
			b.position = i.at
			b.rotation.y = i.yaw
			var mi := MeshInstance3D.new()
			mi.mesh = _meshes[i.mesh]
			mi.material_override = _mats[i.mesh]
			mi.scale = Vector3.ONE * i.size
			b.add_child(mi)
			b.reset_physics_interpolation()
			i.body = b
			out.append(i)
			_draw(i, false)

## It was already down when the city was saved.
func take_away(i: Item) -> void:
	i.gone = true
	_draw(i, false)

## New lamps, lights and trees where the old ones were torn down.
func mend(c: Vector3, r: float) -> int:
	var n := 0
	for i in near(c, r):
		if i.standing():
			continue
		if is_instance_valid(i.body):
			i.body.queue_free()
		i.body = null
		i.gone = false
		out.erase(i)
		_draw(i, true)
		n += 1
	return n

## The ones still standing far from the last blasts need no body any more.
func _physics_process(_dt: float) -> void:
	_tick += 1
	if _tick % 30 != 0 or out.size() < 260:
		return
	for n in 20:
		var i: Item = out.pop_front()
		if i.standing():
			i.body.queue_free()
			i.body = null
			_draw(i, true)
		elif is_instance_valid(i.body) and i.body.global_position.y > -25.0:
			out.append(i)        # lies about somewhere: keep it
