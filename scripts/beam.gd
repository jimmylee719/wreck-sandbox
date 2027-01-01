class_name Beam
extends Node3D
## What comes out of a giant's mouth: a jet of water, a ray, sparks, lightning. Everything it does to the town goes through Might.

const LOOK := {                  # core, halo, width, power, does it set fire to things?
	"water": [Color(0.86, 0.96, 1.0), Color(0.25, 0.65, 0.95, 0.45), 1.5, 16.0, false],
	"prism": [Color(1.0, 0.92, 1.0), Color(0.78, 0.30, 1.0, 0.45), 1.1, 34.0, true],
	"steam": [Color(1.0, 0.98, 0.80), Color(1.0, 0.55, 0.15, 0.40), 1.2, 20.0, true],
	"sun": [Color(1.0, 1.0, 0.90), Color(1.0, 0.72, 0.20, 0.40), 2.4, 55.0, true],
	"bolt": [Color(1.0, 1.0, 0.85), Color(0.95, 0.85, 0.30, 0.5), 0.5, 26.0, true]}

var scene: Node3D
var kind := "water"
var own: Array = []
var blown := 0.0                 # seconds, for tests
var _core: MeshInstance3D
var _halo: MeshInstance3D
var _lamp: OmniLight3D
var _next := 0.0

func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var l: Array = LOOK[kind]
	_core = _rod(l[0], l[2] * 0.5)
	_halo = _rod(l[1], l[2])
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(l[1], 1.0)
	_lamp.omni_range = 26.0
	_lamp.light_energy = 5.0
	add_child(_lamp)
	visible = false

func _rod(c: Color, r: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := CylinderMesh.new()
	q.height = 1.0
	q.top_radius = r
	q.bottom_radius = r * 0.55
	q.radial_segments = 10
	q.rings = 0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c
	mat.disable_fog = true
	if c.a < 1.0: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.mesh = q
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

func stop() -> void:
	visible = false

func blow(from: Vector3, to: Vector3, dt: float) -> Vector3:
	var l: Array = LOOK[kind]
	var dir := to - from
	var end: Vector3 = scene.might.ray(from, dir, l[3], dt, own, 190.0, l[4])
	visible = true
	blown += dt
	var v := end - from
	var long := maxf(v.length(), 0.5)
	var y := v / long
	var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	for m in [_core, _halo]:
		var w := 1.0 + 0.16 * sin(blown * 41.0 + (2.0 if m == _halo else 0.0))
		m.global_transform = Transform3D(Basis(x * w, y * long, x.cross(y) * w), from + v * 0.5)
	_lamp.global_position = end - y * 2.0
	_next -= dt
	if _next < 0.0:
		_next = 0.13
		if kind == "water":
			scene.waters[0].splash(end, 1.6)
			scene.fires.douse(end, 9.0, 3.0)
			scene.sfx.play("water_splash", end, 0.0, 0.7, 0.2)
			for p in scene.pranks._crowd(end, 6.0): scene.pranks.tease(p, "wet", 2.5)
		else:
			scene.fx.puff(end, 1.2, 4)
			scene.sfx.play("spark_zap", end, 0.0, 0.7, 0.2)
		# what is loose near the end is swept along
		var push := Vector3(y.x, 0.25, y.z).normalized()
		scene.scenery.ensure(end, 5.0)
		scene.might.strike(end, push, 7.0, 3.6, own)
	return end
