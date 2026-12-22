class_name Island
extends Node3D
## A06 — the town becomes an island: grass on the blocks, a ring of sand sloping into the sea, and
## turquoise water out to the horizon. Made of many separate tiles so the build clip can place them.

const HALF := 62.0            # half width of the flat land (rounded square)
const SEA_Y := -0.9           # still water level (streets are at 0)
const SEABED_Y := -5.0        # the empty blueprint floor under everything
const SECTORS := 40
const SAND_RINGS := [-3.0, 7.0, 17.0, 44.0]                                   # metres outside the coast
const SEA_RINGS := [6.0, 22.0, 45.0, 80.0, 140.0, 260.0, 600.0, 3000.0]
const WAVE_LOOP := 19.5       # seconds until the sea repeats exactly (the release clips loop)
const C_SAND := Color(0.78, 0.66, 0.45)
const C_SAND_WET := Color(0.66, 0.54, 0.36)

var water_mat: ShaderMaterial
var grass_mat: ShaderMaterial

## Distance from the island's centre to the coast (edge of the flat land) in direction `a`.
static func coast(a: float) -> float:
	var c := absf(cos(a))
	var s := absf(sin(a))
	var r := HALF / pow(pow(c, 5.0) + pow(s, 5.0), 0.2)
	return r + 1.6 * sin(a * 5.0 + 0.6) + 1.1 * sin(a * 9.0 + 2.0)

## Ground height `d` metres outside the coast: flat, then beach, then the sea floor.
static func beach_y(d: float) -> float:
	if d <= 1.0:
		return 0.03
	return lerpf(0.03, SEABED_Y - 0.3, smoothstep(1.0, 44.0, d))

static func on_land(p: Vector3) -> bool:
	return Vector2(p.x, p.z).length() < coast(atan2(p.z, p.x))

func _ready() -> void:
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://scripts/water.gdshader")
	water_mat.set_shader_parameter("noise_tex", _noise())
	_collision()
	_sand()
	_grass()
	_sea()

## Wave clock in seconds. The recordings pass the clip's own clock so the last frame meets the first.
func set_clock(sec: float) -> void:
	water_mat.set_shader_parameter("phase", fposmod(sec / WAVE_LOOP, 1.0))

## Playing doesn't need separate tiles: draw them as one mesh per material (hundreds of draw calls less).
func merge() -> void:
	var by_mat := {}
	for c in get_children():
		if c is MeshInstance3D:
			var m: Material = c.mesh.surface_get_material(0)
			if not by_mat.has(m):
				by_mat[m] = SurfaceTool.new()
			by_mat[m].append_from(c.mesh, 0, c.transform)
			c.visible = false
	for m in by_mat:
		var mi := MeshInstance3D.new()
		by_mat[m].set_material(m)
		mi.mesh = by_mat[m].commit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _piece(mesh: Mesh, at: Vector3, order: float, drop: float, spin: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	Town.tag(mi, "A06")
	# how the build recording places it: order, fall height (negative = rises), tumble
	mi.set_meta("build_order", order)
	mi.set_meta("build_drop", drop)
	mi.set_meta("build_spin", spin)

## One ring sector as a small grid, vertices relative to its centre. height: Callable(d) -> y
func _sector(k: int, d0: float, d1: float, nr: int, na: int, height: Callable, col: Callable) -> Array:
	var am := (k + 0.5) / SECTORS * TAU
	var rm := coast(am) + (d0 + d1) * 0.5
	var ctr := Vector3(cos(am) * rm, height.call((d0 + d1) * 0.5), sin(am) * rm)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in nr + 1:
		var f := float(i) / nr
		var d := lerpf(d0, d1, f * f if d1 > 200.0 else f)
		for j in na + 1:
			var a := (k + float(j) / na) / SECTORS * TAU
			# far rings turn into circles, so the coast's wobble doesn't stretch to the horizon
			var r := lerpf(coast(a), HALF * 1.08, smoothstep(40.0, 260.0, d)) + d
			var p := Vector3(cos(a) * r, height.call(d), sin(a) * r)
			var e := 0.5
			st.set_normal(Vector3(-cos(a) * (height.call(d + e) - height.call(d - e)), 2.0 * e, -sin(a) * (height.call(d + e) - height.call(d - e))).normalized())
			st.set_color(col.call(d))
			st.set_uv(Vector2(d, a))
			st.add_vertex(p - ctr)
	for i in nr:
		for j in na:
			var v := i * (na + 1) + j
			for idx in [v, v + na + 1, v + 1, v + 1, v + na + 1, v + na + 2]:
				st.add_index(idx)
	return [st, ctr]

func _sand() -> void:
	var col := func(d: float) -> Color: return C_SAND.lerp(C_SAND_WET, smoothstep(8.5, 14.0, d))
	for r in SAND_RINGS.size() - 1:
		for k in SECTORS:
			var s := _sector(k, SAND_RINGS[r], SAND_RINGS[r + 1], 5, 4, beach_y, col)
			s[0].set_material(MeshUtil.material())
			_piece(s[0].commit(), s[1], (2 - r) + float(k) / SECTORS, 9.0, 0.7)

func _sea() -> void:
	var flat := func(_d: float) -> float: return SEA_Y
	var white := func(_d: float) -> Color: return Color.WHITE
	for r in SEA_RINGS.size() - 1:
		var d0: float = SEA_RINGS[r]
		var d1: float = SEA_RINGS[r + 1]
		for k in SECTORS:
			var s := _sector(k, d0, d1, 8 if d1 < 300.0 else 5, 6, flat, white)
			s[0].set_material(water_mat)
			# water wells up from the empty floor, ring after ring (the wide outer rings in one go)
			_piece(s[0].commit(), s[1], 5.0 + r + (float(k) / SECTORS if r < 3 else 0.0), SEABED_Y - SEA_Y - 0.6, 0.0)

## Lawn tiles on every town block that isn't street, pavement or the plot. The shader trims the coast.
func _grass() -> void:
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load("res://scripts/grass.gdshader")
	grass_mat.set_shader_parameter("noise_tex", _noise())
	# coast radius lookup for the shader
	var img := Image.create(720, 1, false, Image.FORMAT_RF)
	for i in 720:
		img.set_pixel(i, 0, Color(coast((i + 0.5) / 720.0 * TAU), 0, 0))
	grass_mat.set_shader_parameter("coast_tex", ImageTexture.create_from_image(img))
	# inland tiles skip the trimming (discard makes the GPU give up early depth rejection)
	var inland := grass_mat.duplicate() as ShaderMaterial
	var plain := Shader.new()
	plain.code = grass_mat.shader.code.replace("discard;", "")
	inland.shader = plain
	var xs := [-68.0, -57.25, -46.5, -35.75, -25.0, -19.0, -8.5, 0.0, 8.5, 19.0, 25.0, 35.75, 46.5, 57.25, 68.0]
	var zs := [-68.0, -57.0, -46.2, -35.4, -24.5, -18.5, -7.0, 7.0, 18.5, 24.5, 35.4, 46.2, 57.0, 68.0]
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var c := Vector3((xs[i] + xs[i + 1]) * 0.5, 0.05, (zs[j] + zs[j + 1]) * 0.5)
			if not Town.is_lawn(c) or not on_land(c * 0.93):
				continue
			var pm := PlaneMesh.new()
			pm.size = Vector2(xs[i + 1] - xs[i], zs[j + 1] - zs[j])
			var far := c + Vector3(signf(c.x) * pm.size.x, 0, signf(c.z) * pm.size.y) * 0.5
			pm.material = inland if far.length() + 3.0 < coast(atan2(far.z, far.x)) else grass_mat
			_piece(pm, c, 3.0 + fposmod(atan2(c.z, c.x), TAU) / TAU, 0.0, 0.0)
			# grows out of the ground: a tile falling from above would cut through the buildings
			get_child(-1).set_meta("build_grow", true)

## Tileable value noise, 64 cells across (looked up by the shaders instead of computed per pixel).
static var _noise_tex: ImageTexture
static func _noise() -> ImageTexture:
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

func _collision() -> void:
	# beach: a trimesh ring around the flat box under the town (see Town._ground)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	var f := PackedVector3Array()
	var ds := [-1.0, 1.0, 10.0, 20.0, 44.0]
	var n := SECTORS * 2
	for k in n:
		var a0 := float(k) / n * TAU
		var a1 := float(k + 1) / n * TAU
		for i in ds.size():
			# first ring reaches in under the box's edge
			var ri: float = 40.0 if i == 0 else ds[i - 1]
			var q: Array = []
			for a in [a0, a1]:
				var c := coast(a)
				q.append(Vector3(cos(a), 0, sin(a)) * (ri if i == 0 else c + ri) + Vector3(0, 0.0 if i == 0 else beach_y(ri) - 0.03, 0))
				q.append(Vector3(cos(a), 0, sin(a)) * (c + ds[i]) + Vector3(0, beach_y(ds[i]) - 0.03, 0))
			f.append_array(PackedVector3Array([q[0], q[1], q[2], q[2], q[1], q[3]]))
	sh.set_faces(f)
	sh.backface_collision = true
	cs.shape = sh
	body.add_child(cs)
	add_child(body)
