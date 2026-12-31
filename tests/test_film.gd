extends SceneTree
## The film writer and the player's file, without a city.
##   godot --headless --path . --script res://tests/test_film.gd -- --part=1
var fails := 0
func check(name: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, info])
	if not ok: fails += 1

func _initialize() -> void:
	var pics := []
	for i in 48:
		var img := Image.create(320, 180, false, Image.FORMAT_RGB8)
		img.fill(Color.from_hsv(i / 48.0, 0.8, 0.9))
		img.fill_rect(Rect2i(i * 5, 60, 40, 40), Color.WHITE)
		pics.append([10.0 + i / 24.0, img.save_jpg_to_buffer(0.8)])
	var pcm := PackedByteArray()
	pcm.resize(44100 * 2 * 4)
	for i in 44100 * 2:
		var s := int(sin(i * TAU * 440.0 / 44100.0) * 9000.0)
		pcm.encode_s16(i * 4, s)
		pcm.encode_s16(i * 4 + 2, s)
	for slow: float in [1.0, 2.0]:
		var to := "user://test_film_%d.mov" % slow
		check("a film is written (%d x slower)" % slow, Recorder.film(to, pics, pcm, 44100, Vector2i(320, 180), slow) == OK, ProjectSettings.globalize_path(to))
		check("with everything in it", FileAccess.get_file_as_bytes(to).size() > pcm.size())
	check("two pictures are the least", Recorder.film("user://test_none.mov", [], pcm, 44100, Vector2i(320, 180)) != OK and not FileAccess.file_exists("user://test_none.mov"))
	# the player's file
	Saves.on = true
	Profile.file = "user://test_player.cfg"
	Profile.forget()
	Profile.settings.music = 0.3
	check("a new record", Profile.won("metro", 2, 3.0) and Profile.total() == 2)
	check("worse is no record and takes no star away", not Profile.won("metro", 1, 5.0) and Profile.total() == 2 and Profile.best.metro == 3.0)
	Profile.won("dark", 3, 1.0)
	Profile.wear = "builder"
	Profile.save()
	Profile.forget()
	Profile.load_()
	check("all of it comes back", Profile.total() == 5 and absf(Profile.settings.music - 0.3) < 0.01 and Profile.wear == "builder", str(Profile.stars))
	check("stars open the prizes", Missions.open("builder") and Missions.open("confetti") and not Missions.open("duck") and Arsenal.ours(Arsenal.CONFETTI) and not Arsenal.ours(Arsenal.DUCK))
	check("twelve missions, each with its name in Chinese", Missions.LIST.size() == 12 and Missions.LIST.all(func(m): return Lang.ZH.has(m.name) and Lang.ZH.has(m.what) and Lang.ZH.has(m.hint)))
	check("all the prizes can be won", Missions.PRIZES.all(func(p): return p[0] <= Missions.LIST.size() * 3 and Lang.ZH.has(p[2])))
	Profile.forget()
	Saves.on = false
	Profile.save()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
