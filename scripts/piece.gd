class_name Piece
extends RigidBody3D
## One block of a destructible structure. Frozen (static, free to simulate) until it loses support.

var structure: Structure
var kind := 0
var level := 0
var half := Vector3.ONE  # half extents, for distance tests
var links: Array = []
var released := false
var prev_vel := Vector3.ZERO
var behind := 1.0         # tonnes behind each square metre that meets the air (matter.gd)
var grace := 0
var idle := 0             # ticks it has hardly moved
var baled := false        # drawn together with the others at the moment (structure.gd)
var rested := false       # rubble that has come to lie still: fixed in place until something disturbs it
var let_go := 0           # times it was found at rest on nothing and dropped, without getting anywhere
var let_at := Vector3.ZERO
var ball_hit := false
var home := false          # a wall whose window is lit at night
var rank := 0.0            # its light is on while more than this share of the building's windows is lit
var lit := true
var glass := false      # wall with an unbroken window pane
var had_glass := false
var number := 0        # its place in the list when the building was put together: the same every time
var along_x := false
var part: Works.Part   # its drawing in the plan (none: the plain concrete building of structure.gd)
var role := 0          # what it does (Works.POST...)
var skin := false
var room := -1         # a floor: what is standing on it (rooms.gd)
var need := 0          # this many of the parts it rests on must be there
var rests: Array = []  # the links to them

func intact_count() -> int:
	var n := 0
	for l in links:
		if not l.broken:
			n += 1
	return n
