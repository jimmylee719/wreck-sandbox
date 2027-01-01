class_name Flier
extends Beast
## Giants that do not touch the ground: they come, they hang or sweep over the roofs, and they leave through the sky.

var came := ""
var ask := Vector3.ZERO
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var root := Node3D.new()
var chest: AnimatableBody3D
var _goal: City.Building
var _tried := []
var _bank := 0.0
var _pitch := 0.0
var _met := false
var _scared := 0.0

func _init() -> void:
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(root)

func piece(under: Node3D, at_: Vector3, mesh: Mesh, boxes: Array, r: float) -> AnimatableBody3D:
	var b := part(mesh, boxes, r)
	b.reparent(under, false)
	b.position = at_
	return b

func mesh_of(what: String, made: Callable) -> ArrayMesh:
	return MeshUtil.cached("%s_%s" % [name_key, what], made)

func middle() -> Vector3:
	return chest.global_position if chest and state not in [ASLEEP, WAKING] else home

func place(p: Vector3) -> void:
	ask = p
	home = p

func _tell(p: Vector3) -> void:
	scene.response.say(Lang.f(came, [Lang.place(p)]), "beast", 1.0)

func _next() -> void:
	_goal = prey(ask if not _met else pos * Vector3(1, 0, 1), Vector3.ZERO, 140.0 if not _met else 260.0, _tried)
	if _goal:
		_tried.append(_goal)
		if _tried.size() > 5: _tried.pop_front()

## Those below run; called all the time.
func _fright(dt: float) -> void:
	_scared -= dt
	if _scared < 0.0:
		_scared = 1.2
		var p := pos * Vector3(1, 0, 1)
		scene.people.flee(p, 70.0)
		if pos.y < 70.0: scene.response.trouble(p, 3.0, 0.8)

func _set_root() -> void:
	root.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _bank), pos)
