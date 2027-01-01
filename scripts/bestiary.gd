class_name Bestiary
extends Node3D
## All the giants one can call (C11), and the calling. The three that sleep under the town wake by themselves when somebody digs
## too deep (depths.gd); here the player whistles for any of them. Where it comes from is its own business.

const LIST := [                  # name, what it does
	["Reef King", "From the sea. A coral reef on two legs that spouts water."],
	["Lighthouse Crab", "From the sea. Walks sideways, with a lighthouse on its back."],
	["Ink Kraken", "From the sea. Eight arms and a lot of ink."],
	["Sky Manta", "Leaps out of the sea and flies. The wind of its wings sweeps the streets."],
	["Basalt Bear", "The volcano erupts and throws it into the town."],
	["Walking Mountain", "A hill at the edge of town stands up. When it stamps, everything jumps."],
	["Drill Mole", "From below. Dives under a house and comes up through it."],
	["Lava-back titan", "From below. Four legs, and it spits burning rock."],
	["Crystal-back titan", "From below. Its cousin, with a cold blue fire inside."],
	["Street-swallower worm", "From below. In and out of the street, in great leaps."],
	["Thunder Trio", "Out of a black cloud. Three heads: lightning, wind and hail."],
	["Prism Star", "From space. An eye among crystals, with a violet ray."],
	["Wind-up Rex", "By parcel post. A tin toy, far too big."]]
enum { REEF, CRAB, KRAKEN, MANTA, BEAR, MOUNTAIN, MOLE, LAVA, CRYSTAL, WORM, TRIO, PRISM, REX }
const AT_ONCE := 3

var scene: Node3D
var called: Array = []
var _home: Array = []            # gone, and soon forgotten
var _watch: Beast                # the eye goes to it as soon as there is something to see
var _eye := Vector3.ZERO

static func make(i: int) -> Beast:
	var b: Beast
	match i:
		REEF: b = ReefKing.new()
		CRAB: b = LighthouseCrab.new()
		KRAKEN: b = InkKraken.new()
		MANTA: b = SkyManta.new()
		BEAR: b = BasaltBear.new()
		MOUNTAIN: b = WalkingMountain.new()
		MOLE: b = DrillMole.new()
		WORM: b = Worm.new()
		TRIO: b = ThunderTrio.new()
		PRISM: b = PrismStar.new()
		REX: b = WindupRex.new()
		_:
			b = Brute.new()
			if i == CRYSTAL: crystal(b)
	return b

static func crystal(b: Beast) -> void:
	b.name_key = "Crystal-back titan"
	b.skin = Color(0.26, 0.34, 0.42)
	b.glow = Color(0.30, 0.85, 1.0, 0.0)
	b.tone = 0.88

func call_up(i: int, at: Vector3) -> Beast:
	if scene.depths.beasts.size() >= AT_ONCE:
		scene.response.say(Lang.t("Three giants at a time are enough: send one of them home first"), "", 0.0)
		return null
	var b := make(i)
	b.scene = scene
	at.y = City.height(at.x, at.z)
	if Land.shore(at.x, at.z) > -12.0:      # the player pointed at the water: the nearest dry place
		var q := Vector3(at.x, 0, at.z)
		for k in 200:
			if Land.shore(q.x, q.z) < -20.0: break
			q = q.move_toward(Vector3.ZERO, 8.0)
		at = Vector3(q.x, City.height(q.x, q.z), q.z)
	if b.has_method("place"): b.place(at)
	else:
		if absf(at.x) < 24.0: at.x = 30.0 * (1.0 if at.x > 0.0 else -1.0)      # clear of the metro
		b.home = Vector3(at.x, City.height(at.x, at.z) + Depths.SLEEP, at.z)
	scene.depths.release(b)
	called = called.filter(func(q): return is_instance_valid(q) and q.state != Beast.GONE)
	called.append(b)
	_watch = b
	_eye = scene.target
	return b

func _process(_dt: float) -> void:
	for q in called.duplicate():
		if is_instance_valid(q) and q.state != Beast.GONE: continue
		called.erase(q)
		if is_instance_valid(q): _home.append(q)
	for q in _home.duplicate():      # no lair to go back to; but the cleaners may still be at work on its shell
		if scene.war.litter.any(func(l): return l[0] == q): continue
		_home.erase(q)
		q.queue_free()
	if _watch == null: return
	if not is_instance_valid(_watch) or not _watch.alive() or scene.hero.on or scene.target.distance_to(_eye) > 25.0:
		_watch = null            # the player looks somewhere else
	elif _watch.seen():
		scene.follow(_watch)
		_watch = null
