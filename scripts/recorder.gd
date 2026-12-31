class_name Recorder
extends Node
## The last twenty seconds, always (D05): small pictures and the sound, kept in memory only until the player asks to see them
## again or to save them as a film. Nothing leaves the computer. The film is a QuickTime file of JPEG pictures and plain sound:
## it needs no foreign code to write and opens everywhere.

const SIZE := Vector2i(1280, 720)
const FPS := 24.0
const LONG := 20.0

var scene: Node3D
var on := false
var frames: Array = []           # [when, JPEG bytes], in order
var _sound: Array = []           # [when it ended, samples]
var _sub: SubViewport
var _rect: TextureRect
var _rd: RenderingDevice
var _cap: AudioEffectCapture
var _t := 0.0
var _next := 0.0
var _wait := 0
var _asked := 0                  # pictures on their way
var _lock := Mutex.new()
var _jobs: Array[int] = []

func setup(s: Node3D) -> void:
	scene = s
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rd = RenderingServer.get_rendering_device()
	if _rd == null or DisplayServer.get_name() == "headless": return
	_sub = SubViewport.new()
	_sub.size = SIZE
	_sub.disable_3d = true
	_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sub)
	_rect = TextureRect.new()
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_rect.size = SIZE
	_rect.texture = get_viewport().get_texture()
	_sub.add_child(_rect)
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectCapture: _cap = AudioServer.get_bus_effect(0, i)
	if _cap == null:
		_cap = AudioEffectCapture.new()
		_cap.buffer_length = 0.6
		AudioServer.add_bus_effect(0, _cap)
	_cap.clear_buffer()
	on = true

func wanted() -> bool:
	return on and bool(Profile.settings.replay) and not scene.front.busy()

func _process(dt: float) -> void:
	for i in range(_jobs.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_jobs[i]):
			WorkerThreadPool.wait_for_task_completion(_jobs[i])
			_jobs.remove_at(i)
	if not wanted():
		if _cap: _cap.clear_buffer()
		_wait = 3                # what was drawn last still has a page of the menu on it
		return
	_wait -= 1
	if _wait > 0: return
	_t += dt / maxf(Engine.time_scale, 0.0001)
	var n := _cap.get_frames_available()
	if n > 0: _sound.append([_t, _cap.get_buffer(n)])
	while not _sound.is_empty() and _sound[0][0] < _t - LONG - 0.5: _sound.pop_front()
	_lock.lock()
	while not frames.is_empty() and frames[0][0] < _t - LONG: frames.pop_front()
	_lock.unlock()
	if _t < _next or _asked > 3: return      # the computer is busy: rather a picture less
	_next = maxf(_next + 1.0 / FPS, _t)
	_sub.render_target_update_mode = SubViewport.UPDATE_ONCE
	_grab(_t)

func _grab(when: float) -> void:
	_asked += 1
	await RenderingServer.frame_post_draw
	if not is_inside_tree(): return
	if scene.front.busy():
		_asked -= 1
		return
	var tex := RenderingServer.texture_get_rd_texture(_sub.get_texture().get_rid())
	if not tex.is_valid() or _rd.texture_get_data_async(tex, 0, _came.bind(when)) != OK: _asked -= 1

func _came(data: PackedByteArray, when: float) -> void:
	_asked -= 1
	if data.size() != SIZE.x * SIZE.y * 4: return
	_jobs.append(WorkerThreadPool.add_task(func():
		var jpg := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8, data)
		jpg.convert(Image.FORMAT_RGB8)
		var b := jpg.save_jpg_to_buffer(0.84)
		_lock.lock()
		var i := frames.size()
		while i > 0 and frames[i - 1][0] > when: i -= 1
		frames.insert(i, [when, b])
		_lock.unlock(), false, "replay"))

## For the page that shows it: [pictures, sound (16 bit stereo), samples a second]. The last `long` seconds.
func take(long: float) -> Array:
	for j in _jobs: WorkerThreadPool.wait_for_task_completion(j)
	_jobs.clear()
	if frames.is_empty(): return [[], PackedByteArray(), 44100]
	var end: float = frames[-1][0]
	var pics := frames.filter(func(f): return f[0] >= end - long)
	var rate := int(AudioServer.get_mix_rate())
	var all := PackedVector2Array()
	var stop: float = _sound[-1][0] if not _sound.is_empty() else end
	for q in _sound: all.append_array(q[1])
	var from := maxi(all.size() - int((stop - float(pics[0][0])) * rate), 0)
	var upto := mini(from + int((end - float(pics[0][0]) + 1.0 / FPS) * rate), all.size())
	var pcm := PackedByteArray()
	pcm.resize(maxi(upto - from, 0) * 4)
	for i in range(from, upto):
		pcm.encode_s16((i - from) * 4, int(clampf(all[i].x, -1.0, 1.0) * 32767.0))
		pcm.encode_s16((i - from) * 4 + 2, int(clampf(all[i].y, -1.0, 1.0) * 32767.0))
	return [pics, pcm, rate]

func _exit_tree() -> void:
	for j in _jobs: WorkerThreadPool.wait_for_task_completion(j)
	_jobs.clear()

# ---------------------------------------------------------------- the film

static var place := ""           # a test keeps its films and pictures to itself
static func folder(kind: int) -> String:
	if place != "": return place
	var d := OS.get_system_dir(kind)
	if d == "" or not DirAccess.dir_exists_absolute(d): d = ProjectSettings.globalize_path("user://")
	d = d.path_join("Wreck Sandbox")
	DirAccess.make_dir_recursive_absolute(d)
	return d

static func stamp() -> String:
	return Time.get_datetime_string_from_system().replace("T", " ").replace(":", ".")

static func _atom(name_: String, body: PackedByteArray) -> PackedByteArray:
	var s := StreamPeerBuffer.new()
	s.big_endian = true
	s.put_u32(body.size() + 8)
	s.put_data(name_.to_ascii_buffer())
	s.put_data(body)
	return s.data_array

## Numbers one after another: ints are 32 bits, [n] is 16 bits, strings and byte arrays as they are.
static func _bytes(list: Array) -> PackedByteArray:
	var s := StreamPeerBuffer.new()
	s.big_endian = true
	for v in list:
		if v is Array: s.put_u16(int(v[0]) & 0xffff)
		elif v is String: s.put_data(v.to_ascii_buffer())
		elif v is PackedByteArray: s.put_data(v)
		else: s.put_u32(int(v))
	return s.data_array

const UNIT := [0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x40000000]
const SCALE := 2400

## slow: 1 as it was, 2 half as fast (the sound goes with it, lower).
static func film(path: String, pics: Array, pcm: PackedByteArray, rate: int, size: Vector2i, slow := 1.0) -> Error:
	if pics.size() < 2: return ERR_INVALID_DATA
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return FileAccess.get_open_error()
	f.big_endian = true
	f.store_buffer(_atom("ftyp", _bytes(["qt  ", 0x20050300, "qt  "])))
	var total := pcm.size()
	for p in pics: total += p[1].size()
	f.store_32(total + 8)
	f.store_buffer("mdat".to_ascii_buffer())
	var places := []
	var sizes := []
	var last: float = pics[0][0]
	var times := []              # [count, how long]
	var long := 0
	for i in pics.size():
		places.append(f.get_position())
		sizes.append(pics[i][1].size())
		f.store_buffer(pics[i][1])
		var d: float = (float(pics[i + 1][0]) - float(pics[i][0])) if i + 1 < pics.size() else 1.0 / FPS
		var upto := roundi((float(pics[i][0]) + d - last) * slow * SCALE)
		times.append_array([1, maxi(upto - long, 1)])
		long += maxi(upto - long, 1)
	var pcm_at := f.get_position()
	f.store_buffer(pcm)
	var n := pcm.size() / 4
	var hz := int(rate / slow)
	var tracks := PackedByteArray()
	var dinf := _atom("dinf", _atom("dref", _bytes([0, 1, 12, "alis", 1])))
	for k in 2:
		if k == 1 and n == 0: break
		var dur := long if k == 0 else int(float(n) / hz * SCALE)
		var tkhd := _atom("tkhd", _bytes([0xf, 0, 0, k + 1, 0, dur, 0, 0, [0], [0], [0x100 if k else 0], [0]] + UNIT + [size.x << 16 if k == 0 else 0, size.y << 16 if k == 0 else 0]))
		var mdhd := _atom("mdhd", _bytes([0, 0, 0, SCALE if k == 0 else hz, long if k == 0 else n, [0], [0]]))
		var hdlr := _atom("hdlr", _bytes([0, "mhlr", "vide" if k == 0 else "soun", 0, 0, 0]) + PackedByteArray([0]))
		var head: PackedByteArray
		var stbl: PackedByteArray
		if k == 0:
			head = _atom("vmhd", _bytes([1, [0x40], [0x8000], [0x8000], [0x8000]]))
			var name_ := PackedByteArray([4]) + "JPEG".to_ascii_buffer()
			name_.resize(32)
			stbl = _atom("stsd", _bytes([0, 1]) + _atom("jpeg", _bytes([0, [0], [1], 0, 0, 512, 512, [size.x], [size.y], 0x480000, 0x480000, 0, [1], name_, [24], [0xffff]])))
			stbl += _atom("stts", _bytes([0, pics.size()] + times))
			stbl += _atom("stsc", _bytes([0, 1, 1, 1, 1]))
			stbl += _atom("stsz", _bytes([0, 0, pics.size()] + sizes))
			stbl += _atom("stco", _bytes([0, pics.size()] + places))
		else:
			head = _atom("smhd", _bytes([0, [0], [0]]))
			stbl = _atom("stsd", _bytes([0, 1]) + _atom("sowt", _bytes([0, [0], [1], 0, 0, [2], [16], [0], [0], hz << 16])))
			stbl += _atom("stts", _bytes([0, 1, n, 1]))
			stbl += _atom("stsc", _bytes([0, 1, 1, n, 1]))
			stbl += _atom("stsz", _bytes([0, 4, n]))
			stbl += _atom("stco", _bytes([0, 1, pcm_at]))
		tracks += _atom("trak", tkhd + _atom("mdia", mdhd + hdlr + _atom("minf", head + dinf + _atom("stbl", stbl))))
	var mvhd := _atom("mvhd", _bytes([0, 0, 0, SCALE, long, 0x10000, [0x100], [0], 0, 0] + UNIT + [0, 0, 0, 0, 0, 0, 3]))
	f.store_buffer(_atom("moov", mvhd + tracks))
	return f.get_error()
