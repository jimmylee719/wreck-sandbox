class_name Opening
extends Node3D
## The first five minutes (D03): the player drops a bomb, finds the metro under the street, sees the whole town come to help, and
## then the city is theirs. Escape skips it. It teaches by letting one do it; nothing is locked while it runs.

enum { SWOOP, BOMB, BANG, DEEP, LOOK, HELP, MEND, HERE, OFF }

var scene: Node3D
var step := OFF
var age := 0.0
var _mark: Missions.Goal
var _hole := Vector3.ZERO
var _tries := 0
var _follow: Squad.Unit

func begin(s: Node3D) -> void:
	scene = s
	scene.menu.visible = false
	scene.arsenal.fired.connect(_fired)
	scene.terrain.carved.connect(func(c: Vector3, _r: float): _hole = c)
	scene.city.hour = 9.0
	scene.target = Vector3(0, 0, 8)
	scene.dist = 330.0
	scene.pitch = deg_to_rad(-26.0)
	scene.yaw = deg_to_rad(70.0)
	_go(SWOOP)

func _go(n: int) -> void:
	if step == LOOK: scene.look_below(0)
	step = n
	age = 0.0
	if _mark: _mark.queue_free()
	_mark = null
	var skip := Lang.t("Esc: skip")
	match step:
		SWOOP: scene.front.say(Lang.t("Good morning! This city is yours."), skip)
		BOMB:
			scene.weapon = Arsenal.BIG
			scene.menu.choose(Arsenal.BIG)
			_point(Vector3(1.0, 0.3, 26.0))
			scene.front.say(Lang.t("Click the street: drop a bomb!") if not scene.pad else Lang.t("Aim at the street and press A: drop a bomb!"), skip)
		BANG: scene.front.say(Lang.t("BOOM! Look at the pipes and cables down there."), skip)
		DEEP:
			scene.weapon = Arsenal.BUNKER
			scene.menu.choose(Arsenal.BUNKER)
			_point(Vector3(_hole.x, 0.3, _hole.z))
			scene.front.say(Lang.t("Something rumbles even deeper. Again, with the bunker buster!") if _tries == 0 else Lang.t("Nearly there. Once more into the same hole!"), skip)
		LOOK: scene.front.say(Lang.t("The metro! It really runs under the whole city."), skip)
		HELP: scene.front.say(Lang.t("Here they come: fire engines, ambulances, police."), skip)
		MEND: scene.front.say(Lang.t("Nobody is left behind. Later the builders come and mend it all."), skip)
		HERE:
			scene.menu.visible = not scene._clean
			scene.front.say(Lang.t("Now it is your turn! P: walk around as the kid. Esc: missions and settings."))
		OFF:
			scene.front.say("")
			scene.menu.visible = not scene._clean
			Profile.seen_opening = true
			Profile.save()
			queue_free()

func skip() -> void:
	if step != OFF: _go(OFF)

func _point(p: Vector3) -> void:
	_mark = Missions.Goal.new(4.0, Color(1.0, 0.80, 0.18, 0.9))
	add_child(_mark)
	_mark.position = p

func _fired(_w: int) -> void:
	if step == BOMB: _go(BANG)
	elif step == DEEP:
		_tries += 1
		age = -4.0               # give it time to go off
		if _mark: _mark.visible = false

## The eye goes to a place by itself, softly.
func _glide(to: Vector3, d: float, down: float, turn: float, dt: float, quick := 0.9) -> void:
	var far := Vector2(scene.target.x - to.x, scene.target.z - to.z).length()
	if far > 45.0:               # over the roofs, not through the houses: up first, then across
		scene.dist = move_toward(scene.dist, 130.0, 150.0 * dt)
		scene.pitch = move_toward(scene.pitch, deg_to_rad(-72.0), 1.2 * dt)
		if scene.dist < 85.0: return
		d = 130.0
		down = -72.0
	var w := 1.0 - exp(-quick * dt)
	scene.target.x = lerpf(scene.target.x, to.x, w)
	scene.target.z = lerpf(scene.target.z, to.z, w)
	scene.dist = lerpf(scene.dist, d, w)
	scene.pitch = lerpf(scene.pitch, deg_to_rad(down), w)
	scene.yaw = lerp_angle(scene.yaw, deg_to_rad(turn), w)

func _process(dt: float) -> void:
	if step == OFF or scene.front.busy(): return
	var real := dt / maxf(Engine.time_scale, 0.0001)
	age += real
	match step:
		SWOOP:
			_glide(Vector3(0, 0, 24), 52.0, -38.0, 14.0, real, 0.75)
			if age > 6.0: _go(BOMB)
		BANG:
			if age > 1.5: _glide(_hole, 34.0, -52.0, 14.0, real)
			if age > 6.5 and scene.quiet(): _go(LOOK if scene.metro.breached else DEEP)
		DEEP:
			if scene.metro.breached: _go(LOOK)
			elif age > -0.1 and age < 0.5 and _tries > 0 and _mark and not _mark.visible: _go(DEEP)
		LOOK:
			if age > 2.6 and scene.metro.peel == 0: scene.look_below(3)      # the street comes off: there are the platforms and the trains
			if age < 2.6: _glide(_hole, 26.0, -66.0, 30.0, real)
			else: _glide(Vector3(0, 0, -2), 46.0, -47.0, 5.0, real, 1.4)      # along the street: no house in the way
			if age > 11.0: _go(HELP)
		HELP:
			if _follow == null or not is_instance_valid(_follow.body):
				for u: Squad.Unit in scene.response.squad.units:
					if u.kind in ["fire", "ladder", "ambulance"] and u.state != Squad.HOME: _follow = u
			if _follow and is_instance_valid(_follow.body): _glide(_follow.body.global_position, 34.0, -48.0, rad_to_deg(_follow.body.global_rotation.y), real, 1.6)      # behind it, over the street
			if age > 15.0: _go(MEND)
		MEND:
			_glide(_hole, 40.0, -54.0, 6.0, real, 1.4)
			if age > 8.0: _go(HERE)
		HERE:
			if age > 9.0: _go(OFF)
