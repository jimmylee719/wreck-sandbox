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
	var body: RigidBody3D
	func standing() -> bool:
		return body == null or (is_instance_valid(body) and body.freeze)

var items: Array[Item] = []
var make: Callable               # (item) -> RigidBody3D with its shapes, without a picture
var out: Array[Item] = []        # the ones that are real now
var _mm := {}                    # mesh name -> MultiMesh
var _meshes := {}
var _mats := {}
var _cells := {}                 # Vector2i -> Array[Item]
var _tick := 0

func add_mesh(name: String, mesh: Mesh, mat: Material = null) -> void:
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
	for i in items:
		i.index = count.get(i.mesh, 0)
		count[i.mesh] = i.index + 1
		var c := City.block_of(i.at.x, i.at.z)
		if not _cells.has(c):
			_cells[c] = []
		_cells[c].append(i)
	for name in count:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _meshes[name]
		mm.instance_count = count[name]
		var mi := MultiMeshInstance3D.new()
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.multimesh = mm
		mi.material_override = _mats[name]
		add_child(mi)
		_mm[name] = mm
	for i in items:
		_draw(i, true)

static func xform(i: Item) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, i.yaw).scaled(Vector3.ONE * i.size), i.at)

func _draw(i: Item, on: bool) -> void:
	_mm[i.mesh].set_instance_transform(i.index, xform(i) if on else Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -90, 0)))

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
		if i.body == null:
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
