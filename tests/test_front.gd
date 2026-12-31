extends SceneTree
## Menus, opening, automatic saving (D01, D03, D04). part 1: every page with a gamepad alone; part 2: the opening and what is kept.
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_front.gd -- --part=1
var fails := 0
var c: Node

func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok: fails += 1

func frames(n: int) -> void:
	for i in n: await process_frame

func _initialize() -> void:
	create_timer(420.0, true, false, true).timeout.connect(func():
		print("FAIL  timed out")
		quit(99))
	Saves.dir = "user://test_front/"
	Profile.file = "user://test_front.cfg"
	for f in DirAccess.get_files_at(Saves.dir): DirAccess.remove_absolute(Saves.dir + f)
	for f in [Profile.file, Profile.file + ".old"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(f)
	Saves.fresh = false
	Saves.on = true
	Profile._read = true
	if "--part=2" in OS.get_cmdline_user_args(): await opening()
	else: await pages()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)

func scene_() -> void:
	change_scene_to_file("res://crossing.tscn")
	await process_frame
	await here()

func here() -> void:             # the scene that comes after the one we know
	while current_scene == null or current_scene == c or not current_scene.is_node_ready(): await process_frame
	c = current_scene
	await frames(8)

func pad(b: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = down
		e.pressure = 1.0 if down else 0.0
		root.push_input(e)
		await frames(2)

func focus() -> String:
	var f := root.gui_get_focus_owner()
	return "" if f == null else (f.text if f is Button else f.get_class())

func pages() -> void:
	Profile.seen_opening = true
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS      # without a screen the window is tiny
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(1280, 720)
	await scene_()
	var f: Front = c.front
	check("it starts with the title", f.title and f.busy() and not c.menu.visible and not paused)
	check("something has the focus", focus() != "", focus())
	await pad(JOY_BUTTON_A)
	check("A begins the game", not f.busy() and c.menu.visible)
	await pad(JOY_BUTTON_START)
	check("Start stops it", f.busy() and paused and focus() != "", focus())
	await pad(JOY_BUTTON_B)
	check("B goes on", not f.busy() and not paused)
	for q in [["pause", f._pause_page], ["missions", f._missions_page], ["clothes", f._wear_page], ["cities", f._cities_page], ["settings", f._settings_page], ["camera", Share.page.bind(f, Share.CAMERA)], ["replay", Share.page.bind(f, Share.REPLAY)], ["town", Builder.page.bind(f)]]:
		f.push(f._pause_page)
		if q[0] != "pause": f.push(q[1])
		await frames(3)
		var at := focus()
		var all: Array = f._pages[-1][0].find_children("*", "Control", true, false).filter(func(k): return k.focus_mode == Control.FOCUS_ALL and k.is_visible_in_tree() and not (k is Button and k.disabled))
		var seen := {}
		var todo := [root.gui_get_focus_owner()]
		while not todo.is_empty():   # every button can be reached with the pad
			var k: Control = todo.pop_back()
			if k == null or seen.has(k): continue
			seen[k] = true
			for side in 4: todo.append(k.find_valid_focus_neighbor(side))
		check("%s: every button can be reached" % q[0], root.gui_get_focus_owner() != null and all.all(func(k): return seen.has(k)), "%d of %d, first: %s" % [all.filter(func(k): return seen.has(k)).size(), all.size(), at if all.all(func(k): return seen.has(k)) else str(all.filter(func(k): return not seen.has(k)).map(func(k): return k.text if k is Button else k.name))])
		var size_: Vector2 = f._root.size
		check("%s: nothing sticks out" % q[0], all.all(func(k): return f._pages[-1][0].find_children("*", "ScrollContainer", true, false).any(func(s): return s.is_ancestor_of(k)) or Rect2(Vector2(-1, -1), size_ + Vector2(2, 2)).encloses(k.get_global_rect())), "%s %s" % [size_, all.map(func(k): return k.get_global_rect())] if q[0] == "pause" else "")
		await pad(JOY_BUTTON_B)
		if q[0] != "pause":
			check("%s: B leads back" % q[0], f._pages.size() == 1 and root.gui_get_focus_owner() != null, focus())
			await pad(JOY_BUTTON_B)
		check("%s: and out" % q[0], not f.busy() and not paused)
	Profile.stars = {"metro": 3, "dark": 3}
	c.missions.on = Missions.LIST[0]
	f.push(f._over_page.bind(true, 3, true))
	await frames(2)
	check("the end of a mission has a page", focus() != "", focus())
	f.close()
	c.missions.on = {}
	# clothes
	for w: String in Hero.WEAR:
		Profile.stars = {"a": 36}
		c.hero.dress(w)
		check("clothes: %s" % w, c.hero._kit.mesh != null and c.hero._kit.mesh.get_surface_count() > 0)
	# toys
	Profile.stars = {}
	c.menu.pick(9)
	check("a toy that is not won cannot be chosen", c.menu.weapon != Arsenal.DUCK)
	c.toys.duck(Vector3(4, 0, 24))
	c.toys.confetti(Vector3(4, 0, 30))
	var hard := 0.0
	for i in 60 * 14:
		await physics_frame
		if not c.toys.ducks.is_empty() and is_instance_valid(c.toys.ducks[0][0]): hard = maxf(hard, c.toys.ducks[0][0].linear_velocity.length())
	var d: Array = c.toys.ducks[0] if not c.toys.ducks.is_empty() else []
	check("the duck falls, bounces and comes to rest", not d.is_empty() and d[1] >= 2 and hard > 20.0 and d[0].linear_velocity.length() < 3.0, "%s hits, %.0f m/s, now %.1f m/s, turning %.1f at %s" % [d[1] if d else 0, hard, d[0].linear_velocity.length() if d else 0.0, d[0].angular_velocity.length() if d else 0.0, d[0].global_position if d else ""])
	check("and leaves the street whole", c.terrain.solid_at(Vector3(4, -0.8, 24)) and c.terrain.solid_at(Vector3(4, -0.8, 30)))
	check("confetti", c.toys.parties == 1)

func opening() -> void:
	await scene_()
	var o: Opening = c.opening
	check("the first time there is no title but a story", o != null and not c.front.busy() and o.step == Opening.SWOOP)
	var steps := {}
	for i in 60 * 110:
		await process_frame
		if not is_instance_valid(o) or o.is_queued_for_deletion(): break
		steps[o.step] = true
		if o.step == Opening.BOMB: c.weapon = Arsenal.SMALL      # a small one does not reach the metro: then there is more to do
		if o.step in [Opening.BOMB, Opening.DEEP] and o._mark and o._mark.visible and o.age > 1.0:
			var at: Vector3 = o._mark.position
			var y := 2.0
			while y > -59 and not c.terrain.solid_at(Vector3(at.x, y, at.z)): y -= 1.0
			c.arsenal.fire(c.weapon, Vector3(at.x, y + 0.5, at.z), Vector3.UP, Vector3.FORWARD)
			o.age = 0.0
	check("bomb, metro, help, builders, your turn", [Opening.BOMB, Opening.BANG, Opening.DEEP, Opening.LOOK, Opening.HELP, Opening.MEND, Opening.HERE].all(func(k): return steps.has(k)), str(steps.keys()))
	check("the metro lies open", c.metro.breached)
	check("it comes only once", Profile.seen_opening and FileAccess.file_exists(Profile.file) and c.menu.visible)
	# the game keeps the city by itself
	check("the city was saved by itself", Saves.has(Saves.AUTO))
	c.city.hour = 15.0
	c.keep_now()
	var hole := Vector3(o_hole().x, -2, o_hole().z)
	Saves.pending = Saves.read(Saves.AUTO)      # as when the game is started again
	await scene_()
	check("next time: the title, over the same city", c.front.title and absf(c.city.hour - 15.0) < 0.2 and not c.terrain.solid_at(hole))
	c.front.close()
	c.do("reset")
	await here()
	check("start over: a whole city, without the title", not c.front.busy() and c.terrain.solid_at(hole))
	check("the old one is still there", Saves.has(Saves.LAST) and absf(Saves.read(Saves.LAST).hour - 15.0) < 0.2)
	c.city.hour = 18.0
	c.front.play("metro")
	await here()
	check("a mission has a city of its own", c.missions.state == Missions.RUN and absf(c.city.hour - 9.0) < 0.2)
	c.keep_now()
	c.front.home()
	await here()
	check("and afterwards one is at home again", c.missions.state == Missions.NONE and absf(c.city.hour - 18.0) < 0.3, "%.1f" % c.city.hour)

func o_hole() -> Vector3:
	var best := Vector3.ZERO
	for x in range(-12, 13):
		for z in range(0, 50):
			if not c.terrain.solid_at(Vector3(x, -4, z)) and Vector2(x, z - 26).length() < Vector2(best.x, best.z - 26).length() + 0.01: best = Vector3(x, 0, z)
	return best
