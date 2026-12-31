class_name Builder
extends Control
## The player's own town (D06): click a house, make it taller, build it another way, paint it, or plant trees in its place.
## While one edits there are models on the lots; when it is done the city is really built that way. What is kept are only the
## changes (City.edits), so a town fits into a line of text that can be sent to a friend.

const HOW := [Works.RC, Works.PRECAST, Works.STEEL, Works.CORE, Works.BRICK, Works.DECK]
const HOW_NAMES := ["Concrete", "Big panels", "Steel frame", "Glass tower", "Old brick", "Car park"]

var scene: Node3D
var front: Front
var edits := {}
var _b: City.Building
var _models := {}                # building -> its model
var _side: VBoxContainer
var _ring: Missions.Goal
var _was: Array = []
var _at := Vector3.ZERO
var _yaw := 0.0
var _pitch := -0.95
var _far := 120.0
var _drag := 0
var _moved := 0.0
var _locked := {}
var _cross: Control

static func page(f: Front) -> VBoxContainer:
	var v := VBoxContainer.new()
	var s := Builder.new()
	s.front = f
	s.scene = f.scene
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	v.set_meta("page", s)
	s.add_child(v)
	s._begin(v)
	return v

func _begin(v: VBoxContainer) -> void:
	edits = City.edits.duplicate(true)
	var cam: Camera3D = scene.cam
	_was = [cam.global_transform, cam.fov, scene.menu.visible, scene.hero._hud.visible]
	scene.menu.visible = false
	scene.hero._hud.visible = false
	_at = Vector3(clampf(scene.target.x, -City.EDGE, City.EDGE), 0, clampf(scene.target.z, -City.EDGE, City.EDGE))
	_yaw = scene.yaw
	for i in City.MIDDLE.size() + City.LANDMARKS.size(): _locked[City.buildings[i]] = "This one belongs to the middle of town"
	for st in City.stations: _locked[st.b] = "Firemen, police and doctors need this one"
	for b in City.banks: _locked[b] = "This is a bank"
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.offset_top = 20
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(Front.outlined(Lang.t("Click a house to change it.   Drag: move   Right button: turn   Wheel: zoom"), 20))
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 10)
	v.add_child(r)
	r.add_child(Front.button(Lang.t("Done: build it!"), _finish, 22, true))
	r.add_child(Front.button(Lang.t("Copy the town's code"), func():
		DisplayServer.clipboard_set(code(edits))
		front.toast(Lang.t("Copied: paste it to a friend"), 3.0), 18))
	r.add_child(Front.button(Lang.t("Paste a code"), func():
		var d = from_code(DisplayServer.clipboard_get())
		if d == null: front.toast(Lang.t("That is not a town's code"), 3.0)
		else:
			edits = d
			_choose(null)
			_model_all(), 18))
	r.add_child(Front.button(Lang.t("Everything as it was"), func():
		edits = {}
		_choose(null)
		_model_all(), 18))
	r.add_child(Front.button(Lang.t("Leave it"), front.back, 18))
	_side = VBoxContainer.new()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Menu._box(Color(0.07, 0.10, 0.17, 0.95), Menu.EDGE, 18))
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.offset_left = -24
	p.offset_right = -24
	p.visible = false
	p.name = "Side"
	_side.custom_minimum_size.x = 300
	_side.add_theme_constant_override("separation", 10)
	p.add_child(_side)
	add_child(p)
	_cross = Control.new()
	_cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.draw.connect(func(): _cross.draw_arc(Vector2.ZERO, 14.0, 0, TAU, 24, Color.WHITE, 3.0, true))
	add_child(_cross)
	_model_all()

# ---------------------------------------------------------------- what a house may be

## The storeys it may have, built that way.
static func storeys(b: City.Building, how: int) -> Array:
	var most := City.MAX_PIECES / Works.per_storey(how, b.bays) if how in [Works.CORE, Works.STEEL, Works.PRECAST, Works.BRICK] else City.MAX_PIECES / ((b.bays.x + 1) * (b.bays.y + 1) + b.bays.x * b.bays.y + 4 * (b.bays.x + b.bays.y))
	var all: Array = {Works.RC: range(2, 15), Works.PRECAST: [4, 6, 8, 10], Works.STEEL: [6, 9, 12], Works.CORE: [9, 12, 15], Works.BRICK: [2, 3, 4], Works.DECK: [4]}[how]
	return all.filter(func(n): return n <= most)

static func ways(b: City.Building) -> Array:
	return HOW.filter(func(h): return not (h == Works.CORE and (b.bays.x > 4 or b.bays.y > 4)) and not storeys(b, h).is_empty())

## Only what a house can be; whatever else is in a file from somebody else is thrown away.
static func clean(d) -> Dictionary:
	var out := {}
	if not d is Dictionary: return out
	for k in d:
		var e = d[k]
		if not k is Vector2i or not e is Array or e.size() != 4: continue
		if not (e[0] is int and e[1] is int and e[2] is int and e[3] is int): continue
		if e[0] != -1 and not e[0] in HOW: continue
		out[k] = [e[0], clampi(e[1], 1, 15), clampi(e[2], -1, City.PAINT.size() - 1), 0]
		if out.size() > 2000: break
	return out

static func code(d: Dictionary) -> String:
	var s := Marshalls.raw_to_base64(var_to_bytes(d).compress(FileAccess.COMPRESSION_DEFLATE))
	return "WRECK1-%s-%s" % [s.md5_text().left(5), s]      # the five letters tell whether it arrived whole

static func from_code(s: String) -> Variant:
	s = s.strip_edges()
	if not s.begins_with("WRECK1-") or s.length() > 60000: return null
	var body := s.substr(13)
	if body.md5_text().left(5) != s.substr(7, 5): return null
	var raw := Marshalls.base64_to_raw(body)
	var d = bytes_to_var(raw.decompress_dynamic(400000, FileAccess.COMPRESSION_DEFLATE))
	return clean(d) if d is Dictionary else null

func _now(b: City.Building) -> Array:      # [construction or -1 for trees, storeys, paint or -1, spare]
	return edits.get(b.lot, [b.works, b.floors, -1, 0])

# ---------------------------------------------------------------- models

func _show_real(b: City.Building, on: bool) -> void:
	for e in scene.facades.extras:       # what stands on its roof and hangs on its walls
		if e.b == b and is_instance_valid(e.node): e.node.visible = on
	for p in scene.skyway.pads:
		if p.b == b:
			p.node.visible = on
			if p.who and is_instance_valid(p.who.body): p.who.body.visible = on
	if scene.buildings.real.has(b): scene.buildings.real[b].visible = on
	else: scene.buildings._show(b, on)

func _model_all() -> void:
	for b in _models:
		_models[b].queue_free()
		_show_real(b, true)
	_models.clear()
	for i in range(City.MIDDLE.size() + City.LANDMARKS.size(), City.town_lots.size()):
		var b: City.Building = City.town_lots[i]
		if edits.get(b.lot, []) != City.edits.get(b.lot, []): _model(b)

func _model(b: City.Building) -> void:
	if _models.has(b): _models[b].queue_free()
	elif not b.gone: _show_real(b, false)
	var e := _now(b)
	var n := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rough := b.size()
	if e[0] == -1:
		for k in 4:
			var at := Vector3((k % 2 - 0.5) * rough.x * 0.5, 0, (k / 2 - 0.5) * rough.z * 0.5)
			MeshUtil.add_box(st, at + Vector3(0, 1.2, 0), Vector3(0.4, 2.4, 0.4), Color(0.42, 0.30, 0.20))
			Beast.boulder(st, Transform3D(Basis(), at + Vector3(0, 3.6, 0)), Vector3(3.2, 3.4, 3.2), Color(0.32, 0.62, 0.28), k + 3, 8)
	else:
		var tall: float = {Works.RC: b.lot_storey, Works.PRECAST: b.lot_storey, Works.STEEL: b.lot_storey, Works.CORE: b.lot_storey, Works.BRICK: 3.2, Works.DECK: 3.0}[e[0]]
		var wide := Vector2(b.bays) * (3.0 if e[0] in [Works.BRICK, Works.DECK] else b.lot_bay) + Vector2(0.5, 0.5)
		var wall := City.PAINT[e[2]][0] as Color if e[2] >= 0 else b.wall
		var stripe := City.PAINT[e[2]][1] as Color if e[2] >= 0 else b.stripe
		for s in e[1]:
			var y: float = s * tall
			MeshUtil.add_box(st, Vector3(0, y + tall * 0.18, 0), Vector3(wide.x, tall * 0.36, wide.y), wall if e[0] != Works.DECK else Color(0.86, 0.86, 0.84))
			MeshUtil.add_box(st, Vector3(0, y + tall * 0.60, 0), Vector3(wide.x - 0.3, tall * 0.48, wide.y - 0.3), Color(0.16, 0.24, 0.34) if e[0] != Works.DECK else Color(0.22, 0.24, 0.27))
			MeshUtil.add_box(st, Vector3(0, y + tall * 0.92, 0), Vector3(wide.x + 0.06, tall * 0.16, wide.y + 0.06), stripe)
		MeshUtil.add_box(st, Vector3(0, e[1] * tall + 0.15, 0), Vector3(wide.x, 0.3, wide.y), wall.darkened(0.12))
	n.mesh = st.commit()
	n.material_override = MeshUtil.material()
	n.position = b.pos
	scene.add_child(n)
	_models[b] = n

# ---------------------------------------------------------------- the panel

func _choose(b: City.Building) -> void:
	_b = b
	if _ring: _ring.queue_free()
	_ring = null
	get_node("Side").visible = b != null
	if b == null: return
	_ring = Missions.Goal.new(maxf(b.size().x, b.size().z) * 0.5 + 2.4, Color(1.0, 0.80, 0.18, 0.9))
	_ring.tip.visible = false
	_ring.process_mode = Node.PROCESS_MODE_ALWAYS
	scene.add_child(_ring)
	_ring.position = Vector3(b.pos.x, 0.35, b.pos.z)
	_fill()

func _change(e: Array) -> void:
	edits[_b.lot] = e
	_model(_b)
	_fill()

func _fill() -> void:
	for c in _side.get_children(): c.free()
	var b := _b
	if _locked.has(b):
		var l := Front.text(Lang.t(_locked[b]), 20, Menu.PALE, true)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_side.add_child(l)
		_side.add_child(Front.button(Lang.t("Close"), _choose.bind(null), 18))
		_resize()
		return
	var e := _now(b).duplicate()
	var how := ways(b)
	if e[0] == -1:
		_side.add_child(Front.text(Lang.t("Trees grow here"), 22, Menu.GOLD, true))
		_side.add_child(Front.button(Lang.t("Build a house"), func(): _change([Works.RC, 3, 0, 0]), 20, true))
	else:
		_side.add_child(Front.text(Lang.t(HOW_NAMES[maxi(HOW.find(e[0]), 0)]), 24, Menu.GOLD, true))
		_side.add_child(Front.button(Lang.t("Build it another way"), func():
			var h: int = how[(how.find(e[0]) + 1) % how.size()]
			var list := storeys(b, h)
			var near: int = list[0]
			for n: int in list:
				if absi(n - e[1]) < absi(near - e[1]): near = n
			_change([h, near, e[2], 0]), 20))
		var list := storeys(b, e[0])
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 12)
		_side.add_child(row)
		for d: int in [-1, 1]:
			var i := clampi(list.find(e[1]) + d, 0, list.size() - 1)
			var bt := Front.button("−" if d < 0 else "+", func(): _change([e[0], list[i], e[2], 0]), 28)
			bt.custom_minimum_size.x = 64
			row.add_child(bt)
			if d < 0:
				var t := Front.text(Lang.f("%d storeys", [e[1]]), 22, Menu.PALE, true)
				t.custom_minimum_size.x = 120
				row.add_child(t)
		var g := GridContainer.new()
		g.columns = 4
		g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		_side.add_child(g)
		for k in City.PAINT.size():
			var s := Button.new()
			s.custom_minimum_size = Vector2(60, 44)
			for q in [["normal", Color.TRANSPARENT], ["hover", Color.WHITE], ["pressed", Menu.GOLD], ["focus", Menu.GOLD]]:
				var box := Menu._box(City.PAINT[k][0], Menu.GOLD if e[2] == k else q[1], 4)
				if q[0] == "focus": box.bg_color.a = 0.0
				s.add_theme_stylebox_override(q[0], box)
			s.pressed.connect(func(): _change([e[0], e[1], k, 0]))
			g.add_child(s)
		_side.add_child(Front.button(Lang.t("Plant trees instead"), func(): _change([-1, 1, -1, 0]), 18))
	_side.add_child(Front.button(Lang.t("As it was"), func():
		edits.erase(_b.lot)
		if City.edits.has(_b.lot): edits[_b.lot] = [_b.lot_works, _b.lot_floors, -1, 0]
		_model(_b)
		_fill(), 18))
	_side.add_child(Front.button(Lang.t("Close"), _choose.bind(null), 18))
	_resize()

func _resize() -> void:
	get_node("Side").reset_size()

func _finish() -> void:
	if edits == City.edits:
		front.back()
		return
	scene.keep_now()
	if Saves.on: Saves.copy(Saves.AUTO, Saves.LAST)
	var c: CityLife = scene.city
	Saves.pending = {"plan": edits, "hour": c.hour, "day": c.day, "speed": c.speed, "seed": scene._seed, "view": [_at, _yaw, _pitch, clampf(_far, 30.0, 300.0), scene.weapon]}
	Saves.straight = true
	front._swap()

# ---------------------------------------------------------------- the eye

func _pick(at: Vector2) -> void:
	var from: Vector3 = scene.cam.project_ray_origin(at)
	var way: Vector3 = scene.cam.project_ray_normal(at)
	var best: City.Building
	var near := INF
	for b in City.town_lots:     # by their boxes: houses that are only pictures have nothing a ray could hit
		var s := b.size()
		if _now(b)[0] == -1: s.y = 5.0
		var h = AABB(b.pos - Vector3(s.x * 0.5, 0, s.z * 0.5), s).intersects_ray(from, way)
		if h != null and from.distance_to(h) < near:
			near = from.distance_to(h)
			best = b
	scene.sfx.play("ui_click", scene.cam.global_position, -8.0)
	_choose(best)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if e.pressed: _moved = 0.0
			elif e.button_index == MOUSE_BUTTON_LEFT and _moved < 8.0: _pick(get_viewport().get_mouse_position())
			_drag = (1 if e.button_index == MOUSE_BUTTON_LEFT else 2) if e.pressed else 0
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: _far = maxf(_far * 0.92, 30.0)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _far = minf(_far * 1.08, 420.0)
	elif e is InputEventMouseMotion and _drag > 0:
		_moved += e.relative.length()
		if _drag == 1: _at -= Vector3(e.relative.x, 0, e.relative.y).rotated(Vector3.UP, _yaw) * _far * 0.0013
		else:
			_yaw -= e.relative.x * 0.005
			_pitch = clampf(_pitch - e.relative.y * 0.004, -1.5, -0.3)

func _process(dt: float) -> void:
	var real := dt / maxf(Engine.time_scale, 0.0001)
	var k := func(a: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) else 0.0
	var go := Vector2(k.call(KEY_D) - k.call(KEY_A), k.call(KEY_S) - k.call(KEY_W))
	for i in Input.get_connected_joypads():
		var r := Vector2(Input.get_joy_axis(i, JOY_AXIS_RIGHT_X), Input.get_joy_axis(i, JOY_AXIS_RIGHT_Y))
		if r.length() > 0.2: go = r
		_far = clampf(_far * (1.0 + (Input.get_joy_axis(i, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(i, JOY_AXIS_TRIGGER_RIGHT)) * real), 30.0, 420.0)
	_at += Vector3(go.x, 0, go.y).rotated(Vector3.UP, _yaw) * real * _far * 0.6
	_at = _at.clamp(Vector3(-City.EDGE, 0, -City.EDGE), Vector3(City.EDGE, 0, City.EDGE))
	_cross.visible = scene.pad
	scene.cam.fov = 50.0
	scene.cam.global_position = _at + Vector3(0, 0, _far).rotated(Vector3.RIGHT, _pitch).rotated(Vector3.UP, _yaw)
	scene.cam.look_at(_at)

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_X:      # the stick on the right moves, X picks
		_pick(get_viewport().get_visible_rect().size * 0.5)
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	if not is_instance_valid(scene) or not scene.is_inside_tree(): return
	for b in _models:
		if is_instance_valid(_models[b]): _models[b].queue_free()
		if not b.gone: _show_real(b, true)
	if is_instance_valid(_ring): _ring.queue_free()
	scene.cam.global_transform = _was[0]
	scene.cam.fov = _was[1]
	scene.menu.visible = _was[2]
	scene.hero._hud.visible = _was[3]
