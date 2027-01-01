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
signal spilled(at: Transform3D, room: int, push: Vector3)       # the things in a room are thrown out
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
var works := 0                         # Works.RC... : how it is built
var plan: Works.Plan                    # everything but the plain concrete building has one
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
	var rests := false                      # a stands on b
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
var fallen_out := 0              # pieces that left the world (below the bedrock)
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
	if works == Works.RC:
		build()
	else:
		_build_plan()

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

## The front door belongs to the piece of wall behind it.
func hang_door(at: Transform3D) -> void:
	var best: Piece
	var here := global_transform.affine_inverse() * at
	for p in pieces:
		if p.level == 0 and p.kind == WALL and p.role != Works.GEAR and (best == null or p.position.distance_to(here.origin + Vector3(0, 1.4, 0)) < best.position.distance_to(here.origin + Vector3(0, 1.4, 0))):
			best = p
	if best:
		var d := MeshInstance3D.new()
		d.mesh = door_mesh()
		d.set_meta("door", true)
		best.add_child(d)
		d.global_transform = at

## Metres from the walls to a point, seen from above.
func reach(c: Vector3) -> float:
	var q := global_transform.affine_inverse() * c
	return Vector2(maxf(absf(q.x) - bays_x * bay * 0.5, 0.0), maxf(absf(q.z) - bays_z * bay * 0.5, 0.0)).length()

## Puts up what the plan says (works.gd).
func _build_plan() -> void:
	if plan == null:
		plan = Works.plan(works, Vector2i(bays_x, bays_z), floors, bay, storey)
	for k in floors:
		columns_by_storey.append([])
		walls_by_storey.append([])
	var by_storey := works in [Works.STEEL, Works.SITE, Works.DECK, Works.HOUSE, Works.TANK, Works.SILO, Works.STACK, Works.CRANE]
	for q in plan.parts:
		var p := _make_piece(q.kind, q.level, q.pos, q.size, Works.mesh_of(q, wall_col, stripe_col))
		p.basis = q.turn
		p.part = q
		p.role = q.role
		p.need = q.need
		p.skin = q.role == Works.SKIN or q.role == Works.GEAR
		p.mass = q.mass
		p.home = q.home
		p.rank = q.rank
		p.along_x = q.along_x
		p.glass = not q.panes.is_empty()
		if p.glass:
			window_total += 1
		if by_storey and not q.apart and q.level < floors:
			if q.kind == COLUMN:
				columns_by_storey[q.level].append(p)
			elif q.kind == WALL:
				walls_by_storey[q.level].append(p)
		_center += p.position
	_center /= maxf(1.0, pieces.size())
	for j in plan.joints:
		_link(pieces[j[0]], pieces[j[1]] if j[1] >= 0 else null, pieces[j[0]].kind, j[2], j[3])
	var tiles := Works.tiles(plan.fixed)
	for t in tiles:
		_on_ground(Works.tiles_mesh(tiles[t], wall_col, stripe_col), Vector3.ZERO, tiles[t][0][0])
	_furnish()
	if plan.ball != Vector3.ZERO:
		_hang_damper()

var use := -1                    # CityLife.HOME, OFFICE, SHOP: what the rooms are for (-1: nothing in them)
var _ground: Array = []          # what stands on the ground: [node, where, room or -1]

func _on_ground(mesh: Mesh, at: Vector3, where: Vector3, room := -1) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	add_child(mi)
	_ground.append([mi, where, room])

## Fills the storeys with rooms. A room stands on its floor and goes wherever that goes.
## Nobody can see them through whole walls, so they are only drawn from the first damage on (_unpack).
func _furnish() -> void:
	if use < 0 or works in [Works.HALL, Works.TIMBER, Works.SITE, Works.DECK, Works.DEPOT, Works.MILL, Works.TERMINAL, Works.ATC, Works.HANGAR] or works in Works.GEARS:
		return
	var low := storey * 0.5 if works == Works.TOWER else storey
	var high := low - SLAB_T - 0.06
	for x in bays_x:
		for z in bays_z:
			if works in [Works.CORE, Works.TOWER] and x > 0 and x < bays_x - 1 and z > 0 and z < bays_z - 1:
				continue
			if works == Works.BRICK and z == 0:      # the arcade
				continue
			var at := Vector3((x + 0.5 - bays_x * 0.5) * bay, 0, (z + 0.5 - bays_z * 0.5) * bay)
			var room := Rooms.choose(CityLife.SHOP if works == Works.BRICK or use == CityLife.SHOP else (CityLife.OFFICE if use == CityLife.OFFICE else CityLife.HOME), hash([home_seed, x, z, -1]))
			_on_ground(MeshUtil.cached("ground_%d_%.1f_%.1f" % [room, bay, high], func(st: SurfaceTool): Rooms.into(st, room, bay, high, 0.04, false, false)), at, at, room)
			_ground[-1][0].visible = works == Works.BRICK      # shop windows
	for p in pieces:
		if p.kind != SLAB or p.level >= floors - 1:
			continue
		var x := floori(p.position.x / bay + bays_x * 0.5)
		var z := floori(p.position.z / bay + bays_z * 0.5)
		if works in [Works.CORE, Works.TOWER] and x > 0 and x < bays_x - 1 and z > 0 and z < bays_z - 1:
			continue
		p.room = Rooms.choose(use, hash([home_seed, x, z, p.level]))
		p.home = true                 # its lamp
		p.rank = home_rank(home_seed, 4, x * 8 + z, p.level)
		_packed[p] = _room_mesh(p, false)

var _packed := {}                # floor -> how it looks with its room

var _cover: Array[MeshInstance3D] = []      # the picture of the whole building (buildings.gd), drawn until the first damage

func cover(picture: Array[MeshInstance3D]) -> void:
	_cover = picture
	for p in pieces:
		if p.part:
			p.visible = false

# A building nobody touches, or a heap of rubble at rest: the same shapes are drawn in one go instead of block by block.
var _bales: Array[MultiMeshInstance3D] = []
var _baled: Array[Piece] = []
var _quiet := 0.0
static var _bale_tick := -1      # one building per tick

func unbale() -> void:
	_quiet = 0.0
	if _bales.is_empty():
		return
	for p in _baled:
		if is_instance_valid(p):
			p.visible = true
			p.baled = false
	_baled.clear()
	for mi in _bales:
		mi.queue_free()
		mi.visible = false
	_bales.clear()

func _bale() -> void:
	var sorts := {}
	var here := global_transform.affine_inverse()
	for p in pieces:
		if not is_instance_valid(p) or not p.visible or p.released and (p.collision_layer == 0 or not (p.freeze or p.sleeping)):
			continue
		_baled.append(p)
		for c in p.get_children():
			if c is MeshInstance3D and c.visible and c.mesh:
				var key := [c.mesh, c.material_override]
				if not sorts.has(key):
					sorts[key] = []
				sorts[key].append(here * p.global_transform * c.transform)
	for p in _baled:
		p.visible = false
		p.baled = true
	for key: Array in sorts:
		var list: Array = sorts[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = key[0]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = key[1]
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		_bales.append(mi)

func _rest(dt: float) -> void:
	if not _bales.is_empty() or open or not _cover.is_empty():
		return
	if _dirty or _sway or not groups.is_empty() or not dynamic.is_empty() and _calm < 1.0:
		_quiet = 0.0
		return
	_quiet += dt
	if _quiet > 1.5 and Engine.get_physics_frames() != _bale_tick:
		_bale_tick = Engine.get_physics_frames()
		_bale()

func _unpack() -> void:
	unbale()
	if not _cover.is_empty():
		for mi in _cover:
			mi.visible = false
		_cover = []
		for p in pieces:
			if is_instance_valid(p) and p.part:
				p.visible = true
	if _packed.is_empty():
		return
	for p: Piece in _packed:
		if is_instance_valid(p):
			p.get_child(1).mesh = _packed[p]
	_packed.clear()
	for g in _ground:
		g[0].visible = true

func _dress(p: Piece, empty: bool) -> void:
	unbale()
	p.get_child(1).mesh = _room_mesh(p, empty)

func _room_mesh(p: Piece, empty: bool) -> ArrayMesh:
	var low := storey * 0.5 if works == Works.TOWER else storey
	var high := low - SLAB_T - 0.06
	var body := "%x" % hash(p.part.boxes) if p.part else "rc"
	return MeshUtil.cached("room_%d_%s_%s_%s_%s_%s_%s" % [p.room, empty, body, p.half, wall_col.to_html(), stripe_col.to_html(), storey], func(st: SurfaceTool):
		if p.part:
			Works.boxes_into(st, p.part, wall_col, stripe_col)
		else:
			_slab_boxes(st, p.half * 2.0, C_SILL)
		Rooms.into(st, p.room, bay, high, p.half.y + 0.01, empty)
		if works == Works.TOWER:
			Rooms.into(st, p.room ^ 16, bay, high, p.half.y + 0.01 - low, empty)
		MeshUtil.add_box(st, Vector3(0, -p.half.y - (0.32 if p.part else 0.06), 0), Vector3(1.1, 0.06, 0.3), Rooms.LAMP))

## Steel bars that stick out of broken concrete.
func _bars(p: Piece) -> void:
	if _bared > 90 or works >= Works.PIER or p.has_meta("bars") or works in [Works.STEEL, Works.BRICK, Works.HALL, Works.TIMBER, Works.DEPOT, Works.MILL, Works.TANK, Works.SILO, Works.CRANE, Works.SHIP, Works.ARCH, Works.STONE, Works.TERMINAL, Works.HANGAR] or p.skin or p.kind == WALL and p.part == null:
		return
	_bared += 1
	p.set_meta("bars", true)
	var s := p.half * 2.0
	var mi := MeshInstance3D.new()
	mi.set_meta("door", true)         # not a window: leave it alone when the lights change
	mi.mesh = MeshUtil.cached("bars_%s" % s, func(st: SurfaceTool):
		var a := s.max_axis_index()
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for q in 5:
			var c := Vector3(rng.randf_range(-0.38, 0.38) * s.x, rng.randf_range(-0.3, 0.3) * s.y, rng.randf_range(-0.38, 0.38) * s.z)
			var l := Vector3(0.05, 0.05, 0.05)
			c[a] = rng.randf_range(-0.15, 0.15)
			l[a] = s[a] + rng.randf_range(0.5, 1.0)
			MeshUtil.add_box(st, c, l, Color(0.45, 0.24, 0.16), Basis.from_euler(Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05)))))
	p.add_child(mi)

var _bared := 0
var _damper: Node3D
var _swing := Vector2.ZERO        # of the damper, radians
var _swing_v := Vector2.ZERO

## The tuned mass damper: a heavy ball on ropes that swings against the tower's own swaying.
func _hang_damper() -> void:
	_damper = Node3D.new()
	_damper.position = Vector3(0, (floors - 0.12) * storey, 0)
	add_child(_damper)
	var mi := MeshInstance3D.new()
	var len := _damper.position.y - plan.ball.y
	mi.mesh = MeshUtil.cached("damper_%.1f" % len, func(st: SurfaceTool):
		for q in 4:
			MeshUtil.add_box(st, Vector3((q % 2 - 0.5) * 1.6, -len * 0.4, (q / 2 - 0.5) * 1.6), Vector3(0.08, len * 0.8, 0.08), Works.DARK)
		for q in 7:              # a ball of steel plates
			var y := (q - 3) * 0.52
			var w := sqrt(maxf(2.0 * 2.0 - y * y, 0.3)) * 1.75
			for a in 2:
				MeshUtil.add_box(st, Vector3(0, -len + y, 0), Vector3(w, 0.46, w), Works.YELLOW.darkened(0.06 * (q % 2)), Basis(Vector3.UP, a * PI * 0.25)))
	_damper.add_child(mi)

func _swing_damper(dt: float) -> void:
	_swing_v += (-_swing * 2.4 - _swing_v * 0.12) * dt
	_swing += _swing_v * dt
	_damper.rotation = Vector3(_swing.x, 0, _swing.y)

# ---------------------------------------------------------------- the plain concrete frame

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
		p.role = [Works.POST, Works.BEAM, Works.SKIN if p.level < floors else Works.GEAR][p.kind]
	_center /= maxf(1.0, pieces.size())
	_furnish()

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
	return MeshUtil.cached("slab_%s_%s_%s" % [size, stripe_col.to_html(), top.to_html()], func(st: SurfaceTool): _slab_boxes(st, size, top))

func _slab_boxes(st: SurfaceTool, size: Vector3, top: Color) -> void:
	MeshUtil.add_box(st, Vector3(0, 0.01, 0), Vector3(size.x - 0.02, size.y, size.z - 0.02), top)
	MeshUtil.add_box(st, Vector3(0, -0.03, 0), Vector3(size.x + 0.04, size.y - 0.04, size.z + 0.04), stripe_col)
	if top != C_SILL:        # a roof: no stripe showing in the joints
		MeshUtil.add_box(st, Vector3(0, 0.0, 0), Vector3(size.x + 0.05, size.y, size.z + 0.05), top.darkened(0.2))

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
	p.had_glass = true
	windows_broken += 1
	_unpack()
	_shattered.append(p)
	_set_window_mesh(p, true)
	if p.part:
		var pane: Array = p.part.boxes[p.part.panes[0]]
		var m: Vector3 = pane[0]
		var o := Vector3(0, 0, p.position.z - _center.z) if p.along_x else Vector3(p.position.x - _center.x, 0, 0)
		var all: float = p.part.panes.size() if p.part.clear else 1.0
		window_shattered.emit(p.to_global(m if all == 1.0 else Vector3.ZERO), (p.global_basis * o).normalized(), (p.global_basis * (Vector3.RIGHT if p.along_x else Vector3.BACK)).normalized(),
			Vector2((pane[1].x if p.along_x else pane[1].z) * minf(all, 2.0), pane[1].y), clampf(power, 0.3, 2.0))
		return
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
	unbale()
	for c in p.get_children():
		if c is MeshInstance3D and not c.has_meta("door"):
			c.mesh = Works.mesh_of(p.part, wall_col, stripe_col, broken) if p.part else _wall_mesh(_wall_size(p), p.along_x, broken, p.home)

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
	p.number = pieces.size()
	pieces.append(p)
	return p

func _link(a: Piece, b: Piece, kind: int, strength := -1.0, rests := false) -> void:
	var l := Link.new()
	l.a = a
	l.b = b
	l.kind = kind
	l.max_hp = STRENGTH[kind] if strength < 0.0 else strength
	l.rests = rests
	if rests:
		a.rests.append(l)
	l.hp = l.max_hp
	a.links.append(l)
	if b:
		b.links.append(l)
	links.append(l)
	link_total[kind] += 1

# ---------------------------------------------------------------- being built (assembly.gd)

## Nothing of it is there yet.
func bare() -> void:
	for p in pieces:
		p.visible = false
		(p.get_child(0) as CollisionShape3D).disabled = true
	for g in _ground:
		g[0].visible = false
	set_physics_process(false)

## This piece is in its place.
func put(p: Piece) -> void:
	p.visible = true
	(p.get_child(0) as CollisionShape3D).disabled = false

## The pieces in `away` were never put in: the rest is a structure of its own from now on.
func strip(away: Dictionary) -> void:
	for p: Piece in away:
		for l: Link in p.links:
			l.broken = true
	links = links.filter(func(l): return not l.broken)
	link_total = [0, 0, 0]
	for l in links:
		link_total[l.kind] += 1
	pieces = pieces.filter(func(p): return not away.has(p))
	for p in pieces:
		p.links = p.links.filter(func(l): return not l.broken)
		p.rests = p.rests.filter(func(l): return not l.broken)
	for lists in [columns_by_storey, walls_by_storey]:
		for k in lists.size():
			lists[k] = lists[k].filter(func(p): return not away.has(p))
	for p: Piece in away:
		p.queue_free()
	set_meta("half", true)
	set_physics_process(true)
	_dirty = true

## As it stood when the city was saved: only the pieces in `left`, without the panes of `bare_`.
func resume(left: PackedInt32Array, bare_: PackedInt32Array, broken: int) -> void:
	var keep := {}
	for i in left:
		keep[i] = true
	var away := {}
	for p in pieces:
		p.had_glass = p.had_glass or p.glass
		if not keep.has(p.number):
			away[p] = true
	unbale()
	_unpack()
	if not away.is_empty():
		for p: Piece in away:
			p.visible = false
		strip(away)
		remove_meta("half")
	var open_ := {}
	for i in bare_:
		open_[i] = true
	for p in pieces:
		if open_.has(p.number) and p.glass:
			p.glass = false
			windows_broken += 1
			_shattered.append(p)
			_set_window_mesh(p, true)
	broken_count = maxi(broken, 1 if not away.is_empty() else 0)
	_dirty = true

# ---------------------------------------------------------------- damage API

## Damages links around `point`. `direct` (optional) takes the full amount.
## Returns true if a link of `direct` broke (it will come loose next tick).
func hit(point: Vector3, amount: float, radius: float, direct: Piece = null, push_dir := Vector3.ZERO) -> bool:
	var dmg := {}
	for p: Piece in ([direct] as Array if direct and radius <= 0.0 else pieces):      # debris only hurts what it falls on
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
	if _damper:
		var side := to_local(point)
		_swing_v += Vector2(-side.z, side.x).normalized() * clampf(power / 9000.0, 0.1, 0.5)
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
	if not _ground.is_empty() and not solid.call(global_position + Vector3(0, -0.4, 0)):
		_unpack()
	for g in _ground:
		if not g[0].visible:
			continue
		var at := to_global(g[1])
		if not solid.call(at + Vector3(0, -1.0, 0)) or not solid.call(at + Vector3(0, -0.4, 0)):
			g[0].visible = false
			if g[2] >= 0:
				spilled.emit(global_transform * Transform3D(Basis.IDENTITY, g[1]), g[2], (at - center).normalized() * 6.0 + Vector3(0, 5, 0))
	for p in pieces:
		if not is_instance_valid(p):
			continue
		if p.released:
			if p.freeze and p.global_position.distance_to(center) < radius * 1.5:
				_wake(p)
			continue
		if p.level > 0 or works == Works.SHIP:
			continue
		for l: Link in p.links:
			if l.b == null and not l.broken:
				var foot := p.global_position - Vector3(0, p.half.y + 1.0, 0)
				if plan and p.role != Works.SKIN and p.role != Works.GEAR:      # piles reach further down than footings
					foot.y -= plan.deep - 1.0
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
	_unpack()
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
	_look_under()
	_rest(dt)
	if _damper:
		_swing_damper(dt)
	if _sway:
		_bend(dt)
	if _again > 0:
		_again -= 1
		if _again == 0:
			_dirty = true
	if _dirty and _again == 0:
		_dirty = false
		_resolve()
	if not _pending_impulse.is_empty():
		for p in _pending_impulse:
			if is_instance_valid(p) and p.released:
				p.apply_central_impulse(_pending_impulse[p])
				p.grace = 2
		_pending_impulse.clear()

static var crowd := 0            # blocks tumbling in the whole town (buildings.gd adds them up)
var awake := 0

## Rubble that hardly moves any more is fixed where it lies; the more there is, the sooner.
func _lie_down(p: Piece, v: Vector3, ticks: int) -> void:
	var slow := 0.09 if crowd < 600 else (0.4 if crowd < 1200 else 1.0)
	if v.length_squared() > slow or p.angular_velocity.length_squared() > slow * 4.0 or p.get_contact_count() == 0:
		p.idle = 0
		return
	p.idle += ticks
	if p.idle > (30 if crowd < 600 else 12):
		p.idle = 0
		if p.intact_count() == 0:
			p.rested = true
			p.freeze = true

## Something was taken out of the heap: what lies around there may slide.
func loosen(at: Vector3, r: float) -> void:
	for p in dynamic:
		if is_instance_valid(p) and p.rested and p.global_position.distance_squared_to(at) < r * r:
			_wake(p)

var _calm := 0.0                 # seconds since anything here last moved
var _calm_ticks := 0

func _update_dynamic() -> void:
	if dynamic.is_empty():
		awake = 0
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
		awake = 0
		_calm += get_physics_process_delta_time() * (10.0 if _calm > 2.0 else 1.0)
		return
	if _calm > 2.0:              # it may have moved for a few ticks unseen: that is not an impact
		for p in dynamic:
			if is_instance_valid(p):
				p.prev_vel = p.linear_velocity
	_calm = 0.0
	unbale()
	var n := 0
	var by := 2 if crowd > 700 and dynamic.size() > 90 else 1      # half the town is falling: every other block, in turn
	var i := dynamic.size() - 1
	if by == 2 and (i + Engine.get_physics_frames()) % 2:
		i -= 1
	while i >= 0:
		var p := dynamic[i]
		if not is_instance_valid(p):
			dynamic.remove_at(i)
			i -= by
			continue
		if p.sleeping or p.freeze:
			i -= by
			continue
		n += by
		if p.global_position.y < DigTerrain.Y0 - 6.0:
			dynamic.remove_at(i)
			fallen_out += 1
			p.freeze = true      # put away, not freed: links and piece lists still point at it
			p.visible = false
			p.collision_layer = 0
			p.collision_mask = 0
			for l: Link in p.links:      # or the rest of its group would hang from it
				if not l.broken:
					_break(l)
			i -= by
			continue
		var v := p.linear_velocity
		var dv := (v - p.prev_vel).length()
		p.prev_vel = v
		Matter.sail(p, v.length(), p.behind)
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
		else:
			_lie_down(p, v, by)
		i -= by
	awake = n

func _resolve() -> void:
	var guard := 0
	var changed := true
	while changed and guard < 30:
		guard += 1
		changed = _hang_rule()
		if not changed:
			changed = _storey_rule()
	if plan and _rest_rule():
		_hang_rule()
	_connectivity()

var _again := 0                  # ticks until the next parts notice that they stand on nothing
var _sway: Dictionary            # a steel frame that is bending: {k, lean, t, from}

## A part needs so many of those it rests on. What has lost them comes down, and then whatever rested on that:
## at once, or part by part (Plan.pace). Falling neighbours hold on to each other as far as their joints allow.
func _rest_rule() -> bool:
	var falling := {}
	var more := true
	while more:
		more = false
		var found: Array[Piece] = []
		for p in pieces:
			if p.need == 0 or p.released or falling.has(p):
				continue
			var n := 0
			for l: Link in p.rests:
				if not l.broken and (l.b == null or not (l.b.released or falling.has(l.b))):
					n += 1
			if n < p.need:
				found.append(p)
		for p in found:
			falling[p] = true
		more = not found.is_empty() and plan.pace == 0
	if falling.is_empty():
		return false
	for p: Piece in falling:
		if p.part.apart and p.part.kind == COLUMN:      # a crane does not sink down, it keels over
			_topple[p.level] = Vector3(randf() - 0.5, 0, randf() - 0.5).normalized()
		for l: Link in p.links:
			if l.broken:
				continue
			var o := l.other(p)
			if o == null or not falling.has(o) or (p.part.loose or (randf() > plan.cling and not (p.part.apart and p.role == Works.GEAR))):
				_break(l)
	if plan.pace > 0:
		_again = plan.pace
	return true

## Steel gives way slowly: the storey's columns bend, everything above leans over further and further, then it goes.
func _bend(dt: float) -> void:
	const LASTS := 2.3
	const FAR := 0.24
	_sway.t += dt
	var u: float = clampf(_sway.t / LASTS, 0.0, 1.0)
	var a := FAR * u * u * (0.75 + 0.25 * u)
	var lean: Vector3 = _sway.lean
	var axis := Vector3.UP.cross(lean).normalized()
	var base: float = _sway.k * storey
	var pivot := Vector3(0, base, 0) + lean * minf(bays_x, bays_z) * bay * 0.25
	for i in _sway.from:
		var p: Piece = i[0]
		if p.released:
			continue
		var x: Transform3D = i[1]
		var share := a if p.level > _sway.k or p.kind == SLAB else a * clampf(0.5 + (x.origin.y - base) / storey * 0.5, 0.0, 1.0)
		var turn := Basis(axis, share)
		p.transform = Transform3D(turn * x.basis, pivot + turn * (x.origin - pivot))
	if u < 1.0:
		return
	var k: int = _sway.k
	var speed := FAR * 2.6 / LASTS
	for i in _sway.from:
		var p: Piece = i[0]
		if not p.released:
			_pending_impulse[p] = axis.cross(p.position - pivot) * speed * p.mass
	_sway = {}
	for p: Piece in columns_by_storey[k] + walls_by_storey[k]:
		if not p.released and not p.has_meta("crushed"):
			_crush(p)
		for l in p.links:
			if not l.broken:
				_break(l)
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
		if p.need > 0:           # the plan says what it stands on
			continue
		var n := p.intact_count()
		if n > 0 and n < MIN_LINKS[p.kind]:
			for l in p.links:
				if not l.broken:
					_break(l)
			any = true
	return any

func _storey_rule() -> bool:
	if _sway:
		return false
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
			if not p.released and p.level >= k and not (p.part and p.part.apart):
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
		if works == Works.STEEL and standing.size() > 0:
			if lean == Vector3.ZERO:
				lean = Vector3.RIGHT
			_sway = {"k": k, "lean": lean, "t": 0.0, "from": []}
			for p in pieces:
				if not p.released and p.level >= k:
					_sway.from.append([p, p.transform])
			return false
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

## Scaffolding, a tower crane and cladding hang on to the building, they do not hold it up.
static func _light(p: Piece) -> bool:
	return p.part != null and (p.skin or p.part.apart)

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
			if o and not o.released and not supported.has(o) and (_light(o) or not _light(p)):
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
				if o and supported.has(o):
					_break(l)
				elif o and not o.released and not seen.has(o):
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
		p.behind = Matter.air(p, p.half * 2.0)      # cladding sails, slabs drop
		p.contact_monitor = true
		p.max_contacts_reported = 4
		p.prev_vel = Vector3.ZERO
		p.grace = 2
		dynamic.append(p)
		p.set_meta("load", clampf(1.0 + group.size() * 0.03, 1.0, 5.0))
		if p.kind == SLAB and works in [Works.PRECAST, Works.BRICK] and p.level < floors:      # its bearings break off: it fits between the walls and falls on the next floor
			var bs := BoxShape3D.new()
			bs.size = p.half * 2.0 * Vector3(0.84, 1.0, 0.95)
			p.get_child(0).shape = bs
		if group.size() == 1:
			shatter_window(p, 0.5)
			_bars(p)
		if p.room >= 0 and randf() < (0.8 if group.size() == 1 else 0.25):
			spilled.emit(p.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, p.half.y, 0)), p.room, _pending_impulse.get(p, Vector3.ZERO) / p.mass)
			_dress(p, true)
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

# What has come to rest is fixed in place. The heap it lies on may still move on, be carted away or blown up:
# so all rubble is looked at again and again, a few blocks per tick, and what has nothing under it falls on.
const LOOKS := 24                # blocks per tick in the whole town
const AGAIN := 90                # ticks between two rounds while something still moves, and when all lies still
const SELDOM := 600
static var _line: Array = []     # the buildings that want to look, one after the other; those still falling go first
static var _looks := 0
static var _looks_tick := -1
var _round: Array = []           # the blocks of this round that still have to be looked at
var _round_all := {}             # Piece -> those it touches
var _round_held := {}
var _round_wait := 0

static func _bottom(p: Piece) -> float:
	var b := p.global_basis
	return p.global_position.y - absf(b.x.y) * p.half.x - absf(b.y.y) * p.half.y - absf(b.z.y) * p.half.z

func _look_under() -> void:
	if dynamic.is_empty():
		_line.erase(self)
		return
	if _round.is_empty():
		if _calm < 2.0:
			_round_wait = mini(_round_wait, AGAIN)
		_round_wait -= 1
		if _round_wait > 0:
			return
		for p in dynamic:
			if is_instance_valid(p) and p.collision_layer != 0 and (p.freeze or p.sleeping) and (p.let_go < 4 or p.global_position.distance_squared_to(p.let_at) > 0.1):
				_round.append(p)
		if _round.is_empty():
			_round_wait = 30
			return
		_line.erase(self)
		if _calm < 2.0:
			_line.insert(mini(1, _line.size()), self)
		else:
			_line.append(self)
	if not self in _line:
		_line.append(self)
	while not is_instance_valid(_line[0]) or _line[0].is_queued_for_deletion() or not _line[0].is_physics_processing():
		_line.pop_front()
	if _line[0] != self:
		return
	if Engine.get_physics_frames() != _looks_tick:
		_looks_tick = Engine.get_physics_frames()
		_looks = LOOKS
	if _looks <= 0:
		return
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	q.shape = box
	q.collision_mask = 0xFFFFFFFF
	while _looks > 0 and not _round.is_empty():
		_looks -= 1
		var p: Piece = _round.pop_back()
		if not is_instance_valid(p) or p.collision_layer == 0 or not (p.freeze or p.sleeping):
			continue
		var on: Array[Piece] = []
		_round_all[p] = on
		for l: Link in p.links:
			if not l.broken and l.b != null:
				on.append(l.other(p))
		var cs: CollisionShape3D = p.get_child(0)
		box.size = (cs.shape as BoxShape3D).size + Vector3.ONE * 0.2
		q.transform = cs.global_transform
		q.exclude = [p.get_rid()]
		var low := _bottom(p) + 0.1
		for hit_ in space.intersect_shape(q, 24):
			var o: Node = hit_.collider
			if not o is Piece:
				if o is RigidBody3D and not o.freeze and o.global_position.y > p.global_position.y:
					continue     # it lies on top
				_round_held[p] = true
				break
			if _bottom(o) > low:
				continue
			if o.structure != self or not o.released or not (o.freeze or o.sleeping):
				_round_held[p] = true
				break
			on.append(o)
	if _round.is_empty():
		_line.erase(self)
		_round_wait = SELDOM if _calm > 2.0 else AGAIN
		_let_go()
		_round_all.clear()
		_round_held.clear()

func _let_go() -> void:
	var carries := {}            # the other way round: who rests on it
	for p in _round_all:
		for o in _round_all[p]:
			if not carries.has(o):
				carries[o] = []
			carries[o].append(p)
	var todo := _round_held.keys()
	while not todo.is_empty():
		for o in carries.get(todo.pop_back(), []):
			if not _round_held.has(o):
				_round_held[o] = true
				todo.append(o)
	var g := Group.new()
	for p in _round_all:
		if not is_instance_valid(p) or _round_held.has(p) or p.collision_layer == 0 or not (p.freeze or p.sleeping):
			continue
		if p.global_position.distance_squared_to(p.let_at) > 0.1:
			p.let_go = 0
			p.let_at = p.global_position
		p.let_go += 1
		if p.let_go > 2:
			_wake(p)
		p.remove_meta("settled")
		p.rested = false
		p.idle = 0
		p.freeze = false
		p.sleeping = false
		p.prev_vel = Vector3.ZERO
		p.grace = 2
		g.pieces.append(p)
	if g.pieces.is_empty():
		return
	unbale()
	_calm = 0.0
	_round_wait = 40
	for p in g.pieces:           # what still holds together falls together
		for l: Link in p.links:
			if not l.broken and l.a == p and l.b != null and l.joint == null:
				_make_joint(l)
	g.pieces = g.pieces.filter(func(p): return p.intact_count() > 0)
	if not g.pieces.is_empty():
		groups.append(g)

func _wake(p: Piece) -> void:
	unbale()
	if not p.freeze:
		return
	p.remove_meta("settled")
	p.rested = false
	p.idle = 0
	for l in p.links:
		if not l.broken:
			_break(l)
	p.freeze = false
	p.sleeping = false
	p.grace = 2

## A column/wall under a landing floor buckles into a squat rubble block so it stops propping the floor.
func _crush(p: Piece) -> void:
	unbale()
	shatter_window(p, 0.8)
	if p.part and p.skin:        # sheet and glass come off, they do not squash
		return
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
	_bars(p)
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

# ---------------------------------------------------------------- looking into it

var open := false                # without its walls and glass

func look(inside: bool) -> void:
	unbale()
	open = inside
	if open:
		_unpack()
	for p in pieces:
		if is_instance_valid(p) and p.role == Works.SKIN:
			p.visible = not open
