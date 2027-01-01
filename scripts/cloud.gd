class_name Cloud
## A thundercloud, as big as a block: for the beast that lives in one.

static func mesh() -> ArrayMesh:
	return MeshUtil.cached("thundercloud", func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = 12
		for k in 26:
			var a := k * 2.4
			var r := 21.0 * sqrt(k / 26.0)
			var s := rng.randf_range(11.0, 18.0) * (1.15 - r / 45.0)
			var c := Color(0.34, 0.37, 0.46).lerp(Color(0.62, 0.66, 0.74), clampf(k % 5 / 5.0, 0.0, 1.0))
			Beast.boulder(st, Transform3D(Basis(), Vector3(cos(a) * r * 1.25, rng.randf_range(-2.0, 4.0), sin(a) * r)), Vector3(s, s * 0.62, s), c, 300 + k, 8)
		for k in 7:
			var a := k * 0.9
			Beast.boulder(st, Transform3D(Basis(), Vector3(cos(a) * 13.0, -4.6, sin(a) * 11.0)), Vector3(5.0, 1.6, 5.0), Color(1.0, 0.92, 0.45, 0.0), 340 + k, 6))
