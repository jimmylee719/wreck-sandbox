class_name Sfx
extends Node3D
## Sound effects: loads every clip in res://assets/sfx, groups variations by name
## ("debris_fall_1.ogg", "debris_fall_2.ogg" -> bank "debris_fall"), plays them from a pool of
## 3D players with random variation and per-bank rate limits so a 200-block collapse
## doesn't turn into noise.

const DIR := "res://assets/sfx/"
const VOICES := 28

var muted := false
var _banks := {}            # name -> Array[AudioStream]
var _pool: Array[AudioStreamPlayer3D] = []
var _started := {}          # player -> start time (for voice stealing)
var _last := {}             # bank -> last play time (real seconds)

## Two sliders in the settings: what the world sounds like, and the music.
static func buses() -> void:
	for n in ["World", "Music"]:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, n)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Master")

func _ready() -> void:
	buses()
	# master limiter: many hits at once must never clip
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, lim)
	for f in ResourceLoader.list_directory(DIR):
		if not (f.ends_with(".ogg") or f.ends_with(".wav")):
			continue
		var stream: AudioStream = load(DIR + f)
		var base := f.get_basename()
		var parts := base.rsplit("_", true, 1)
		var bank := parts[0] if parts.size() == 2 and parts[1].is_valid_int() else base
		if not _banks.has(bank):
			_banks[bank] = []
		_banks[bank].append(stream)
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"World"
		p.unit_size = 28.0
		p.max_db = 4.0
		p.max_distance = 400.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_LOGARITHMIC
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p)
		_pool.append(p)

func has(bank: String) -> bool:
	return _banks.has(bank)

func clip(bank: String) -> AudioStream:
	return _banks[bank][0] if _banks.has(bank) else null

func _now() -> float:
	return Time.get_ticks_usec() / 1_000_000.0

## Plays one variation of `bank` at `pos`. `min_gap` = seconds before this bank may play again.
func play(bank: String, pos: Vector3, volume_db := 0.0, pitch := 1.0, min_gap := 0.06, vary := 0.08) -> void:
	if muted or not _banks.has(bank):
		return
	var now := _now()
	if now - float(_last.get(bank, -99.0)) < min_gap:
		return
	_last[bank] = now
	var p := _free_voice()
	p.stop()
	p.stream = _banks[bank].pick_random()
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(1.0 - vary, 1.0 + vary)
	p.play()
	_started[p] = now

func _free_voice() -> AudioStreamPlayer3D:
	var oldest: AudioStreamPlayer3D = _pool[0]
	for p in _pool:
		if not p.playing:
			return p
		if float(_started.get(p, 0.0)) < float(_started.get(oldest, 0.0)):
			oldest = p
	return oldest

## A looping player (engine, wind). Positional when `parent` is a Node3D, else global.
func make_loop(bank: String, parent: Node, volume_db: float) -> Node:
	if not _banks.has(bank):
		return null
	var stream: AudioStream = _banks[bank][0].duplicate()
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var p: Node
	if parent is Node3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = &"World"
		p3.unit_size = 20.0
		p3.max_distance = 300.0
		p3.stream = stream
		p3.volume_db = volume_db
		p = p3
	else:
		var p2 := AudioStreamPlayer.new()
		p2.bus = &"World"
		p2.stream = stream
		p2.volume_db = volume_db
		p = p2
	parent.add_child(p)
	p.call("play")
	return p

func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, m)
