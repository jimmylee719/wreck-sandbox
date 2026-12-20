class_name MeshUtil
## Builds low-poly meshes from coloured boxes merged into one surface (one draw call each).

static var _mat: StandardMaterial3D
static var _cache := {}

static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.85
		_mat.metallic_specular = 0.2
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat

## Adds an axis-aligned box (optionally rotated by `b`) centred at `c`.
static func add_box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY) -> void:
	var h := s * 0.5
	var axes := [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]
	for a in 3:
		for sgn in [-1.0, 1.0]:
			var n: Vector3 = axes[a] * sgn
			var u: Vector3 = axes[(a + 1) % 3]
			var v: Vector3 = axes[(a + 2) % 3]
			var hu: float = h[(a + 1) % 3]
			var hv: float = h[(a + 2) % 3]
			var hn: float = h[a]
			var q := [n * hn - u * hu - v * hv, n * hn + u * hu - v * hv,
				n * hn + u * hu + v * hv, n * hn - u * hu + v * hv]
			var nn := (b * n).normalized()
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(col)
				st.set_normal(nn)
				st.add_vertex(c + b * (q[idx] as Vector3))

## Returns a cached mesh built by `builder` (a Callable taking a SurfaceTool).
static func cached(key: String, builder: Callable) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.set_material(material())
	var m := st.commit()
	_cache[key] = m
	return m

static func box_mesh(size: Vector3, col: Color) -> ArrayMesh:
	return cached("box_%s_%s" % [size, col.to_html()], func(st): add_box(st, Vector3.ZERO, size, col))
