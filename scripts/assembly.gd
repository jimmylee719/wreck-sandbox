class_name Assembly
extends Node3D
## A building goes up piece by piece (C35). Its real structure is there from the first day, but bare: every column, beam,
## slab and wall waits until the crane has brought it. So it can be blown up half built, and then what stands falls the way
## it always does (Structure.strip).

const TRIP := 4.0                # seconds for the crane to come and go
const LOADED := 0.70             # share of that with something on the hook
const YELLOW := Color(0.97, 0.76, 0.14)
const HEAD := 7.0                # the crane is so much higher than the floor that is being built

class Lift:
	var pieces: Array[Piece] = []
	var home: Array[Transform3D] = []
	var pour := false            # concrete: it grows where it is needed
	var level := 0
	var mid := Vector3.ZERO      # over this place (in the world)
	var side := Vector3.ZERO     # comes in through this wall, because there is a roof over it already

var scene: Node3D
var b: City.Building
var s: Structure
var lifts: Array[Lift] = []
var i := 0
var t := 0.0
var high := 0.0                  # of the storey that is being built
var pump: Squad.Unit             # stands near by and has its arm free
var done := false
var skin_level := -1             # facades are finished up to here
var _away := {}                  # Piece -> true: not there yet
var _pile := Vector3.ZERO
var _foot := Vector3.ZERO        # of the crane
var _top := 0.0
var _jib: Node3D
var _trolley: Node3D
var _rope: MeshInstance3D
var _hook: Node3D
var _bucket: MeshInstance3D
var _mast: MultiMesh
var _long := 12.0
var _polar := Vector3.ZERO       # where the hook is: angle, distance, height
var _from := Vector3.ZERO
var _crew: Array[Node3D] = []
var _heap: Node3D
var _sound := 0.0
var _trip := TRIP

func start(scene_: Node3D, b_: City.Building) -> void:
	scene = scene_
	b = b_
	s = scene.buildings.bare(b)
	for p in s.pieces:
		_away[p] = true
	_plan()
	_crane()
	_people()

## The order in which it is built: columns, bracing, beams, floors; walls and windows two storeys behind; what stands on
## the roof last.
func _plan() -> void:
	var stages := {}
	var wet: bool = b.works in [Works.RC, Works.CORE, Works.TOWER, Works.SITE]
	for p in s.pieces:
		var k: int
		if p.role == Works.GEAR and p.level < b.floors:
			k = mini(p.level + 1, b.floors) * 10 + 4
		elif p.role == Works.GEAR or p.level >= b.floors and p.role != Works.BEAM:
			k = (b.floors + 3) * 10 + 8
		elif p.role == Works.SKIN:
			k = mini(p.level + 2, b.floors + 1) * 10 + 5 + (0 if p.level + 2 <= b.floors else 1)
		else:
			k = p.level * 10 + (0 if p.kind == Structure.COLUMN else 1 if p.role == Works.BRACE or p.kind == Structure.WALL else 3 if p.kind == Structure.SLAB else 2)
		if not stages.has(k):
			stages[k] = []
		stages[k].append(p)
	var total := clampf(b.floors * 14.0, 60.0, 170.0)
	var per := maxi(ceili(s.pieces.size() / (total / TRIP)), 2)
	var keys := stages.keys()
	keys.sort()
	for k: int in keys:
		var list: Array = stages[k]
		if k % 10 in [4, 5, 6]:      # one wall after the other
			for face in 4:
				_cut(list.filter(func(p): return _face(p) == face), per, k, wet, face)
			continue
		list.sort_custom(func(x, y): return x.position.x < y.position.x - 0.1 or absf(x.position.x - y.position.x) <= 0.1 and x.position.z < y.position.z)
		_cut(list, per, k, wet, -1)
	_trip = clampf(total / lifts.size(), 2.6, TRIP)      # tall ones have a quick crane

## The wall a piece belongs to, or is nearest to.
func _face(p: Piece) -> int:
	var size := b.size() * 0.5
	var x := absf(p.position.x) - size.x
	var z := absf(p.position.z) - size.z
	return (0 if p.position.x < 0.0 else 1) if x > z else (2 if p.position.z < 0.0 else 3)

func _cut(list: Array, per: int, k: int, wet: bool, face: int) -> void:
	if list.is_empty():
		return
	var many := maxi(roundi(float(list.size()) / per), 1)
	for q in many:
		var l := Lift.new()
		for n in range(list.size() * q / many, list.size() * (q + 1) / many):
			var p: Piece = list[n]
			l.pieces.append(p)
			l.home.append(p.transform)
			l.mid += p.position
			l.level = maxi(l.level, p.level)
		l.mid /= l.pieces.size()
		if face >= 0:
			l.side = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][face]
			var out := absf(l.side.dot(b.size())) * 0.5 + 2.1
			l.mid = l.mid * (Vector3.ONE - l.side.abs()) + l.side * out
			l.side = s.global_basis * l.side
		l.mid = s.global_transform * l.mid
		l.pour = wet and k % 10 == 3
		lifts.append(l)

func _crane() -> void:
	var size := b.size()
	var out := b.out if b.out != Vector3.ZERO else Vector3.BACK
	var along := out.cross(Vector3.UP)
	var deep: float = absf(out.dot(size)) * 0.5
	var wide: float = absf(along.dot(size)) * 0.5
	_pile = b.pos + out * (deep + 2.6) + along * minf(wide * 0.6, 4.0)
	var best := -INF
	for x: float in [-1.0, 0.0, 1.0]:      # beside the house, where there is room
		for z: float in [-1.0, 0.0, 1.0]:
			if x == 0.0 and z == 0.0:
				continue
			var p := b.pos + Vector3(x * (size.x * 0.5 + 1.9), 0, z * (size.z * 0.5 + 1.9))
			var room := 6.0
			for o in City.buildings_near(p, 6.0):
				if o != b:
					room = minf(room, City.gap(o, p))
			var v := room - (4.0 if City.in_streets(p.x, p.z) and City.ground_kind(p) == 0 else 0.0) - (0.0 if scene.terrain.solid_at(p + Vector3(0, -1, 0)) else 5.0) - p.distance_to(_pile) * 0.05
			if v > best:
				best = v
				_foot = p
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			_long = maxf(_long, Vector2(b.pos.x + x * size.x - _foot.x, b.pos.z + z * size.z - _foot.z).length() + 3.6)
	_long = ceilf(maxf(_long, Vector2(_pile.x - _foot.x, _pile.z - _foot.z).length() + 1.5))
	var base := MeshInstance3D.new()
	base.mesh = MeshUtil.box_mesh(Vector3(2.6, 0.5, 2.6), Color(0.68, 0.67, 0.65))
	base.position = _foot + Vector3(0, 0.15, 0)
	add_child(base)
	_mast = MultiMesh.new()
	_mast.transform_format = MultiMesh.TRANSFORM_3D
	_mast.mesh = MeshUtil.cached("crane_section", func(st: SurfaceTool):
		for x: float in [-0.55, 0.55]:
			for z: float in [-0.55, 0.55]:
				MeshUtil.add_box(st, Vector3(x, 1.5, z), Vector3(0.15, 3.0, 0.15), YELLOW)
		for f in 4:
			var q := Basis(Vector3.UP, f * PI * 0.5)
			MeshUtil.add_box(st, q * Vector3(0, 0.04, 0.55), Vector3(1.1, 0.09, 0.09), YELLOW, q)
			MeshUtil.add_box(st, q * Vector3(0, 0.75, 0.55), Vector3(0.08, 1.80, 0.07), YELLOW, q * Basis(Vector3.BACK, 0.64))
			MeshUtil.add_box(st, q * Vector3(0, 2.25, 0.55), Vector3(0.08, 1.80, 0.07), YELLOW, q * Basis(Vector3.BACK, -0.64))
		for y in 6:              # the ladder inside
			MeshUtil.add_box(st, Vector3(0.3, 0.3 + y * 0.5, 0), Vector3(0.05, 0.05, 0.4), Color(0.7, 0.7, 0.7)))
	_mast.instance_count = ceili((b.floors * b.storey + HEAD + 6.0) / 3.0) + 1
	for q in _mast.instance_count:
		_mast.set_instance_transform(q, Transform3D(Basis.IDENTITY, _foot + Vector3(0, 0.4 + q * 3.0, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mast
	mi.material_override = MeshUtil.material()
	add_child(mi)
	_jib = Node3D.new()
	add_child(_jib)
	var j := MeshInstance3D.new()
	var L := _long
	j.mesh = MeshUtil.cached("crane_jib_%.0f" % L, func(st: SurfaceTool):
		Plant.tube(st, Vector3(0, 0.1, 0), 0.85, 0.3, Plant.IRON, Basis(Vector3.BACK, PI * 0.5), 14)      # what it turns on
		MeshUtil.add_box(st, Vector3(0, 0.55, 0), Vector3(1.3, 0.6, 1.3), YELLOW.darkened(0.15))
		Plant.cab(st, Vector3(1.05, 0.15, -0.75), Vector3(0.95, 1.35, 1.1), Color(0.93, 0.94, 0.95))
		Plant.driver(st, Vector3(1.05, 0.42, -0.62))
		for x: float in [-0.35, 0.35]:
			MeshUtil.add_box(st, Vector3(x * 0.5, 2.5, 0), Vector3(0.12, 4.0, 0.12), YELLOW, Basis(Vector3.BACK, x * 0.22))
			MeshUtil.add_box(st, Vector3(x, 0.75, -L * 0.5), Vector3(0.12, 0.12, L), YELLOW)
			MeshUtil.add_box(st, Vector3(x, 0.75, 2.6), Vector3(0.12, 0.12, 5.2), YELLOW)
		MeshUtil.add_box(st, Vector3(0, 1.45, -L * 0.5), Vector3(0.11, 0.11, L - 1.0), YELLOW)
		var n := int(L / 1.0)
		for q in n:
			var z := -0.5 - q * (L - 0.6) / n
			for x: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(x * 0.18, 1.1, z), Vector3(0.05, 0.92, 0.05), YELLOW, Basis(Vector3.RIGHT, 0.62 if q % 2 else -0.62) * Basis(Vector3.BACK, x * 0.42))
			MeshUtil.add_box(st, Vector3(0, 0.75, z), Vector3(0.75, 0.05, 0.05), YELLOW)
		for e: Vector3 in [Vector3(0, 1.5, -L * 0.72), Vector3(0, 0.85, 4.6)]:      # the stays
			var a := Vector3(0, 4.4, 0)
			MeshUtil.add_box(st, (a + e) * 0.5, Vector3(0.05, 0.05, a.distance_to(e)), Plant.IRON, Basis.looking_at(e - a))
		for q in 3:
			MeshUtil.add_box(st, Vector3(0, 0.45, 3.7 + q * 0.62), Vector3(1.15, 1.5, 0.55), Color(0.60, 0.60, 0.58))
		MeshUtil.add_box(st, Vector3(0, 4.6, 0), Vector3(0.2, 0.2, 0.2), Color(1.0, 0.25, 0.2, 0.0)))
	_jib.add_child(j)
	_trolley = MeshInstance3D.new()
	(_trolley as MeshInstance3D).mesh = MeshUtil.cached("crane_trolley", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.55, 0), Vector3(0.95, 0.16, 0.8), Plant.IRON)
		for x: float in [-0.42, 0.42]:
			for z: float in [-0.28, 0.28]:
				Plant.tube(st, Vector3(x, 0.72, z), 0.12, 0.1, Plant.STEEL, Basis.IDENTITY, 8))
	_jib.add_child(_trolley)
	_rope = MeshInstance3D.new()
	_rope.mesh = MeshUtil.cached("crane_rope", func(st: SurfaceTool):
		for x: float in [-0.14, 0.14]:
			MeshUtil.add_box(st, Vector3(x, -0.5, 0), Vector3(0.045, 1.0, 0.045), Color(0.15, 0.15, 0.16)))
	_trolley.add_child(_rope)
	_hook = MeshInstance3D.new()
	(_hook as MeshInstance3D).mesh = MeshUtil.cached("crane_hook", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.1, 0), Vector3(0.46, 0.5, 0.26), YELLOW)
		MeshUtil.add_box(st, Vector3(0, 0.1, 0), Vector3(0.48, 0.14, 0.28), Plant.TYRE)
		MeshUtil.add_box(st, Vector3(0, -0.28, 0), Vector3(0.09, 0.3, 0.09), Plant.IRON)
		MeshUtil.add_box(st, Vector3(0.09, -0.44, 0), Vector3(0.26, 0.09, 0.09), Plant.IRON)
		MeshUtil.add_box(st, Vector3(0.2, -0.36, 0), Vector3(0.08, 0.16, 0.09), Plant.IRON))
	add_child(_hook)
	_bucket = MeshInstance3D.new()   # for concrete, when no pump is there
	_bucket.mesh = MeshUtil.cached("crane_bucket", func(st: SurfaceTool):
		Plant.tube(st, Vector3(0, -1.0, 0), 0.62, 0.9, Color(0.93, 0.50, 0.14), Basis(Vector3.BACK, PI * 0.5), 12)
		Plant.tube(st, Vector3(0, -1.72, 0), 0.22, 0.55, Color(0.80, 0.42, 0.12), Basis(Vector3.BACK, PI * 0.5), 12, 0.6)
		for x: float in [-0.5, 0.5]:
			MeshUtil.add_box(st, Vector3(x * 0.6, -0.45, 0), Vector3(0.05, 0.5, 0.05), Plant.IRON, Basis(Vector3.BACK, x * 1.2)))
	_hook.add_child(_bucket)
	_bucket.visible = false
	_heap = Node3D.new()             # what lies ready
	add_child(_heap)
	_heap.position = _pile
	_heap.rotation.y = atan2(-out.x, -out.z)
	var h := MeshInstance3D.new()
	var steel: bool = b.works in [Works.STEEL, Works.TOWER, Works.CORE, Works.HALL]
	h.mesh = MeshUtil.cached("pile_%s" % steel, func(st: SurfaceTool):
		for x: float in [-1.2, 1.2]:
			MeshUtil.add_box(st, Vector3(x, 0.08, 0), Vector3(0.16, 0.16, 1.7), Plant.BRICKS.lightened(0.3))
		for y in 3:
			for z in 4 - y:
				var c := Vector3(0, 0.30 + y * 0.27, (z - (3 - y) * 0.5) * 0.42)
				if steel:
					MeshUtil.add_box(st, c + Vector3(0, 0.1, 0), Vector3(3.6, 0.05, 0.26), Works.RED_LEAD)
					MeshUtil.add_box(st, c, Vector3(3.6, 0.2, 0.06), Works.RED_LEAD)
					MeshUtil.add_box(st, c - Vector3(0, 0.1, 0), Vector3(3.6, 0.05, 0.26), Works.RED_LEAD)
				else:
					MeshUtil.add_box(st, c, Vector3(3.4, 0.22, 0.34), Works.CONCRETE.lightened(0.04 * (z % 3))))
	_heap.add_child(h)
	_polar = _to_polar(_pile + Vector3(0, 4, 0))
	_from = _polar
	_climb(0.0, 99.0)
	_place()

func _people() -> void:
	for q in 3:
		var m := MeshInstance3D.new()
		m.mesh = MeshUtil.cached("builder_%d" % q, func(st: SurfaceTool):
			var vest := Color(0.98, 0.46, 0.10) if q != 1 else Color(0.80, 0.92, 0.20)
			for x: float in [-0.12, 0.12]:
				MeshUtil.add_box(st, Vector3(x, 0.42, 0), Vector3(0.18, 0.84, 0.2), Color(0.20, 0.27, 0.42))
			MeshUtil.add_box(st, Vector3(0, 1.12, 0), Vector3(0.46, 0.58, 0.26), vest)
			MeshUtil.add_box(st, Vector3(0, 1.10, 0), Vector3(0.48, 0.08, 0.28), Color(0.94, 0.95, 0.75))
			for x: float in [-0.29, 0.29]:
				MeshUtil.add_box(st, Vector3(x, 1.12, -0.18), Vector3(0.12, 0.13, 0.5), vest)
			MeshUtil.add_box(st, Vector3(0, 1.56, 0), Vector3(0.27, 0.28, 0.27), Color(0.86, 0.66, 0.50) if q else Color(0.52, 0.36, 0.26))
			MeshUtil.add_box(st, Vector3(0, 1.73, 0), Vector3(0.33, 0.13, 0.33), Color(0.98, 0.80, 0.15) if q != 2 else Color(0.95, 0.95, 0.95))
			MeshUtil.add_box(st, Vector3(0, 1.10, -0.46), Vector3(0.06, 0.06, 0.4), Color(0.55, 0.38, 0.22))
			MeshUtil.add_box(st, Vector3(0, 1.10, -0.66), Vector3(0.22, 0.12, 0.10), Plant.IRON))
		m.position = _pile + Vector3(q - 1.0, 0, 1.4)
		add_child(m)
		_crew.append(m)

# ---------------------------------------------------------------- the crane

func _to_polar(p: Vector3) -> Vector3:
	var d := p - _foot
	return Vector3(atan2(-d.x, -d.z), Vector2(d.x, d.z).length(), p.y)

func _climb(to: float, dt: float) -> void:
	_top = move_toward(_top, to + HEAD + b.storey, dt * 2.5)
	_mast.visible_instance_count = clampi(ceili((_top - 0.4) / 3.0), 1, _mast.instance_count)
	_jib.position = _foot + Vector3(0, _top, 0)

func _place() -> void:
	_jib.rotation.y = _polar.x
	_trolley.position.z = -clampf(_polar.y, 1.6, _long - 0.4)
	var at := _foot + Vector3(-sin(_polar.x) * -_trolley.position.z, minf(_polar.z, _top - 0.8), -cos(_polar.x) * -_trolley.position.z)
	_hook.position = at
	_hook.rotation.y = _polar.x
	_rope.scale.y = maxf(_top + 0.45 - at.y, 0.1)
	_rope.position.y = 0.5

## From one place to another: up, round, down. `w` 0..1.
func _swing(a: Vector3, c: Vector3, w: float) -> void:
	var over := maxf(maxf(a.z, c.z), high + b.storey * 0.6 + 2.8)
	over = minf(over, _top - 1.0)
	var f := smoothstep(0.16, 0.80, w)
	_polar.x = a.x + angle_difference(a.x, c.x) * f
	_polar.y = lerpf(a.y, c.y, f)
	_polar.z = lerpf(a.z, over, smoothstep(0.0, 0.30, w)) if w < 0.5 else lerpf(over, c.z, smoothstep(0.66, 1.0, w))

# ---------------------------------------------------------------- at work

func work(k: float) -> void:
	if done:
		return
	if i >= lifts.size():
		done = true
		return
	var l := lifts[i]
	high = l.level * b.storey if l.pieces[0].role != Works.SKIN else maxf(high, l.level * b.storey)
	_climb(minf(high, b.floors * b.storey), k)
	var was := t
	t += k / _trip
	_men(l, k)
	if l.pour:
		_pour(l, was)
	elif t < LOADED:
		var w := t / LOADED
		var tall := l.pieces[0].half.y
		var goal := _to_polar(l.mid + Vector3(0, tall + 1.6, 0))
		_swing(_from, goal, w)
		_place()
		_bucket.visible = false
		for n in l.pieces.size():
			var p := l.pieces[n]
			p.visible = true
			var f := smoothstep(0.72 + 0.12 * float(n) / l.pieces.size(), 1.0, w)
			p.global_transform = _in_bundle(p, n, l.pieces.size(), l.home[n]).interpolate_with(s.global_transform * l.home[n], f)
	else:
		if was < LOADED:
			_settle(l)
			_from = _polar
		var w := (t - LOADED) / (1.0 - LOADED)
		_swing(_from, _to_polar(_pile + Vector3(0, 3.4, 0)), w)
		_place()
	if t >= 1.0:
		if l.pour:
			_settle(l)
		t = 0.0
		_from = _polar
		if l.pieces[0].role == Works.SKIN:
			skin_level = maxi(skin_level, l.level)
		i += 1

## The first `n` lifts were done before the city was saved.
func skip(n: int) -> void:
	i = mini(n, lifts.size())
	for q in i:
		var l := lifts[q]
		for k in l.pieces.size():
			l.pieces[k].transform = l.home[k]
			s.put(l.pieces[k])
			_away.erase(l.pieces[k])
		if l.pieces[0].role == Works.SKIN:
			skin_level = maxi(skin_level, l.level)
		else:
			high = maxf(high, l.level * b.storey)
	_climb(minf(high, b.floors * b.storey), 100.0)

## Hanging from the hook: flat things on top of each other, tall ones side by side.
func _in_bundle(p: Piece, n: int, many: int, home: Transform3D) -> Transform3D:
	var o := _hook.global_position + Vector3(0, -0.6, 0)
	var turn := Basis(Vector3.UP, _polar.x - _from.x) * 1.0
	var h := p.half * 2.0
	var at := Vector3.ZERO
	var own := s.global_basis * home.basis
	var thin_x := h.x < h.z
	if h.y >= 0.8 and maxf(h.x, h.z) > minf(h.x, h.z) * 2.5:      # panels: like books on a shelf
		var thick := minf(h.x, h.z) + 0.1
		return Transform3D(turn * own, o + turn * (own * (Vector3.RIGHT if thin_x else Vector3.BACK) * (n - (many - 1) * 0.5) * thick - Vector3(0, p.half.y + 0.4, 0)))
	if h.y < 0.8:
		at.y = -0.5 - minf(n, 9) * (h.y + 0.04)
	else:
		var row := ceili(sqrt(many))
		var thin := minf(h.x, h.z)
		at = Vector3((n % row - (row - 1) * 0.5) * (thin + 0.12), -p.half.y - 0.4, (n / row - (row - 1) * 0.5) * (thin + 0.12))
	return Transform3D(turn * own, o + turn * at)

func _settle(l: Lift) -> void:
	for n in l.pieces.size():
		var p := l.pieces[n]
		if not _away.has(p):
			continue
		p.transform = l.home[n]
		s.put(p)
		_away.erase(p)
	scene.fx.puff(l.mid, 0.7, 4)
	if _sound <= 0.0:
		_sound = 2.2
		scene.sfx.play("concrete_break" if l.pour else "jackhammer", l.mid, -18.0, 1.3, 1.5)

## Wet concrete: the hose goes over the floor, and behind it the slab is there.
func _pour(l: Lift, was: float) -> void:
	var m := l.pieces.size()
	var n := mini(int(t * m), m - 1)
	var at: Vector3 = s.global_transform * l.home[n].origin
	var next: Vector3 = s.global_transform * l.home[mini(n + 1, m - 1)].origin
	var here := at.lerp(next, fposmod(t * m, 1.0)) + Vector3(0, 0.3, 0)
	for q in range(0, n + 1):
		var p := l.pieces[q]
		if not _away.has(p):
			continue
		p.visible = true
		var f := clampf((t * m - q) * 0.8, 0.12, 1.0)
		p.transform = Transform3D(l.home[q].basis * Basis.from_scale(Vector3(1, f, 1)), l.home[q].origin - Vector3(0, p.half.y * (1.0 - f), 0))
	if pump and is_instance_valid(pump.body) and pump.plant:
		var o := pump.body.global_transform.affine_inverse() * here
		if Vector2(o.x, o.z - pump.turret.position.z).length() < Plant.ARM * 3.6:
			_bucket.visible = false
			pump.plant.reach(pump.plant.get_meta("hose", o).lerp(o, 0.12))
			pump.plant.set_meta("hose", pump.plant.get_meta("hose", o).lerp(o, 0.12))
			return
	_bucket.visible = t < 0.96
	var g := _to_polar(here + Vector3(0, 2.4, 0))
	if was == 0.0:
		_from = _polar
	var f := smoothstep(0.0, 0.18, t)
	_polar = Vector3(_from.x + angle_difference(_from.x, g.x) * f, lerpf(_from.y, g.y, f), maxf(lerpf(_from.z, g.z, f), g.z))
	_place()

## Three of them are always where the next piece comes down.
func _men(l: Lift, k: float) -> void:
	_sound -= k
	var size := b.size() * 0.5 - Vector3(0.7, 0, 0.7)
	for q in _crew.size():
		var m := _crew[q]
		var g := l.mid + Vector3(cos(q * 2.1 + i) * 1.7, 0, sin(q * 2.1 + i) * 1.7)
		var o := g - b.pos
		o.x = clampf(o.x, -size.x, size.x)
		o.z = clampf(o.z, -size.z, size.z)
		var floor_y := 0.0
		if l.level > 0:
			floor_y = minf(l.level, b.floors) * b.storey
		g = Vector3(b.pos.x + o.x, floor_y + 0.02, b.pos.z + o.z)
		if absf(m.position.y - g.y) > 0.5:      # up the ladder
			m.position.y = move_toward(m.position.y, g.y, k * 3.0)
			continue
		var d := Vector3(g.x - m.position.x, 0, g.z - m.position.z)
		if d.length() > 0.15:
			m.position += d.limit_length(k * 1.8)
			m.rotation.y = lerp_angle(m.rotation.y, atan2(-d.x, -d.z), minf(k * 6.0, 1.0))
			m.position.y = g.y + absf(sin(scene.t * 9.0 + q)) * 0.05
			m.rotation.x = 0.0
		else:                    # hammering
			m.rotation.x = -0.12 + 0.16 * absf(sin(scene.t * 6.0 + q * 1.3))

func share() -> float:
	return float(i) / maxi(lifts.size(), 1)

## Somebody blew it up. What stands becomes an ordinary building with pieces missing; the crane comes down.
func struck() -> Structure:
	for p in _away:
		p.visible = false
	s.strip(_away)
	scene.buildings.adopt(b, s)
	var out := (_foot - b.pos)
	out.y = 0.0
	out = out.normalized()
	var mast: RigidBody3D = scene._body(9.0, false)
	scene._solid(mast, Vector3(1.2, _top - 0.6, 1.2), Vector3.ZERO)
	mast.position = _foot + Vector3(0, _top * 0.5 + 0.2, 0)
	for q in _mast.visible_instance_count:
		var m := MeshInstance3D.new()
		m.mesh = _mast.mesh
		m.position = Vector3(0, 0.2 + q * 3.0 - _top * 0.5, 0)
		if q * 3.0 < _top - 1.5:
			mast.add_child(m)
		else:
			m.free()
	mast.angular_velocity = Vector3(out.z, 0, -out.x) * 0.35
	var jib: RigidBody3D = scene._body(5.0, false)
	scene._solid(jib, Vector3(0.9, 0.9, _long), Vector3(0, 1.0, -_long * 0.5))
	scene._solid(jib, Vector3(1.2, 1.4, 2.4), Vector3(0, 0.5, 4.2))
	jib.global_transform = _jib.global_transform
	_jib.get_child(0).reparent(jib)
	jib.position.y += 0.6
	jib.angular_velocity = Vector3(randf_range(-0.4, 0.4), randf_range(-0.6, 0.6), randf_range(-0.4, 0.4))
	for q: RigidBody3D in [mast, jib]:
		q.reset_physics_interpolation()
	scene.response._out_of(_pile, b.pos, 3)      # the builders were quick
	return s

## Finished: the painted building takes over.
func finish() -> void:
	s.queue_free()
	scene.buildings.complete(b)
