class_name MeshUtil
## Builds low-poly meshes from coloured boxes merged into one surface (one draw call each).

static var _mat: ShaderMaterial
static var _dark: ShaderMaterial
static var _indoor: ShaderMaterial
static var _cache := {}

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://scripts/lowpoly.gdshader")
	return _mat

## Underground: the lamps burn by day too.
static func indoor_material() -> ShaderMaterial:
	if _indoor == null:
		_indoor = ShaderMaterial.new()
		_indoor.shader = load("res://scripts/lowpoly.gdshader")
		_indoor.set_shader_parameter("indoor", 1.0)
	return _indoor

## The same without electricity: no window glows at night.
static func dark_material() -> ShaderMaterial:
	if _dark == null:
		_dark = ShaderMaterial.new()
		_dark.shader = load("res://scripts/lowpoly.gdshader")
		_dark.set_shader_parameter("power", 0.0)
	return _dark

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
			# clockwise seen from outside: Godot turns the normal of a back face around
			for idx in ([0, 2, 1, 0, 3, 2] if sgn > 0.0 else [0, 1, 2, 0, 2, 3]):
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

## Side outline extruded along x; the top edge can be narrower (w1) than the bottom (w0).
static func extrude(st: SurfaceTool, pts: Array, w0: float, w1: float, col: Color) -> void:
	var lo := INF
	var hi := -INF
	for p in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var l := []
	var r := []
	for p in pts:
		var w := lerpf(w0, w1, (p.y - lo) / maxf(hi - lo, 0.01))
		l.append(Vector3(-w, p.y, p.x))
		r.append(Vector3(w, p.y, p.x))
	var c := Vector3(0, (lo + hi) * 0.5, 0)
	var n := pts.size()
	for i in n:
		var j := (i + 1) % n
		var mid: Vector3 = (l[i] + r[j]) * 0.5 - c
		BlastFx._face(st, [l[i], l[j], r[j]], mid, col)
		BlastFx._face(st, [l[i], r[j], r[i]], mid, col)
	for i in range(1, n - 1):
		BlastFx._face(st, [l[0], l[i], l[i + 1]], Vector3.LEFT, col)
		BlastFx._face(st, [r[0], r[i], r[i + 1]], Vector3.RIGHT, col)

## Tileable value noise, 64 cells across (looked up by the shaders instead of computed per pixel).
static var _noise_tex: ImageTexture
static func noise() -> ImageTexture:
	if _noise_tex:
		return _noise_tex
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var cells := PackedFloat32Array()
	for i in 64 * 64:
		cells.append(rng.randf())
	var img := Image.create(256, 256, false, Image.FORMAT_R8)
	for y in 256:
		for x in 256:
			var ix := x >> 2
			var iy := y >> 2
			var fx := smoothstep(0.0, 1.0, (x & 3) / 4.0)
			var fy := smoothstep(0.0, 1.0, (y & 3) / 4.0)
			var x1 := (ix + 1) & 63
			var y1 := ((iy + 1) & 63) * 64
			var v := lerpf(lerpf(cells[iy * 64 + ix], cells[iy * 64 + x1], fx), lerpf(cells[y1 + ix], cells[y1 + x1], fx), fy)
			img.set_pixel(x, y, Color(v, 0, 0))
	img.generate_mipmaps()
	_noise_tex = ImageTexture.create_from_image(img)
	return _noise_tex
