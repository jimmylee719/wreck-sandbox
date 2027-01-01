class_name Bolt
## A flash of lightning from one place to another.

static func draw_(under: Node, a: Vector3, b: Vector3, c: Color) -> Node3D:
	var n := Node3D.new()
	n.top_level = true
	under.add_child(n)
	for w in [[0.28, Color(1, 1, 0.95, 1.0)], [0.75, Color(c, 0.45)]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(a.x * 7.0 + b.z * 13.0)
		var p := a
		var many := maxi(int(a.distance_to(b) / 5.0), 4)
		for k in many:
			var q := a.lerp(b, (k + 1.0) / many)
			if k < many - 1: q += Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 2.4
			Beast.loft(st, [[p, w[0], w[0], w[1]], [q, w[0], w[0], w[1]]], 5)
			if k % 3 == 1:
				var r := q + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 0.2), rng.randf_range(-1, 1)) * 7.0
				Beast.loft(st, [[q, w[0] * 0.6, w[0] * 0.6, w[1]], [r, 0.03, 0.03, w[1]]], 4)
			p = q
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.disable_fog = true
		if w[1].a < 1.0: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(m)
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = 9.0
	l.omni_range = 45.0
	n.add_child(l)
	l.position = b + Vector3(0, 4, 0)
	return n
