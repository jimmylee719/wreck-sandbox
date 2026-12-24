class_name Structure
extends Node3D
## A building made of blocks glued by breakable links.
##
## How it works (no joint-force readout exists in Godot/Jolt, so the glue is our own):
## - Every block starts frozen (a static body, costs ~nothing to simulate).
## - Hits (wrecking ball, heavy ball, explosion, falling debris) damage the links near the hit.
##   A link breaks when its HP runs out. Columns are strongest, slabs medium, walls weakest.
## - After damage we resolve the structure:
##   1. hang rule: a slab or wall left with fewer than 2 links tears off,
##   2. storey rule: if a storey loses most of its columns, or the weight above leans outside
##      the remaining columns, that storey gives way,
##   3. connectivity: blocks no longer connected to the ground are released. A connected group
##      falls together, held by locked joints that break when it lands hard.

signal link_broken(kind: int)
signal piece_released(piece: Piece)
signal piece_crushed(piece: Piece)
signal debris_impact(pos: Vector3, strength: float)        # a loose block hit something hard
signal touched(body: Node, force: float)                   # debris hit something that is no block: a building still in one piece, the railway
signal group_landed(pos: Vector3, speed: float, size: int)  # a falling chunk of floors hit bottom
signal window_shattered(pos: Vector3, out_dir: Vector3, across: Vector3, size: Vector2, power: float)

enum { COLUMN, SLAB, WALL }
const KIND_NAMES := ["column", "slab", "wall"]
const STRENGTH := [900.0, 380.0, 140.0]   # link HP, in impulse units (mass * m/s)
const MASS := [3.0, 6.0, 2.0]
const MIN_LINKS := [1, 2, 2]
const WEAR_FRACTION := 0.25               # hits below this share of max HP do no damage
const DV_MIN := 2.5                       # m/s velocity jump per tick that counts as an impact
const DYN_K := 2.2                        # impact -> damage scale for moving pieces
const CRUSH_K := 1.2                      # damage a moving piece deals to frozen pieces it hits

const C_WHITE := Color(0.84, 0.83, 0.81)
const C_STRIPE := Color(0.86, 0.38, 0.22)
const C_WINDOW := Color(0.36, 0.62, 0.88)
const C_WINDOW_LIT := Color(0.36, 0.62, 0.88, 0.0)   # somebody is home: glows at night (lowpoly.gdshader)
const C_SILL := Color(0.80, 0.84, 0.88)
const C_HOLE := Color(0.12, 0.15, 0.2)     # dark room behind a broken window
const C_SHARD := Color(0.62, 0.8, 0.96)    # glass left stuck in the frame
const GLASS_HP := 45.0                     # hit needed to break a window (below the wall link threshold)
const WIN_Y := 0.12                        # window centre above the wall centre

@export var bays_x := 3
@export var bays_z := 2
@export var floors := 7
@export var bay := 3.0
@export var storey := 3.0
@export var wall_col := C_WHITE
@export var stripe_col := C_STRIPE
var door_at := Vector2i(-1, 0)          # face and half bay of the front door (City.Building)
@export var home_seed := 0             # another number: other windows are lit (building.gdshader knows the same rule)
var roof: Array = []                   # machines on the roof: [place, size, colour]
const SLAB_T := 0.3
const COL_W := 0.5
const WALL_T := 0.25
const GAP := 0.02

class Link:
	var a: Piece
	var b: Piece   # null = ground anchor
	var kind := 0
	var hp := 0.0
	var max_hp := 0.0
	var broken := false
	var joint: Joint3D
	func other(p: Piece) -> Piece:
		return b if p == a else a

var pieces: Array[Piece] = []
var links: Array = []
var link_total := [0, 0, 0]
var broken_by_kind := [0, 0, 0]
var broken_count := 0
var dynamic: Array[Piece] = []
var columns_by_storey: Array = []
var walls_by_storey: Array = []
var fallen_out := 0              # pieces that left the world (y < -30)
var windows_broken := 0
var _shattered: Array[Piece] = []   # in the order they broke (for the demo rewind)
var window_total := 0
var _center := Vector3.ZERO

var groups: Array = []

class Group:
	var pieces: Array[Piece] = []
	var peak := 0.0
	var still := 0.0
	var age := 0.0

var _dirty := false
var _pending_impulse := {}     # Piece -> Vector3
var _topple := {}              # storey -> Vector3 lean direction
var _phys_mat: PhysicsMaterial

func _ready() -> void:
	add_to_group("crane_obstacle")
	_phys_mat = PhysicsMaterial.new()
	_phys_mat.friction = 0.8
	_phys_mat.bounce = 0.05
	build()

var _obs_aabb := AABB()
var _obs_frame := -100

## World box around the blocks still standing (for the crane's boom limiter). Refreshed every 10 ticks.
func crane_obstacle_aabb() -> AABB:
	var f := Engine.get_physics_frames()
	if f - _obs_frame >= 10 or _obs_frame < 0:
		_obs_frame = f
		var first := true
		for p in pieces:
			if not is_instance_valid(p) or p.released:
				continue
			var a := AABB(p.global_position - p.half, p.half * 2.0)
			if first:
				_obs_aabb = a
				first = false
			else:
				_obs_aabb = _obs_aabb.merge(a)
		if first:
			_obs_aabb = AABB()
	return _obs_aabb

# ---------------------------------------------------------------- building

func _col_xz(i: int, j: int) -> Vector2:
	return Vector2((i - bays_x * 0.5) * bay, (j - bays_z * 0.5) * bay)

func build() -> void:
	var cols := {}
	var slabs := {}
	var h_col := storey - SLAB_T
	for k in floors:
		columns_by_storey.append([])
		walls_by_storey.append([])
		var y0 := k * storey
		# columns
		for i in bays_x + 1:
			for j in bays_z + 1:
				var xz := _col_xz(i, j)
				var size := Vector3(COL_W, h_col, COL_W) - Vector3.ONE * GAP
				var p := _make_piece(COLUMN, k, Vector3(xz.x, y0 + h_col * 0.5, xz.y), size,
					MeshUtil.box_mesh(size, wall_col))
				cols[Vector3i(i, j, k)] = p
				columns_by_storey[k].append(p)
				if k == 0:
					_link(p, null, COLUMN)
				else:
					_link(p, cols[Vector3i(i, j, k - 1)], COLUMN)
		# slabs on top of this storey
		for bx in bays_x:
			for bz in bays_z:
				var c0 := _col_xz(bx, bz)
				var size := Vector3(bay, SLAB_T, bay) - Vector3.ONE * GAP
				var p := _make_piece(SLAB, k, Vector3(c0.x + bay * 0.5, y0 + storey - SLAB_T * 0.5, c0.y + bay * 0.5),
					size, _slab_mesh(size, roof_col(wall_col) if home_seed != 0 and k == floors - 1 else C_SILL))
				slabs[Vector3i(bx, bz, k)] = p
				for di in 2:
					for dj in 2:
						_link(p, cols[Vector3i(bx + di, bz + dj, k)], SLAB)
				if bx > 0:
					_link(p, slabs[Vector3i(bx - 1, bz, k)], SLAB)
				if bz > 0:
					_link(p, slabs[Vector3i(bx, bz - 1, k)], SLAB)
		# columns of this storey stand on the slabs of the storey below
		if k > 0:
			for i in bays_x + 1:
				for j in bays_z + 1:
					var c: Piece = cols[Vector3i(i, j, k)]
					var bx := clampi(i, 0, bays_x - 1)
					var bz := clampi(j, 0, bays_z - 1)
					_link(c, slabs[Vector3i(bx, bz, k - 1)], SLAB)
		# exterior walls, each bay split in two halves with a window
		for face in 4:
			var along_x := face < 2
			var n_bays := bays_x if along_x else bays_z
			for b in n_bays:
				var i0: int
				var j0: int
				var i1: int
				var j1: int
				var bx: int
				var bz: int
				if along_x:
					j0 = 0 if face == 0 else bays_z
					i0 = b; i1 = b + 1; j1 = j0
					bx = b; bz = 0 if face == 0 else bays_z - 1
				else:
					i0 = 0 if face == 2 else bays_x
					j0 = b; j1 = b + 1; i1 = i0
					bz = b; bx = 0 if face == 2 else bays_x - 1
				var p0 := _col_xz(i0, j0)
				var p1 := _col_xz(i1, j1)
				var clear := bay - COL_W
				var half_len := clear * 0.5 - GAP
				var hgt := h_col - GAP
				var halves: Array[Piece] = []
				for hidx in 2:
					var t := (COL_W * 0.5 + clear * 0.25 + clear * 0.5 * hidx) / bay
					var xz := p0.lerp(p1, t)
					var size := Vector3(half_len, hgt, WALL_T) if along_x else Vector3(WALL_T, hgt, half_len)
					var p := _make_piece(WALL, k, Vector3(xz.x, y0 + h_col * 0.5, xz.y), size,
						_wall_mesh(size, along_x, false, home_seed != 0 or _is_home(window_total)))
					p.home = home_seed != 0 or _is_home(window_total)
					p.rank = home_rank(home_seed, face, b * 2 + hidx, k)
					if k == 0 and door_at == Vector2i(face, b * 2 + hidx):
						var d := MeshInstance3D.new()
						d.mesh = door_mesh()
						d.material_override = MeshUtil.material()
						d.set_meta("door", true)
						d.transform = Transform3D(Basis(Vector3.UP, [0.0, PI, PI * 0.5, -PI * 0.5][face]), Vector3(0, -p.position.y, 0) + [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][face] * 0.25)
						p.add_child(d)
					p.glass = true
					p.along_x = along_x
					window_total += 1
					halves.append(p)
					walls_by_storey[k].append(p)
					var col: Piece = cols[Vector3i(i0, j0, k)] if hidx == 0 else cols[Vector3i(i1, j1, k)]
					_link(p, col, WALL)
					_link(p, slabs[Vector3i(bx, bz, k)], WALL)
					if k == 0:
						_link(p, null, WALL)
					else:
						_link(p, slabs[Vector3i(bx, bz, k - 1)], WALL)
				_link(halves[0], halves[1], WALL)
	for r in roof:
		var size: Vector3 = r[1]
		var p := _make_piece(WALL, floors, Vector3(0, floors * storey, 0) + r[0], size, MeshUtil.box_mesh(size, r[2]))
		var under: Piece = slabs[Vector3i(clampi(floori(r[0].x / bay + bays_x * 0.5), 0, bays_x - 1), clampi(floori(r[0].z / bay + bays_z * 0.5), 0, bays_z - 1), floors - 1)]
		_link(p, under, WALL)
		_link(p, under, WALL)
	for p in pieces:
		_center += p.position
	_center /= maxf(1.0, pieces.size())

## Window `n` (counted along the wall) is lit while more than this share (0..1) of a building's windows is.
## The same sum as in building.gdshader.
static func home_rank(s: int, face: int, n: int, level: int) -> float:
	var h := (s * 73856093 ^ face * 19349663 ^ n * 83492791 ^ level * 49979687) & 0xffffffff
	h ^= h >> 13
	h = (h * 1274126177) & 0xffffffff
	h ^= h >> 16
	return (h % 101 + 0.5) / 101.0

## A front door with a canopy; -Z is the street, y = 0 the ground, z = 0 the front of the columns.
static func door_mesh() -> ArrayMesh:
	return MeshUtil.cached("front_door", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 1.12, 0.06), Vector3(1.18, 2.24, 0.2), Color(0.90, 0.90, 0.88))
		MeshUtil.add_box(st, Vector3(-0.26, 1.06, -0.05), Vector3(0.48, 2.0, 0.06), Color(0.16, 0.24, 0.32, 0.25))
		MeshUtil.add_box(st, Vector3(0.26, 1.06, -0.05), Vector3(0.48, 2.0, 0.06), Color(0.16, 0.24, 0.32, 0.25))
		MeshUtil.add_box(st, Vector3(-0.06, 1.05, -0.1), Vector3(0.04, 0.5, 0.05), Color(0.85, 0.72, 0.35))
		MeshUtil.add_box(st, Vector3(0.06, 1.05, -0.1), Vector3(0.04, 0.5, 0.05), Color(0.85, 0.72, 0.35))
		MeshUtil.add_box(st, Vector3(0, 2.42, -0.45), Vector3(1.7, 0.12, 1.2), Color(0.30, 0.34, 0.40))
		MeshUtil.add_box(st, Vector3(0, 0.05, -0.35), Vector3(1.5, 0.1, 0.8), Color(0.62, 0.61, 0.59)))

## Two windows out of three have a light on at night (always the same ones).
static func _is_home(i: int) -> bool:
	return hash(i * 7 + 3) % 3 != 0

## The roof takes on some of the walls' colour (the same mix as in building.gdshader).
static func roof_col(wall: Color) -> Color:
	return Color(0.62, 0.61, 0.59).lerp(wall, 0.4)

func _slab_mesh(size: Vector3, top := C_SILL) -> ArrayMesh:
	return MeshUtil.cached("slab_%s_%s_%s" % [size, stripe_col.to_html(), top.to_html()], func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.01, 0), Vector3(size.x - 0.02, size.y, size.z - 0.02), top)
		MeshUtil.add_box(st, Vector3(0, -0.03, 0), Vector3(size.x + 0.04, size.y - 0.04, size.z + 0.04), stripe_col)
		if top != C_SILL:        # a roof: no stripe showing in the joints
			MeshUtil.add_box(st, Vector3(0, 0.0, 0), Vector3(size.x + 0.05, size.y, size.z + 0.05), top.darkened(0.2)))

func _wall_mesh(size: Vector3, along_x: bool, broken := false, home := false) -> ArrayMesh:
	return MeshUtil.cached("wall_%s_%s_%s_%s_%s" % [size, broken, home, wall_col.to_html(), stripe_col.to_html()], func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3.ZERO, size, wall_col)
		var w := (size.x if along_x else size.z) * 0.5
		var win := Vector3(w, size.y * 0.42, WALL_T + 0.04) if along_x else Vector3(WALL_T + 0.04, size.y * 0.42, w)
		MeshUtil.add_box(st, Vector3(0, WIN_Y, 0), win, C_HOLE if broken else (C_WINDOW_LIT if home else C_WINDOW))
		if broken:
			_add_jagged(st, w, size.y * 0.42, along_x)
		var band := Vector3(size.x, 0.32, WALL_T + 0.06) if along_x else Vector3(WALL_T + 0.06, 0.32, size.z)
		MeshUtil.add_box(st, Vector3(0, size.y * 0.5 - 0.16, 0), band, stripe_col)
		var sill := Vector3(w + 0.16, 0.08, WALL_T + 0.1) if along_x else Vector3(WALL_T + 0.1, 0.08, w + 0.16)
		MeshUtil.add_box(st, Vector3(0, WIN_Y - size.y * 0.21 - 0.04, 0), sill, C_SILL))

## Glass teeth left in a broken frame, on both faces of the wall (fixed seed: same look every time).
static func _add_jagged(st: SurfaceTool, w: float, h: float, along_x: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var u := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var n := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var up := Vector3.UP
	var c := Vector3(0, WIN_Y, 0)
	for side: float in [-1.0, 1.0]:
		var face: Vector3 = c + n * side * (WALL_T * 0.5 + 0.03)
		# corners: a triangle hugging each corner of the frame
		for cx: float in [-1.0, 1.0]:
			for cy: float in [-1.0, 1.0]:
				var corner: Vector3 = face + u * cx * w * 0.5 + up * cy * h * 0.5
				var a := rng.randf_range(0.18, 0.42) * w
				var b := rng.randf_range(0.25, 0.55) * h
				_tri(st, corner, corner - u * cx * a, corner - up * cy * b, n * side)
		# teeth hanging from the top edge and standing on the bottom edge
		for edge: float in [-1.0, 1.0]:
			var x := -w * 0.5 + rng.randf_range(0.15, 0.3) * w
			while x < w * 0.4:
				var tw := rng.randf_range(0.08, 0.16) * w
				var th := rng.randf_range(0.12, 0.3) * h
				var base: Vector3 = face + up * edge * h * 0.5
				_tri(st, base + u * x, base + u * (x + tw), base + u * (x + tw * 0.5) - up * edge * th, n * side)
				x += tw + rng.randf_range(0.1, 0.3) * w

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	var cw := (b - a).cross(c - a).dot(normal) < 0.0     # clockwise from outside, see MeshUtil.add_box
	for v in ([a, b, c] if cw else [a, c, b]):
		st.set_color(C_SHARD)
		st.set_normal(normal)
		st.add_vertex(v)

## Breaks a wall's window: swaps in the empty-frame mesh and asks for flying glass.
func shatter_window(p: Piece, power := 1.0) -> void:
	if not p.glass or not is_instance_valid(p):
		return
	p.glass = false
	windows_broken += 1
	_shattered.append(p)
	_set_window_mesh(p, true)
	var size := _wall_size(p)
	var n_local := Vector3(0, 0, 1) if p.along_x else Vector3(1, 0, 0)
	if n_local.dot(p.position - _center) < 0.0:
		n_local = -n_local
	var u_local := Vector3(1, 0, 0) if p.along_x else Vector3(0, 0, 1)
	var b := p.global_transform.basis
	var w := (size.x if p.along_x else size.z) * 0.5
	window_shattered.emit(p.to_global(Vector3(0, WIN_Y, 0)), (b * n_local).normalized(), (b * u_local).normalized(),
		Vector2(w, size.y * 0.42), clampf(power, 0.3, 2.0))

func _wall_size(p: Piece) -> Vector3:
	var size := p.half * 2.0
	if p.has_meta("crushed"):
		size.y /= 0.25
	return size

func _set_window_mesh(p: Piece, broken: bool) -> void:
	for c in p.get_children():
		if c is MeshInstance3D and not c.has_meta("door"):
			c.mesh = _wall_mesh(_wall_size(p), p.along_x, broken, p.home)

## Rewind helper: put the panes back until only `keep` windows are broken.
func restore_windows(keep: int) -> void:
	while windows_broken > maxi(keep, 0) and not _shattered.is_empty():
		var p: Piece = _shattered.pop_back()
		windows_broken -= 1
		if is_instance_valid(p):
			p.glass = true
			_set_window_mesh(p, false)

func _make_piece(kind: int, level: int, pos: Vector3, size: Vector3, mesh: Mesh) -> Piece:
	var p := Piece.new()
	p.structure = self
	p.kind = kind
	p.level = level
	p.half = size * 0.5
	p.mass = MASS[kind]
	p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	p.freeze = true
	p.physics_material_override = _phys_mat
	p.angular_damp = 0.3
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	p.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	p.add_child(mi)
	p.position = pos
	add_child(p)
	pieces.append(p)
	return p

func _link(a: Piece, b: Piece, kind: int) -> void:
	var l := Link.new()
	l.a = a
	l.b = b
	l.kind = kind
	l.max_hp = STRENGTH[kind]
	l.hp = l.max_hp
	a.links.append(l)
	if b:
		b.links.append(l)
	links.append(l)
	link_total[kind] += 1

# ---------------------------------------------------------------- damage API

## Damages links around `point`. `direct` (optional) takes the full amount.
## Returns true if a link of `direct` broke (it will come loose next tick).
func hit(point: Vector3, amount: float, radius: float, direct: Piece = null, push_dir := Vector3.ZERO) -> bool:
	var dmg := {}
	for p in pieces:
		if not is_instance_valid(p):
			continue
		if p.glass:
			var gd := 0.0 if p == direct else maxf(0.0, (to_local(point) - p.position).length() - p.half[p.half.max_axis_index()] * 0.6)
			if gd < radius * 1.3 and amount * (1.0 - gd / (radius * 1.3)) >= GLASS_HP:
				shatter_window(p, amount * (1.0 - gd / (radius * 1.3)) / 600.0)
		if p.released:
			if p.freeze and is_instance_valid(p):
				var dd := (to_local(point) - p.position).length()
				if p == direct or (dd < radius and amount * (1.0 - dd / radius) > 60.0):
					_wake(p)
					if push_dir != Vector3.ZERO:
						_pending_impulse[p] = push_dir.normalized() * minf(amount * 0.1, p.mass * 10.0)
			continue
		var f := 0.0
		if p == direct:
			f = 1.0
		else:
			var d := maxf(0.0, (to_local(point) - p.position).length() - p.half[p.half.max_axis_index()] * 0.6)
			if d >= radius:
				continue
			f = 1.0 - d / radius
		for l in p.links:
			if not l.broken:
				dmg[l] = maxf(dmg.get(l, 0.0), amount * f)
	var direct_broke := false
	for l in dmg:
		if _hurt(l, dmg[l]) and direct and (l.a == direct or l.b == direct):
			direct_broke = true
	if direct and direct_broke and push_dir != Vector3.ZERO:
		_pending_impulse[direct] = push_dir.normalized() * minf(amount * 0.12, direct.mass * 14.0)
	return direct_broke

## Blast: damages links in a radius and throws loose pieces outward.
func explode(point: Vector3, power: float, radius: float) -> void:
	hit(point, power, radius)
	for p in pieces:
		var off := p.global_position - point
		var d := off.length()
		if d > radius * 1.4:
			continue
		var f := 1.0 - d / (radius * 1.4)
		var imp := (off.normalized() + Vector3.UP * 0.35).normalized() * minf(power * 0.03 * f, p.mass * 22.0)
		if p.released:
			_wake(p)
			p.apply_central_impulse(imp)
			p.grace = 2
		else:
			_pending_impulse[p] = imp

## The ground changed: whatever stood on ground that is gone loses its footing, and rubble that had
## come to rest there falls on. `solid` is a Callable(Vector3) -> bool.
func undermine(solid: Callable, center: Vector3, radius: float) -> void:
	for p in pieces:
		if not is_instance_valid(p):
			continue
		if p.released:
			if p.freeze and p.global_position.distance_to(center) < radius * 1.5:
				_wake(p)
			continue
		if p.level > 0:
			continue
		for l in p.links:
			if l.b == null and not l.broken:
				var foot := p.global_position - Vector3(0, p.half.y + 1.0, 0)
				if not solid.call(foot):
					_break(l)

func _hurt(l: Link, amount: float) -> bool:
	if l.broken or amount < l.max_hp * WEAR_FRACTION:
		return false
	l.hp -= amount
	if l.hp <= 0.0:
		_break(l)
		return true
	return false

func _break(l: Link) -> void:
	if l.broken:
		return
	l.broken = true
	broken_count += 1
	broken_by_kind[l.kind] += 1
	if l.joint and is_instance_valid(l.joint):
		l.joint.queue_free()
	l.joint = null
	_dirty = true
	link_broken.emit(l.kind)

# ---------------------------------------------------------------- simulation

func _physics_process(dt: float) -> void:
	_update_dynamic()
	_update_groups(dt)
	if _dirty:
		_dirty = false
		_resolve()
	if not _pending_impulse.is_empty():
		for p in _pending_impulse:
			if is_instance_valid(p) and p.released:
				p.apply_central_impulse(_pending_impulse[p])
				p.grace = 2
		_pending_impulse.clear()

var _calm := 0.0                 # seconds since anything here last moved
var _calm_ticks := 0

func _update_dynamic() -> void:
	if dynamic.is_empty():
		return
	if _calm > 2.0:              # rubble at rest: look only now and then whether something woke it
		_calm_ticks += 1
		if _calm_ticks % 10 != 0:
			return
	var moving := false
	for p in dynamic:
		if is_instance_valid(p) and not p.sleeping and not p.freeze:
			moving = true
			break
	if not moving:
		_calm += get_physics_process_delta_time() * (10.0 if _calm > 2.0 else 1.0)
		return
	if _calm > 2.0:              # it may have moved for a few ticks unseen: that is not an impact
		for p in dynamic:
			if is_instance_valid(p):
				p.prev_vel = p.linear_velocity
	_calm = 0.0
	var i := dynamic.size() - 1
	while i >= 0:
		var p := dynamic[i]
		if not is_instance_valid(p):
			dynamic.remove_at(i)
			i -= 1
			continue
		if p.global_position.y < -30.0:
			dynamic.remove_at(i)
			fallen_out += 1
			p.freeze = true      # put away, not freed: links and piece lists still point at it
			p.visible = false
			p.collision_layer = 0
			p.collision_mask = 0
			i -= 1
			continue
		var v := p.linear_velocity
		var dv := (v - p.prev_vel).length()
		p.prev_vel = v
		if p.grace > 0:
			p.grace -= 1
		elif dv > DV_MIN:
			var j: float = p.mass * dv * DYN_K * float(p.get_meta("load", 1.0))
			debris_impact.emit(p.global_position, j)
			for l in p.links:
				if not l.broken:
					_hurt(l, j)
			if p.get_contact_count() > 0:
				for b in p.get_colliding_bodies():
					if b is Piece and not b.released:
						b.structure.hit(p.global_position, j * CRUSH_K, 0.0, b)
					elif b.has_meta("building") or b.has_meta("rail"):
						touched.emit(b, p.mass * dv)
		i -= 1

func _resolve() -> void:
	var guard := 0
	var changed := true
	while changed and guard < 30:
		guard += 1
		changed = _hang_rule()
		if not changed:
			changed = _storey_rule()
	_connectivity()

func _is_below(other: Piece, k: int) -> bool:
	if other == null:
		return true
	if other.kind == SLAB:
		return other.level == k - 1
	return other.level < k

func _hang_rule() -> bool:
	var any := false
	for p in pieces:
		if p.released:
			continue
		var n := p.intact_count()
		if n > 0 and n < MIN_LINKS[p.kind]:
			for l in p.links:
				if not l.broken:
					_break(l)
			any = true
	return any

func _storey_rule() -> bool:
	for k in floors:
		var cols: Array = columns_by_storey[k]
		var standing: Array[Piece] = []
		for c: Piece in cols:
			if c.released:
				continue
			for l in c.links:
				if not l.broken and _is_below(l.other(c), k):
					standing.append(c)
					break
		if standing.size() == cols.size():
			continue
		# weight above (frozen pieces at or above this storey)
		var com := Vector3.ZERO
		var m := 0.0
		for p in pieces:
			if not p.released and p.level >= k:
				com += p.position * p.mass
				m += p.mass
		if m <= 0.0:
			continue
		com /= m
		var fail := false
		var lean := Vector3.ZERO
		if standing.size() < ceili(cols.size() * 0.34):
			fail = true
		else:
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for c in standing:
				lo = Vector2(minf(lo.x, c.position.x), minf(lo.y, c.position.z))
				hi = Vector2(maxf(hi.x, c.position.x), maxf(hi.y, c.position.z))
			var mid := (lo + hi) * 0.5
			lo -= Vector2.ONE * 0.6
			hi += Vector2.ONE * 0.6
			if com.x < lo.x or com.x > hi.x or com.z < lo.y or com.z > hi.y:
				fail = true
				lean = Vector3(com.x - mid.x, 0, com.z - mid.y).normalized()
		if not fail:
			continue
		if lean == Vector3.ZERO and not standing.is_empty():
			var sc := Vector3.ZERO
			for c in standing:
				sc += c.position
			sc /= standing.size()
			lean = Vector3(com.x - sc.x, 0, com.z - sc.z).normalized()
		_topple[k] = lean
		var broke := false
		# the failing storey buckles: its columns and walls tear loose, the rest drops onto them
		for p: Piece in cols + walls_by_storey[k]:
			if not p.released and not p.has_meta("crushed"):
				_crush(p)
			for l in p.links:
				if not l.broken:
					_break(l)
					broke = true
		if broke:
			return true
	return false

func _connectivity() -> void:
	var supported := {}
	var queue: Array[Piece] = []
	for p in pieces:
		if p.released:
			continue
		for l in p.links:
			if l.b == null and not l.broken:
				supported[p] = true
				queue.append(p)
				break
	while not queue.is_empty():
		var p: Piece = queue.pop_back()
		for l in p.links:
			if l.broken:
				continue
			var o: Piece = l.other(p)
			if o and not o.released and not supported.has(o):
				supported[o] = true
				queue.append(o)
	var seen := {}
	for p in pieces:
		if p.released or supported.has(p) or seen.has(p):
			continue
		var group: Array[Piece] = [p]
		seen[p] = true
		var gi := 0
		while gi < group.size():
			var q := group[gi]
			gi += 1
			for l in q.links:
				if l.broken:
					continue
				var o: Piece = l.other(q)
				if o and not o.released and not seen.has(o):
					seen[o] = true
					group.append(o)
		_release_group(group)
	_topple.clear()

func _release_group(group: Array[Piece]) -> void:
	var lowest := 999
	for p in group:
		lowest = mini(lowest, p.level)
		p.released = true
		p.freeze = false
		p.sleeping = false
		p.can_sleep = true
		p.contact_monitor = true
		p.max_contacts_reported = 4
		p.prev_vel = Vector3.ZERO
		p.grace = 2
		dynamic.append(p)
		p.set_meta("load", clampf(1.0 + group.size() * 0.03, 1.0, 5.0))
		if group.size() == 1:
			shatter_window(p, 0.5)
		piece_released.emit(p)
	if group.size() > 1:
		var g := Group.new()
		g.pieces = group.duplicate()
		groups.append(g)
		for p in group:
			for l in p.links:
				if not l.broken and l.joint == null and l.a == p and l.b != null:
					_make_joint(l)
	if _topple.has(lowest) and group.size() > 4:
		var lean: Vector3 = _topple[lowest]
		var base := lowest * storey
		for p in group:
			var hgt := maxf(0.0, p.position.y - base)
			_pending_impulse[p] = lean * p.mass * (1.0 + hgt * 0.3)

## Falling groups: when a group that was falling fast stops, it "lands": the lowest storey of
## the group buckles (columns and walls turn to rubble), so the floors above drop onto it again.
## That repeats storey by storey (progressive collapse). Once a group lies still it is frozen again.
func _update_groups(dt: float) -> void:
	var gi := groups.size() - 1
	while gi >= 0:
		var g: Group = groups[gi]
		var vy := 0.0
		var n := 0
		var maxv := 0.0
		for p in g.pieces:
			if is_instance_valid(p) and not p.freeze and p.intact_count() > 0:
				vy += p.linear_velocity.y
				maxv = maxf(maxv, p.linear_velocity.length())
				n += 1
		if n == 0:
			groups.remove_at(gi)
			gi -= 1
			continue
		vy /= n
		if vy < -2.5:
			g.peak = maxf(g.peak, -vy)
		elif g.peak > 2.5 and vy > -1.0:
			_group_land(g, g.peak, n)
			g.peak = 0.0
		g.age += dt
		g.still = g.still + dt if maxv < 0.5 else 0.0
		if g.still > 1.0 and g.age > 2.5:
			_settle(g)
			groups.remove_at(gi)
		gi -= 1

func _group_land(g: Group, speed: float, n: int) -> void:
	var load := clampf(1.0 + n * 0.03, 1.0, 5.0)
	var c := Vector3.ZERO
	var cn := 0
	var low := INF
	for p in g.pieces:
		if is_instance_valid(p):
			c += p.global_position
			cn += 1
			low = minf(low, p.global_position.y)
	if cn > 0:
		group_landed.emit(Vector3(c.x / cn, maxf(low, 0.5), c.z / cn), speed, n)
	# the jolt of landing pops out windows all over the falling chunk
	var pop := clampf(speed / 14.0, 0.0, 0.7)
	for p in g.pieces:
		if is_instance_valid(p) and p.glass and randf() < pop:
			shatter_window(p, 0.4 + pop)
	var lowest := 9999
	for p in g.pieces:
		if is_instance_valid(p) and p.kind != SLAB and not p.has_meta("crushed") and p.intact_count() > 0:
			lowest = mini(lowest, p.level)
	if speed * load > 12.0 and lowest < 9999:
		for p in g.pieces:
			if is_instance_valid(p) and p.kind != SLAB and p.level == lowest and p.intact_count() > 0:
				_crush(p)
				for l in p.links:
					if not l.broken:
						_break(l)
	var chance := clampf(speed / 45.0, 0.0, 0.3)
	for p in g.pieces:
		if not is_instance_valid(p):
			continue
		for l in p.links:
			if not l.broken and l.a == p and randf() < chance * (0.4 if l.kind == COLUMN else 1.0):
				_break(l)

## Freeze a group that came to rest (saves CPU, stops joint jitter). Hits wake it up again.
func _settle(g: Group) -> void:
	for p in g.pieces:
		if not is_instance_valid(p) or p.freeze:
			continue
		for l in p.links:
			if l.joint and is_instance_valid(l.joint):
				l.joint.queue_free()
			l.joint = null
		p.freeze = true
		p.set_meta("settled", true)

func _wake(p: Piece) -> void:
	if not p.freeze:
		return
	p.remove_meta("settled")
	for l in p.links:
		if not l.broken:
			_break(l)
	p.freeze = false
	p.sleeping = false
	p.grace = 2

## A column/wall under a landing floor buckles into a squat rubble block so it stops propping the floor.
func _crush(p: Piece) -> void:
	shatter_window(p, 0.8)
	p.set_meta("crushed", true)
	var f := 0.25
	for c in p.get_children():
		if c is CollisionShape3D:
			var bs := BoxShape3D.new()
			bs.size = Vector3(p.half.x * 2.0, p.half.y * 2.0 * f, p.half.z * 2.0)
			c.shape = bs
		elif c is MeshInstance3D:
			c.scale = Vector3(1.15, f, 1.15)
	p.half.y *= f
	var out := p.position - Vector3(0, p.position.y, 0)
	p.apply_central_impulse((out.normalized() + Vector3(randf() - 0.5, 0, randf() - 0.5)).normalized() * p.mass * 3.0)
	piece_crushed.emit(p)

func _make_joint(l: Link) -> void:
	var j := Generic6DOFJoint3D.new()
	add_child(j)
	j.global_position = (l.a.global_position + l.b.global_position) * 0.5
	j.node_a = j.get_path_to(l.a)
	j.node_b = j.get_path_to(l.b)
	l.joint = j

## Pieces that are currently simulated and awake.
func moving_count() -> int:
	var n := 0
	for p in dynamic:
		if is_instance_valid(p) and not p.freeze and not p.sleeping:
			n += 1
	return n

## Highest point of any piece that is still frozen in place (for tests / HUD).
func standing_height() -> float:
	var h := 0.0
	for p in pieces:
		if not p.released:
			h = maxf(h, p.position.y + p.half.y)
	return h
