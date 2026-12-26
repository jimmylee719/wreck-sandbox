class_name Fires
extends Node3D
## Everything that burns. One mesh of flames and one of smoke, drawn once per fire; they move in the shader.

const MAX := 48
const FLAME := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
varying vec3 c;
void vertex() {
	// UV.x: which tongue, UV.y: how high on it
	float w = TIME * 7.0 + UV.x * 23.0 + INSTANCE_CUSTOM.r * 40.0;
	float s = 0.72 + 0.28 * sin(w) * cos(w * 0.61 + UV.x * 9.0);
	VERTEX.y *= s;
	VERTEX.x += UV.y * UV.y * 0.22 * sin(w * 0.8);
	VERTEX.z += UV.y * UV.y * 0.22 * cos(w * 0.7);
	c = COLOR.rgb;
}
void fragment() { ALBEDO = pow(c, vec3(2.2)) * 1.5; }
"""
const SMOKE := """shader_type spatial;
render_mode cull_back;
varying float dark;
void vertex() {
	// UV.x: which puff
	float p = fract(TIME * 0.13 + UV.x + INSTANCE_CUSTOM.r);
	float s = smoothstep(0.0, 0.25, p) * (1.0 - smoothstep(0.72, 1.0, p)) * (0.7 + 1.5 * p);
	float a = UV.x * 37.0 + INSTANCE_CUSTOM.r * 9.0;
	VERTEX *= s;
	VERTEX += vec3(sin(a) * 0.7 + p * p * 5.0, 1.2 + p * 11.0, cos(a) * 0.7 + p * 1.6);
	dark = mix(0.10, 0.42, p);
}
void fragment() { ALBEDO = vec3(dark, dark * 0.98, dark * 0.96) * 0.6; ROUGHNESS = 1.0; SPECULAR = 0.0; }
"""

class Fire:
	var at := Vector3.ZERO
	var size := 0.2
	var most := 1.0
	var fuel := 90.0
	var body: Node3D                  # it burns on this and moves with it
	var off := Vector3.ZERO
	var building: City.Building
	var seed := randf()
	var wet := 0.0
	var damp := 0.0                   # seconds until it can grow again

signal lit(f: Fire)
signal out(f: Fire)

var list: Array[Fire] = []
var focus := Vector3.ZERO
var _flames: MultiMesh
var _smoke: MultiMesh
var _lamps: Array[OmniLight3D] = []
var _t := 0.0
var night := 0.0

func _ready() -> void:
	_flames = _many(_flame_mesh(), FLAME)
	_smoke = _many(_smoke_mesh(), SMOKE)
	for i in 3:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.55, 0.2)
		l.omni_range = 16.0
		l.visible = false
		add_child(l)
		_lamps.append(l)

func _many(m: Mesh, code: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-1100, -40, -1000), Vector3(1900, 260, 1900))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sh := Shader.new()
	sh.code = code
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mi.material_override = mat
	add_child(mi)
	return mm

static func _flame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 8:
		var a := k * 2.4
		var at := Vector3(cos(a), 0, sin(a)) * (0.0 if k == 0 else rng.randf_range(0.45, 0.95))
		var h := 2.7 if k == 0 else rng.randf_range(1.0, 2.0)
		var w := 0.62 if k == 0 else rng.randf_range(0.28, 0.46)
		for layer in 2:               # yellow inside, seen where the orange one is thin
			var f := 1.0 if layer == 0 else 0.62
			var low := Color(1.0, 0.45, 0.10) if layer == 0 else Color(1.0, 0.84, 0.32)
			var top := Color(0.93, 0.20, 0.06) if layer == 0 else Color(1.0, 0.62, 0.15)
			var o := at + (Vector3.ZERO if layer == 0 else Vector3(cos(a), 0, sin(a)) * w * 0.55)
			var ring := [[0.0, 0.75], [0.35, 1.0], [0.75, 0.5], [1.0, 0.0]]
			for r in 3:
				for s in 4:
					var u := s * PI * 0.5
					var v := u + PI * 0.5
					var q := []
					for e in [[r, u], [r, v], [r + 1, v], [r + 1, u]]:
						var y: float = ring[e[0]][0]
						var rad: float = ring[e[0]][1] * w * f
						q.append([o + Vector3(cos(e[1]) * rad, y * h * f, sin(e[1]) * rad), y])
					for i in [0, 1, 2, 0, 2, 3]:
						st.set_color(low.lerp(top, q[i][1]))
						st.set_uv(Vector2(k / 8.0 + layer * 0.05, q[i][1]))
						st.add_vertex(q[i][0])
	return st.commit()

static func _smoke_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 9:
		var turn := Basis.from_euler(Vector3(k * 0.7, k * 1.3, k * 0.4))
		var b := BoxMesh.new()
		b.size = Vector3(1.5, 1.3, 1.4)
		var arr := b.get_mesh_arrays()
		for i in arr[Mesh.ARRAY_INDEX]:
			st.set_normal(turn * arr[Mesh.ARRAY_NORMAL][i])
			st.set_uv(Vector2(k / 9.0, 0))
			st.add_vertex(turn * arr[Mesh.ARRAY_VERTEX][i])
	return st.commit()

func light(at: Vector3, most := 1.0, fuel := 90.0, body: Node3D = null, b: City.Building = null) -> Fire:
	for f in list:
		if f.at.distance_to(at) < 1.6:
			f.fuel = maxf(f.fuel, fuel)
			return f
	if list.size() >= MAX:
		return null
	var f := Fire.new()
	f.at = at
	f.most = most
	f.fuel = fuel
	f.building = b
	if body:
		f.body = body
		f.off = body.global_transform.affine_inverse() * at
	list.append(f)
	lit.emit(f)
	return f

## Water: puts out what it reaches, bit by bit.
func douse(at: Vector3, r: float, amount: float) -> void:
	for f in list:
		if f.at.distance_to(at) < r:
			f.wet += amount

func near(at: Vector3, r: float) -> Array[Fire]:
	return list.filter(func(f): return Vector2(f.at.x - at.x, f.at.z - at.z).length() < r)

func _physics_process(dt: float) -> void:
	_t += dt
	for i in range(list.size() - 1, -1, -1):
		var f := list[i]
		f.fuel -= dt
		if is_instance_valid(f.body) and f.body.is_inside_tree():
			f.at = f.body.global_transform * f.off
		elif f.off != Vector3.ZERO:      # cleared away
			f.fuel = 0.0
		var goal := f.most if f.fuel > 6.0 else f.most * maxf(f.fuel, 0.0) / 6.0
		f.damp = maxf(f.damp - dt, 0.0)
		if f.damp <= 0.0 or goal < f.size:
			f.size = move_toward(f.size, goal, dt * 0.22)
		if f.wet > 0.0:
			f.size -= f.wet * 0.26
			f.wet = 0.0
			f.damp = 2.5
		if f.size <= 0.02 or f.fuel <= 0.0 or f.at.y < City.SEA_Y - 0.5 and Land.shore(f.at.x, f.at.z) > 0.0:
			list.remove_at(i)
			out.emit(f)

func _process(_dt: float) -> void:
	var n := list.size()
	_flames.visible_instance_count = n
	_smoke.visible_instance_count = n
	for i in n:
		var f := list[i]
		var c := Color(f.seed, 0, 0, 0)
		_flames.set_instance_transform(i, Transform3D(Basis(Vector3.UP, f.seed * 6.0) * Basis.from_scale(Vector3.ONE * maxf(f.size, 0.05)), f.at))
		_flames.set_instance_custom_data(i, c)
		_smoke.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(f.size, 0.05)), f.at))
		_smoke.set_instance_custom_data(i, c)
	var by := list.duplicate() if night > 0.2 else []
	by.sort_custom(func(a, b): return a.at.distance_squared_to(focus) < b.at.distance_squared_to(focus))
	for i in _lamps.size():
		_lamps[i].visible = i < by.size()
		if i < by.size():
			_lamps[i].position = by[i].at + Vector3(0, 2.0, 0)
			_lamps[i].light_energy = by[i].size * night * (2.6 + 0.5 * sin(_t * 11.0 + i))
