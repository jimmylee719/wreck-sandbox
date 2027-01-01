class_name Matter
## What things are made of (C49). One table for the whole island: whoever makes a new thing only says what it is
## (`Matter.make(body, "wood")`), and its weight, grip, bounce, the drag of the air and whether it swims follow
## from the size of its boxes. 1 unit of mass is one tonne, 1 unit of length one metre.

## density: tonnes per cubic metre of the box around it (hollow things are lighter than what they are made of)
## solid: density of the stuff itself, for when the water has run into it; soak: seconds until it has (0: never)
## crush: how much a hard landing dents it; sound: what one hears when it lands
const TABLE := {
	"concrete": {density = 2.3, solid = 2.3, grip = 0.80, bounce = 0.05, soak = 0.0, crush = 0.0, sound = "debris_fall"},
	"brick": {density = 1.8, solid = 1.8, grip = 0.85, bounce = 0.04, soak = 0.0, crush = 0.0, sound = "debris_fall"},
	"stone": {density = 2.6, solid = 2.6, grip = 0.90, bounce = 0.06, soak = 0.0, crush = 0.0, sound = "debris_fall"},
	"earth": {density = 1.6, solid = 1.6, grip = 0.95, bounce = 0.00, soak = 0.0, crush = 0.0, sound = ""},
	"asphalt": {density = 2.2, solid = 2.2, grip = 0.95, bounce = 0.02, soak = 0.0, crush = 0.0, sound = "debris_fall"},
	"steel": {density = 0.9, solid = 7.8, grip = 0.45, bounce = 0.16, soak = 4.0, crush = 0.2, sound = "metal"},       # posts, beams and frames: mostly air inside
	"iron": {density = 7.0, solid = 7.0, grip = 0.40, bounce = 0.10, soak = 0.0, crush = 0.0, sound = "metal"},
	"sheet": {density = 0.25, solid = 4.0, grip = 0.40, bounce = 0.20, soak = 6.0, crush = 0.6, sound = "metal"},      # tin roofs, signs
	"glass": {density = 2.5, solid = 2.5, grip = 0.35, bounce = 0.02, soak = 0.0, crush = 0.0, sound = "glass_shatter"},
	"wood": {density = 0.55, solid = 0.75, grip = 0.60, bounce = 0.18, soak = 0.0, crush = 0.0, sound = "wood_crack"},
	"tree": {density = 0.30, solid = 0.80, grip = 0.70, bounce = 0.08, soak = 0.0, crush = 0.0, sound = "wood_crack"},
	"furniture": {density = 0.18, solid = 0.65, grip = 0.55, bounce = 0.15, soak = 40.0, crush = 0.0, sound = "wood_crack"},
	"hay": {density = 0.16, solid = 0.90, grip = 0.90, bounce = 0.22, soak = 60.0, crush = 0.3, sound = ""},
	"cloth": {density = 0.05, solid = 1.10, grip = 0.80, bounce = 0.05, soak = 15.0, crush = 0.0, sound = ""},
	"plastic": {density = 0.10, solid = 0.95, grip = 0.40, bounce = 0.35, soak = 0.0, crush = 0.1, sound = ""},
	"rubber": {density = 0.35, solid = 0.95, grip = 1.00, bounce = 0.70, soak = 0.0, crush = 0.0, sound = ""},
	"body": {density = 0.26, solid = 0.97, grip = 0.70, bounce = 0.05, soak = 0.0, crush = 0.0, sound = ""},           # people and animals, in their roomy boxes
	"car": {density = 0.19, solid = 1.60, grip = 0.55, bounce = 0.12, soak = 14.0, crush = 1.0, sound = "metal"},
	"lorry": {density = 0.27, solid = 1.80, grip = 0.55, bounce = 0.08, soak = 10.0, crush = 0.7, sound = "metal"},
	"bike": {density = 0.10, solid = 3.00, grip = 0.50, bounce = 0.15, soak = 1.5, crush = 0.3, sound = "metal"},
	"armour": {density = 0.90, solid = 4.00, grip = 0.70, bounce = 0.03, soak = 3.0, crush = 0.0, sound = "metal"},
	"boat": {density = 0.15, solid = 0.90, grip = 0.40, bounce = 0.10, soak = 0.0, crush = 0.3, sound = "wood_crack"},
}
## What vehicles really weigh, in tonnes: engines and steel plates are not spread evenly through the box around them.
const LOAD := {"sedan": 1.5, "hatch": 1.2, "taxi": 1.7, "sport": 1.4, "pickup": 2.3, "suv": 2.2, "van": 2.6, "post": 2.5, "parcel": 4.5, "armored": 7.5, "garbage": 17.0, "bus": 13.0, "semi": 28.0,
	"moto": 0.32, "scooter": 0.2, "bicycle": 0.1, "ebike": 0.12, "police": 1.9, "ambulance": 4.6, "fire": 15.0, "ladder": 19.0, "press": 3.2, "truck": 11.0, "flak": 16.0, "tractor": 5.5, "combine": 14.0,
	"digger": 22.0, "dozer": 20.0, "roller": 12.0, "paver": 17.0, "marker": 3.0, "forklift": 4.5, "dumper": 19.0, "flatbed": 9.0, "mixer": 26.0, "pump": 28.0, "flyer": 1.3}
const WATER := 1.0
const G := 9.8
const QUICK := 16.0              # metres per second: more than a quarter of a metre in one tick
const LIGHTEST := 0.04           # below that the solver gets restless
const USUAL := 0.27              # tonnes behind each square metre that meets the blast: a car

class Stuff:
	var what := "steel"
	var volume := 1.0            # of its boxes
	var face := 1.0              # square metres that meet the wind, on average
	var thin := 1.0              # its smallest side
	var long := 1.0              # its longest side
	var behind := 1.0            # tonnes behind each of those square metres: what is thin and light is thrown far and falls slowly
	var density := 1.0
	var middle := Vector3.ZERO   # of its boxes, as it stands
	var wet := 0.0               # seconds in the water
	func row() -> Dictionary: return Matter.TABLE[what]

## Says what a body is made of. Its shapes must be there already. `mass`: when it is known (0: from the size).
static func make(b: RigidBody3D, what: String, mass := 0.0) -> Stuff:
	var s := _measure(b)
	s.what = what
	var row: Dictionary = TABLE[what]
	var real := mass if mass > 0.0 else s.volume * float(row.density)
	b.mass = maxf(real, LIGHTEST)
	_finish(b, s, real)
	b.physics_material_override = _grips(what)
	b.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	b.linear_damp = 0.0
	return s

## What a body is made of; one that nobody has told counts by its weight.
static func of(b: RigidBody3D) -> Stuff:
	if b.has_meta("matter"):
		return b.get_meta("matter")
	var s := _measure(b)
	var d := b.mass / s.volume
	s.what = "sheet" if d < 0.35 else ("steel" if d < 1.4 else "concrete")
	_finish(b, s, b.mass)
	return s

static func _finish(b: RigidBody3D, s: Stuff, mass: float) -> void:
	s.density = mass / s.volume
	s.behind = mass / s.face
	b.set_meta("matter", s)

static func _measure(b: RigidBody3D) -> Stuff:
	var s := Stuff.new()
	s.volume = 0.0
	s.face = 0.0
	var all := AABB()
	var first := true
	for c in b.get_children():
		if not c is CollisionShape3D or c.shape == null:
			continue
		var size := size_of(c.shape)
		var v := size.x * size.y * size.z
		if c.shape is CylinderShape3D: v *= 0.785
		elif c.shape is SphereShape3D: v *= 0.524
		elif c.shape is ConvexPolygonShape3D: v *= 0.6
		s.volume += v
		s.face += (size.x * size.y + size.y * size.z + size.z * size.x) / 3.0
		var box: AABB = c.transform * AABB(-size * 0.5, size)
		all = box if first else all.merge(box)
		first = false
	if first:
		s.volume = 1.0
		s.face = 1.0
		return s
	s.volume = maxf(s.volume, 0.001)
	s.face = maxf(s.face, 0.01)
	s.middle = all.get_center()
	s.thin = all.size[all.size.min_axis_index()]
	s.long = all.size[all.size.max_axis_index()]
	return s

static func size_of(shape: Shape3D) -> Vector3:
	if shape is BoxShape3D: return shape.size
	if shape is SphereShape3D: return Vector3.ONE * shape.radius * 2.0
	if shape is CylinderShape3D or shape is CapsuleShape3D: return Vector3(shape.radius * 2.0, shape.height, shape.radius * 2.0)
	if shape is ConvexPolygonShape3D and not shape.points.is_empty():
		var a := AABB(shape.points[0], Vector3.ZERO)
		for p in shape.points: a = a.expand(p)
		return a.size
	return Vector3.ONE

static var _pm := {}
static func _grips(what: String) -> PhysicsMaterial:
	if not _pm.has(what):
		var m := PhysicsMaterial.new()
		m.friction = TABLE[what].grip
		m.bounce = TABLE[what].bounce
		_pm[what] = m
	return _pm[what]

## The fastest it can fall: there the air holds it up (thicker air than ours, so that one sees it).
## A concrete slab 110 m/s, a sheet of tin 16, a cushion 12.
static func top(behind: float) -> float:
	return sqrt(7400.0 * maxf(behind, 0.0001))

## The air pushes back with the square of the speed: hardly at all on what is slow or heavy. Called while something flies.
## What is fast is looked at along its whole way, or it would be through the wall between two ticks.
static func sail(b: RigidBody3D, speed: float, behind: float) -> void:
	if b.has_meta("own_air"):        # the big wheel looks after itself
		return
	var damp := minf(G * speed / (7400.0 * maxf(behind, 0.0001)), 6.0) if speed > 2.0 else 0.0
	if absf(damp - b.linear_damp) > 0.004:
		b.linear_damp = damp
	if speed > QUICK:
		look_ahead(b)
	elif b.continuous_cd and b.has_meta("quick"):      # whoever has it switched on for good keeps it
		b.continuous_cd = false
		b.remove_meta("quick")

## From now on until it is slow again nothing gets past it unseen.
static func look_ahead(b: RigidBody3D) -> void:
	if not b.continuous_cd:
		b.continuous_cd = true
		b.set_meta("quick", true)

## A piece of a building that has come off: it keeps the weight its plan gave it. Returns the tonnes behind each square metre.
static func air(b: RigidBody3D, size: Vector3) -> float:
	b.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	b.linear_damp = 0.0
	return b.mass * 3.0 / maxf(size.x * size.y + size.y * size.z + size.z * size.x, 0.01)

## Metres per second when it arrives from `height` metres up.
static func arrives(height: float, behind: float) -> float:
	var most := top(behind)
	return most * sqrt(1.0 - exp(-2.0 * G * maxf(height, 0.0) / (most * most)))

## How much of a push it takes up, a car being 1: a sheet of tin more than twice as much, a block of stone a third.
static func yields(b: RigidBody3D) -> float:
	return clampf(pow(USUAL / of(b).behind, 0.4), 0.3, 2.2)

## A blast throws it. `speed`: what a car would get, in metres per second.
static func push(b: RigidBody3D, dir: Vector3, speed: float, spin := 0.0) -> void:
	var e := yields(b)
	b.sleeping = false
	b.apply_central_impulse(dir * b.mass * speed * e)
	if spin > 0.0:
		b.angular_velocity += Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * spin * e

## Too small to stop a car or to block a road.
static func small(b: RigidBody3D) -> bool:
	var s := of(b)
	return b.mass < 1.0 and s.long < 1.1

## How fast a loaded vehicle gets going, a car being 1.
static func nimble(mass: float) -> float:
	return clampf(pow(1.4 / maxf(mass, 0.1), 0.25), 0.5, 1.3)

## Moves what is driven along a lane or a track. When it is taken away to quite another place it does not fly there: the solver
## would give it hundreds of metres per second for that one tick, and whoever touched it was hurled through the town.
static func move(b: RigidBody3D, x: Transform3D) -> void:
	if not b.is_inside_tree():
		b.transform = x
	elif b.freeze and b.freeze_mode == RigidBody3D.FREEZE_MODE_KINEMATIC and b.global_position.distance_squared_to(x.origin) > 4.0:
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.global_transform = x
		b.force_update_transform()
		b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	else: b.global_transform = x
