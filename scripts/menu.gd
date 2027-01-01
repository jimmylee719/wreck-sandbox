class_name Menu
extends CanvasLayer
## Everything on the screen: the clock, the row of weapons, the buttons on the right, how the city copes, and the
## headline at the bottom. It only shows things and says what was clicked.

signal chosen(weapon: int)
signal pressed(what: String)
signal locked(weapon: int)

const NAVY := Color(0.07, 0.10, 0.17, 0.80)
const EDGE := Color(0.30, 0.38, 0.52, 0.55)
const GOLD := Color(0.99, 0.79, 0.22)
const PALE := Color(0.95, 0.96, 0.98)
const DIM := Color(0.70, 0.76, 0.85)
const RED := Color(0.93, 0.25, 0.20)
const LEVELS := ["All quiet", "Accident", "Emergency", "Major disaster", "Army called in", "State of emergency"]
const BUTTONS := [["pause", "Esc", "Menu"], ["hero", "P", "Play as the kid"], ["day", "N", "Day / night"], ["clock", "T", "Clock"], ["slow", "␣", "Slow motion"], ["below", "V", "Under the street"], ["inside", "B", "Look inside"],
	["tv", "C", "News camera"], ["scene", "G", "Go to the scene"], ["photo", "O", "Photo"], ["replay", "L", "Replay"], ["shake", "K", "Shake"], ["mute", "M", "Sound"], ["reset", "R", "Start over"]]

class Sign extends Control:      # the small sign on a button on the left
	var what := ""
	var on := false:
		set(v):
			if v != on:
				on = v
				queue_redraw()
	func _draw() -> void:
		var o := size * 0.5
		var c := GOLD if on else Color(0.86, 0.90, 0.97)
		var d := Color(c, 0.38)
		match what:
			"day":
				if on:
					draw_circle(o, 7.5, c, true, -1.0, true)
					draw_circle(o + Vector2(3.8, -2.6), 6.6, Color(0.12, 0.16, 0.25), true, -1.0, true)
				else:
					draw_circle(o, 4.8, c, true, -1.0, true)
					for k in 8:
						var v := Vector2.from_angle(k * TAU / 8)
						draw_line(o + v * 7.0, o + v * 9.8, c, 2.0, true)
			"photo":
				draw_rect(Rect2(o + Vector2(-9.5, -5.5), Vector2(19, 13)), c, false, 2.0, true)
				draw_rect(Rect2(o + Vector2(-3.5, -8.5), Vector2(7, 3)), c, true)
				draw_arc(o + Vector2(0, 1), 3.8, 0, TAU, 18, c, 2.0, true)
			"replay":
				draw_arc(o, 8.0, -2.4, 2.4, 22, c, 2.0, true)
				draw_colored_polygon(PackedVector2Array([o + Vector2(-9.6, -8.4), o + Vector2(-2.4, -8.0), o + Vector2(-7.2, -1.8)]), c)
				draw_colored_polygon(PackedVector2Array([o + Vector2(-2.4, -4), o + Vector2(4.4, 0), o + Vector2(-2.4, 4)]), c)
			"pause":
				for k in 3: draw_line(o + Vector2(-7.5, -5.5 + k * 5.5), o + Vector2(7.5, -5.5 + k * 5.5), c, 2.4, true)
			"clock":
				draw_arc(o, 8.2, 0, TAU, 28, c, 2.0, true)
				draw_line(o, o + Vector2(0, -5.2), c, 2.0, true)
				draw_line(o, o + Vector2(3.8, 2.0), c, 2.0, true)
			"slow":
				for k in 2:
					draw_colored_polygon(PackedVector2Array([o + Vector2(-8 + k * 8, -6.5), o + Vector2(k * 8, 0), o + Vector2(-8 + k * 8, 6.5)]), c if k else d)
				draw_line(o + Vector2(-9, 9.5), o + Vector2(9, 9.5), c, 1.6, true)
			"below":
				for k in 3:
					var y := -5.0 + k * 5.0
					draw_polyline(PackedVector2Array([o + Vector2(-9, y), o + Vector2(0, y + 4.2), o + Vector2(9, y)]), c if k == 0 else Color(c, 0.7 - k * 0.2), 2.0, true)
				draw_colored_polygon(PackedVector2Array([o + Vector2(-9, -5), o + Vector2(0, -9.4), o + Vector2(9, -5), o + Vector2(0, -0.8)]), c)
			"inside":
				draw_rect(Rect2(o + Vector2(-8, -9), Vector2(11, 18)), c, false, 1.8, true)
				for k in 6:
					draw_rect(Rect2(o + Vector2(-5.6 + (k % 2) * 4.2, -6.4 + (k / 2) * 4.6), Vector2(2.4, 2.6)), d)
				draw_circle(o + Vector2(4.6, 3.4), 4.4, Color(0.12, 0.16, 0.25), true, -1.0, true)
				draw_arc(o + Vector2(4.6, 3.4), 4.2, 0, TAU, 18, c, 2.0, true)
				draw_line(o + Vector2(7.6, 6.6), o + Vector2(10.2, 9.6), c, 2.6, true)
			"tv":
				draw_rect(Rect2(o + Vector2(-9.5, -4.5), Vector2(12.5, 11)), c, true)
				draw_colored_polygon(PackedVector2Array([o + Vector2(4.2, 1), o + Vector2(10, -3.4), o + Vector2(10, 5.4)]), c)
				for k in 2:
					draw_circle(o + Vector2(-6 + k * 6, -7), 2.6, c, false, 1.8, true)
			"scene":
				draw_colored_polygon(PackedVector2Array([o + Vector2(0, 10), o + Vector2(-5.6, 0.6), o + Vector2(5.6, 0.6)]), c)
				draw_circle(o + Vector2(0, -2.6), 6.6, c, true, -1.0, true)
				draw_circle(o + Vector2(0, -2.6), 2.6, Color(0.12, 0.16, 0.25), true, -1.0, true)
			"shake":
				draw_rect(Rect2(o + Vector2(-4, -7), Vector2(8, 14)), c, false, 2.0, true)
				for s: float in [-1.0, 1.0]:
					draw_arc(o + Vector2(s * 3, 0), 6.4, -0.7 if s > 0 else PI - 0.7, 0.7 if s > 0 else PI + 0.7, 8, c, 1.8, true)
			"hero":              # a cap and two shoulders
				draw_circle(o + Vector2(0, -2.6), 4.6, c, true, -1.0, true)
				draw_rect(Rect2(o + Vector2(-5.4, -7.6), Vector2(10.8, 3.4)), c, true)
				draw_rect(Rect2(o + Vector2(2.0, -5.4), Vector2(7.4, 1.8)), c, true)
				draw_rect(Rect2(o + Vector2(-7, 3.4), Vector2(14, 6.4)), c, true)
			"mute":
				draw_colored_polygon(PackedVector2Array([o + Vector2(-9, -3), o + Vector2(-5, -3), o + Vector2(0, -7.5), o + Vector2(0, 7.5), o + Vector2(-5, 3), o + Vector2(-9, 3)]), c)
				for k in 2:
					draw_arc(o + Vector2(1, 0), 4.4 + k * 4.0, -0.8, 0.8, 10, c if on else d, 1.8, true)
			"reset":
				draw_arc(o, 7.4, -0.9, TAU - 1.9, 26, c, 2.2, true)
				draw_colored_polygon(PackedVector2Array([o + Vector2(2.4, -10.6), o + Vector2(9.0, -6.6), o + Vector2(2.6, -2.6)]), c)

const EVENT := 100               # numbers from here on are events (events.gd)
const MONSTER := 200             # ... and from here on giants (bestiary.gd)
const TABS := ["Weapons", "Pranks", "Monsters", "Events"]
static var _pages: Array = []    # the numbers on each page
static func pages() -> Array:
	if _pages.is_empty():
		_pages = [Arsenal.HARD, Arsenal.SOFT, range(Bestiary.LIST.size()).map(func(i): return MONSTER + i), range(Events.LIST.size()).map(func(i): return EVENT + i)]
	return _pages
static func page_of(id: int) -> int:
	for k in 4:
		if id in pages()[k]: return k
	return 0
static func about(id: int) -> Array:
	return Bestiary.LIST[id - MONSTER] if id >= MONSTER else (Events.LIST[id - EVENT] if id >= EVENT else Arsenal.LIST[id])
var weapon := 1
var clock: Label
var who: Label
var _cards: Array[Button] = []     # weapons, then events
var _tabs: Array[Button] = []
var _rowbox: Array[HBoxContainer] = []
var _last := [Arsenal.BIG, Arsenal.PEBBLE, MONSTER, EVENT]      # what was chosen on each page
var icons: Icons
var _hint: Label
var _hint_box: PanelContainer
var _tool := {}                  # what -> Button
var _level: Label
var _lamps: Array[Panel] = []
var _rows := {}
var _status: PanelContainer
var _news: PanelContainer
var _headline: Label
var _fuse: Button
var _said := 0.0
var _root: Control
var _hover := -1

static func _box(bg: Color, line := Color.TRANSPARENT, pad := 10.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.set_corner_radius_all(8)
	b.set_content_margin_all(pad)
	if line.a > 0.0:
		b.border_color = line
		b.set_border_width_all(2)
	return b

static func _label(size: int, col := PALE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _style(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", _box(Color(0.16, 0.20, 0.31, 0.92) if on else NAVY, GOLD if on else EDGE, 7))
	b.add_theme_stylebox_override("hover", _box(Color(0.15, 0.20, 0.31, 0.95), GOLD if on else DIM, 7))
	b.add_theme_stylebox_override("pressed", _box(Color(0.24, 0.28, 0.40, 0.98), GOLD, 7))
	b.focus_mode = Control.FOCUS_NONE

func _ready() -> void:
	_root = Control.new()
	_fit()
	get_viewport().size_changed.connect(_fit)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_clock()
	_build_weapons()
	_build_status()
	_build_tools()
	_build_news()
	choose(weapon)

## The same size on every screen: drawn for 900 lines.
func _fit() -> void:
	var v := get_viewport().get_visible_rect().size
	var k := clampf(minf(v.y / 900.0, v.x / 1500.0), 0.5, 4.0)
	scale = Vector2.ONE * k
	_root.size = v / k

## Drawn smaller, held at the side of the screen it hangs on (`hold` as a share of its size).
func _shrink(c: Control, k: float, hold: Vector2) -> void:
	c.scale = Vector2.ONE * k
	c.pivot_offset = c.size * hold
	c.resized.connect(func(): c.pivot_offset = c.size * hold)

func _build_clock() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(NAVY, EDGE, 12))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.position = Vector2(18, 16)
	_root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	clock = _label(24)
	who = _label(18, DIM)
	v.add_child(clock)
	v.add_child(who)

var _arms: Control
## The child has no bombs.
func hero(on: bool) -> void:
	_arms.visible = not on
	for t: String in _tool:      # what does nothing down there
		_tool[t].visible = not on or t in ["pause", "photo", "replay", "hero", "day", "clock", "shake", "mute"]

func _build_weapons() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.offset_bottom = -58
	col.offset_top = -58
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 8)
	_root.add_child(col)
	_arms = col
	_shrink(col, 0.8, Vector2(0.5, 1))
	_fuse = Button.new()
	_fuse.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fuse.add_theme_font_size_override("font_size", 22)
	_style(_fuse, true)
	_fuse.add_theme_stylebox_override("normal", _box(Color(0.72, 0.15, 0.12, 0.95), GOLD, 10))
	_fuse.visible = false
	_fuse.pressed.connect(func(): pressed.emit("blow"))
	col.add_child(_fuse)
	_hint_box = PanelContainer.new()
	_hint_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hint_box.add_theme_stylebox_override("panel", _box(NAVY, Color.TRANSPARENT, 7))
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint = _label(18)
	_hint_box.add_child(_hint)
	col.add_child(_hint_box)
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 6)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(tabs)
	for k in TABS.size():
		var t := Button.new()
		t.text = Lang.t(TABS[k])
		t.add_theme_font_size_override("font_size", 18)
		t.custom_minimum_size = Vector2(130, 0)
		t.pressed.connect(func(): _page(k))
		tabs.add_child(t)
		_tabs.append(t)
	var tab := _label(15)
	tab.text = "Tab"
	tab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tab.size_flags_vertical = Control.SIZE_FILL
	var chip := PanelContainer.new()      # like the key chips on the left
	chip.add_theme_stylebox_override("panel", _box(NAVY, Color.TRANSPARENT, 5))
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(tab)
	tabs.add_child(chip)
	icons = Icons.new()
	add_child(icons)
	for page in TABS.size():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(row)
		_rowbox.append(row)
		var list: Array = pages()[page]
		for i in list.size():
			var id: int = list[i]
			var c := _card(about(id)[0], i, id, "%s%d" % ["m" if id >= MONSTER else ("e" if id >= EVENT else "w"), id % 100])
			c.custom_minimum_size.x = minf(128.0, 1400.0 / list.size() - 6.0)      # they all fit beside the buttons
			row.add_child(c)

## One thing to choose: its picture, its name, its key.
func _card(title: String, i: int, id: int, shot: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(128, 116)
	b.clip_contents = true
	b.pressed.connect(func():
		if id < EVENT and not Arsenal.ours(id):
			locked.emit(id)
			return
		choose(id)
		chosen.emit(id))
	b.mouse_entered.connect(func():
		_hover = id
		_say_hint())
	b.mouse_exited.connect(func():
		_hover = -1
		_say_hint())
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.offset_left = 3
	pic.offset_right = -3
	pic.offset_top = 3
	pic.offset_bottom = -25
	b.add_child(pic)
	icons.want(shot, func(t): pic.texture = t)
	var band := Panel.new()
	var dark := StyleBoxFlat.new()
	dark.bg_color = Color(0.04, 0.06, 0.11, 0.86)
	dark.corner_radius_bottom_left = 6
	dark.corner_radius_bottom_right = 6
	band.add_theme_stylebox_override("panel", dark)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	band.offset_left = 2
	band.offset_right = -2
	band.offset_top = -29
	band.offset_bottom = -2
	b.add_child(band)
	var name := _label(18)
	name.text = Lang.t(title)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	name.offset_top = -29
	name.offset_bottom = -3
	name.clip_text = true
	if Lang.t(title).length() > 5:
		name.add_theme_font_size_override("font_size", 15 if Lang.zh else 12)
	b.add_child(name)
	if i < 10: b.add_child(_chip(str((i + 1) % 10), Vector2(6, 6)))
	if id < EVENT and not Arsenal.ours(id):      # still to be won
		pic.modulate = Color(0.25, 0.28, 0.36)
		var need := 0
		for p in Missions.PRIZES:
			if p[1] == Arsenal.PRIZE[id]: need = p[0]
		var l := _label(26, GOLD)
		l.text = "★ %d" % need
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.offset_bottom = -24
		b.add_child(l)
	b.set_meta("id", id)
	_cards.append(b)
	return b

## A key, as it looks on the keyboard.
func _chip(key: String, at: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.90, 0.92, 0.96)
	s.set_corner_radius_all(4)
	s.border_color = Color(0.55, 0.60, 0.70)
	s.border_width_bottom = 2
	s.content_margin_left = 6
	s.content_margin_right = 6
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.position = at
	var l := _label(14, Color(0.10, 0.13, 0.20))
	l.text = key
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p

## Weapons or events?
func _page(k: int) -> void:
	choose(_last[k])
	chosen.emit(weapon)

func turn() -> void:
	_page((page_of(weapon) + 1) % TABS.size())

static func _free(id: int) -> bool:
	return id >= EVENT or Arsenal.ours(id)

## Number key `n` on the page that is open.
func pick(n: int) -> void:
	var list: Array = pages()[page_of(weapon)]
	if n >= list.size(): return
	if _free(list[n]): choose(list[n])
	else: locked.emit(list[n])

## The next one on this page (gamepad).
func step(k: int) -> void:
	var list: Array = pages()[page_of(weapon)]
	var i := list.find(weapon)
	for _try in list.size():
		i = posmod(i + k, list.size())
		if _free(list[i]): break
	choose(list[i])
	chosen.emit(weapon)

func _say_hint() -> void:
	var i := _hover if _hover >= 0 else weapon
	var what := about(i)
	_hint.text = "%s — %s" % [Lang.t(what[0]), Lang.t(what[1])]

func choose(i: int) -> void:
	weapon = i
	var page := page_of(i)
	_last[page] = i
	for b in _cards:
		_style(b, b.get_meta("id") == i)
	for k in TABS.size():
		_rowbox[k].visible = k == page
		_style(_tabs[k], k == page)
		_tabs[k].add_theme_color_override("font_color", GOLD if k == page else DIM)
	_say_hint()

var _boss: VBoxContainer
var _boss_name: Label
var _boss_bar: Panel

## The strength of what has come out of the ground, at the top of the screen. An empty name hides it.
func boss(name: String, share: float) -> void:
	if _boss == null:
		_boss = VBoxContainer.new()
		_boss.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_boss.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_boss.offset_top = 16
		_boss.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(_boss)
		_boss_name = _label(24)
		_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_boss_name.add_theme_constant_override("outline_size", 8)
		_boss_name.add_theme_color_override("font_outline_color", Color(0.07, 0.10, 0.17))
		_boss.add_child(_boss_name)
		var back := Panel.new()
		back.custom_minimum_size = Vector2(460, 20)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_theme_stylebox_override("panel", _box(NAVY, EDGE, 0))
		_boss.add_child(back)
		_boss_bar = Panel.new()
		_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boss_bar.position = Vector2(4, 4)
		_boss_bar.add_theme_stylebox_override("panel", _box(RED, Color.TRANSPARENT, 0))
		back.add_child(_boss_bar)
	_boss.visible = name != ""
	_boss_name.text = name
	_boss_bar.size = Vector2(452.0 * clampf(share, 0.0, 1.0), 12)

func _build_status() -> void:
	_status = PanelContainer.new()
	_status.add_theme_stylebox_override("panel", _box(NAVY, EDGE, 12))
	_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_status.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_status.offset_left = -18
	_status.offset_right = -18
	_status.offset_top = 16
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_status)
	_shrink(_status, 0.7, Vector2(1, 0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	_status.add_child(v)
	_level = _label(22)
	v.add_child(_level)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	v.add_child(row)
	for i in 5:
		var p := Panel.new()
		p.custom_minimum_size = Vector2(38, 9)
		row.add_child(p)
		_lamps.append(p)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 1)
	v.add_child(g)
	for k in ["Fire engines", "Ambulances", "Police", "Army", "Press", "Works", "Fires", "Hurt", "Rescued", "In hospital", "Well again", "Under repair", "Repaired"]:
		var a := _label(18, DIM)
		a.text = Lang.t(k)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := _label(18)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		g.add_child(a)
		g.add_child(b)
		_rows[k] = [a, b]
	status(0, {})

## `rows`: name -> text. Rows that are not in it are left out.
func status(level: int, rows: Dictionary) -> void:
	_level.text = Lang.t(LEVELS[level])
	var c: Color = [Color(0.45, 0.80, 0.50), GOLD, Color(0.98, 0.62, 0.20), RED.lightened(0.1), RED, RED][level]
	_level.add_theme_color_override("font_color", c)
	for i in 5:
		_lamps[i].add_theme_stylebox_override("panel", _box(c if i < level else Color(1, 1, 1, 0.13), Color.TRANSPARENT, 0))
	for k in _rows:
		for l: Label in _rows[k]:
			l.visible = rows.has(k)
		if rows.has(k):
			_rows[k][1].text = rows[k]
	_status.reset_size()

func _build_tools() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.offset_left = 18
	v.offset_top = -58
	v.offset_bottom = -58
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(v)
	_shrink(v, 0.8, Vector2(0, 1))
	for t in BUTTONS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(196, 32)
		_style(b, false)
		var mark_ := Sign.new()
		mark_.what = t[0]
		mark_.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark_.position = Vector2(7, 4)
		mark_.size = Vector2(24, 24)
		b.add_child(mark_)
		var l := _label(17)
		l.text = Lang.t(t[2])
		l.position = Vector2(40, 3)
		b.add_child(l)
		var chip := _chip(t[1], Vector2.ZERO)
		chip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		chip.grow_vertical = Control.GROW_DIRECTION_BOTH
		chip.offset_left = -7
		chip.offset_right = -7
		b.add_child(chip)
		b.set_meta("sign", mark_)
		b.set_meta("label", l)
		b.pressed.connect(func(): pressed.emit(t[0]))
		v.add_child(b)
		_tool[t[0]] = b

## A button that is switched on is lit.
func mark(what: String, on: bool) -> void:
	var b: Button = _tool[what]
	if b.get_meta("on", false) != on:
		b.set_meta("on", on)
		b.get_meta("sign").on = on
		b.get_meta("label").add_theme_color_override("font_color", GOLD if on else PALE)

func charges(n: int) -> void:
	_fuse.visible = n > 0
	_fuse.text = "F  %s  × %d" % [Lang.t("BLOW IT UP"), n]

func _build_news() -> void:
	_news = PanelContainer.new()
	_news.add_theme_stylebox_override("panel", _box(Color(0.96, 0.96, 0.95, 0.94), Color.TRANSPARENT, 0))
	_news.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_news.offset_left = 18
	_news.offset_right = -18
	_news.offset_top = -48
	_news.offset_bottom = -12
	_news.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_news.visible = false
	_root.add_child(_news)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_news.add_child(row)
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", _box(RED, Color.TRANSPARENT, 6))
	var l := _label(20)
	l.text = "  %s  " % Lang.t("BREAKING")
	tag.add_child(l)
	row.add_child(tag)
	_headline = _label(20, Color(0.09, 0.11, 0.16))
	_headline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_headline.clip_text = true
	row.add_child(_headline)

var _cross: Control
## A cross in the middle of the picture: a gamepad has no pointer.
func aim(on: bool) -> void:
	if _cross == null:
		if not on: return
		_cross = Control.new()
		_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_cross.draw.connect(func():
			for q in [[8.0, Color(0, 0, 0, 0.45)], [4.0, Color.WHITE]]:
				_cross.draw_arc(Vector2.ZERO, 17.0, 0, TAU, 32, q[1], q[0], true)
				for k in 4: _cross.draw_line(Vector2.from_angle(k * PI * 0.5) * 10.0, Vector2.from_angle(k * PI * 0.5) * 26.0, q[1], q[0], true))
		_root.add_child(_cross)
	_cross.visible = on

func headline(text: String) -> void:
	_headline.text = text
	_news.visible = true
	_said = 9.0

func _process(dt: float) -> void:
	if _said > 0.0:
		_said -= dt / maxf(Engine.time_scale, 0.05)
		if _said <= 0.0:
			_news.visible = false
