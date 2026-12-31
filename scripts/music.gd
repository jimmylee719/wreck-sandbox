class_name Music
extends Node
## Three pieces (D04): one for the title, one for the city, one for when things get wild. One fades into the other.

const DIR := "res://assets/music/"
const LOUD := {"menu": -8.0, "sandbox_loop": -11.0, "action_loop": -9.0}

var scene: Node3D
var now := ""
var _players := {}
var _wild := 0.0                 # seconds the excitement still lasts

func setup(s: Node3D) -> void:
	scene = s
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless": return
	for k: String in LOUD:
		if not ResourceLoader.exists(DIR + k + ".ogg"): continue
		var a := AudioStreamPlayer.new()
		a.stream = load(DIR + k + ".ogg")
		a.stream.loop = true
		a.bus = &"Music"
		a.volume_db = -60.0
		add_child(a)
		_players[k] = a

func want() -> String:
	if scene.front.title: return "menu"
	return "action_loop" if _wild > 0.0 else "sandbox_loop"

func _process(dt: float) -> void:
	var real := dt / maxf(Engine.time_scale, 0.0001)
	_wild -= real
	if scene.response.level >= 3 or not scene.war.threats.is_empty(): _wild = 14.0
	now = want()
	for k: String in _players:
		var a: AudioStreamPlayer = _players[k]
		var to: float = LOUD[k] if k == now else -60.0
		if k == now and not a.playing: a.play()
		a.volume_db = move_toward(a.volume_db, to, real * (26.0 if k == now else 18.0))
		if a.playing and a.volume_db <= -59.0: a.stop()
