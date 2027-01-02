class_name Animals
extends Node3D
## The animals of the farms and of the zoo (C37, C38). Each has a pen, grazes, wanders, lies down, goes in for the night.
## A bang frightens them; if the fence is down they are off, and come home when it is quiet again. Nothing ever hurts them:
## one that is thrown through the air sits there dizzy for a moment and gets up.
## All of a kind are one MultiMesh. Far from the player they think and move rarely.

enum { STAND, WALK, LIE, FLEE, FLY, DIZZY, LOOSE, HOME, INSIDE }
const FAR := 260.0
const NOWHERE := Transform3D(Vector3(0.001, 0, 0), Vector3(0, 0.001, 0), Vector3(0, 0, 0.001), Vector3(0, -90, 0))
## walking, running, length of the legs, how far the head goes down, half its length, how deep it sinks into water, its voice
const KINDS := {
	"cow": [0.9, 5.0, 0.75, 1.05, 1.2, 0.0, "cow_moo"], "sheep": [0.8, 5.0, 0.42, 0.9, 0.7, 0.0, "sheep_baa"], "pig": [0.8, 4.6, 0.32, 0.5, 0.7, 0.0, "pig_oink"],
	"horse": [1.3, 9.0, 1.0, 1.35, 1.2, 0.0, "horse_neigh"], "hen": [0.7, 3.6, 0.16, 1.1, 0.25, 0.0, ""], "sheepdog": [2.4, 8.0, 0.30, 0.6, 0.45, 0.0, "dog_bark"],
	"elephant": [1.0, 5.0, 1.35, 0.35, 2.0, 0.0, "elephant"], "giraffe": [1.2, 7.5, 1.9, 1.5, 1.5, 0.0, ""], "zebra": [1.2, 9.0, 0.9, 1.3, 1.1, 0.0, ""],
	"lion": [0.9, 8.0, 0.62, 0.35, 1.0, 0.0, "lion_roar"], "monkey": [1.5, 6.0, 0.30, 0.5, 0.4, 0.0, "monkeys"], "penguin": [0.5, 2.2, 0.12, 0.6, 0.25, 0.55, ""],
	"hippo": [0.7, 4.5, 0.45, 0.35, 1.4, 1.05, ""], "flamingo": [0.6, 4.0, 0.85, 2.2, 0.35, 0.45, ""], "panda": [0.6, 4.0, 0.36, 0.5, 0.75, 0.0, ""],
	"sealion": [0.9, 4.0, 0.16, 0.35, 0.8, 0.45, ""], "goat": [1.0, 5.0, 0.42, 0.8, 0.6, 0.0, "sheep_baa"], "rabbit": [1.2, 5.0, 0.10, 0.3, 0.22, 0.0, ""]}

class Pen:
	var name := ""
	var rect: Rect2
	var gate := Vector3.INF      # middle of the gate; INF: there is no fence
	var out := Vector3.ZERO      # from the gate outwards
	var way: Array[Vector3] = [] # from the gate to the barn; empty: they sleep out here
	var water := Rect2()
	var items: Array[Scenery.Item] = []
	var door: MeshInstance3D
	var shut := Transform3D.IDENTITY
	var open := 0.0              # seconds the gate stays open
	var broken := false
	var upset := 0.0             # seconds since something frightened them, counted down
	var up := 6.0
	var bed := 19.0
	var here: Array[Critter] = []
	var helper: People.Person    # looks after them and mends the fence
	var mending := 0.0

class Critter:
	var kind := ""
	var n := 0                   # which of its kind
	var pen: Pen
	var pos := Vector3.ZERO
	var dir := Vector3.FORWARD
	var goal := Vector3.ZERO
	var way: Array[Vector3] = []
	var state := STAND
	var time := 0.0
	var v := 0.0
	var stride := 0.0
	var head := 0.0              # down
	var lie := 0.0
	var size := 1.0
	var vel := Vector3.ZERO
	var spin := 0.0
	var fear := Vector3.INF
	var still := false           # drawn as it is, nothing to do

var scene: Node3D
var pens: Array[Pen] = []
var all: Array[Critter] = []
var loose: Array[Critter] = []     # outside their pen: drivers have to look out
var escaped := 0                 # so many have got out / come home, all told
var returned := 0
var thrown := 0
var mended := 0
var _mm := {}
var _count := {}
var _tick := 0
var _far := []

# ---------------------------------------------------------------- what they look like

static func _mesh(kind: String, f: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	f.call(func(what: int, phase: float, joint: Vector2, c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY):
		st.set_uv(Vector2(what, phase))
		st.set_uv2(joint)
		MeshUtil.add_box(st, c, s, col, b))
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/animal.gdshader")
	m.set_shader_parameter("hip", KINDS[kind][2])
	m.set_shader_parameter("light", 0.0 if kind in ["elephant", "hippo"] else 1.0)
	m.set_shader_parameter("graze", KINDS[kind][3])
	st.set_material(m)
	return st.commit()

## How fast the legs go so that no hoof slides: animal.gdshader has the same numbers. `l`: how long the legs are.
static func gait(v: float, l: float) -> float:
	var go := clampf(v / 2.2, 0.0, 1.0)
	return minf(PI * lerpf(0.68, 0.42, go) * v / maxf(l * 0.5 * pow(go, 0.4), 0.03), 26.0)

static func _legs(box: Callable, h: float, x: float, z0: float, z1: float, w: float, col: Color, hoof: Color) -> void:
	for s: float in [-1.0, 1.0]:
		for z: float in [z0, z1]:
			var ph := 0.0 if s * (1.0 if z == z0 else -1.0) > 0.0 else PI
			box.call(1, ph, Vector2(h, z), Vector3(s * x, h * 0.765, z), Vector3(w * 1.08, h * 0.51, w * 1.12), col)
			box.call(1, ph, Vector2(h, z), Vector3(s * x, h * 0.29, z), Vector3(w * 0.94, h * 0.42, w * 0.94), col)
			box.call(1, ph, Vector2(h, z), Vector3(s * x, h * 0.07, z), Vector3(w * 1.08, h * 0.14, w * 1.12), hoof)

static func _eyes(box: Callable, joint: Vector2, c: Vector3, x: float, r: float) -> void:
	for s: float in [-1.0, 1.0]:
		box.call(2, 0.0, joint, c + Vector3(s * x, 0, 0), Vector3(r * 0.5, r, r), Color(0.05, 0.05, 0.06))

static func mesh_of(kind: String) -> ArrayMesh:
	var shape := func(box: Callable) -> void:
		var w := Color.WHITE
		var ink := Color(0.10, 0.10, 0.11)
		match kind:
			"cow":
				_legs(box, 0.75, 0.27, -0.62, 0.62, 0.17, w, ink)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 1.08, 0), Vector3(0.80, 0.76, 1.75), w)
				for q: Array in [[Vector3(0.25, 1.28, -0.3), Vector3(0.34, 0.40, 0.6)], [Vector3(-0.28, 1.12, 0.35), Vector3(0.30, 0.50, 0.55)], [Vector3(0.24, 1.0, 0.62), Vector3(0.36, 0.36, 0.42)]]:
					box.call(0, 0.0, Vector2.ZERO, q[0], q[1], Color(0.16, 0.13, 0.13))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.68, 0.48), Vector3(0.34, 0.16, 0.36), Color(0.95, 0.68, 0.66))
				var j := Vector2(1.25, -0.80)
				box.call(2, 0.0, j, Vector3(0, 1.34, -0.98), Vector3(0.36, 0.42, 0.52), w, Basis(Vector3.RIGHT, 0.35))
				box.call(2, 0.0, j, Vector3(0, 1.52, -1.34), Vector3(0.38, 0.40, 0.46), Color(0.16, 0.13, 0.13))
				box.call(2, 0.0, j, Vector3(0, 1.52, -1.46), Vector3(0.13, 0.41, 0.28), w)
				box.call(2, 0.0, j, Vector3(0, 1.42, -1.62), Vector3(0.32, 0.24, 0.16), Color(0.95, 0.72, 0.70))
				_eyes(box, j, Vector3(0, 1.58, -1.45), 0.195, 0.07)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.29, 1.62, -1.20), Vector3(0.22, 0.10, 0.07), Color(0.16, 0.13, 0.13))
					box.call(2, 0.0, j, Vector3(s * 0.14, 1.77, -1.24), Vector3(0.06, 0.16, 0.06), Color(0.90, 0.86, 0.74))
				box.call(3, 0.0, Vector2(1.38, 0), Vector3(0, 1.05, 0.92), Vector3(0.06, 0.66, 0.06), w)
				box.call(3, 0.0, Vector2(1.38, 0), Vector3(0, 0.68, 0.92), Vector3(0.11, 0.16, 0.10), ink)
			"sheep", "goat":
				var wool := kind == "sheep"
				var skin := Color(0.22, 0.20, 0.20) if wool else w
				_legs(box, 0.42, 0.17, -0.32, 0.32, 0.11, skin, ink)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.68, 0), Vector3(0.60, 0.56, 1.0) if wool else Vector3(0.38, 0.42, 0.95), w)
				if wool:
					box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.72, 0), Vector3(0.68, 0.40, 0.80), w)
					box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.94, 0.05), Vector3(0.42, 0.12, 0.7), w)
				var j := Vector2(0.80, -0.45)
				box.call(2, 0.0, j, Vector3(0, 0.90, -0.60), Vector3(0.24, 0.30, 0.42), skin if not wool else w, Basis(Vector3.RIGHT, 0.4))
				box.call(2, 0.0, j, Vector3(0, 1.02, -0.80), Vector3(0.24, 0.26, 0.36), skin)
				_eyes(box, j, Vector3(0, 1.07, -0.86), 0.125, 0.05)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.19, 1.07, -0.70), Vector3(0.16, 0.07, 0.06), skin)
					if not wool:
						box.call(2, 0.0, j, Vector3(s * 0.07, 1.24, -0.66), Vector3(0.05, 0.24, 0.05), Color(0.52, 0.46, 0.38), Basis(Vector3.RIGHT, -0.5))
				if not wool:
					box.call(2, 0.0, j, Vector3(0, 0.84, -0.94), Vector3(0.07, 0.16, 0.06), w.darkened(0.3))
				box.call(3, 0.0, Vector2(0.9, 0), Vector3(0, 0.80, 0.54), Vector3(0.12, 0.24, 0.10), w)
			"pig":
				_legs(box, 0.32, 0.18, -0.34, 0.36, 0.13, w, Color(0.45, 0.30, 0.30))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.60, 0), Vector3(0.56, 0.56, 1.15), w)
				var j := Vector2(0.62, -0.5)
				box.call(2, 0.0, j, Vector3(0, 0.66, -0.68), Vector3(0.44, 0.44, 0.36), w)
				box.call(2, 0.0, j, Vector3(0, 0.60, -0.90), Vector3(0.22, 0.18, 0.12), w.darkened(0.14))
				_eyes(box, j, Vector3(0, 0.74, -0.84), 0.16, 0.05)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.05, 0.60, -0.965), Vector3(0.035, 0.06, 0.01), Color(0.45, 0.25, 0.25))
					box.call(2, 0.0, j, Vector3(s * 0.16, 0.90, -0.66), Vector3(0.15, 0.16, 0.06), w.darkened(0.12), Basis(Vector3.RIGHT, -0.4))
				box.call(3, 0.0, Vector2(0.75, 0), Vector3(0, 0.74, 0.60), Vector3(0.05, 0.16, 0.05), w.darkened(0.12), Basis(Vector3.BACK, 0.7))
			"horse", "zebra":
				var z := kind == "zebra"
				var mane := ink if z else Color(0.24, 0.16, 0.12)
				var h: float = KINDS[kind][2]
				_legs(box, h, 0.20, -0.55, 0.55, 0.14, w, ink)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, h + 0.30, 0), Vector3(0.52, 0.64, 1.50), w)
				var j := Vector2(h + 0.42, -0.65)
				box.call(2, 0.0, j, Vector3(0, h + 0.74, -0.88), Vector3(0.28, 0.86, 0.38), w, Basis(Vector3.RIGHT, -0.45))
				box.call(2, 0.0, j, Vector3(0, h + 0.86, -0.72), Vector3(0.09, 0.86, 0.16), mane, Basis(Vector3.RIGHT, -0.45))
				box.call(2, 0.0, j, Vector3(0, h + 1.10, -1.24), Vector3(0.26, 0.28, 0.62), w, Basis(Vector3.RIGHT, -0.45))
				box.call(2, 0.0, j, Vector3(0, h + 0.96, -1.50), Vector3(0.22, 0.22, 0.16), w.darkened(0.35 if not z else 0.75), Basis(Vector3.RIGHT, -0.45))
				_eyes(box, j, Vector3(0, h + 1.20, -1.18), 0.135, 0.06)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.09, h + 1.36, -1.02), Vector3(0.07, 0.18, 0.06), w)
				box.call(3, 0.0, Vector2(h + 0.5, 0), Vector3(0, h + 0.14, 0.82), Vector3(0.12, 0.76, 0.12), mane)
				if z:
					for k in 6:
						box.call(0, 0.0, Vector2.ZERO, Vector3(0, h + 0.32, -0.62 + k * 0.25), Vector3(0.535, 0.62, 0.09), ink)
					for k in 3:
						box.call(2, 0.0, j, Vector3(0, h + 0.52 + k * 0.22, -0.78 - k * 0.10), Vector3(0.295, 0.08, 0.36), ink, Basis(Vector3.RIGHT, -0.45))
			"hen":
				for s: float in [-1.0, 1.0]:
					box.call(1, 0.0 if s > 0.0 else PI, Vector2(0.16, 0), Vector3(s * 0.05, 0.08, 0), Vector3(0.03, 0.16, 0.03), Color(0.95, 0.66, 0.16))
					box.call(4, s, Vector2(0.36, 0), Vector3(s * 0.13, 0.27, 0.02), Vector3(0.04, 0.15, 0.24), w.darkened(0.1))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.27, 0.0), Vector3(0.22, 0.22, 0.34), w)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.40, 0.18), Vector3(0.10, 0.20, 0.12), w.darkened(0.15), Basis(Vector3.RIGHT, 0.4))
				var j := Vector2(0.32, -0.12)
				box.call(2, 0.0, j, Vector3(0, 0.44, -0.17), Vector3(0.12, 0.26, 0.12), w)
				box.call(2, 0.0, j, Vector3(0, 0.50, -0.26), Vector3(0.05, 0.05, 0.08), Color(0.95, 0.66, 0.16))
				box.call(2, 0.0, j, Vector3(0, 0.60, -0.17), Vector3(0.03, 0.09, 0.12), Color(0.86, 0.14, 0.12))
				_eyes(box, j, Vector3(0, 0.52, -0.20), 0.06, 0.025)
			"sheepdog":
				_legs(box, 0.30, 0.09, -0.24, 0.26, 0.08, w, w)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.44, 0.02), Vector3(0.26, 0.28, 0.70), ink)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.46, -0.28), Vector3(0.28, 0.30, 0.16), w)
				var j := Vector2(0.52, -0.3)
				box.call(2, 0.0, j, Vector3(0, 0.66, -0.42), Vector3(0.24, 0.24, 0.24), ink)
				box.call(2, 0.0, j, Vector3(0, 0.62, -0.58), Vector3(0.12, 0.13, 0.18), w)
				box.call(2, 0.0, j, Vector3(0, 0.65, -0.68), Vector3(0.06, 0.05, 0.04), ink)
				_eyes(box, j, Vector3(0, 0.69, -0.53), 0.07, 0.04)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.09, 0.82, -0.38), Vector3(0.08, 0.12, 0.06), ink)
				box.call(3, 0.0, Vector2(0.5, 0), Vector3(0, 0.62, 0.42), Vector3(0.08, 0.34, 0.08), w, Basis(Vector3.RIGHT, 0.6))
			"elephant":
				_legs(box, 1.35, 0.50, -0.85, 0.85, 0.46, w, w.darkened(0.25))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 1.98, 0), Vector3(1.55, 1.45, 2.7), w)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 2.70, 0.1), Vector3(1.05, 0.22, 1.9), w)
				var j := Vector2(2.35, -1.25)
				box.call(2, 0.0, j, Vector3(0, 2.50, -1.70), Vector3(1.05, 1.05, 0.95), w)
				for k in 5:      # the trunk
					box.call(2, 0.0, j, Vector3(0, 2.22 - k * 0.42, -2.22 - 0.16 * sin(k * 0.8)), Vector3(0.36 - k * 0.045, 0.48, 0.36 - k * 0.045), w.darkened(0.04 * (k % 2)))
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.36, 1.98, -2.35), Vector3(0.12, 0.13, 0.62), Color(0.96, 0.93, 0.82), Basis(Vector3.RIGHT, 0.25))
					box.call(4, s, Vector2(2.9, 0), Vector3(s * 0.88, 2.42, -1.42), Vector3(0.72, 1.05, 0.10), w.darkened(0.08), Basis(Vector3.UP, s * 0.5))
				_eyes(box, j, Vector3(0, 2.66, -1.98), 0.53, 0.10)
				box.call(3, 0.0, Vector2(2.4, 0), Vector3(0, 1.90, 1.42), Vector3(0.09, 1.0, 0.09), w.darkened(0.2))
			"giraffe":
				var spot := Color(0.62, 0.36, 0.16)
				_legs(box, 1.9, 0.26, -0.62, 0.62, 0.19, w, Color(0.35, 0.24, 0.16))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 2.28, 0), Vector3(0.74, 0.84, 1.75), w, Basis(Vector3.RIGHT, 0.12))
				for k in 7:
					box.call(0, 0.0, Vector2.ZERO, Vector3(0.0, 2.18 + 0.24 * (k % 2), -0.66 + k * 0.22), Vector3(0.77, 0.20, 0.15), spot)
				var j := Vector2(2.5, -0.75)
				box.call(2, 0.0, j, Vector3(0, 3.62, -1.12), Vector3(0.34, 2.5, 0.40), w, Basis(Vector3.RIGHT, -0.28))
				for k in 6:
					box.call(2, 0.0, j, Vector3(0, 2.80 + k * 0.36, -0.88 - k * 0.105), Vector3(0.36, 0.17, 0.30), spot, Basis(Vector3.RIGHT, -0.28))
				box.call(2, 0.0, j, Vector3(0, 4.88, -1.68), Vector3(0.32, 0.34, 0.66), w, Basis(Vector3.RIGHT, -0.2))
				box.call(2, 0.0, j, Vector3(0, 4.78, -2.02), Vector3(0.24, 0.22, 0.16), Color(0.50, 0.34, 0.24))
				_eyes(box, j, Vector3(0, 4.98, -1.64), 0.165, 0.07)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.09, 5.18, -1.46), Vector3(0.05, 0.26, 0.05), spot)
					box.call(2, 0.0, j, Vector3(s * 0.25, 5.00, -1.42), Vector3(0.20, 0.10, 0.06), w)
				box.call(3, 0.0, Vector2(2.5, 0), Vector3(0, 2.10, 0.95), Vector3(0.07, 0.80, 0.07), Color(0.35, 0.24, 0.16))
			"lion":
				_legs(box, 0.62, 0.20, -0.52, 0.54, 0.18, w, w.lightened(0.2))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.86, 0), Vector3(0.50, 0.52, 1.45), w)
				var j := Vector2(0.95, -0.62)
				box.call(2, 0.0, j, Vector3(0, 1.10, -0.78), Vector3(0.86, 0.90, 0.44), Color(0.62, 0.32, 0.12))
				box.call(2, 0.0, j, Vector3(0, 1.12, -0.90), Vector3(0.66, 0.70, 0.40), Color(0.76, 0.42, 0.16))
				box.call(2, 0.0, j, Vector3(0, 1.12, -1.10), Vector3(0.44, 0.44, 0.34), w)
				box.call(2, 0.0, j, Vector3(0, 1.02, -1.32), Vector3(0.24, 0.20, 0.16), w.lightened(0.35))
				box.call(2, 0.0, j, Vector3(0, 1.10, -1.41), Vector3(0.11, 0.07, 0.03), ink)
				_eyes(box, j, Vector3(0, 1.20, -1.26), 0.14, 0.055)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.20, 1.42, -0.98), Vector3(0.14, 0.14, 0.08), w)
				box.call(3, 0.0, Vector2(1.0, 0), Vector3(0, 0.80, 0.80), Vector3(0.07, 0.62, 0.07), w)
				box.call(3, 0.0, Vector2(1.0, 0), Vector3(0, 0.46, 0.80), Vector3(0.13, 0.16, 0.13), Color(0.62, 0.32, 0.12))
			"monkey":
				_legs(box, 0.30, 0.11, -0.18, 0.20, 0.09, w, w.darkened(0.3))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.44, 0.0), Vector3(0.27, 0.32, 0.50), w, Basis(Vector3.RIGHT, 0.3))
				var j := Vector2(0.55, -0.2)
				box.call(2, 0.0, j, Vector3(0, 0.72, -0.30), Vector3(0.30, 0.30, 0.28), w)
				box.call(2, 0.0, j, Vector3(0, 0.70, -0.45), Vector3(0.22, 0.22, 0.05), Color(0.94, 0.74, 0.58))
				_eyes(box, j, Vector3(0, 0.75, -0.475), 0.055, 0.04)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.18, 0.74, -0.30), Vector3(0.08, 0.13, 0.10), Color(0.94, 0.74, 0.58))
				box.call(3, 0.0, Vector2(0.45, 0), Vector3(0, 0.66, 0.36), Vector3(0.05, 0.62, 0.05), w, Basis(Vector3.RIGHT, 0.35))
			"penguin":
				for s: float in [-1.0, 1.0]:
					box.call(1, 0.0 if s > 0.0 else PI, Vector2(0.12, 0), Vector3(s * 0.09, 0.03, -0.05), Vector3(0.12, 0.06, 0.20), Color(0.98, 0.62, 0.14))
					box.call(4, s, Vector2(0.62, 0), Vector3(s * 0.21, 0.42, 0), Vector3(0.05, 0.42, 0.16), ink)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.42, 0.02), Vector3(0.36, 0.66, 0.30), ink)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.40, -0.05), Vector3(0.27, 0.56, 0.22), Color(0.97, 0.97, 0.95))
				var j := Vector2(0.74, 0)
				box.call(2, 0.0, j, Vector3(0, 0.86, 0), Vector3(0.27, 0.25, 0.26), ink)
				box.call(2, 0.0, j, Vector3(0, 0.84, -0.18), Vector3(0.08, 0.06, 0.14), Color(0.98, 0.62, 0.14))
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.125, 0.84, -0.03), Vector3(0.03, 0.12, 0.13), Color(0.99, 0.82, 0.36))
				_eyes(box, j, Vector3(0, 0.91, -0.10), 0.13, 0.04)
			"hippo":
				_legs(box, 0.45, 0.38, -0.62, 0.66, 0.30, w, w.darkened(0.25))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.95, 0), Vector3(1.20, 1.05, 2.1), w)
				var j := Vector2(1.1, -0.95)
				box.call(2, 0.0, j, Vector3(0, 1.10, -1.22), Vector3(0.80, 0.76, 0.60), w)
				box.call(2, 0.0, j, Vector3(0, 0.98, -1.70), Vector3(0.88, 0.62, 0.56), w.lightened(0.08))
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.24, 1.32, -1.80), Vector3(0.14, 0.10, 0.14), w.darkened(0.2))
					box.call(2, 0.0, j, Vector3(s * 0.30, 1.55, -1.10), Vector3(0.14, 0.16, 0.08), Color(0.86, 0.58, 0.58))
				_eyes(box, j, Vector3(0, 1.46, -1.36), 0.32, 0.10)
				box.call(3, 0.0, Vector2(1.2, 0), Vector3(0, 1.05, 1.08), Vector3(0.10, 0.34, 0.08), w.darkened(0.15))
			"flamingo":
				for s: float in [-1.0, 1.0]:
					box.call(1, 0.0 if s > 0.0 else PI, Vector2(0.85, 0), Vector3(s * 0.07, 0.42, 0), Vector3(0.04, 0.86, 0.04), Color(0.95, 0.52, 0.50))
					box.call(4, s, Vector2(1.12, 0), Vector3(s * 0.17, 0.98, 0.06), Vector3(0.05, 0.26, 0.44), w.darkened(0.12))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.98, 0.04), Vector3(0.30, 0.30, 0.50), w)
				var j := Vector2(1.02, -0.18)
				box.call(2, 0.0, j, Vector3(0, 1.34, -0.30), Vector3(0.08, 0.76, 0.09), w, Basis(Vector3.RIGHT, -0.2))
				box.call(2, 0.0, j, Vector3(0, 1.74, -0.42), Vector3(0.13, 0.14, 0.20), w)
				box.call(2, 0.0, j, Vector3(0, 1.67, -0.56), Vector3(0.08, 0.14, 0.12), Color(0.98, 0.90, 0.86), Basis(Vector3.RIGHT, 0.4))
				box.call(2, 0.0, j, Vector3(0, 1.60, -0.60), Vector3(0.07, 0.07, 0.08), ink)
				_eyes(box, j, Vector3(0, 1.77, -0.46), 0.07, 0.03)
			"panda":
				_legs(box, 0.36, 0.24, -0.38, 0.40, 0.25, ink, ink)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.74, 0.06), Vector3(0.78, 0.74, 1.05), w)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.76, -0.36), Vector3(0.80, 0.70, 0.30), ink)
				var j := Vector2(0.92, -0.45)
				box.call(2, 0.0, j, Vector3(0, 1.08, -0.72), Vector3(0.62, 0.54, 0.48), w)
				box.call(2, 0.0, j, Vector3(0, 0.98, -0.99), Vector3(0.26, 0.20, 0.10), w)
				box.call(2, 0.0, j, Vector3(0, 1.03, -1.05), Vector3(0.12, 0.08, 0.03), ink)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.15, 1.14, -0.965), Vector3(0.14, 0.17, 0.02), ink)
					box.call(2, 0.0, j, Vector3(s * 0.15, 1.15, -0.98), Vector3(0.05, 0.05, 0.02), w)
					box.call(2, 0.0, j, Vector3(s * 0.26, 1.40, -0.64), Vector3(0.18, 0.17, 0.10), ink)
			"sealion":
				var j := Vector2(0.42, -0.5)
				for s: float in [-1.0, 1.0]:
					box.call(1, 0.0 if s > 0.0 else PI, Vector2(0.20, -0.32), Vector3(s * 0.38, 0.08, -0.26), Vector3(0.50, 0.07, 0.28), w.darkened(0.2), Basis(Vector3.UP, s * 0.4))
					box.call(1, 0.0 if s > 0.0 else PI, Vector2(0.20, 0.8), Vector3(s * 0.15, 0.08, 0.98), Vector3(0.20, 0.06, 0.40), w.darkened(0.2), Basis(Vector3.UP, -s * 0.3))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.36, -0.22), Vector3(0.60, 0.62, 0.72), w, Basis(Vector3.RIGHT, -0.25))
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.26, 0.34), Vector3(0.48, 0.44, 0.70), w)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.18, 0.78), Vector3(0.28, 0.26, 0.40), w)
				box.call(2, 0.0, j, Vector3(0, 0.76, -0.56), Vector3(0.40, 0.66, 0.40), w, Basis(Vector3.RIGHT, -0.35))
				box.call(2, 0.0, j, Vector3(0, 1.12, -0.74), Vector3(0.36, 0.32, 0.40), w)
				box.call(2, 0.0, j, Vector3(0, 1.06, -0.98), Vector3(0.24, 0.18, 0.16), w.lightened(0.18))
				box.call(2, 0.0, j, Vector3(0, 1.11, -1.07), Vector3(0.10, 0.07, 0.04), ink)
				_eyes(box, j, Vector3(0, 1.18, -0.88), 0.17, 0.06)
			"rabbit":
				_legs(box, 0.10, 0.07, -0.10, 0.12, 0.07, w, w)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.18, 0.02), Vector3(0.20, 0.20, 0.32), w)
				var j := Vector2(0.22, -0.12)
				box.call(2, 0.0, j, Vector3(0, 0.30, -0.20), Vector3(0.16, 0.16, 0.16), w)
				_eyes(box, j, Vector3(0, 0.32, -0.23), 0.082, 0.03)
				for s: float in [-1.0, 1.0]:
					box.call(2, 0.0, j, Vector3(s * 0.045, 0.48, -0.16), Vector3(0.05, 0.22, 0.04), w)
				box.call(0, 0.0, Vector2.ZERO, Vector3(0, 0.22, 0.20), Vector3(0.08, 0.08, 0.07), Color(0.98, 0.98, 0.98))
	return _mesh(kind, shape)

const COATS := {
	"cow": [Color.WHITE, Color(0.98, 0.95, 0.90), Color(0.90, 0.68, 0.48)], "sheep": [Color(0.96, 0.95, 0.90), Color(0.92, 0.90, 0.84), Color(0.55, 0.50, 0.46)],
	"pig": [Color(0.96, 0.70, 0.68), Color(0.94, 0.64, 0.62)], "horse": [Color(0.56, 0.34, 0.20), Color(0.86, 0.80, 0.72), Color(0.34, 0.24, 0.19), Color(0.74, 0.50, 0.30)],
	"hen": [Color.WHITE, Color(0.76, 0.42, 0.22), Color(0.95, 0.88, 0.76)], "elephant": [Color(0.58, 0.60, 0.65), Color(0.54, 0.56, 0.62)],
	"giraffe": [Color(0.97, 0.82, 0.52)], "lion": [Color(0.90, 0.68, 0.38), Color(0.86, 0.64, 0.36)], "monkey": [Color(0.50, 0.34, 0.22), Color(0.42, 0.28, 0.19)],
	"hippo": [Color(0.58, 0.48, 0.56)], "flamingo": [Color(0.98, 0.56, 0.60), Color(0.98, 0.66, 0.68)], "goat": [Color(0.95, 0.92, 0.86), Color(0.62, 0.45, 0.32), Color(0.42, 0.40, 0.40)],
	"sealion": [Color(0.40, 0.29, 0.22), Color(0.32, 0.25, 0.21)], "rabbit": [Color.WHITE, Color(0.66, 0.52, 0.42), Color(0.62, 0.62, 0.64)]}

# ---------------------------------------------------------------- pens

## A fence round `r` with a gate in the middle of the side towards `out`. Only the plan; the pieces belong to the scenery.
static func fence(r: Rect2, kind: int, out: Vector3) -> Pen:
	var p := Pen.new()
	p.rect = r
	p.out = out
	var mid := r.get_center()
	for d: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var along_x := d.x == 0.0
		var long := r.size.x if along_x else r.size.y
		var n := ceili(long / Outskirts.SEG)
		if n % 2 == 0:
			n += 1
		for i in n:
			var u := ((i + 0.5) / n - 0.5) * long
			var q := Vector3(mid.x + (u if along_x else d.x * r.size.x * 0.5), 0, mid.y + (d.z * r.size.y * 0.5 if along_x else u))
			q.y = City.height(q.x, q.z)
			if d == out and i == n / 2:
				p.gate = q
			else:
				Outskirts.fences.append([q, 0.0 if along_x else PI * 0.5, kind])
	return p

static func gate_mesh() -> ArrayMesh:      # hinged at x = 0
	return MeshUtil.cached("pen_gate", func(st: SurfaceTool):
		var c := Color(0.90, 0.88, 0.80)
		for y: float in [0.3, 0.65, 1.0]:
			MeshUtil.add_box(st, Vector3(1.8, y, 0), Vector3(3.5, 0.12, 0.07), c)
		for x: float in [0.1, 1.8, 3.5]:
			MeshUtil.add_box(st, Vector3(x, 0.65, 0), Vector3(0.10, 0.95, 0.09), c)
		MeshUtil.add_box(st, Vector3(1.8, 0.65, 0.02), Vector3(3.4, 0.09, 0.05), c.darkened(0.1), Basis(Vector3.BACK, 0.19)))

## `who`: kind -> how many live there.
func settle(p: Pen, who: Dictionary) -> void:
	pens.append(p)
	if p.gate != Vector3.INF:
		for i in scene.scenery.near(Vector3(p.rect.get_center().x, 0, p.rect.get_center().y), p.rect.size.length() * 0.5 + 3.0):
			var q := Vector2(i.at.x, i.at.z)
			if i.kind == "fence" and p.rect.grow(0.3).has_point(q) and not p.rect.grow(-0.3).has_point(q):
				p.items.append(i)
		p.door = MeshInstance3D.new()
		p.door.mesh = gate_mesh()
		var side := Traffic.right(p.out)
		p.shut = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), p.gate - side * 1.8)
		p.door.transform = p.shut
		p.door.visibility_range_end = 260.0
		add_child(p.door)
	for kind: String in who:
		for k in int(who[kind]):
			var b := Critter.new()
			b.kind = kind
			b.pen = p
			b.n = _count.get(kind, 0)
			_count[kind] = b.n + 1
			b.size = randf_range(0.9, 1.08) * (0.62 if k % 5 == 4 and kind not in ["hen", "rabbit"] else 1.0)      # a young one now and then
			b.pos = _inside(p, kind)
			b.dir = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			b.stride = randf() * TAU
			b.time = randf_range(0.0, 6.0)
			p.here.append(b)
			all.append(b)

func start() -> void:
	for kind: String in _count:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = mesh_of(kind)
		mm.instance_count = _count[kind]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(-1200, -60, -1200), Vector3(2400, 200, 2400))
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		_mm[kind] = mm
	for b in all:
		_mm[b.kind].set_instance_color(b.n, COATS.get(b.kind, [Color.WHITE])[b.n % COATS.get(b.kind, [0]).size()])
		if _asleep(b.pen):
			_to_bed(b)
		_draw(b)

func _inside(p: Pen, kind: String) -> Vector3:
	var swims: bool = KINDS[kind][5] > 0.0
	var m: float = minf(KINDS[kind][4] + 0.6, minf(p.rect.size.x, p.rect.size.y) * 0.4)
	var q := Vector2.ZERO
	for i in 8:
		q = Vector2(randf_range(p.rect.position.x + m, p.rect.end.x - m), randf_range(p.rect.position.y + m, p.rect.end.y - m))
		if swims or not p.water.grow(m).has_point(q):
			break
	return Vector3(q.x, City.height(q.x, q.y), q.y)

func _asleep(p: Pen) -> bool:
	var h: float = scene.city.hour
	return h < p.up or h > p.bed

func _to_bed(b: Critter) -> void:
	b.v = 0.0
	if b.pen.way.is_empty():
		b.state = LIE
	else:
		b.state = INSIDE
	b.time = randf_range(0.0, 14.0)

# ---------------------------------------------------------------- what they do

func _floor(p: Vector3) -> float:
	var y := City.height(p.x, p.z)
	if scene.traffic.mess.has(Traffic._square(p)):
		while y > -45.0 and not scene.terrain.solid_at(Vector3(p.x, y - 0.6, p.z)):
			y -= 0.8
	return y

func _physics_process(dt: float) -> void:
	_tick += 1
	var eye: Vector3 = scene.people.focus
	for i in all.size():
		var b := all[i]
		var far := b.pos.distance_squared_to(eye) > FAR * FAR
		if far and (_tick + i) % 20 != 0:
			continue
		var t := dt * (20.0 if far else 1.0)
		b.time -= t
		_live(b, t, far)
	if _tick % 15 == 0:
		for p in pens:
			_tend(p, dt * 15.0)

func _live(b: Critter, dt: float, far: bool) -> void:
	var k: Array = KINDS[b.kind]
	match b.state:
		STAND, LIE:
			if b.time <= 0.0:
				_think(b)
			b.v = 0.0
		WALK, HOME:
			var to := b.goal - b.pos
			to.y = 0.0
			if to.length() < (1.4 if b.state == HOME and not b.way.is_empty() else 0.5 + b.v * 0.15):
				if b.way.is_empty():
					_arrived(b)
				else:
					b.goal = b.way.pop_front()
			elif b.time <= 0.0 and b.state == WALK:
				_think(b)
			else:
				_go(b, to, (k[0] if b.state == WALK else maxf(k[0], 1.5)) * (0.8 + 0.4 * fposmod(b.n * 0.37, 1.0)), dt)
		FLEE, LOOSE:
			var to := b.goal - b.pos
			to.y = 0.0
			if to.length() < 1.2:
				if not b.way.is_empty():
					b.goal = b.way.pop_front()
				elif b.state == FLEE:
					b.state = STAND
					b.time = randf_range(1.0, 3.0)
				else:
					b.v = move_toward(b.v, 0.0, dt * 8.0)
					if b.pen.upset > 6.0 and randf() < dt * 0.5:
						b.goal = _away(b, 14.0)
			else:
				_go(b, to, k[1] * (1.0 if b.pen.upset > 0.0 else 0.4), dt)
			if b.state == LOOSE and b.pen.upset <= 0.0 and b.time <= 0.0:
				_go_home(b)
		FLY:
			b.vel.y -= Matter.G * dt
			b.pos += b.vel * dt
			b.spin += dt * 7.0
			var g := _floor(b.pos)
			if b.pos.y <= g and b.vel.y < 0.0:
				b.pos.y = g
				if b.vel.y < -5.0:
					b.vel = Vector3(b.vel.x * 0.5, -b.vel.y * 0.35, b.vel.z * 0.5)
				else:
					b.state = DIZZY
					b.time = randf_range(1.6, 3.0)
					b.spin = 0.0
					b.v = 0.0
		DIZZY:
			b.dir = b.dir.rotated(Vector3.UP, sin(b.time * 5.0) * dt * 1.4)
			if b.time <= 0.0:
				_run(b)
		INSIDE:
			if b.time <= 0.0:
				b.time = randf_range(2.0, 12.0)
				if not _asleep(b.pen) and b.pen.upset <= 0.0:
					b.pos = b.pen.way[-1]
					b.way = b.pen.way.duplicate()
					b.way.reverse()
					b.way.append(b.pen.gate - b.pen.out * 3.0)
					b.goal = b.way.pop_front()
					b.state = HOME
	if b.state != FLY and b.state != INSIDE:
		var y := _floor(b.pos)
		if k[5] > 0.0 and b.pen.water.has_point(Vector2(b.pos.x, b.pos.z)):
			y -= k[5] * b.size
		b.pos.y = lerpf(b.pos.y, y, minf(dt * 9.0, 1.0))
	var head := 1.0 if b.state == STAND and b.fear == Vector3.INF and fposmod(b.time * 0.13 + b.n * 0.31, 1.0) < 0.72 else 0.0
	var lie := 1.0 if b.state == LIE or b.state == DIZZY else 0.0
	b.still = b.v < 0.01 and absf(head - b.head) < 0.004 and absf(lie - b.lie) < 0.004 and b.state in [STAND, LIE, INSIDE]
	if b.still and (_tick + b.n) % 60 != 0:
		return
	b.head = move_toward(b.head, head, dt * 1.2)
	b.lie = move_toward(b.lie, lie, dt * 0.9)
	_draw(b)

func _go(b: Critter, to: Vector3, v: float, dt: float) -> void:
	var want := to.normalized()
	if (_tick + b.n) % 6 == 0:      # they keep off each other
		var push := Vector3.ZERO
		var room: float = KINDS[b.kind][4] * 1.5
		for o in b.pen.here:
			if o != b and o.state != INSIDE and o.pos.distance_squared_to(b.pos) < room * room and not (b.state == HOME and o.state == HOME and _before(b, o)):
				push += (b.pos - o.pos).normalized()
		push.y = 0.0
		push = push.limit_length(1.0)      # however many stand there, it still gets on
		if push.dot(want) < -0.6:          # right in the way: round it
			push += Vector3(-want.z, 0, want.x) * (1.2 if b.n % 2 else -1.2)
		want = (want + push * 0.7).normalized() if push.length() > 0.01 else want
	b.dir = b.dir.slerp(want, minf(dt * 4.5, 1.0)) if b.dir.dot(want) > -0.98 else b.dir.rotated(Vector3.UP, dt * 4.0)
	b.dir.y = 0.0
	b.dir = b.dir.normalized()
	b.v = move_toward(b.v, v * clampf(b.dir.dot(want) + 0.3, 0.15, 1.0), dt * 6.0)
	var was := b.pos
	b.pos += b.dir * b.v * dt
	if b.state == WALK and b.pen.gate != Vector3.INF:      # nobody is pushed through the fence by the others
		var r := b.pen.rect.grow(-0.7)
		if r.has_point(Vector2(was.x, was.z)):
			b.pos.x = clampf(b.pos.x, r.position.x, r.end.x)
			b.pos.z = clampf(b.pos.z, r.position.y, r.end.y)
	b.stride += gait(b.v, KINDS[b.kind][2] * b.size) * dt

## Both on the same way: who is further along goes on, the others make room.
func _before(b: Critter, o: Critter) -> bool:
	if b.way.size() != o.way.size():
		return b.way.size() < o.way.size()
	var x := b.pos.distance_squared_to(b.goal)
	var y := o.pos.distance_squared_to(o.goal)
	return x < y or x == y and b.n < o.n

func _think(b: Critter) -> void:
	b.fear = Vector3.INF
	if _asleep(b.pen):
		if b.pen.way.is_empty():
			b.state = LIE
			b.time = randf_range(8.0, 20.0)
		else:
			b.way = [b.pen.gate + b.pen.out * 2.5]
			b.way.append_array(b.pen.way)
			b.goal = b.pen.gate - b.pen.out * 3.0
			b.state = HOME
		return
	if b.pen.gate != Vector3.INF and b not in loose and not b.pen.rect.has_point(Vector2(b.pos.x, b.pos.z)):      # on the wrong side of the fence: round to the gate
		_go_home(b)
		return
	var r := randf()
	var voice: String = KINDS[b.kind][6]
	if voice != "" and r < 0.10 and b.pos.distance_squared_to(scene.people.focus) < 6400.0:
		scene.sfx.play(voice, b.pos, -9.0, 1.25 if b.size < 0.8 else 1.0, 5.0, 0.1)
	if r < 0.52 and (b.pen.gate == Vector3.INF or b.pos.distance_squared_to(b.pen.gate) > 36.0):      # not in the gate: others want to get through
		b.state = STAND
		b.time = randf_range(4.0, 13.0)
	elif r < 0.92 or b.kind == "hen":
		b.state = WALK
		b.goal = _inside(b.pen, b.kind)
		if b.kind not in ["hen", "monkey", "penguin"]:      # a few steps, not right across
			b.goal = b.pos.lerp(b.goal, 0.5)
		if KINDS[b.kind][5] == 0.0 and b.pen.water.has_area():
			for i in 5:
				var q := b.pos.lerp(b.goal, i / 4.0)
				if b.pen.water.grow(0.8).has_point(Vector2(q.x, q.z)):
					b.state = STAND
		b.time = 25.0
	else:
		b.state = LIE
		b.time = randf_range(10.0, 25.0)

func _arrived(b: Critter) -> void:
	if b.state == HOME:
		if b in loose:
			loose.erase(b)
			returned += 1
		if _asleep(b.pen) and not b.pen.way.is_empty() and b.pos.distance_to(b.pen.way[-1]) < 3.0:
			b.state = INSIDE
			b.v = 0.0
			b.time = 10.0
			return
		if not _asleep(b.pen) and b.pen.gate != Vector3.INF and b.pos.distance_to(b.pen.gate) < 8.0:      # on into the meadow: the others are behind it in the gate
			b.state = WALK
			b.goal = _inside(b.pen, b.kind)
			b.time = 60.0
			return
	b.state = STAND
	b.time = randf_range(1.0, 6.0)

func _away(b: Critter, far: float) -> Vector3:
	var d := b.pos - b.fear if b.fear != Vector3.INF else b.dir
	d.y = 0.0
	d = d.normalized() if d.length() > 0.1 else b.dir
	for i in 8:
		var q := b.pos + d.rotated(Vector3.UP, randf_range(-0.7, 0.7) * (1.0 + i * 0.4)) * far * randf_range(0.7, 1.2)
		if City.building_at(q.x, q.z, 2.0) == null and Land.shore(q.x, q.z) < -12.0 and Land.near_river(q.x, q.z) > 4.0 and not City.in_streets(q.x, q.z):
			return q
	return b.pos

## Something banged at b.fear.
func _run(b: Critter) -> void:
	b.pen.upset = maxf(b.pen.upset, randf_range(14.0, 20.0))
	var r := b.pen.rect
	var outside := not r.grow(0.5).has_point(Vector2(b.pos.x, b.pos.z))
	b.way.clear()
	if b.pen.gate == Vector3.INF or outside:      # out in the open
		b.state = LOOSE
	else:
		var gap := _gap(b)
		if gap != Vector3.INF:
			var d := Vector3(clampf(gap.x, r.position.x, r.end.x) - r.get_center().x, 0, clampf(gap.z, r.position.y, r.end.y) - r.get_center().y)
			d = Vector3(signf(d.x), 0, 0) if absf(d.x) / r.size.x > absf(d.z) / r.size.y else Vector3(0, 0, signf(d.z))
			b.goal = gap - d * 1.5
			b.way = [gap + d * 3.0]
			var on := gap + d * 3.0
			var was := b.pos
			b.pos = on
			b.way.append(_away(b, 26.0))
			b.pos = was
			b.state = LOOSE
		else:                    # to the far end of the pen
			var far := Vector3.ZERO
			for i in 5:
				var q := _inside(b.pen, b.kind)
				if i == 0 or b.fear != Vector3.INF and q.distance_squared_to(b.fear) > far.distance_squared_to(b.fear):
					far = q
			b.goal = far
			b.state = FLEE
			return
	b.time = randf_range(8.0, 20.0)
	if b.way.is_empty():
		b.goal = _away(b, 26.0)
	if b.pen.gate != Vector3.INF and b not in loose:
		loose.append(b)
		escaped += 1

func _gap(b: Critter) -> Vector3:
	var best := Vector3.INF
	for i in b.pen.items:
		if not i.standing() and (best == Vector3.INF or i.at.distance_squared_to(b.pos) < best.distance_squared_to(b.pos)):
			best = i.at
	return best

func _go_home(b: Critter) -> void:
	b.fear = Vector3.INF
	if b.pen.gate == Vector3.INF:
		b.goal = _inside(b.pen, b.kind)
		b.way.clear()
	else:
		b.goal = b.pen.gate + b.pen.out * 4.0
		b.way = [b.pen.gate - b.pen.out * 3.0, _inside(b.pen, b.kind)]
		var mid := Vector2(b.pen.rect.get_center())
		var from := Vector2(b.pos.x, b.pos.z) - mid
		if from.dot(Vector2(b.pen.out.x, b.pen.out.z)) < (b.pen.rect.size.x if b.pen.out.x != 0.0 else b.pen.rect.size.y) * 0.5:      # round the outside of the fence
			var side := Traffic.right(b.pen.out)
			var s := signf(from.dot(Vector2(side.x, side.z)))
			var half := absf(b.pen.rect.size.dot(Vector2(side.x, side.z))) * 0.5 + 2.5
			var deep := absf(b.pen.rect.size.dot(Vector2(b.pen.out.x, b.pen.out.z))) * 0.5 + 2.5
			var c := Vector3(mid.x, 0, mid.y) + side * (s if s != 0.0 else 1.0) * half
			b.way.push_front(b.goal)
			b.way.push_front(c + b.pen.out * deep)
			b.goal = c + b.pen.out * minf(from.dot(Vector2(b.pen.out.x, b.pen.out.z)), deep) if absf(from.dot(Vector2(side.x, side.z))) < half else c + b.pen.out * deep
	b.state = HOME

## The gate, and whoever looks after them: he comes running and mends the fence.
func _tend(p: Pen, dt: float) -> void:
	p.upset = maxf(p.upset - dt, 0.0)
	p.open = maxf(p.open - dt, 0.0)
	if p.door:
		for b in p.here:
			if b.state == HOME and b.pos.distance_squared_to(p.gate) < 40.0:
				p.open = 1.5
		var want := p.shut * Transform3D(Basis(Vector3.UP, 1.7 if p.open > 0.0 else 0.0), Vector3.ZERO)
		p.door.transform = p.door.transform.interpolate_with(want, 0.35)
	var was := p.broken
	p.broken = p.items.any(func(i): return not i.standing())
	if p.broken and not was:         # the fence falls a moment after the bang: now there is a way out
		for b in p.here:
			if b.state == FLEE and b.fear != Vector3.INF:
				_run(b)
	if p.broken and p.upset <= 0.0 and not _hole_under(p):
		p.mending += dt
		if p.helper and p.helper.state == People.DUTY:
			var at := Vector3.INF
			for i in p.items:
				if not i.standing():
					at = i.at
			p.helper.goal = at + p.out * 0.8
			p.helper.run = true
			p.helper.look = at
			p.helper.act = "work"
		if p.mending > 14.0:
			for i in p.items:
				if not i.standing():
					scene.scenery.mend(i.at, 0.5)
					mended += 1
			p.mending = 0.0
			if p.helper:
				p.helper.run = false
	else:
		p.mending = 0.0

func _hole_under(p: Pen) -> bool:      # the works fill it first
	for i in p.items:
		if not i.standing() and not scene.terrain.solid_at(i.at + Vector3(0, -0.8, 0)):
			return true
	return false

# ---------------------------------------------------------------- bangs

func near(at: Vector3, r: float) -> bool:
	return all.any(func(b): return b.state != INSIDE and b.pos.distance_squared_to(at) < r * r)

func scare(at: Vector3, r: float) -> void:
	for b in all:
		if b.state in [FLY, DIZZY, INSIDE] or b.pos.distance_squared_to(at) > r * r:
			continue
		b.fear = at
		if b.state not in [LOOSE, FLEE] or randf() < 0.3:
			_run(b)

func blast(at: Vector3, r: float) -> void:
	var cried := false
	for b in all:
		var off := b.pos - at
		var d := off.length()
		if d > 110.0 or b.state == INSIDE and d > r * 1.5:
			continue
		b.fear = Vector3(at.x, 0, at.z)
		if d < r * 2.0:
			var f := pow(1.0 - d / (r * 2.0), 0.7)
			var out := Vector3(off.x, 0, off.z)
			out = out.normalized() if out.length() > 0.1 else Vector3.RIGHT
			if b.state == INSIDE:
				b.pos = b.pen.way[-1]
			b.vel = (out * 0.9 + Vector3.UP) * (3.0 + f * (7.0 + r * 0.9)) / sqrt(maxf(KINDS[b.kind][4], 0.7))
			b.state = FLY
			b.pos.y += 0.3
			b.spin = 0.0
			thrown += 1
		elif b.state not in [FLY, DIZZY]:
			_run(b)
		if not cried and KINDS[b.kind][6] != "":
			cried = true
			scene.sfx.play(KINDS[b.kind][6], b.pos, -3.0, 1.15, 0.5, 0.1)

# ---------------------------------------------------------------- drawing

func _draw(b: Critter) -> void:
	var mm: MultiMesh = _mm[b.kind]
	if b.state == INSIDE:
		mm.set_instance_transform(b.n, NOWHERE)
		return
	var basis := Basis.looking_at(b.dir)
	var at := b.pos
	if b.state == FLY:
		var h: float = KINDS[b.kind][2] + 0.3
		basis = basis * Basis(Vector3.RIGHT, b.spin)
		at += Vector3(0, h, 0) - basis.y * h
	mm.set_instance_transform(b.n, Transform3D(basis.scaled_local(Vector3.ONE * b.size), at))
	mm.set_instance_custom_data(b.n, Color(fposmod(b.stride, TAU), clampf(b.v / 2.2, 0.0, 1.0) if b.state != FLY else 1.0, b.head, b.lie))
