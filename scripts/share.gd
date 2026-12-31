class_name Share
extends Control
## Two pages for showing off (D05): the replay with its film, and the camera.

enum { REPLAY, CAMERA }
const LOOKS := ["As it is", "Bright", "Old film", "Black and white", "Comic"]

var scene: Node3D
var front: Front
var kind := REPLAY
# the replay
var _all := []
var _pics := []
var _pcm: PackedByteArray
var _rate := 44100
var _long := 10.0
var _slow := 1.0
var _at := 0.0
var _seen := -1
var _show: TextureRect
var _bar: ProgressBar
var _player: AudioStreamPlayer
var _busy := -1
var _path := ""
var _ok := OK
# the camera
var _was: Array = []
var _yaw := 0.0
var _pitch := 0.0
var _from := Vector3.ZERO
var _look := 0
var _roll := 0.0
var _drag := false
var _bottom: Control
var _flash: ColorRect

static func page(f: Front, what: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	var s := Share.new()
	s.front = f
	s.scene = f.scene
	s.kind = what
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	v.set_meta("page", s)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 10)
	v.alignment = BoxContainer.ALIGNMENT_END
	s.add_child(v)
	if what == REPLAY: s._replay(v)
	else: s._camera(v)
	return v

func _row(v: VBoxContainer) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 10)
	v.add_child(r)
	return r

# ---------------------------------------------------------------- the last twenty seconds

func _replay(v: VBoxContainer) -> void:
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_show = TextureRect.new()
	_show.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_show.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_show.custom_minimum_size = Vector2(1120, 630)
	_show.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_show)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(1120, 10)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.add_theme_stylebox_override("background", Menu._box(Color(0.2, 0.25, 0.36), Color.TRANSPARENT, 0))
	_bar.add_theme_stylebox_override("fill", Menu._box(Menu.GOLD, Color.TRANSPARENT, 0))
	v.add_child(_bar)
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_all = scene.recorder.take(Recorder.LONG)
	var r := _row(v)
	var len_ := Front.button("", func(): pass, 20)
	var name_len := func(): len_.text = Lang.f("Last %d seconds", [int(_long)])
	len_.pressed.connect(func():
		_long = {5.0: 10.0, 10.0: 20.0, 20.0: 5.0}[_long]
		name_len.call()
		_cut())
	name_len.call()
	var speed := Front.button("", func(): pass, 20)
	var name_speed := func(): speed.text = "%s: %s" % [Lang.t("Speed"), {1.0: "1×", 2.0: "½×", 4.0: "¼×"}[_slow]]
	speed.pressed.connect(func():
		_slow = {1.0: 2.0, 2.0: 4.0, 4.0: 1.0}[_slow]
		name_speed.call()
		_play())
	name_speed.call()
	r.add_child(Front.button(Lang.t("Save the film"), _save, 22, true))
	r.add_child(len_)
	r.add_child(speed)
	r.add_child(Front.button(Lang.t("Back"), front.back, 20))
	_cut()

func _cut() -> void:
	var end: float = _all[0][-1][0] if not _all[0].is_empty() else 0.0
	_pics = _all[0].filter(func(f): return f[0] >= end - _long)
	_rate = _all[2]
	if _pics.is_empty(): return
	var skip := int((float(_pics[0][0]) - float(_all[0][0][0])) * _rate) * 4
	_pcm = _all[1].slice(mini(skip, _all[1].size()))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.stereo = true
	w.mix_rate = _rate
	w.data = _pcm
	_player.stream = w
	_play()

func _play() -> void:
	_at = 0.0
	_seen = -1
	if not _pcm.is_empty():
		_player.pitch_scale = 1.0 / _slow
		_player.play.call_deferred()      # the page may not be up yet

func _save() -> void:
	if _busy != -1 or _pics.size() < 2: return
	_path = Recorder.folder(OS.SYSTEM_DIR_MOVIES).path_join("Wreck Sandbox %s.mov" % Recorder.stamp())
	front.toast(Lang.t("Saving..."), 9.0)
	_busy = WorkerThreadPool.add_task(func(): _ok = Recorder.film(_path, _pics, _pcm, _rate, Recorder.SIZE, _slow), false, "film")

# ---------------------------------------------------------------- the camera

func _camera(v: VBoxContainer) -> void:
	var cam: Camera3D = scene.cam
	_was = [cam.global_transform, cam.fov, scene.menu.visible, scene.hero._hud.visible]
	scene.menu.visible = false
	scene.hero._hud.visible = false
	_from = cam.global_position
	var e := cam.global_basis.get_euler()
	_yaw = e.y
	_pitch = e.x
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	_bottom = v
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.offset_bottom = -26
	v.add_child(Front.outlined(Lang.t("Drag: look   Wheel: zoom   W A S D: move   Q E: tilt"), 18))
	var r := _row(v)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(Front.button(Lang.t("Take the picture"), _snap, 24, true))
	var look := Front.button("%s: %s" % [Lang.t("Look"), Lang.t(LOOKS[0])], func(): pass, 20)
	look.pressed.connect(func():
		_look = (_look + 1) % LOOKS.size()
		look.text = "%s: %s" % [Lang.t("Look"), Lang.t(LOOKS[_look])]
		_dress())
	r.add_child(look)
	r.add_child(Front.button(Lang.t("Back"), front.back, 20))

func _dress() -> void:
	var e: Environment = scene._env
	e.adjustment_enabled = _look > 0
	e.adjustment_brightness = [1.0, 1.06, 1.02, 1.05, 1.10][_look]
	e.adjustment_contrast = [1.0, 1.10, 1.08, 1.18, 1.45][_look]
	e.adjustment_saturation = [1.0, 1.35, 0.35, 0.0, 1.7][_look]
	e.adjustment_color_correction = null
	if _look == 2:               # everything goes brown
		var g := GradientTexture1D.new()
		g.gradient = Gradient.new()
		g.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.gradient.colors = PackedColorArray([Color(0.10, 0.05, 0.02), Color(0.62, 0.48, 0.32), Color(1.0, 0.95, 0.82)])
		e.adjustment_color_correction = g

func _gui_input(e: InputEvent) -> void:
	if kind != CAMERA: return
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]: _drag = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: scene.cam.fov = maxf(scene.cam.fov * 0.93, 12.0)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: scene.cam.fov = minf(scene.cam.fov * 1.07, 95.0)
	elif e is InputEventMouseMotion and _drag:
		_yaw -= e.relative.x * 0.0035
		_pitch = clampf(_pitch - e.relative.y * 0.0035, -1.5, 1.5)

func _snap() -> void:
	_bottom.visible = false
	front._toast_for = 0.0
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_path = Recorder.folder(OS.SYSTEM_DIR_PICTURES).path_join("Wreck Sandbox %s.png" % Recorder.stamp())
	var ok := img.save_png(_path)
	_bottom.visible = true
	_bottom.find_children("*", "Button", true, false)[0].grab_focus()
	_flash.color.a = 0.9
	scene.sfx.play("ui_click", scene.cam.global_position, 0.0, 0.7)
	front.toast(Lang.t("Saved in your pictures folder") if ok == OK else Lang.t("It could not be saved"), 3.0)

func _process(dt: float) -> void:
	var real := dt / maxf(Engine.time_scale, 0.0001)
	if kind == REPLAY:
		if not _pics.is_empty():
			var t0: float = _pics[0][0]
			var long: float = float(_pics[-1][0]) - t0
			_at += real / _slow
			if _at > long + 0.4: _play()
			var i := 0
			while i + 1 < _pics.size() and float(_pics[i + 1][0]) - t0 <= _at: i += 1
			if i != _seen:
				_seen = i
				var img := Image.new()
				if img.load_jpg_from_buffer(_pics[i][1]) == OK:
					if _show.texture is ImageTexture and _show.texture.get_size() == Vector2(img.get_size()): _show.texture.update(img)
					else: _show.texture = ImageTexture.create_from_image(img)
			_bar.value = _at / maxf(long, 0.1) * 100.0
		if _busy != -1 and WorkerThreadPool.is_task_completed(_busy):
			WorkerThreadPool.wait_for_task_completion(_busy)
			_busy = -1
			front.toast(Lang.t("Saved in your films folder") if _ok == OK else Lang.t("It could not be saved"), 4.0)
			if _ok == OK and not OS.has_feature("mobile") and Recorder.place == "": OS.shell_show_in_file_manager(_path)
		return
	_flash.color.a = maxf(_flash.color.a - real * 2.5, 0.0)
	var k := func(a: Key) -> float: return 1.0 if Input.is_physical_key_pressed(a) else 0.0
	var go := Vector3(k.call(KEY_D) - k.call(KEY_A), 0, k.call(KEY_S) - k.call(KEY_W))
	_roll = clampf(_roll + (k.call(KEY_Q) - k.call(KEY_E)) * real * 0.8, -0.8, 0.8)
	for i in Input.get_connected_joypads():
		var l := Vector2(Input.get_joy_axis(i, JOY_AXIS_LEFT_X), Input.get_joy_axis(i, JOY_AXIS_LEFT_Y))
		var r := Vector2(Input.get_joy_axis(i, JOY_AXIS_RIGHT_X), Input.get_joy_axis(i, JOY_AXIS_RIGHT_Y))
		if l.length() > 0.2: go = Vector3(l.x, 0, l.y)
		if r.length() > 0.2:
			_yaw -= r.x * real * 1.4
			_pitch = clampf(_pitch - r.y * real * 1.2, -1.5, 1.5)
		scene.cam.fov = clampf(scene.cam.fov * (1.0 + (Input.get_joy_axis(i, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(i, JOY_AXIS_TRIGGER_RIGHT)) * real), 12.0, 95.0)
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	_from += b * go * real * clampf((_from.y - City.height(_from.x, _from.z)) * 0.8, 4.0, 90.0)
	_from.y = clampf(_from.y, City.height(_from.x, _from.z) + 0.4 if scene.terrain.solid_at(Vector3(_from.x, City.height(_from.x, _from.z) - 0.8, _from.z)) else -50.0, 700.0)
	scene.cam.global_transform = Transform3D(b * Basis(Vector3.BACK, _roll), _from)

func _exit_tree() -> void:
	if kind == CAMERA and not _was.is_empty():
		_look = 0
		_dress()
		scene.cam.global_transform = _was[0]
		scene.cam.fov = _was[1]
		scene.menu.visible = _was[2]
		scene.hero._hud.visible = _was[3]
	if _busy != -1: WorkerThreadPool.wait_for_task_completion(_busy)
