# Changelog

每次更新一段，最新的在最上面：版本、日期、這版新增什麼、一句「這版最好看的一刻」。
發佈流程（README「每次更新的發佈流程」）：寫這一段 → 改 `project.godot` 的 `config/version` → commit → `git tag v<版本>` → `zsh tools/record_release.sh <版本>`。
`record_release.sh` 會把這一段放進 `media/releases/<版本>/release.json`，shorts-pilot 拿來寫開發日誌。

## 0.3.4 — 2026-12-24 — Coast road & night
- 954 new pieces: a road around the whole island that joins the ends of the streets, with kerbs, a dashed centre line and a footpath on the sea side, 56 street lamps and 7 traffic lights at the four crossings.
- Night: press N and the sun goes down, the lamps flicker on one after another, two out of three tower windows light up and stars come out. TNT charges blink red in the dark, and the fireball lights up the whole street.
- Traffic lights run green, amber, red, and never give both streets a go at once. Lamps and traffic lights are loose, heavy objects: hit one hard enough and it falls, light and all.
- Both clips now go from day to night and back: the build clip follows the paving crew round the island until the two ends meet, then the lamps come on; the wrecking demo brings the tower down after dark.
- Fixed: in the rewind the crane rope floated free of the boom and the ball for a moment. A palm no longer grows into the lifeguard tower's roof.
- **Best moment:** the last road slab closes the ring, the sky turns orange, and the lamps light up all the way round the island.

## 0.3.3 — 2026-12-23 — Beach & sunlight
- 1205 new pieces: 57 palm trees around the coast and along the streets, a wooden boardwalk with a rope rail, sun umbrellas with loungers, surfboards and a yellow lifeguard tower on the main beach.
- Palms sway in the wind, and a TNT blast bends them: the shock wave reaches the near ones first, then the beach.
- Umbrellas and loungers are loose, so anything heavy knocks them over.
- Fixed: half of the faces of every box were lit from the wrong side, so roofs, pavements and sunny walls looked grey. The sun now lights them properly; the Short opens in the old light and sweeps to the new one.
- The demo sets nine charges instead of six and fires them earlier, so the tower comes down floor by floor before the rewind.
- **Best moment:** the fixed sunlight sweeps across the grey town and everything turns bright.

## 0.3.2 — 2026-12-22 — Island
- The flat grid is gone: the town now stands on an island. 480 new pieces: a ring of sand that slopes into the water, lawns on every block, and turquoise sea with gentle waves, breakers and a foam line, out to the horizon.
- The build recording pulls back to show the whole island while the sand drops in and the water rises ring by ring.
- Crane now works its wrecking ball like a real crawler crane: the fake "pump" force is gone, the ball is a true pendulum, and the operator swings it sideways by slewing in rhythm with it (Shift = auto-swing), with eased, speed-limited slew/luff/hoist.
- A boom anti-collision limiter keeps the boom and head at least 1.5 m from every building; in the demo the crane swings clear before the blast. The ball is heavier (70 kg) and its rope sags when slack.
- Fixed: pavements no longer run across the streets, and no building or tree stands on a street any more.
- Polish made after the v0.3.2 tag (in the recordings): TNT is a rolling fireball that cools from white-hot to soot instead of flat yellow spheres; the collapse demo throws a third heavy ball and gives the tower time to fall all the way down; lawns grow out of the ground instead of dropping through buildings.
- **Best moment:** the bare town floats on an empty grid, then the beach closes around it and the ocean wells up to the horizon.

## 0.3.1 — 2026-12-21 — Roadmap & build clips
- ROADMAP.md: the town gets built one small item a day (Phase A: shops, gas station, water tower, bridge, park ...), then each area gets its own destruction (Phase B: score, car crush, chain reactions, missions).
- Every piece of the town is tagged with the roadmap item that added it.
- New build recording: today's part drops into the town piece by piece, floor by floor, while the camera circles once, then rewinds so the clip loops.
- **Best moment:** the glass tower rises out of the empty lawn, 266 blocks dropping into place floor by floor.

## 0.3.0 — 2026-12-21 — Glass
- Breakable windows: all 140 panes shatter when hit, blasted, torn off or jolted by a landing floor. Shiny glass slivers spray out, bounce and glitter on the street; the frame is left dark with jagged glass teeth, and each pane plays its own glass-break sound.
- **Best moment:** the wrecking ball punches the wall and a sparkling waterfall of glass pours down onto the street.

## 0.2.0 — 2026-12-20 — Feel & sound
- Camera shake builds up from every hit and settles smoothly; big hits get a split-second slow-motion freeze; the TNT blast punches the camera in.
- Concrete chips fly off when the ball smashes a wall; falling floors throw up big dust clouds.
- Sound: wrecking-ball impacts, cracking concrete, breaking glass, rubble, the collapse rumble, TNT fuse and blast, the crane's diesel engine (louder when it works), cable creak, wind. Every sound has 2–3 takes picked at random.
- K = camera shake 100/50/0 %, M = mute.
- Release recorder: one command records a looping 9:16 Short, a 30 s 16:9 trailer and store screenshots.
- **Best moment:** the TNT goes off, the camera punches in, and the whole tower leans over with a deep rumble — then rewinds back to new.

## 0.1.0 — 2026-12-20 — First playable
- A 7-storey building of 266 blocks and 863 breakable links: columns strongest, slabs medium, walls weakest.
- Walls break first and columns hold; lose a storey and the floors above pancake one by one, or the tower topples to one side.
- Crane with a swinging wrecking ball (let go with Space), heavy balls on left click, TNT on right click, R resets.
- **Best moment:** blowing out one side of the ground floor and watching the whole building tip over.
