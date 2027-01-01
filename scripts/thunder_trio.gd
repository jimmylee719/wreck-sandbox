class_name ThunderTrio
extends Titan
## The Thunder Trio: three brothers who share one cloud for a body, and cannot agree which way to go. One makes lightning, one
## wind and one hail. Their cloud lets them down into the town and fetches them again.

const WHO := [Color(1.0, 0.84, 0.22), Color(0.35, 0.80, 1.0), Color(0.80, 0.48, 1.0)]
var bolts := 0
var _bolts: Array = []           # [node, seconds]
var _due: Array = []             # [which head, where, when]

func _init() -> void:
	super()
	name_key = "Thunder Trio"
	arrives = "storm"
	leaves = "storm"
	omen = "A black cloud gathers over the town, and something in it is arguing"
	came = "A beast with three heads climbs down from a thundercloud at %s!"
	tone = 1.1
	most = 2800.0
	health = most
	skin = Color(0.72, 0.76, 0.86)
	glow = Color(1.0, 0.92, 0.40, 0.0)
	hip = 13.0
	bone = [8.4, 8.6]
	hips = [Vector3(-6.0, -1.0, -6.5), Vector3(6.0, -1.0, -6.5), Vector3(-5.8, -1.0, 7.5), Vector3(5.8, -1.0, 7.5)]
	feet = [Vector3(-7.8, 0, -7.5), Vector3(7.8, 0, -7.5), Vector3(-7.2, 0, 7.5), Vector3(7.2, 0, 7.5)]
	pace = 7.5
	rears = 0.20
	reach = 19.0
	nimble = 0.5

func build() -> void:
	var c := skin
	chest = piece(root, Vector3.ZERO, mesh_of("body", func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = 21
		for k in 34:             # billows
			var a := k * 2.4
			var z := lerpf(-10.0, 11.0, (k % 7) / 6.0)
			var r := 6.4 * sqrt(maxf(1.0 - pow(z / 14.0, 2), 0.1))
			var s := rng.randf_range(6.0, 9.0)
			var p := Vector3(cos(a) * r * 1.1, 1.5 + sin(a) * r * 0.85, z)
			boulder(st, Transform3D(Basis(), p), Vector3(s, s * 0.82, s), c.darkened(0.30).lerp(Color(0.97, 0.98, 1.0), clampf((p.y + 5.0) / 13.0, 0.0, 1.0)), 60 + k, 9)
		for k in 7:              # it flickers underneath
			boulder(st, Transform3D(Basis(), Vector3(sin(k * 2.0) * 3.5, -4.9, -9.0 + k * 3.0)), Vector3(3.6, 1.8, 3.6), glow, 100 + k, 7)
		), [[Vector3(17, 13, 26), Vector3(0, 1, 0)]], 9.0)
	for k in 3:
		var who: Color = WHO[k]
		var s := k - 1.0
		var skull := piece(root, Vector3(s * 11.0, 20.0, -16.0), mesh_of("head%d" % k, func(st: SurfaceTool):
			var b := who.darkened(0.12)
			loft(st, [[Vector3(0, 0, 3.6), 2.3, 2.2, b], [Vector3(0, 0.7, 0.5), 3.7, 3.1, b], [Vector3(0, 0.4, -3.0), 3.0, 2.2, b.lightened(0.05)], [Vector3(0, 0.0, -6.6), 2.5, 1.5, b.lightened(0.1)], [Vector3(0, -0.1, -8.2), 1.5, 0.9, b.lightened(0.14)]], 11)
			loft(st, [[Vector3(0, -1.9, -0.5), 2.4, 0.8, Color(0.96, 0.95, 0.92)], [Vector3(0, -2.3, -4.5), 2.1, 0.7, Color(0.96, 0.95, 0.92)], [Vector3(0, -2.0, -7.4), 1.3, 0.5, Color(0.96, 0.95, 0.92)]], 9)      # lower jaw
			loft(st, [[Vector3(0, -1.4, -1.0), 2.0, 0.5, Color(who, 0.0)], [Vector3(0, -1.4, -7.0), 1.5, 0.4, Color(who, 0.0)]], 8)
			for t: float in [-1.0, 1.0]:
				eye(st, Vector3(t * 2.5, 1.7, -2.3), Vector3(t * 0.55, 0.1, -0.9), 1.05, Color(who, 0.0))
				# horns like lightning
				var p := Vector3(t * 1.8, 2.6, 0.6)
				for q: Vector3 in [Vector3(t * 3.6, 5.6, 1.0), Vector3(t * 2.9, 6.0, 2.4), Vector3(t * 5.0, 10.0, 3.6)]:
					loft(st, [[p, 0.62, 0.62, Color(1.0, 0.96, 0.75)], [q, 0.40, 0.40, Color(1.0, 0.96, 0.75)]], 5)
					p = q
				for z in 4: spike(st, Vector3(t * (2.1 - z * 0.25), -0.9, -3.6 - z * 1.1), Vector3(t * (2.1 - z * 0.25), -2.0, -3.7 - z * 1.1), 0.55, Color.WHITE, 4)
			for j in 9: boulder(st, Transform3D(Basis(), Vector3(cos(j * 0.7) * 3.2, 0.2 + sin(j * 0.7) * 3.0, 2.8)), Vector3.ONE * 3.0, Color(0.95, 0.96, 1.0), 110 + j, 7)      # a collar of cloud
			), [[Vector3(6.5, 6.5, 11), Vector3(0, 0, -2)]], 4.0)
		neck(8, Vector3(s * 3.4, 4.5, -8.0), Vector3(s * 12.5, 21.0 + (3.5 if k == 1 else 0.0), -17.0 - (4.0 if k == 1 else 0.0)), func(st: SurfaceTool, i: int):
			var w := lerpf(3.3, 2.0, i / 7.0)
			loft(st, [[Vector3(0, 0, 2.1), w, w, who.darkened(0.16).lerp(c, 1.0 - i / 7.0)], [Vector3(0, 0, -2.1), w * 0.93, w * 0.93, who.darkened(0.12).lerp(c, 1.0 - i / 7.0)]], 10, Color(0.97, 0.97, 0.95))
			spike(st, Vector3(0, w * 0.8, 0.5), Vector3(0, w * 1.9, 1.8), w * 0.5, Color(1.0, 0.96, 0.75), 4), skull)
		if k == 1: head = skull
	for i in 4:
		leg(mesh_of("thigh", func(st: SurfaceTool):
			loft(st, [[Vector3(0, 1.0, 0), 3.4, 3.8, c.darkened(0.1)], [Vector3(0, -8.4, 0), 2.3, 2.4, c.darkened(0.16)]], 9)
			for k in 6: boulder(st, Transform3D(Basis(), Vector3(cos(k * 1.9) * 2.4, 0.5 - k * 0.9, sin(k * 1.9) * 2.6)), Vector3.ONE * 4.4, Color(0.90, 0.92, 0.97).darkened(0.05 * k), 130 + k, 8)),
			mesh_of("shin", func(st: SurfaceTool):
				loft(st, [[Vector3(0, 0.8, 0), 2.4, 2.5, c.darkened(0.16)], [Vector3(0, -5, 0), 2.1, 2.3, c.darkened(0.2)], [Vector3(0, -8.0, -0.3), 3.2, 3.6, c.darkened(0.24)]], 9)
				for k in 5: boulder(st, Transform3D(Basis(), Vector3(cos(k * 1.257) * 2.3, -6.0, sin(k * 1.257) * 2.3)), Vector3.ONE * 2.8, Color(0.93, 0.95, 1.0), 140 + k, 7)
				for k in 3: spike(st, Vector3((k - 1) * 1.7, -7.8, -3.0), Vector3((k - 1) * 2.1, -8.6, -6.4), 1.4, Color(1.0, 0.96, 0.75), 5)))
	tail(root, Vector3(0, 1.0, 12.0), 8, 4.2, 6.5, 2.0, func(st: SurfaceTool, i: int, w: float):
		if i < 7:
			for k in 4: boulder(st, Transform3D(Basis(), Vector3(cos(k * 1.57) * w * 0.2, sin(k * 1.57) * w * 0.2, (k - 1.5) * 1.3)), Vector3(w, w * 0.9, w) * 0.95, Color(0.95, 0.96, 1.0).darkened(0.04 * i), 150 + i * 4 + k, 8)
		else:                    # the tip is a flash
			var p := Vector3(0, 0, -2)
			for q: Vector3 in [Vector3(2.0, 0, 2.0), Vector3(-1.4, 0, 2.8), Vector3(0.6, 0, 9.0)]:
				loft(st, [[p, 1.1, 0.6, glow], [q, 0.7 if q.z < 8.0 else 0.1, 0.4, glow]], 5)
				p = q)

func move(_dt: float) -> void:
	chest.scale = Vector3.ONE * (1.0 + 0.012 * sin(age * 2.0))

func crown() -> Vector3:
	return head.global_position + Vector3(0, 9.0, 0)

func busy() -> bool:
	return not _due.is_empty()

## One after the other, each at something else.
func special(to: Vector3) -> void:
	roar(1.2)
	for k in 3:
		var p := to + Vector3((k - 1) * 20.0, 0, 0).rotated(Vector3.UP, yaw) + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
		if k == 1 and _goal: p = Vector3(_goal.pos.x, 0, _goal.pos.z)
		p = scene.arsenal.surface(p)
		scene.buildings.prepare(p, 4.0)
		_due.append([k, p, age + 0.7 + k * 0.5])

func live(dt: float) -> void:
	super(dt)
	for q in _due.duplicate():
		if age >= q[2]:
			_due.erase(q)
			if state == HUNT: _flash(q[0], q[1])
	for i in range(_bolts.size() - 1, -1, -1):
		_bolts[i][1] -= dt
		_bolts[i][0].visible = fmod(_bolts[i][1], 0.09) > 0.03
		if _bolts[i][1] <= 0.0:
			_bolts[i][0].queue_free()
			_bolts.remove_at(i)

## Lightning, a gust or a shower of ice, out of the mouth of brother `k`.
func _flash(k: int, p: Vector3) -> void:
	bolts += 1
	var from: Vector3 = (necks[k][1] as Node3D).global_transform * Vector3(0, -1.4, -8.0)
	_bolts.append([Bolt.draw_(self, from, p, WHO[k]), 0.4])
	scene.sfx.play("spark_zap", p, 6.0, 0.6, 0.05)
	scene.sfx.play("explosion", p, 0.0, 1.5, 0.05)
	scene.add_trauma(0.25 * near())
	match k:
		0:
			smash(p + Vector3(0, 1, 0), 4.0, 0.8)
			scene.burn(p, 5.0, 2)
		1:
			scene.trifles.gust(p - (p - from).normalized() * Vector3(1, 0, 1) * 8.0, (p - from) * Vector3(1, 0, 1), 20.0, 13.0)
		2:
			scene.trifles.hail(p, 14)
