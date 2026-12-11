extends RefCounted
class_name DicePolyhedra
## 程序化生成标准 D&D 六种多面骰（d4/d6/d8/d10/d12/d20）的倒角 3D 网格、碰撞体、面法线与凸多面体半空间平面数据

# 返回 Dictionary:
#   "mesh": ArrayMesh (带倒角金属棱边与顶点色 edge_dist / bevel_mask)
#   "shape": ConvexPolygonShape3D
#   "faces": Array[Dictionary] ({ "value": int, "center": Vector3, "normal": Vector3, "up": Vector3 })
#   "planes": Array[Vector4] (每个面的 xyz=外法线, w=center.dot(normal)，供宝石着色器内部光追)
#   "inradius": float

static func build(sides: int, radius: float = 0.62) -> Dictionary:
	match sides:
		4: return _build_d4(radius * 1.15)
		6: return _build_d6(radius * 0.92)
		8: return _build_d8(radius * 1.05)
		10: return _build_d10(radius * 1.05)
		12: return _build_d12(radius * 1.02)
		_: return _build_d20(radius * 1.05)

static func _finalize_from_polygons(polys: Array, values: Array, scale_r: float) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var all_pts := PackedVector3Array()
	var faces: Array[Dictionary] = []
	var planes: Array[Vector4] = []
	var min_inradius: float = 999.0

	var inset_ratio := 0.895

	for i in range(polys.size()):
		var poly: Array = polys[i]
		var pts: Array[Vector3] = []
		var center := Vector3.ZERO
		for p in poly:
			var v: Vector3 = p * scale_r
			pts.append(v)
			all_pts.append(v)
			center += v
		center /= float(pts.size())

		# Compute outward face normal
		var n := (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
		if n.dot(center) < 0.0:
			pts.reverse()
			n = -n

		var plane_d: float = center.dot(n)
		planes.append(Vector4(n.x, n.y, n.z, plane_d))
		min_inradius = minf(min_inradius, plane_d)

		# Build inset inner gem facet + watertight chamfered bevel ring
		var m := pts.size()
		var inner_pts: Array[Vector3] = []
		for j in range(m):
			inner_pts.append(center.lerp(pts[j], inset_ratio))

		# 1. Inner gem facet fan (COLOR.r = edge_dist, COLOR.g = 0.0 bevel_mask)
		for j in range(m):
			var jn := (j + 1) % m
			st.set_color(Color(1.0, 0.0, 0.0, 1.0))
			st.set_normal(n)
			st.add_vertex(center)

			st.set_color(Color(0.22, 0.0, 0.0, 1.0))
			st.set_normal(n)
			st.add_vertex(inner_pts[jn])

			st.set_color(Color(0.22, 0.0, 0.0, 1.0))
			st.set_normal(n)
			st.add_vertex(inner_pts[j])

		# 2. Chamfered metallic bevel ring (COLOR.r -> 0.0, COLOR.g = 1.0 bevel_mask)
		for j in range(m):
			var jn := (j + 1) % m
			var bn_j := (n * 0.68 + pts[j].normalized() * 0.32).normalized()
			var bn_jn := (n * 0.68 + pts[jn].normalized() * 0.32).normalized()

			# Tri 1: inner[j], inner[jn], outer[jn]
			st.set_color(Color(0.14, 0.92, 0.0, 1.0))
			st.set_normal(n)
			st.add_vertex(inner_pts[j])

			st.set_color(Color(0.14, 0.92, 0.0, 1.0))
			st.set_normal(n)
			st.add_vertex(inner_pts[jn])

			st.set_color(Color(0.0, 1.0, 0.0, 1.0))
			st.set_normal(bn_jn)
			st.add_vertex(pts[jn])

			# Tri 2: inner[j], outer[jn], outer[j]
			st.set_color(Color(0.14, 0.92, 0.0, 1.0))
			st.set_normal(n)
			st.add_vertex(inner_pts[j])

			st.set_color(Color(0.0, 1.0, 0.0, 1.0))
			st.set_normal(bn_jn)
			st.add_vertex(pts[jn])

			st.set_color(Color(0.0, 1.0, 0.0, 1.0))
			st.set_normal(bn_j)
			st.add_vertex(pts[j])

		var up_vec := (pts[0] - center).normalized()
		faces.append({
			"value": values[i],
			"center": center,
			"normal": n,
			"up": up_vec,
		})

	var mesh := st.commit()
	var shape := ConvexPolygonShape3D.new()
	shape.points = all_pts
	return {
		"mesh": mesh,
		"shape": shape,
		"faces": faces,
		"planes": planes,
		"inradius": min_inradius,
	}

static func _build_d4(r: float) -> Dictionary:
	var a := 1.0 / sqrt(3.0)
	var v0 := Vector3(a, a, a)
	var v1 := Vector3(a, -a, -a)
	var v2 := Vector3(-a, a, -a)
	var v3 := Vector3(-a, -a, a)
	var polys := [
		[v0, v2, v1],
		[v0, v1, v3],
		[v0, v3, v2],
		[v1, v2, v3],
	]
	return _finalize_from_polygons(polys, [1, 2, 3, 4], r)

static func _build_d6(r: float) -> Dictionary:
	var h := 0.72
	var v := [
		Vector3(-h, -h, -h), Vector3(h, -h, -h), Vector3(h, h, -h), Vector3(-h, h, -h),
		Vector3(-h, -h, h), Vector3(h, -h, h), Vector3(h, h, h), Vector3(-h, h, h),
	]
	# Opposite faces sum to 7
	var polys := [
		[v[3], v[2], v[6], v[7]], # Top: 6
		[v[0], v[4], v[5], v[1]], # Bottom: 1
		[v[4], v[7], v[6], v[5]], # Front: 2
		[v[1], v[2], v[3], v[0]], # Back: 5
		[v[1], v[5], v[6], v[2]], # Right: 3
		[v[0], v[3], v[7], v[4]], # Left: 4
	]
	return _finalize_from_polygons(polys, [6, 1, 2, 5, 3, 4], r)

static func _build_d8(r: float) -> Dictionary:
	var px := Vector3(1, 0, 0)
	var nx := Vector3(-1, 0, 0)
	var py := Vector3(0, 1, 0)
	var ny := Vector3(0, -1, 0)
	var pz := Vector3(0, 0, 1)
	var nz := Vector3(0, 0, -1)
	var polys := [
		[py, pz, px], [py, px, nz], [py, nz, nx], [py, nx, pz],
		[ny, px, pz], [ny, nz, px], [ny, nx, nz], [ny, pz, nx],
	]
	return _finalize_from_polygons(polys, [8, 7, 6, 5, 3, 4, 1, 2], r)

static func _build_d10(r: float) -> Dictionary:
	# Pentagonal trapezohedron (standard D&D d10)
	var top := Vector3(0, 1.0, 0)
	var bot := Vector3(0, -1.0, 0)
	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	var h := (1.0 - cos(PI / 5.0)) / (1.0 + cos(PI / 5.0))
	var rad := 0.96
	for i in range(5):
		var ang_a := TAU * float(i) / 5.0
		var ang_b := ang_a + TAU / 10.0
		ring_a.append(Vector3(cos(ang_a) * rad, h, sin(ang_a) * rad))
		ring_b.append(Vector3(cos(ang_b) * rad, -h, sin(ang_b) * rad))

	var polys := []
	var vals := []
	var top_vals := [10, 2, 4, 6, 8]
	var bot_vals := [1, 3, 5, 7, 9]
	for i in range(5):
		var nxt := (i + 1) % 5
		# Upper kite
		polys.append([top, ring_a[nxt], ring_b[i], ring_a[i]])
		vals.append(top_vals[i])
		# Lower kite
		polys.append([bot, ring_b[i], ring_a[nxt], ring_b[nxt]])
		vals.append(bot_vals[i])
	return _finalize_from_polygons(polys, vals, r)

static func _build_d12(r: float) -> Dictionary:
	# Regular dodecahedron via dual of icosahedron (12 pentagonal faces)
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var inv_phi := 1.0 / phi
	var verts := [
		Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(1, -1, 1), Vector3(1, -1, -1),
		Vector3(-1, 1, 1), Vector3(-1, 1, -1), Vector3(-1, -1, 1), Vector3(-1, -1, -1),
		Vector3(0, inv_phi, phi), Vector3(0, inv_phi, -phi), Vector3(0, -inv_phi, phi), Vector3(0, -inv_phi, -phi),
		Vector3(inv_phi, phi, 0), Vector3(inv_phi, -phi, 0), Vector3(-inv_phi, phi, 0), Vector3(-inv_phi, -phi, 0),
		Vector3(phi, 0, inv_phi), Vector3(phi, 0, -inv_phi), Vector3(-phi, 0, inv_phi), Vector3(-phi, 0, -inv_phi),
	]
	for i in range(verts.size()):
		verts[i] = verts[i].normalized()

	var face_idx := [
		[0, 8, 10, 2, 16],
		[0, 16, 17, 1, 12],
		[0, 12, 14, 4, 8],
		[1, 17, 3, 11, 9],
		[1, 9, 5, 14, 12],
		[2, 10, 6, 15, 13],
		[2, 13, 3, 17, 16],
		[3, 13, 15, 7, 11],
		[4, 14, 5, 19, 18],
		[4, 18, 6, 10, 8],
		[5, 9, 11, 7, 19],
		[6, 18, 19, 7, 15],
	]
	var polys := []
	var vals := [12, 11, 10, 9, 8, 5, 7, 3, 6, 4, 1, 2]
	for fi in face_idx:
		var p := []
		for idx in fi:
			p.append(verts[idx])
		polys.append(p)
	return _finalize_from_polygons(polys, vals, r)

static func _build_d20(r: float) -> Dictionary:
	# Regular icosahedron (20 triangular faces)
	var t := (1.0 + sqrt(5.0)) * 0.5
	var verts := [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	for i in range(verts.size()):
		verts[i] = verts[i].normalized()

	var tris := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	var vals := [20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 4, 3, 2, 1, 5, 9, 10, 6, 7, 8]
	var polys := []
	for tri in tris:
		polys.append([verts[tri[0]], verts[tri[1]], verts[tri[2]]])
	return _finalize_from_polygons(polys, vals, r)
