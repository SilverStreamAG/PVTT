extends RefCounted
class_name DicePolyhedra
## 程序化生成 Cetus 工艺级 D&D 六种多面骰（d4/d6/d8/d10/d12/d20）四组件 3D 网格：
##   1. gem_mesh: 微倒角宝石切面（精确图集 UV + 面边缘距离 COLOR.r + 纯平几何法线）
##   2. bevel_mesh: 真实 3D 倒角做旧黄铜棱带 + 顶点倒角盖片
##   3. wire_mesh: 真实 3D 立体凸起抛光金丝棱线（每条棱 7 边圆柱）
##   4. rivet_mesh: 真实 3D 顶点宝石铆钉（八面体凸圆铆钉）
## 同时输出单位球空间的 gem_planes / gem_back_u / gem_back_v / gem_frame / inradius / die_scale

const TAU_VAL := PI * 2.0
const HT := 512.0
const OO := 1.0 / (sin(TAU / 5.0) * 2.0 * sqrt(3.0))
const PHI := (1.0 + sqrt(5.0)) * 0.5
const NN := OO * PHI * PHI
const SO_DIR := Vector3(-0.4, 1.0, -0.15)

const SHAPE_DATA := {
	4: {
		"atlas": Vector2i(2, 2), "up": "vertex", "art": "corners",
		"vertices": [[1,1,1],[-1,-1,1],[-1,1,-1],[1,-1,-1]],
		"faces": [[1,0,2],[0,1,3],[0,3,2],[1,2,3]],
		"faceValues": [2,4,3,1],
	},
	6: {
		"atlas": Vector2i(3, 2), "up": "edge", "art": "polygon",
		"vertices": [[-1,-1,-1],[1,-1,-1],[1,1,-1],[-1,1,-1],[-1,-1,1],[1,-1,1],[1,1,1],[-1,1,1]],
		"faces": [[0,3,2,1],[1,2,6,5],[0,1,5,4],[3,7,6,2],[0,4,7,3],[4,5,6,7]],
		"faceValues": [3,5,1,6,2,4],
	},
	8: {
		"atlas": Vector2i(4, 2), "up": "vertex", "art": "triangle",
		"vertices": [[1,0,0],[-1,0,0],[0,1,0],[0,-1,0],[0,0,1],[0,0,-1]],
		"faces": [[0,2,4],[0,4,3],[0,3,5],[0,5,2],[1,3,4],[1,4,2],[1,2,5],[1,5,3]],
		"faceValues": [5,3,1,7,2,8,6,4],
	},
	10: {
		"atlas": Vector2i(5, 2), "up": "apex", "art": "polygon",
		"vertices": [
			[1.0, 0.0, -0.105], [0.8090169943749475, 0.5877852522924731, 0.105],
			[0.3090169943749475, 0.9510565162951535, -0.105], [-0.3090169943749473, 0.9510565162951536, 0.105],
			[-0.8090169943749473, 0.5877852522924732, -0.105], [-1.0, 0.0, 0.105],
			[-0.8090169943749476, -0.587785252292473, -0.105], [-0.3090169943749476, -0.9510565162951535, 0.105],
			[0.3090169943749472, -0.9510565162951536, -0.105], [0.8090169943749473, -0.5877852522924734, 0.105],
			[0.0, 0.0, -1.0], [0.0, 0.0, 1.0],
		],
		"faces": [[5,6,7,11],[4,3,2,10],[1,2,3,11],[0,9,8,10],[7,8,9,11],[8,7,6,10],[9,0,1,11],[2,1,0,10],[3,4,5,11],[6,5,4,10]],
		"faceValues": [1,2,5,10,7,4,3,8,9,6],
	},
	12: {
		"atlas": Vector2i(4, 3), "up": "vertex", "art": "polygon",
		"vertices": [
			[0, 0.6180339887498948, 1.618033988749895], [0, 0.6180339887498948, -1.618033988749895],
			[0, -0.6180339887498948, 1.618033988749895], [0, -0.6180339887498948, -1.618033988749895],
			[1.618033988749895, 0, 0.6180339887498948], [1.618033988749895, 0, -0.6180339887498948],
			[-1.618033988749895, 0, 0.6180339887498948], [-1.618033988749895, 0, -0.6180339887498948],
			[0.6180339887498948, 1.618033988749895, 0], [0.6180339887498948, -1.618033988749895, 0],
			[-0.6180339887498948, 1.618033988749895, 0], [-0.6180339887498948, -1.618033988749895, 0],
			[1,1,1], [1,1,-1], [1,-1,1], [1,-1,-1], [-1,1,1], [-1,1,-1], [-1,-1,1], [-1,-1,-1],
		],
		"faces": [
			[2,14,4,12,0],[15,9,11,19,3],[16,10,17,7,6],[6,7,19,11,18],
			[6,18,2,0,16],[18,11,9,14,2],[1,17,10,8,13],[1,13,5,15,3],
			[13,8,12,4,5],[5,4,14,9,15],[0,12,8,10,16],[3,19,7,17,1],
		],
		"faceValues": [7,5,3,11,12,9,4,1,2,10,8,6],
	},
	20: {
		"atlas": Vector2i(5, 4), "up": "vertex", "art": "triangle",
		"vertices": [
			[-1, 1.618033988749895, 0], [1, 1.618033988749895, 0],
			[-1, -1.618033988749895, 0], [1, -1.618033988749895, 0],
			[0, -1, 1.618033988749895], [0, 1, 1.618033988749895],
			[0, -1, -1.618033988749895], [0, 1, -1.618033988749895],
			[1.618033988749895, 0, -1], [1.618033988749895, 0, 1],
			[-1.618033988749895, 0, -1], [-1.618033988749895, 0, 1],
		],
		"faces": [
			[0,11,5],[0,5,1],[0,1,7],[0,7,10],[0,10,11],
			[1,5,9],[5,11,4],[11,10,2],[10,7,6],[7,1,8],
			[3,9,4],[3,4,2],[3,2,6],[3,6,8],[3,8,9],
			[4,9,5],[2,4,11],[6,2,10],[8,6,7],[9,8,1],
		],
		"faceValues": [10,17,3,16,8,7,12,20,6,19,5,18,4,11,13,15,2,14,9,1],
	},
}

static func build(sides: int, radius: float = 0.62) -> Dictionary:
	var key := sides if SHAPE_DATA.has(sides) else 20
	var scale_mult := 1.12 if key == 4 else (0.94 if key == 6 else (1.04 if key == 8 else (1.05 if key == 10 else (1.02 if key == 12 else 1.06))))
	var die_scale := radius * scale_mult
	return _build_cetus_die(key, die_scale)

static func _make_unit_verts(key: int) -> Array[Vector3]:
	var cfg: Dictionary = SHAPE_DATA[key]
	var verts: Array[Vector3] = []
	for raw in cfg["vertices"]:
		verts.append(Vector3(float(raw[0]), float(raw[1]), float(raw[2])).normalized())
	if key == 10:
		var t := cos(PI / 5.0)
		var a := (1.0 - t) / (1.0 + t)
		var o := sqrt(1.0 - a * a)
		for idx in range(verts.size()):
			var r := verts[idx]
			if absf(r.z) > 0.5:
				continue
			var ang := atan2(r.y, r.x)
			verts[idx] = Vector3(o * cos(ang), o * sin(ang), signf(r.z) * a)
	return verts

static func _inscribed_anchor(u: Array[Vector3]) -> Vector3:
	var n := u.size()
	var bis := func(s: int) -> Vector3:
		var l := u[s]
		return ((u[(s + 1) % n] - l).normalized() + (u[(s + n - 1) % n] - l).normalized()).normalized()
	var a: Vector3 = bis.call(0)
	var o: Vector3 = bis.call(1)
	var r := a.cross(o)
	var denom := r.length_squared()
	if denom < 1e-8:
		var avg := Vector3.ZERO
		for p in u:
			avg += p
		return avg / float(n)
	var t_val := (u[1] - u[0]).cross(o).dot(r) / denom
	return u[0] + a * t_val

static func _face_up_dir(up_mode: String, u: Array[Vector3], anchor: Vector3) -> Vector3:
	var so := SO_DIR.normalized()
	var target := u[0]
	if up_mode == "edge":
		var best_d := -999.0
		for i in range(u.size()):
			var mid := (u[i] + u[(i + 1) % u.size()]) * 0.5
			var d := mid.dot(so)
			if d > best_d:
				best_d = d
				target = mid
	elif up_mode == "apex":
		var best_dist := -1.0
		for p in u:
			var dist := p.distance_to(anchor)
			if dist > best_dist:
				best_dist = dist
				target = p
	else:
		var best_d := -999.0
		for p in u:
			var d := p.dot(so)
			if d > best_d:
				best_d = d
				target = p
	return (target - anchor).normalized()

static func _add_tri_cw_gem(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	# Godot front-face is CW when viewed from outside => (b - a).cross(c - a).dot(n) < 0
	if (b - a).cross(c - a).dot(n) > 0.0:
		st.set_color(ca); st.set_uv(uva); st.set_normal(n); st.add_vertex(a)
		st.set_color(cc); st.set_uv(uvc); st.set_normal(n); st.add_vertex(c)
		st.set_color(cb); st.set_uv(uvb); st.set_normal(n); st.add_vertex(b)
	else:
		st.set_color(ca); st.set_uv(uva); st.set_normal(n); st.add_vertex(a)
		st.set_color(cb); st.set_uv(uvb); st.set_normal(n); st.add_vertex(b)
		st.set_color(cc); st.set_uv(uvc); st.set_normal(n); st.add_vertex(c)

static func _add_tri_cw_solid(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward_ref: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if n.dot(outward_ref) < 0.0:
		n = -n
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(c)
		st.set_normal(n); st.add_vertex(b)
	else:
		st.set_normal(n); st.add_vertex(a)
		st.set_normal(n); st.add_vertex(b)
		st.set_normal(n); st.add_vertex(c)

static func _build_cetus_die(key: int, die_scale: float) -> Dictionary:
	var cfg: Dictionary = SHAPE_DATA[key]
	var atlas_grid: Vector2i = cfg["atlas"]
	var cols := float(atlas_grid.x)
	var rows := float(atlas_grid.y)
	var up_mode: String = cfg["up"]
	var art_mode: String = cfg["art"]
	var faces_idx: Array = cfg["faces"]
	var face_vals: Array = cfg["faceValues"]

	var verts := _make_unit_verts(key)
	var face_records: Array[Dictionary] = []

	for c_idx in range(faces_idx.size()):
		var l: Array = faces_idx[c_idx]
		var u: Array[Vector3] = []
		for r_i in l:
			u.append(verts[int(r_i)])
		var f_norm := (u[1] - u[0]).cross(u[2] - u[0]).normalized()
		var anchor := _inscribed_anchor(u)
		var top_v := _face_up_dir(up_mode, u, anchor)
		var right_v := top_v.cross(f_norm).normalized()

		var flat: Array[Vector2] = []
		for p in u:
			var d := p - anchor
			flat.append(Vector2(d.dot(right_v), d.dot(top_v)))

		var p0 := flat[0]
		var p1 := flat[1]
		var inrad := absf(p0.x * p1.y - p1.x * p0.y) / maxf(1e-6, hypot_v2(p1 - p0))
		var bevel_ratio := 0.031 * OO / inrad
		var bevel_pts: Array[Vector3] = []
		for p in u:
			bevel_pts.append(p.lerp(anchor, bevel_ratio))

		var val := int(face_vals[c_idx])
		var cell := c_idx if art_mode == "corners" else (val - 1)
		face_records.append({
			"indices": l,
			"points": u,
			"anchor": anchor,
			"normal": f_norm,
			"right": right_v,
			"top": top_v,
			"flat": flat,
			"inradius": inrad,
			"bevel_ratio": bevel_ratio,
			"bevel": bevel_pts,
			"value": val,
			"cell": cell,
		})

	# Compute cell projection (aa) from face 0
	var f0_flat: Array = face_records[0]["flat"]
	var xmin := 999.0; var xmax := -999.0; var ymin := 999.0; var ymax := -999.0
	for pt in f0_flat:
		xmin = minf(xmin, pt.x); xmax = maxf(xmax, pt.x)
		ymin = minf(ymin, pt.y); ymax = maxf(ymax, pt.y)
	var proj_scale := minf(472.0 / (xmax - xmin), 472.0 / (ymax - ymin))
	var y_off := 20.0 + (472.0 - (ymax - ymin) * proj_scale) * 0.5 if art_mode == "polygon" else 20.0

	var to_cell := func(pt: Vector2) -> Vector2:
		return Vector2(256.0 + (pt.x - (xmin + xmax) * 0.5) * proj_scale, y_off + (ymax - pt.y) * proj_scale)

	var to_uv := func(cell_i: int, px: Vector2) -> Vector2:
		var cx := float(cell_i % atlas_grid.x)
		var cy := float(cell_i / atlas_grid.x)
		return Vector2((cx + px.x / HT) / cols, (cy + px.y / HT) / rows)

	var anchor_px: Vector2 = to_cell.call(Vector2.ZERO)

	# 1. Gem facets & 2. Brass bevel strips + corner caps
	var st_gem := SurfaceTool.new()
	st_gem.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_bevel := SurfaceTool.new()
	st_bevel.begin(Mesh.PRIMITIVE_TRIANGLES)

	var edge_map := {} # "min:max" -> { "a": int, "b": int, "sides": Array }
	var corner_bevels: Array = []
	for _vi in range(verts.size()):
		corner_bevels.append([])

	var faces_out: Array[Dictionary] = []
	var planes_out: Array[Vector4] = []
	var back_u_out: Array[Vector4] = []
	var back_v_out: Array[Vector4] = []
	var inradius_3d: float = face_records[0]["anchor"].dot(face_records[0]["normal"])

	for h in face_records:
		var pts: Array = h["points"]
		var bevel: Array = h["bevel"]
		var flat: Array = h["flat"]
		var idxs: Array = h["indices"]
		var n: Vector3 = h["normal"]
		var anchor: Vector3 = h["anchor"]
		var right_v: Vector3 = h["right"]
		var top_v: Vector3 = h["top"]
		var cell_i: int = h["cell"]
		var e_cnt := pts.size()

		var uv_anchor: Vector2 = to_uv.call(cell_i, anchor_px)
		var uv_corners: Array[Vector2] = []
		for fp in flat:
			uv_corners.append(to_uv.call(cell_i, to_cell.call(fp)))

		var edge_s: float = float(h["inradius"]) / (3.0 * OO)
		var col_center := Color(edge_s, 1.0, 1.0, 1.0)
		var col_edge := Color(0.0, 1.0, 1.0, 1.0)

		for g in range(e_cnt):
			var y := (g + 1) % e_cnt
			_add_tri_cw_gem(
				st_gem,
				anchor * die_scale, bevel[g] * die_scale, bevel[y] * die_scale,
				n, uv_anchor, uv_corners[g], uv_corners[y],
				col_center, col_edge, col_edge
			)
			var ci := int(idxs[g])
			var cy_i := int(idxs[y])
			corner_bevels[ci].append(bevel[g])
			var ekey := "%d:%d" % [mini(ci, cy_i), maxi(ci, cy_i)]
			if not edge_map.has(ekey):
				edge_map[ekey] = {"a": mini(ci, cy_i), "b": maxi(ci, cy_i), "sides": []}
			var pair_pts := [bevel[g], bevel[y]] if ci == edge_map[ekey]["a"] else [bevel[y], bevel[g]]
			edge_map[ekey]["sides"].append(pair_pts)

		var plane_d := anchor.dot(n)
		planes_out.append(Vector4(n.x, n.y, n.z, plane_d))

		# Back-face UV projection matrix for rearGraving (Godot V-down convention)
		var m_sc: float = proj_scale / (1.0 - float(h["bevel_ratio"]))
		var su := m_sc / (HT * cols)
		var sv := m_sc / (HT * rows)
		back_u_out.append(Vector4(right_v.x * su, right_v.y * su, right_v.z * su, uv_anchor.x - anchor.dot(right_v) * su))
		back_v_out.append(Vector4(-top_v.x * sv, -top_v.y * sv, -top_v.z * sv, uv_anchor.y + anchor.dot(top_v) * sv))

		faces_out.append({
			"value": h["value"],
			"center": anchor * die_scale,
			"normal": n,
			"up": top_v,
		})

	# Bevel quad strips along every shared edge
	for e_entry in edge_map.values():
		var sides_arr: Array = e_entry["sides"]
		if sides_arr.size() < 2:
			continue
		var s0: Array = sides_arr[0]
		var s1: Array = sides_arr[1]
		var e0: Vector3 = s0[0] * die_scale
		var e1: Vector3 = s0[1] * die_scale
		var m0: Vector3 = s1[0] * die_scale
		var m1: Vector3 = s1[1] * die_scale
		var ref_out := (e0 + e1 + m0 + m1).normalized()
		_add_tri_cw_solid(st_bevel, e0, e1, m1, ref_out)
		_add_tri_cw_solid(st_bevel, e0, m1, m0, ref_out)

	# Corner vertex bevel caps
	for vi in range(verts.size()):
		var v_pos := verts[vi]
		var cb: Array = corner_bevels[vi]
		if cb.size() < 3:
			continue
		var ref_t: Vector3 = cb[0] - v_pos
		ref_t = (ref_t - v_pos * ref_t.dot(v_pos)).normalized()
		var ref_b := v_pos.cross(ref_t).normalized()
		var sorted_cb := cb.duplicate()
		sorted_cb.sort_custom(func(a: Vector3, b: Vector3) -> bool:
			return atan2(a.dot(ref_b), a.dot(ref_t)) < atan2(b.dot(ref_b), b.dot(ref_t))
		)
		var tip := v_pos * 0.999 * die_scale
		for ci in range(sorted_cb.size()):
			var p_a: Vector3 = sorted_cb[ci] * die_scale
			var p_b: Vector3 = sorted_cb[(ci + 1) % sorted_cb.size()] * die_scale
			_add_tri_cw_solid(st_bevel, p_a, p_b, tip, v_pos)

	# 3. Raised 3D gold edge wire rods (7-sided cylinders, radius 0.005 * die_scale)
	var st_wire := SurfaceTool.new()
	st_wire.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wire_r := 0.0052 * die_scale
	var wire_segs := 7
	for e_entry in edge_map.values():
		var pa := verts[int(e_entry["a"])]
		var pb := verts[int(e_entry["b"])]
		var start_p := pa.lerp(pb, 0.025) * 0.996 * die_scale
		var end_p := pb.lerp(pa, 0.025) * 0.996 * die_scale
		var axis := (end_p - start_p).normalized()
		var up_ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		var tan_x := axis.cross(up_ref).normalized()
		var tan_z := axis.cross(tan_x).normalized()
		for k in range(wire_segs):
			var a0 := TAU * float(k) / float(wire_segs)
			var a1 := TAU * float(k + 1) / float(wire_segs)
			var d0 := tan_x * cos(a0) + tan_z * sin(a0)
			var d1 := tan_x * cos(a1) + tan_z * sin(a1)
			var v00 := start_p + d0 * wire_r
			var v01 := start_p + d1 * wire_r
			var v10 := end_p + d0 * wire_r
			var v11 := end_p + d1 * wire_r
			var out_n := (d0 + d1).normalized()
			_add_tri_cw_solid(st_wire, v00, v10, v11, out_n)
			_add_tri_cw_solid(st_wire, v00, v11, v01, out_n)

	# 4. Vertex cabochon jewel rivets (octahedron scaled 0.013, 0.0045, 0.013 at v * 0.997)
	var st_rivet := SurfaceTool.new()
	st_rivet.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rx := 0.013 * die_scale
	var ry := 0.0045 * die_scale
	for v_pos in verts:
		var center := v_pos * 0.997 * die_scale
		var n_up := v_pos.normalized()
		var ref_v := Vector3.UP if absf(n_up.y) < 0.9 else Vector3.RIGHT
		var tx := n_up.cross(ref_v).normalized()
		var tz := n_up.cross(tx).normalized()
		var top_pt := center + n_up * ry
		var bot_pt := center - n_up * ry
		var ring := [center + tx * rx, center + tz * rx, center - tx * rx, center - tz * rx]
		for k in range(4):
			var p0: Vector3 = ring[k]
			var p1: Vector3 = ring[(k + 1) % 4]
			_add_tri_cw_solid(st_rivet, top_pt, p0, p1, (n_up + (p0 + p1 - center * 2.0).normalized()).normalized())
			_add_tri_cw_solid(st_rivet, bot_pt, p1, p0, (-n_up + (p0 + p1 - center * 2.0).normalized()).normalized())

	var gem_mesh := st_gem.commit()
	var bevel_mesh := st_bevel.commit()
	var wire_mesh := st_wire.commit()
	var rivet_mesh := st_rivet.commit()

	var all_pts := PackedVector3Array()
	for v_pos in verts:
		all_pts.append(v_pos * die_scale)
	var shape := ConvexPolygonShape3D.new()
	shape.points = all_pts

	# gem_frame = inverse of face 0's (right, top, normal) basis
	var f0: Dictionary = face_records[0]
	var f0_basis := Basis(f0["right"], f0["top"], f0["normal"])
	var gem_frame := f0_basis.transposed()

	return {
		"mesh": gem_mesh,
		"gem_mesh": gem_mesh,
		"bevel_mesh": bevel_mesh,
		"wire_mesh": wire_mesh,
		"rivet_mesh": rivet_mesh,
		"shape": shape,
		"faces": faces_out,
		"planes": planes_out,
		"back_u": back_u_out,
		"back_v": back_v_out,
		"gem_frame": gem_frame,
		"inradius": inradius_3d,
		"gem_core": inradius_3d / NN,
		"die_scale": die_scale,
		"sides_key": key,
	}

static func hypot_v2(v: Vector2) -> float:
	return sqrt(v.x * v.x + v.y * v.y)
