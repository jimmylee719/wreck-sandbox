class_name Front
extends CanvasLayer
## Everything that lies over the game (D03, D04): the title, the pause, missions, clothes, cities, settings, the end of a mission.
## Pages lie on a stack: the top one has the keys, Escape or B goes back one. Every page can be used with a gamepad alone.

const INK := Color(0.05, 0.07, 0.13)
const BLOCKS := [Color(0.93, 0.27, 0.22), Color(0.98, 0.62, 0.16), Color(0.98, 0.80, 0.22), Color(0.30, 0.74, 0.42), Color(0.22, 0.58, 0.92), Color(0.56, 0.40, 0.90), Color(0.94, 0.42, 0.62)]

var scene: Node3D
var _root: Control
var _shade: ColorRect
var _pages: Array = []           # [node, what builds it, what had the focus, may it be left with Escape?]
var title := false
var _toast: PanelContainer
var _toast_text: Label
var _toast_for := 0.0
var _task: PanelContainer
var _task_text: Array[Label] = []
var _task_stars: Stars
var _said: PanelContainer        # the opening talks here
var _said_text: Label
var _said_skip: Label
var _k := 1.0

class Stars extends Control:
	var n := 3
	var of := 3
	var size_ := 22.0
	func _init(n_ := 3, s := 22.0, of_ := 3) -> void:
		n = n_
		size_ = s
		of = of_
		custom_minimum_size = Vector2(s * 1.12 * of, s)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	static func points(c: Vector2, r: float) -> PackedVector2Array:
		var p := PackedVector2Array()
		for k in 10: p.append(c + Vector2.from_angle(-PI * 0.5 + k * PI / 5.0) * (r if k % 2 == 0 else r * 0.46))
		return p
	func _draw() -> void:
		for k in of:
			var c := Vector2(size_ * (0.56 + k * 1.12), size.y * 0.5 + size_ * 0.03)
			draw_colored_polygon(points(c, size_ * 0.5), Menu.GOLD if k < n else Color(0.42, 0.48, 0.60, 0.45))

class Letter extends Control:    # one letter of the title: a toy block
	var text := "A"
	var col := Color.RED
	var t := 0.0
	var tilt := 0.0
	func _init(s: String, c: Color, k: int) -> void:
		text = s
		col = c
		tilt = [0.05, -0.04, 0.02, -0.06, 0.04, -0.02, 0.05][k % 7]
		custom_minimum_size = Vector2(98, 112)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(dt: float) -> void:
		t += dt
		queue_redraw()
	func _draw() -> void:
		var drop := maxf(0.0, 1.0 - t * 1.8)      # it falls into its place and rocks a little
		var off := -drop * drop * 500.0
		var rock := tilt + 0.10 * exp(-t * 3.0) * sin(t * 14.0) * signf(tilt)
		draw_set_transform(size * 0.5 + Vector2(0, off), rock)
		var r := Rect2(-45, -50, 90, 90)
		draw_rect(Rect2(r.position + Vector2(0, 12), r.size), col.darkened(0.45))
		draw_rect(r, col)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 10)), col.lightened(0.25))
		draw_rect(r.grow(-9), col.lightened(0.08), false, 3.0)
		var f := ThemeDB.fallback_font
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 72)
		draw_string_outline(f, Vector2(-w.x * 0.5, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 72, 10, col.darkened(0.55))
		draw_string(f, Vector2(-w.x * 0.5, 22), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 72, Color.WHITE)

func setup(s: Node3D) -> void:
	scene = s
	layer = 5
	for q in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:      # Godot itself knows only the keyboard for these two
		var e := InputEventJoypadButton.new()
		e.button_index = q[1]
		e.device = -1
		if not InputMap.action_has_event(q[0], e): InputMap.action_add_event(q[0], e)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_shade = ColorRect.new()
	_shade.color = Color(0.03, 0.05, 0.10, 0.55)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	_root.add_child(_shade)
	_build_task()
	_build_toast()
	_build_said()
	apply()
	scene.missions.ended.connect(_over)
	scene.missions.told.connect(func(line: String): toast(line, 3.0))

func _fit() -> void:
	var v := get_viewport().get_visible_rect().size
	_k = clampf(minf(v.y / 900.0, v.x / 1500.0), 0.5, 4.0)
	scale = Vector2.ONE * _k
	_root.size = v / _k

# ---------------------------------------------------------------- pieces

func _panel(wide: float, pad := 26.0) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Menu._box(Color(0.07, 0.10, 0.17, 0.96), Menu.EDGE, pad))
	p.custom_minimum_size.x = wide
	var mid := CenterContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.set_meta("page", mid)
	return v

static func text(s: String, size := 20, col := Menu.PALE, middle := false) -> Label:
	var l := Menu._label(size, col)
	l.text = s
	if middle: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## For words that stand right on the picture of the city.
static func outlined(s: String, size := 20) -> Label:
	var l := text(s, size, Color.WHITE, true)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.07, 0.13))
	l.add_theme_constant_override("outline_size", 9)
	return l

static func button(s: String, then: Callable, size := 22, strong := false) -> Button:
	var b := Button.new()
	b.text = s
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size.y = size * 2.1
	for q in [["normal", Color(0.16, 0.42, 0.72) if strong else Color(0.13, 0.18, 0.28), Color.TRANSPARENT], ["hover", Color(0.22, 0.52, 0.84) if strong else Color(0.20, 0.27, 0.40), Color.TRANSPARENT], ["pressed", Color(0.10, 0.14, 0.22), Menu.GOLD], ["focus", Color(0, 0, 0, 0), Menu.GOLD], ["disabled", Color(0.10, 0.13, 0.20, 0.7), Color.TRANSPARENT]]:
		b.add_theme_stylebox_override(q[0], Menu._box(q[1], q[2], 8))
	b.add_theme_color_override("font_color", Menu.PALE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.55, 0.60, 0.70))
	b.pressed.connect(then)
	return b

# ---------------------------------------------------------------- the stack

func busy() -> bool:
	return not _pages.is_empty()

func push(build: Callable, leave_it := true) -> void:
	if not _pages.is_empty():
		_pages[-1][2] = get_viewport().gui_get_focus_owner()
		_pages[-1][0].visible = false
	_pages.append([null, build, null, leave_it])
	_make(_pages[-1])

func _make(p: Array) -> void:
	var v: VBoxContainer = p[1].call()
	p[0] = v.get_meta("page")
	_root.add_child(p[0])
	_shade.visible = (not title or _pages.size() > 1) and not (p[0] is Share and p[0].kind == Share.CAMERA or p[0] is Builder)
	get_tree().paused = not title
	_focus_in(p[0])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## The same page again, after something on it has changed.
func again() -> void:
	var p: Array = _pages[-1]
	var was := get_viewport().gui_get_focus_owner()
	var place := p[0].find_children("*", "Control", true, false).filter(func(c): return c.focus_mode == Control.FOCUS_ALL).find(was) as int
	p[0].free()
	_make(p)
	var all: Array = p[0].find_children("*", "Control", true, false).filter(func(c): return c.focus_mode == Control.FOCUS_ALL)
	if place >= 0 and place < all.size(): all[place].grab_focus()

func _focus_in(page: Control) -> void:
	for c in page.find_children("*", "Button", true, false):
		if c.focus_mode == Control.FOCUS_ALL and not c.disabled and c.is_visible_in_tree():
			c.grab_focus()
			return

func back() -> void:
	if _pages.is_empty(): return
	var p: Array = _pages.pop_back()
	p[0].queue_free()
	if _pages.is_empty():
		close()
		return
	var q: Array = _pages[-1]
	q[0].visible = true
	_shade.visible = not title or _pages.size() > 1
	if is_instance_valid(q[2]) and q[2].is_visible_in_tree(): q[2].grab_focus()
	else: _focus_in(q[0])

func close() -> void:
	for p in _pages: p[0].queue_free()
	_pages.clear()
	_shade.visible = false
	title = false
	get_tree().paused = false
	scene.menu.visible = not scene._clean
	Profile.save()

func _input(e: InputEvent) -> void:
	if not busy(): return
	if e.is_action_pressed("ui_cancel") or e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
		if _pages[-1][3]: back()
		get_viewport().set_input_as_handled()

## Nothing that is typed or clicked while a page is open is meant for the city.
func _unhandled_input(_e: InputEvent) -> void:
	if busy(): get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	var real := dt / maxf(Engine.time_scale, 0.0001)
	if title: scene.yaw += real * 0.035
	_toast_for -= real
	_toast.visible = _toast_for > 0.0
	_toast.modulate.a = clampf(_toast_for * 2.0, 0.0, 1.0)
	var m: Missions = scene.missions
	_task.visible = m.state == Missions.RUN and not busy() and scene.menu.visible
	if _task.visible:
		var l := m.lines()
		for k in 4: _task_text[k].text = l[k]
		if _task_stars.n != l[4]:
			_task_stars.n = l[4]
			_task_stars.queue_redraw()

func _build_task() -> void:
	_task = PanelContainer.new()
	_task.add_theme_stylebox_override("panel", Menu._box(Menu.NAVY, Menu.GOLD, 12))
	_task.position = Vector2(18, 112)
	_task.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_task)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 300
	_task.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	v.add_child(top)
	_task_text.append(text("", 20, Menu.GOLD))
	_task_text[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_task_text[0])
	_task_stars = Stars.new(3, 20)
	top.add_child(_task_stars)
	_task_text.append(text("", 18))
	_task_text[1].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_task_text[1])
	var low := HBoxContainer.new()
	v.add_child(low)
	_task_text.append(text("", 26))
	_task_text[2].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	low.add_child(_task_text[2])
	_task_text.append(text("", 26))
	low.add_child(_task_text[3])

func _strip(y: float, preset: int) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Menu._box(Color(0.07, 0.10, 0.17, 0.9), Menu.EDGE, 14))
	p.set_anchors_and_offsets_preset(preset)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.offset_top = y
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	_root.add_child(p)
	var l := text("", 26, Menu.PALE, true)
	p.add_child(l)
	return [p, l]

func _build_toast() -> void:
	var q := _strip(120.0, Control.PRESET_CENTER_TOP)
	_toast = q[0]
	_toast_text = q[1]

func toast(s: String, long := 2.5) -> void:
	_toast_text.text = s
	_toast.reset_size()
	_toast_for = long

func _build_said() -> void:
	_said = PanelContainer.new()
	_said.add_theme_stylebox_override("panel", Menu._box(Color(0.07, 0.10, 0.17, 0.93), Menu.GOLD, 18))
	_said.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_said.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_said.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_said.offset_bottom = -70
	_said.offset_top = -70
	_said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_said.visible = false
	_root.add_child(_said)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_said.add_child(v)
	_said_text = text("", 30, Menu.PALE, true)
	v.add_child(_said_text)
	_said_skip = text("", 16, Menu.DIM, true)
	v.add_child(_said_skip)

## A line of the opening. Empty: nothing more to say.
func say(s: String, skip := "") -> void:
	_said.visible = s != ""
	_said_text.text = s
	_said_skip.text = skip
	_said_skip.visible = skip != ""
	_said.offset_top = -70.0 if skip != "" else -250.0      # when the weapons are there too: above them
	_said.offset_bottom = _said.offset_top
	_said.reset_size()

# ---------------------------------------------------------------- the title and the pause

func show_title() -> void:
	title = true
	scene.menu.visible = false
	push(_title_page, false)

func _title_page() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_meta("page", v)
	var n := 0
	for word: String in ["WRECK", "SANDBOX"]:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 2)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		for ch in word:
			var l := Letter.new(ch, BLOCKS[n % BLOCKS.size()], n)
			l.t = -0.07 * n
			row.add_child(l)
			n += 1
	v.add_child(text(" ", 14))
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 340
	list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	list.add_theme_constant_override("separation", 9)
	v.add_child(list)
	var old := Saves.has(Saves.AUTO)
	list.add_child(button(Lang.t("Carry on" if old else "Play"), close, 26, true))
	if old: list.add_child(button(Lang.t("New city"), func(): push(_sure.bind("Begin a new city? The old one is kept under My cities.", func():
		City.use({})
		scene.do("reset")))))
	list.add_child(button("%s   ★ %d / %d" % [Lang.t("Missions"), Profile.total(), Missions.LIST.size() * 3], push.bind(_missions_page)))
	list.add_child(button(Lang.t("My cities"), push.bind(_cities_page)))
	list.add_child(button(Lang.t("Settings"), push.bind(_settings_page)))
	if not OS.has_feature("mobile"): list.add_child(button(Lang.t("Quit"), scene.leave))
	return v

func pause() -> void:
	if busy(): return
	push(_pause_page)

func _pause_page() -> VBoxContainer:
	var v := _panel(420)
	var in_mission: bool = not scene.missions.on.is_empty()
	v.add_child(text(Lang.t(scene.missions.on.name) if in_mission else Lang.t("Paused"), 32, Menu.GOLD, true))
	v.add_child(button(Lang.t("Back to the game"), close, 24, true))
	if in_mission:
		v.add_child(text(Lang.t(scene.missions.on.hint), 18, Menu.DIM, true))
		v.get_child(-1).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(button(Lang.t("Try again"), func(): play(scene.missions.on.id)))
		v.add_child(button(Lang.t("Back to my city"), home))
	v.add_child(button("%s   ★ %d / %d" % [Lang.t("Missions"), Profile.total(), Missions.LIST.size() * 3], push.bind(_missions_page)))
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 10)
	v.add_child(pair)
	for q in [["Take a photo", Share.CAMERA], ["Replay", Share.REPLAY]]:
		var b := button(Lang.t(q[0]), push.bind(Share.page.bind(self, q[1])))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = q[1] == Share.REPLAY and (not scene.recorder.on or scene.recorder.frames.size() < 2)
		pair.add_child(b)
	v.add_child(button(Lang.t("Wardrobe and prizes"), push.bind(_wear_page)))
	pair.get_child(0).ready.connect(func():      # half as wide as the others: up and down would jump over it
		var up: Button = v.get_child(pair.get_index() - 1)
		var down: Button = v.get_child(pair.get_index() + 1)
		up.focus_neighbor_bottom = pair.get_child(0).get_path()
		down.focus_neighbor_top = pair.get_child(0).get_path())
	if not in_mission:
		v.add_child(button(Lang.t("Build my own town"), push.bind(Builder.page.bind(self))))
		v.add_child(button(Lang.t("My cities"), push.bind(_cities_page)))
	v.add_child(button(Lang.t("Settings"), push.bind(_settings_page)))
	if not OS.has_feature("mobile"): v.add_child(button(Lang.t("Save and quit") if not in_mission else Lang.t("Quit"), scene.leave))
	return v

func _sure(ask: String, then: Callable) -> VBoxContainer:
	var v := _panel(520)
	var l := text(Lang.t(ask), 24, Menu.PALE, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	for q in [["No, go back", back], ["Yes", then]]:
		var b := button(Lang.t(q[0]), q[1])
		b.custom_minimum_size.x = 200
		row.add_child(b)
	return v

# ---------------------------------------------------------------- missions

func _swap() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	Profile.save()
	get_tree().reload_current_scene()

func play(id: String) -> void:
	scene.keep_now()
	Missions.wanted = id
	Saves.pending = {}
	Saves.straight = true
	_swap()

## From a mission back into one's own city.
func home() -> void:
	Missions.wanted = ""
	Saves.pending = Saves.read(Saves.AUTO) if Saves.on else {}
	Saves.straight = true
	_swap()

func _missions_page() -> VBoxContainer:
	var v := _panel(1180, 22)
	var top := HBoxContainer.new()
	v.add_child(top)
	var name_ := text(Lang.t("Missions"), 32, Menu.GOLD)
	name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_)
	top.add_child(text("★ %d / %d" % [Profile.total(), Missions.LIST.size() * 3], 28, Menu.GOLD))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	v.add_child(g)
	for m in Missions.LIST:
		var b := button("", func(): play(m.id))
		b.custom_minimum_size = Vector2(280, 146)
		g.add_child(b)
		var c := VBoxContainer.new()
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(c)
		c.add_child(text(Lang.t(m.name), 22))
		var w := text(Lang.t(m.what), 16, Menu.DIM)
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		w.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c.add_child(w)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(row)
		var s := Stars.new(int(Profile.stars.get(m.id, 0)), 24)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(s)
		row.add_child(text(_measure(m, Profile.best[m.id]) if Profile.best.has(m.id) else "", 16, Menu.DIM))
	v.add_child(button(Lang.t("Back"), back))
	return v

static func _measure(m: Dictionary, by: float) -> String:
	return Lang.f("%d shots", [int(by)]) if m.by == "shots" else "%d:%02d" % [int(by) / 60, int(by) % 60]

func _over(won: bool, n: int, better: bool) -> void:
	await get_tree().create_timer(2.2 if won else 0.8, true, false, true).timeout
	if not is_inside_tree() or DisplayServer.get_name() == "headless" and not Saves.on: return
	title = false
	push(_over_page.bind(won, n, better), false)

func _over_page(won: bool, n: int, better: bool) -> VBoxContainer:
	var m: Dictionary = scene.missions.on
	var v := _panel(560)
	v.add_child(text(Lang.t("Done!") if won else Lang.t("Not quite"), 40, Menu.GOLD if won else Menu.PALE, true))
	v.add_child(text(Lang.t(m.name), 22, Menu.DIM, true))
	if won:
		var s := Stars.new(n, 74)
		s.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(s)
		v.add_child(text(_measure(m, scene.missions.used()) + ("   " + Lang.t("Best so far!") if better else ""), 24, Menu.PALE, true))
		if n < 3:
			var need: String = _measure(m, m.three)
			v.add_child(text(Lang.f("Three stars: %s or less", [need]), 18, Menu.DIM, true))
		for p in Missions.PRIZES:
			if Profile.total() >= p[0] and Profile.total() - scene.missions.gained < p[0]:
				v.add_child(text("🎁 " + Lang.f("New: %s", [Lang.t(p[2])]), 24, Color(0.55, 0.92, 0.62), true))
	else:
		var l := text(Lang.t(m.hint), 20, Menu.PALE, true)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	var next := Missions.after(m.id)
	if won and next != "": v.add_child(button("%s: %s" % [Lang.t("Next"), Lang.t(Missions.row(next).name)], play.bind(next), 24, true))
	v.add_child(button(Lang.t("Try again"), play.bind(m.id), 22, not won))
	v.add_child(button(Lang.t("All missions"), push.bind(_missions_page)))
	v.add_child(button(Lang.t("Look around here"), close))
	v.add_child(button(Lang.t("Back to my city"), home))
	return v

# ---------------------------------------------------------------- clothes and prizes

func _wear_page() -> VBoxContainer:
	var v := _panel(720)
	v.add_child(text(Lang.t("Wardrobe and prizes"), 32, Menu.GOLD, true))
	v.add_child(text(Lang.f("You have %d stars", [Profile.total()]), 20, Menu.DIM, true))
	for p in [[0, "cap", "Red cap and satchel", "wear"]] + Missions.PRIZES:
		var have: bool = Profile.total() >= p[0]
		var what := Lang.t(p[2])
		if not have: what = "🔒 %s   ★ %d" % [what, p[0]]
		elif p[3] == "wear" and Profile.wear == p[1]: what = "✓ " + what
		elif p[3] != "wear": what += "   " + Lang.t({"toy": "among the weapons", "ride": "every digger you call"}[p[3]])
		var b := button(what, func():
			if p[3] == "wear":
				Profile.wear = p[1]
				scene.hero.dress(p[1])
				again(), 20)
		b.disabled = not have or p[3] != "wear"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(b)
	v.add_child(button(Lang.t("Back"), back))
	return v

# ---------------------------------------------------------------- cities

func _cities_page() -> VBoxContainer:
	var v := _panel(760)
	v.add_child(text(Lang.t("My cities"), 32, Menu.GOLD, true))
	v.add_child(text(Lang.t("The game saves your city by itself. Here you can put some aside."), 18, Menu.DIM, true))
	if not title: v.add_child(button(Lang.t("Put this city aside"), func():
		var n := 1
		while Saves.has("city %d" % n): n += 1
		Saves.write("city %d" % n, Saves.take(scene), true)
		again(), 22, true))
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var roll := ScrollContainer.new()
	roll.follow_focus = true
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.add_child(box)
	v.add_child(roll)
	var all := Saves.list()
	roll.custom_minimum_size.y = clampf(all.size() * 60.0, 0.0, 420.0)
	for q in all:
		var slot: String = q[0]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var d := Time.get_datetime_dict_from_unix_time(int(q[1]) + int(Time.get_time_zone_from_system().bias) * 60)
		var b := button("%s    %d/%d %02d:%02d" % [Lang.t("The city before") if slot == Saves.LAST else Lang.f("City %s", [slot.trim_prefix("city ")]), d.month, d.day, d.hour, d.minute], func():
			var was := Saves.read(slot)
			if was.is_empty():
				toast(Lang.t("This file is broken"))
				return
			if not title: scene.keep_now()
			if slot != Saves.LAST: Saves.copy(Saves.AUTO, Saves.LAST)
			Saves.write(Saves.AUTO, was, true)
			Saves.pending = was
			Saves.straight = true
			_swap(), 20)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(b)
		row.add_child(button(Lang.t("Give to a friend"), func():
			var to := Recorder.folder(OS.SYSTEM_DIR_DOCUMENTS).path_join("%s.city" % slot)
			if DirAccess.copy_absolute(ProjectSettings.globalize_path(Saves.path(slot)), to) == OK:
				toast(Lang.t("The file is in your documents folder"), 4.0)
				if not OS.has_feature("mobile"): OS.shell_show_in_file_manager(to)
			else: toast(Lang.t("It could not be saved"), 3.0), 18))
		row.add_child(button(Lang.t("Delete"), push.bind(_sure.bind("Delete this city for good?", func():
			Saves.forget(slot)
			back()
			again())), 18))
	if all.is_empty(): v.add_child(text(Lang.t("Nothing put aside yet"), 20, Menu.DIM, true))
	v.add_child(button(Lang.t("Open a friend's city"), func():
		DisplayServer.file_dialog_show(Lang.t("Open a friend's city"), OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS), "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, ["*.city"], func(ok: bool, files: PackedStringArray, _i: int):
			if ok and not files.is_empty(): _friend(files[0])), 20))
	v.add_child(button(Lang.t("Back"), back))
	return v

## A city from outside: looked at closely before it is let in.
func _friend(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	var d := Saves.unpack(f.get_buffer(f.get_length())) if f and f.get_length() < 80_000_000 else {}
	if d.is_empty() or not Saves.sound(d):
		toast(Lang.t("This file is no city"), 3.0)
		return
	var n := 1
	while Saves.has("city %d" % n): n += 1
	Saves.write("city %d" % n, d, true)
	toast(Lang.f("It is here now: City %s", [str(n)]), 3.0)
	if busy(): again()

# ---------------------------------------------------------------- settings

func apply() -> void:
	var s := Profile.settings
	scene.shake_strength = s.shake
	for q in [["World", s.effects], ["Music", s.music]]:
		var i := AudioServer.get_bus_index(q[0])
		if i > 0:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(float(q[1]) * float(q[1]) * 1.5625, 0.0001)) if q[0] == "World" else linear_to_db(maxf(float(q[1]) * float(q[1]), 0.0001)))
			AudioServer.set_bus_mute(i, q[1] < 0.01)
	if DisplayServer.get_name() == "headless": return
	var v := get_viewport()
	v.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_4X, Viewport.MSAA_4X][s.quality]
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if s.quality == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	v.scaling_3d_scale = [0.72, 1.0, 1.0][s.quality]
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][s.quality], true)
	if Saves.on:
		var to := DisplayServer.WINDOW_MODE_FULLSCREEN if s.full else DisplayServer.WINDOW_MODE_WINDOWED
		if (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN) != s.full and not OS.has_feature("mobile"): DisplayServer.window_set_mode(to)

func _slider(name_: String, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := text(Lang.t(name_), 22)
	l.custom_minimum_size.x = 210
	row.add_child(l)
	var h := HSlider.new()
	h.min_value = 0.0
	h.max_value = 1.0
	h.step = 0.1
	h.value = Profile.settings[key]
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.custom_minimum_size.y = 36
	var track := Menu._box(Color(0.20, 0.27, 0.40), Color.TRANSPARENT, 4)
	h.add_theme_stylebox_override("slider", track)
	h.add_theme_stylebox_override("grabber_area", Menu._box(Color(0.30, 0.62, 0.95), Color.TRANSPARENT, 4))
	h.add_theme_stylebox_override("grabber_area_highlight", Menu._box(Menu.GOLD, Color.TRANSPARENT, 4))
	row.add_child(h)
	var n := text("%d%%" % roundi(h.value * 100), 20, Menu.DIM)
	n.custom_minimum_size.x = 70
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(n)
	h.value_changed.connect(func(x: float):
		Profile.settings[key] = x
		n.text = "%d%%" % roundi(x * 100)
		apply()
		if key == "effects": scene.sfx.play("ui_click", scene.cam.global_position, -4.0))
	h.focus_entered.connect(func(): l.add_theme_color_override("font_color", Menu.GOLD))
	h.focus_exited.connect(func(): l.add_theme_color_override("font_color", Menu.PALE))
	return row

func _settings_page() -> VBoxContainer:
	var v := _panel(640)
	v.add_child(text(Lang.t("Settings"), 32, Menu.GOLD, true))
	var s := Profile.settings
	v.add_child(_slider("Sound effects", "effects"))
	v.add_child(_slider("Music", "music"))
	v.add_child(_slider("Camera shake", "shake"))
	v.add_child(button("%s: %s" % [Lang.t("Picture"), Lang.t(["Fast", "Normal", "Finest"][s.quality])], func():
		s.quality = (s.quality + 1) % 3
		apply()
		again()))
	v.add_child(button("%s: %s" % [Lang.t("Keep the last 20 seconds for replays"), Lang.t("On" if s.replay else "Off")], func():
		s.replay = not s.replay
		if not s.replay: scene.recorder.frames.clear()
		again()))
	if not OS.has_feature("mobile"): v.add_child(button("%s: %s" % [Lang.t("Full screen"), Lang.t("On" if s.full else "Off")], func():
		s.full = not s.full
		apply()
		again()))
	v.add_child(button("語言 Language: %s" % ("中文" if Lang.zh else "English"), func():
		s.lang = "en" if Lang.zh else "zh"
		Lang.zh = not Lang.zh
		scene.keep_now()
		if not scene.missions.on.is_empty(): Missions.wanted = scene.missions.on.id
		else: Saves.pending = Saves.read(Saves.AUTO) if Saves.on else {}
		Saves.straight = not title
		_swap()))
	v.add_child(button(Lang.t("Show the opening again"), func():
		Profile.seen_opening = false
		scene.do("reset")))
	v.add_child(button(Lang.t("Back"), back))
	return v
