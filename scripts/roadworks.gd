class_name Roadworks
extends Node3D
## A street is made new the way it is really done (C35): the dozer pushes earth into the hole, the roller presses the broken
## stone, the paver lays hot asphalt strip by strip, the roller follows, and at last the lines are painted.

const WIDE := 3.0                # of one strip
const MOST := 14
const SCREED := 2.75             # so far behind the middle of the paver the asphalt comes out
const LAY := 2.3                 # metres a second
const PRESS := 3.6
const WALK := 4.5                # when it only goes somewhere

class Patch:
	var axis := Vector3.RIGHT    # the strips run this way
	var side := Vector3.BACK
	var from := Vector3.ZERO     # where along = 0 and across = 0
	var lo: Array[float] = []    # each strip: where it begins and ends
	var hi: Array[float] = []
	var across: Array[float] = []
	var pressed := PackedFloat32Array()
	var paved := PackedFloat32Array()
	var rolled := PackedFloat32Array()
	var painted := -1000.0
	var node: MeshInstance3D
	var mat: ShaderMaterial
	var press := 0               # the strip each machine is at
	var lay := 0
	var roll := 0
	var way := {}                # machine -> what it is doing
	var stuck := {}
	var a := 0.0                 # the whole length
	var b := 0.0
	func at(along: float, k: int) -> Vector3:
		return from + axis * along + side * across[k]
	func show() -> void:
		mat.set_shader_parameter("pressed", pressed)
		mat.set_shader_parameter("paved", paved)
		mat.set_shader_parameter("rolled", rolled)
		mat.set_shader_parameter("painted", painted)

var repair: Repair
var laid := 0.0                  # metres of asphalt so far

## The street round the holes, cut into strips; null where there is no street.
func open(holes: Array) -> Patch:
	var cells := {}
	var ways := [0, 0]
	for h in holes:
		var r: float = h[1] * 1.45 + 2.0
		for i in range(floori(h[0].x - r), ceili(h[0].x + r)):
			for k in range(floori(h[0].z - r), ceili(h[0].z + r)):
				var p := Vector3(i + 0.5, 0, k + 0.5)
				if Vector2(p.x - h[0].x, p.z - h[0].z).length() < r and City.in_streets(p.x, p.z) and City.ground_kind(p) == 0:
					cells[Vector2i(i, k)] = true
					var q := (p - City.crossing_at(p)).abs()
					ways[0 if q.z < City.CURB else 1] += 1
	if cells.size() < 12:
		return null
	var p := Patch.new()
	if ways[1] > ways[0]:
		p.axis = Vector3.BACK
		p.side = Vector3.RIGHT
	var keys := cells.keys()
	var least := INF
	for c: Vector2i in keys:
		least = minf(least, c.x if p.side.x > 0.5 else c.y)
	p.from = p.side * least
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c: Vector2i in keys:
		var u: float = c.x if p.axis.x > 0.5 else c.y
		var v: float = (c.x if p.side.x > 0.5 else c.y) - least
		var k := mini(int(v / WIDE), MOST - 1)
		while p.lo.size() <= k:
			p.lo.append(INF)
			p.hi.append(-INF)
			p.across.append((p.lo.size() - 0.5) * WIDE)
		p.lo[k] = minf(p.lo[k], u)
		p.hi[k] = maxf(p.hi[k], u + 1.0)
		for t: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u + (t.x if p.axis.x > 0.5 else t.y), k))
			st.add_vertex(Vector3(c.x + t.x, 0.03, c.y + t.y))
	for k in range(p.lo.size() - 1, -1, -1):      # no strip without cells
		if p.lo[k] == INF:
			p.lo[k] = 0.0
			p.hi[k] = 0.0
	p.a = p.lo.min()
	p.b = p.hi.max()
	for k in MOST:
		var x := p.lo[k] if k < p.lo.size() else 0.0
		p.pressed.append(x - 1.0)
		p.paved.append(x - 1.0)
		p.rolled.append(x - 1.0)
	p.mat = ShaderMaterial.new()
	p.mat.shader = load("res://scripts/patch.gdshader")
	p.node = MeshInstance3D.new()
	p.node.mesh = st.commit()
	p.node.material_override = p.mat
	p.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p.node)
	p.show()
	return p

func close(p: Patch) -> void:
	p.node.queue_free()

# ---------------------------------------------------------------- driving about

## Nothing in the way on the straight line from `a` to `b`? `ground`: and firm ground all along.
func _clear(a: Vector3, b: Vector3, ground := false) -> bool:
	var n := maxi(ceili(a.distance_to(b) / 1.5), 1)
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		if City.building_at(p.x, p.z, 1.5) != null or ground and not repair._firm(p):
			return false
	return true

## Where to go first when a house stands between: round by the street.
func _round(a: Vector3, b: Vector3, been: Array[Vector3] = []) -> Vector3:
	if _clear(a, b):
		return b
	var x := City.crossing_at(a)
	var y := City.crossing_at(b)
	var best := b
	var least := INF
	for q: Vector3 in [x, y, Vector3(x.x, 0, a.z), Vector3(a.x, 0, x.z), Vector3(y.x, 0, b.z), Vector3(b.x, 0, y.z), Vector3(a.x, 0, b.z), Vector3(b.x, 0, a.z)]:
		var far := a.distance_to(q)
		if far < 0.3 or not _clear(a, q) or been.any(func(o): return o.distance_to(q) < 0.6):
			continue
		far += q.distance_to(b) + (0.0 if _clear(q, b) else 60.0)
		if far < least:
			least = far
			best = q
	return best

## The same for somebody on the way: it goes on to the corner it has chosen, and not back to one it has been at.
## Choosing anew at every step it would turn round for ever between two that are equally far.
func _corner(u: Squad.Unit, a: Vector3, b: Vector3) -> Vector3:
	if u.goal.distance_to(b) > 2.0:
		u.been.clear()
		u.corner = Vector3.INF
	u.goal = b
	if _clear(a, b):
		u.corner = Vector3.INF
		return b
	if u.corner != Vector3.INF:
		if a.distance_to(u.corner) < 0.3:
			u.been.append(u.corner)
			if u.been.size() > 3: u.been.pop_front()
		elif _clear(a, u.corner):
			return u.corner
	u.corner = _round(a, b, u.been)
	if u.corner == b:            # no way that it has not been: once more from the beginning
		u.been.clear()
		u.corner = _round(a, b)
	return u.corner

## Which way it can go that wants to go along `d`: straight on, round whoever stands there, or not at all. Whoever is in the
## way and can move makes room.
func way(u: Squad.Unit, d: Vector3, k: float, to := Vector3.INF) -> Vector3:
	u.look_at -= k
	if u.bend_for > 0.0:
		u.bend_for -= k
		if repair._alone(u, u.pos + u.bend * 0.6) and _open(u, u.bend):
			return u.bend
		u.bend_for = 0.0
	if repair._alone(u, u.pos + d * 0.35) and not _wall(u, d):
		u.stuck = maxf(u.stuck - k * 0.5, 0.0)
		return d
	u.stuck += k
	if u.stuck > 1.0 and u.look_at <= 0.0 and to != Vector3.INF:
		u.look_at = 3.0
		u.detour = find(u, to)
		if not u.detour.is_empty(): return Vector3.ZERO
	if u.stuck > 1.0 and u.give <= 0.0:
		for o in repair.response.squad.units:
			if o != u and o.give <= 0.0 and o.state == Squad.STAND and not o.trail.is_empty() and o.pos.distance_to(u.pos) < u.half + o.half + 3.0 and (o.pos - u.pos).dot(d) > -1.0:
				o.give = 4.0
				o.give_to = u.pos + d * 2.0
	if u.stuck > 2.0:
		for a: float in [0.7, -0.7, 1.3, -1.3, 2.0, -2.0]:
			var q := d.rotated(Vector3.UP, a if u.id % 2 else -a)
			if repair._alone(u, u.pos + q * 1.2) and _open(u, q):
				u.bend = q
				u.bend_for = 1.6
				return q
	return Vector3.ZERO

## Would it go into a house that way? Never, whatever it is told.
func _wall(u: Squad.Unit, d: Vector3) -> bool:
	var q := u.pos + d * 0.5
	return City.building_at(q.x, q.z, 1.0 if City.building_at(u.pos.x, u.pos.z, 1.0) == null else 0.4) != null

func _open(u: Squad.Unit, q: Vector3) -> bool:
	var p := u.pos + q * (u.half + 0.6)
	var near := u.pos + q * 1.0      # its middle too, not only its nose: a corner of a house fits between the two
	if City.building_at(near.x, near.z, 1.3 if City.building_at(u.pos.x, u.pos.z, 1.3) == null else 0.6) != null: return false
	return repair._firm(near) and City.building_at(p.x, p.z, 1.3) == null and not Railway.blocked(p.x, p.z, 1.2)

## Round whoever stands there, all the way to `to`: the whole path is thought out first (A* over cells of a metre). Trying a few
## metres to one side and then straight on again, it came back to the same parked car for ever.
func find(u: Squad.Unit, to: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var from := Vector3(u.pos.x, 0, u.pos.z)
	to.y = 0.0
	var others := repair.response.squad.units.filter(func(o): return o != u and o.state == Squad.STAND and o.pos.distance_to(from) < 60.0)
	var known := {}
	var goal := Vector2i(roundi(to.x - from.x), roundi(to.z - from.z))
	var cost := {Vector2i.ZERO: 0.0}
	var back := {}
	var done := {}
	var open := [[Vector2(goal).length(), Vector2i.ZERO]]      # kept in order, the best last
	var end := Vector2i(9999, 0)
	var near := Vector2i.ZERO    # as close as it gets, when somebody stands at the very place
	while not open.is_empty() and done.size() < 1400:
		var c: Vector2i = open.pop_back()[1]
		if done.has(c): continue
		done[c] = true
		if (c - goal).length_squared() < (near - goal).length_squared(): near = c
		if (c - goal).length_squared() <= 2:
			end = c
			break
		for w: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var q := c + w
			if done.has(q) or absi(q.x) > 50 or absi(q.y) > 50: continue
			if not known.has(q): known[q] = _dear(u, from + Vector3(q.x, 0, q.y), from, others)
			if known[q] < 0.0: continue
			var g: float = cost[c] + Vector2(w).length() * (1.0 + known[q])
			if g < cost.get(q, INF):
				cost[q] = g
				back[q] = c
				var f := g + Vector2(goal - q).length()
				open.insert(open.bsearch_custom([f, q], func(x, y): return x[0] > y[0]), [f, q])
	if end.x == 9999:
		if Vector2(goal).length() - Vector2(near - goal).length() < 3.0: return out
		end = near
	var all: Array[Vector3] = []
	while end != Vector2i.ZERO:
		all.push_front(from + Vector3(end.x, 0, end.y))
		end = back[end]
	var at := from               # only the corners of it
	var i := 0
	while i < all.size():
		var k := i
		while k + 1 < all.size() and _open_line(u, at, all[k + 1], from, others): k += 1
		out.append(all[k])
		at = all[k]
		i = k + 1
	return out

func _open_line(u: Squad.Unit, a: Vector3, b: Vector3, from: Vector3, others: Array) -> bool:
	var n := maxi(ceili(a.distance_to(b)), 1)
	for i in range(1, n + 1):
		var c := _dear(u, a.lerp(b, float(i) / n), from, others)
		if c < 0.0 or c > 1.0: return false
	return true

## How dear this place is for it: -1 where it cannot be, more where it is narrow.
func _dear(u: Squad.Unit, p: Vector3, from: Vector3, others: Array) -> float:
	var least := INF
	for o: Squad.Unit in others:
		var d := _gap(o, p)
		if d < 2.1 and d <= _gap(o, from) + 0.05: least = minf(least, d)      # away from it is always allowed
	if least < 2.1: return -1.0
	if City.building_at(p.x, p.z, 1.4 if City.building_at(from.x, from.z, 1.4) == null else 0.6) != null or Railway.blocked(p.x, p.z, 1.4) or not repair._firm(p): return -1.0
	least = INF
	for o: Squad.Unit in others: least = minf(least, _gap(o, p))
	return clampf(u.half + 1.6 - least, 0.0, 3.0) * 0.8

static func _gap(o: Squad.Unit, p: Vector3) -> float:
	var off := p - o.pos
	return Vector2(maxf(absf(off.dot(o.dir)) - o.half, 0.0), maxf(absf(off.dot(Squad.right(o.dir))) - 1.15, 0.0)).length()

## Out of somebody's way.
func step_aside(u: Squad.Unit, k: float) -> void:
	u.give -= k
	var off := (u.pos - u.give_to) * Vector3(1, 0, 1)
	if off.length() > u.half + 8.0:
		u.give = 0.0
		return
	var d := off.normalized() if off.length() > 0.1 else u.dir
	for a: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8]:
		var q := d.rotated(Vector3.UP, a)
		if repair._alone(u, u.pos + q * 0.6) and _open(u, q):
			if u.trail.is_empty() or u.trail[-1].distance_to(u.pos) > 2.5:
				u.trail.append(u.pos)
			repair.veer(u, q if q.dot(u.dir) > 0.0 else -q, k * 1.2)
			u.pos += q * 2.6 * k
			u.pos.y = 0.0
			break
	repair.response.squad._move(u)

## Goes towards `to`; `face`: which way it looks while it does (then it may go backwards). True when it is there.
func drive(u: Squad.Unit, to: Vector3, k: float, v: float, face := Vector3.ZERO, keep := 5.0) -> bool:
	if u.give > 0.0:             # repair.gd moves it just now
		return false
	var end := to
	to = _corner(u, Vector3(u.pos.x, 0, u.pos.z), Vector3(to.x, 0, to.z))
	if u.detour.size():
		if u.goal_was.distance_to(end) > 2.0: u.detour.clear()       # it is wanted somewhere else now
		elif u.pos.distance_to(u.detour[0]) < 0.5: u.detour.pop_front()
		if u.detour.size(): to = u.detour[0]
	u.goal_was = end
	if u.detour.is_empty() and u.look_at <= 0.0 and to.distance_to(Vector3(end.x, 0, end.z)) < 0.1 and u.pos.distance_to(to) > 2.0 and not _clear(Vector3(u.pos.x, 0, u.pos.z), to):
		u.look_at = 3.0          # no corner leads round this house: not straight through it
		u.detour = find(u, end)
		if u.detour.size(): to = u.detour[0]
	if to.distance_to(Vector3(end.x, 0, end.z)) > 0.1:
		face = Vector3.ZERO
	var d := to - u.pos
	d.y = 0.0
	var far := d.length()
	if u.trail.is_empty() or u.trail[-1].distance_to(u.pos) > 2.5:
		u.trail.append(u.pos)
	if far < 0.12:
		if face != Vector3.ZERO and u.dir.dot(face) < 0.999:
			repair.veer(u, face, k * 1.4)
			repair.response.squad._move(u)
			return false
		return to.distance_to(Vector3(end.x, 0, end.z)) < 0.1
	d /= far
	var look := d
	if face != Vector3.ZERO and (far < 7.0 or absf(d.dot(face)) > 0.9):
		look = face
	elif d.dot(u.dir) < -0.75 and far < 14.0:      # rather backwards than all the way round
		look = -d
	repair.veer(u, look, k * 1.4)
	u.dir.y = 0.0
	var step := minf(v * k, far) * (1.0 if absf(u.dir.dot(d)) > 0.55 or face != Vector3.ZERO else 0.25)
	d = way(u, d, k, end)
	if d == Vector3.ZERO:
		repair.response.squad._move(u)
		return false
	u.pos += d * step
	u.pos.y = 0.0
	repair.response.squad._move(u)
	return false

# ---------------------------------------------------------------- earth

## The dozer goes up to the edge with a heap in front of it, tips it in, goes back and comes again a little further round.
func push(u: Squad.Unit, h: Array, j: Dictionary, k: float) -> void:
	var c := Vector3(h[0].x, 0, h[0].z)
	if not j.has("round"):
		var ends := []           # from the end of the street it is at, not once round the block
		for way: Vector3 in Squad.WAYS:
			var p: Vector3 = c + way * (h[1] * 1.15 + u.half + 7.0)
			if City.ground_kind(p) == 0:
				ends.append([Vector2(p.x - u.pos.x, p.z - u.pos.z).length(), atan2(way.z, way.x)])
		ends.sort_custom(func(x, y): return x[0] < y[0])
		j.ends = ends.map(func(e): return e[1])
		if ends.is_empty():
			j.ends = [atan2(u.pos.z - c.z, u.pos.x - c.x)]
		j.round = j.ends[0]
		j.done = 0
		j.late = 0.0
		j.base = j.round
		j.push = 0
		j.turn = 0
	var edge: float = h[1] * 1.15 + u.half + 1.5
	var out := Vector3(cos(j.round), 0, sin(j.round))
	var heap: Node3D = u.plant.parts.heap
	match j.push:
		0:                       # to where the earth lies
			j.up = move_toward(j.get("up", 1.0), 1.0, k * 2.0)
			var spot := c + out * (edge + 5.5)
			j.late += k
			if j.late > 30.0 or not _free(u, spot) or drive(u, spot, k, WALK, -out):
				j.push = 1 if j.late <= 30.0 and _free(u, spot) else 3
				j.late = 0.0
				heap.visible = j.push == 1
				heap.scale = Vector3(1, 0.3, 1)
		1:
			j.up = move_toward(j.up, 0.0, k * 2.5)
			heap.scale.y = move_toward(heap.scale.y, 1.0, k * 0.8)
			if j.up < 0.05 and (not repair._firm(u.pos - out * 1.2) or drive(u, c + out * edge, k, 2.4, -out)):
				j.push = 2
				j.tips = j.get("tips", 0) + 1
				heap.visible = false
				repair.scene.fx.puff(u.pos - out * (u.half + 1.2), 1.6, 8)
				repair.scene.sfx.play("debris_fall", u.pos, -8.0, 0.8, 0.3)
		2:
			j.up = move_toward(j.up, 1.0, k * 2.0)
			if drive(u, c + out * (edge + 5.5), k, 3.4, -out):
				j.push = 3
		3:
			j.turn += 1              # a little to the left, a little to the right, further and further
			j.round = j.base + (0.22 * ((j.turn + 1) / 2) * (1 if j.turn % 2 else -1) if j.turn < 5 else 0.0)
			if j.turn >= 5:
				j.turn = 0
				if j.get("tips", 0) == j.done:      # somebody stands everywhere on this side: to the other one
					j.ends.push_back(j.ends.pop_front())
					j.base = j.ends[0]
					j.round = j.base
				j.done = j.get("tips", 0)
			j.push = 0
	u.plant.blade(j.get("up", 1.0))

func _free(u: Squad.Unit, p: Vector3) -> bool:
	var here := Vector3(u.pos.x, 0, u.pos.z)
	var via := _round(here, p)
	return City.building_at(p.x, p.z, 2.2) == null and not Railway.blocked(p.x, p.z, 1.6) and repair._firm(p) and _clear(here if via == p else via, p, true)

# ---------------------------------------------------------------- the surface

## True when the whole patch is a street again. A machine that did not get through is replaced by the workers' hands.
func pave(p: Patch, roller: Squad.Unit, paver: Squad.Unit, marker: Squad.Unit, k: float) -> bool:
	var n := p.lo.size()
	# 1 the stone
	if p.press < n:
		if p.hi[p.press] - p.lo[p.press] < 0.5:
			p.press += 1
			return false
		if _run(p, roller, "press", p.press, p.pressed, PRESS, 0.0, k):
			p.press += 1
	# 2 asphalt, one strip behind it
	if p.lay < n and p.press > p.lay:
		if p.hi[p.lay] - p.lo[p.lay] < 0.5:
			p.lay += 1
		else:
			var before := p.paved[p.lay]
			if _run(p, paver, "lay", p.lay, p.paved, LAY, SCREED, k):
				p.lay += 1
			else:
				laid += maxf(p.paved[p.lay] - before, 0.0)
	if paver and paver.plant.steam:
		paver.plant.steam.emitting = p.lay < n and p.way.get("lay", 0) == 1
	# 3 and rolled while it is hot
	if p.press >= n and p.roll < n and p.lay > p.roll:
		if p.hi[p.roll] - p.lo[p.roll] < 0.5 or _run(p, roller, "roll", p.roll, p.rolled, PRESS, 0.0, k):
			p.roll += 1
	# 4 the lines
	if p.roll >= n:
		var mid := (n - 1) / 2
		if p.painted < -900.0:
			p.painted = p.a - 1.0
		p.way.mark_t = p.way.get("mark_t", 0.0) + k
		if marker and marker.stuck < 25.0 and p.way.mark_t < 120.0:
			var start := p.from + p.axis * (p.a - 2.0) + p.side * (n * WIDE * 0.5)
			if p.way.get("mark", 0) == 0:
				if drive(marker, start, k, WALK, p.axis):
					p.way.mark = 1
			else:
				drive(marker, start + p.axis * (p.b - p.a + 4.5), k, 3.2, p.axis)
				p.painted = maxf(p.painted, (marker.pos - p.from).dot(p.axis))
		else:
			p.painted += k * 3.2
		p.show()
		return p.painted > p.b + 0.5 or mid < 0
	p.show()
	return false

## One machine along one strip: to its beginning, then slowly over it. `behind`: where on it the work comes out.
func _run(p: Patch, u: Squad.Unit, what: String, s: int, made: PackedFloat32Array, v: float, behind: float, k: float) -> bool:
	var late: float = p.way.get(what + "_t", 0.0) + k
	p.way[what + "_t"] = late
	if u == null or u.stuck > 25.0 or late > 90.0:      # none, or it cannot get there: the workers do it by hand
		made[s] = minf(made[s] + v * k * 0.7, p.hi[s] + 1.0)
		if made[s] < p.hi[s] + 1.0:
			return false
		p.way[what] = 0
		p.way[what + "_t"] = 0.0
		return true
	var begin := p.at(p.lo[s] + behind - 0.4, s)
	var end := p.at(p.hi[s] + behind + 0.6, s)
	if p.way.get(what, 0) == 0:
		if drive(u, begin, k, WALK, p.axis):
			p.way[what] = 1
			made[s] = p.lo[s] - 0.5
			repair.scene.sfx.play("jackhammer", u.pos, -14.0, 0.5, 2.0)
	else:
		if drive(u, end, k, v, p.axis):
			p.way[what] = 0
			p.way[what + "_t"] = 0.0
			made[s] = p.hi[s] + 1.0
			return true
		made[s] = clampf((u.pos - p.from).dot(p.axis) - behind, made[s], p.hi[s] + 1.0)      # going round somebody it may get past the end
	return false
