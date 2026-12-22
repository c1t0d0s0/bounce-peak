class_name Scenery
extends Node3D
## 木・草・低木・小石の配置。乱数シード固定なので毎回同じ景色になる。

const HOUSE_CLEAR := 9.0
const TREE_COLLIDE := 24.0
# 描画レイヤー: 地形と家は 1、反射に映さないもの、反射専用の軽い木
const LAYER_GRASS := 4
const LAYER_PROBE := 8
const LAYER_DETAIL := 16

static var _tree_lods: Array = [] # 木のメッシュは全ステージ共通なので一度だけ作る
var houses: Array[Vector2] = [] # (x, z)
var _rng := RandomNumberGenerator.new()
var _patch := FastNoiseLite.new()
var _trunks: StaticBody3D
var _theme := {}


func build() -> void:
	_rng.seed = 20260 + Course.stage
	_theme = Stages.theme(Course.stage)
	_patch.seed = 77
	_patch.frequency = 0.02
	_trunks = StaticBody3D.new()
	_trunks.add_to_group("obstacle")
	add_child(_trunks)
	_trees()
	_grass()
	_undergrowth()


func _blocked(x: float, z: float, margin: float) -> bool:
	for h in houses:
		if Vector2(x, z).distance_squared_to(h) < margin * margin:
			return true
	return false


func _build_lods(specs: Array) -> Array:
	var lods := []
	for s: Array in specs:
		var set_ := []
		for lod in 3:
			set_.append(TreeBuilder.build(s[0], s[1], s[2], s[3], lod))
		lods.append(set_)
	return lods


func _trees() -> void:
	var specs := [[15.0, 3.3, 0.10, 1], [11.0, 2.9, 0.05, 2], [18.0, 3.5, 0.26, 3]]
	if _tree_lods.is_empty():
		_tree_lods = _build_lods(specs)
	var lods := _tree_lods
	for set_: Array in lods:
		for m: Mesh in set_:
			for i in m.get_surface_count():
				_season(m.surface_get_material(i), _theme.tree)
	var scale_n := (Course.goal + 360.0) / 1540.0
	var cells := {}
	var far_cells := {}
	# Web 版で残す割合 (10 本あたり)。ぶつかる木はどの版でも同じ位置にすべて置く
	var near_keep: int = Quality.pick(10, 8, 5)
	var far_keep: int = Quality.pick(10, 7, 4)
	var near_lod: float = Quality.pick(48.0, 30.0, 16.0)
	var far_lod: float = Quality.pick(140.0, 90.0, 55.0)
	# 近〜中景
	for i in int(15000 * scale_n):
		var d := _rng.randf_range(-60.0, Course.goal + 300.0)
		var u := _rng.randf()
		var l := (8.5 + 190.0 * pow(u, 1.5)) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var dens := 0.10 + 0.9 * smoothstep(Course.forest_from - 40.0, Course.forest_from + 50.0, d) * (1.0 - smoothstep(Course.goal - 240.0, Course.goal - 150.0, d))
		if d > Course.goal - 150.0:
			dens = 0.08 if absf(l) > 60.0 else 0.03
		dens *= smoothstep(-0.35, 0.25, _patch.get_noise_2d(l, d))
		if _rng.randf() > dens or Course.near_gap(d, 3.0) and absf(l) < 36.0:
			continue
		_put_tree(l, d, cells, specs.size(), 40.0, i % 10 < near_keep)
	# 遠景の森
	for i in int(16000 * scale_n):
		var d := _rng.randf_range(-250.0, Course.goal + 1120.0)
		var l := _rng.randf_range(190.0, 900.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
		if d > Course.goal + 300.0:
			l = _rng.randf_range(-900.0, 900.0)
		if _rng.randf() > smoothstep(-0.12, 0.2, _patch.get_noise_2d(l * 0.35, d * 0.35)):
			continue
		_put_tree(l, d, far_cells, specs.size(), 200.0, i % 10 < far_keep)
	for key: Vector3i in cells:
		var xf: Array = cells[key]
		var set_: Array = lods[key.z]
		_multimesh(set_[0], xf, 0.0, near_lod, false, LAYER_DETAIL)
		_multimesh(set_[1], xf, near_lod, far_lod, false, LAYER_DETAIL)
		_multimesh(set_[2], xf, far_lod, 0.0, false, LAYER_DETAIL)
		# 影は一段粗いメッシュで代用し、ボールへの映り込みには遠景用メッシュを使う
		for s: Array in [[set_[1], 0.0, near_lod], [set_[2], near_lod, far_lod]]:
			var sh := _multimesh(s[0], xf, s[1], s[2], true, LAYER_DETAIL)
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_multimesh(set_[2], xf, 0.0, 130.0, false, LAYER_PROBE)
	for key: Vector3i in far_cells:
		_multimesh(lods[key.z][2], far_cells[key], 0.0, 0.0, false, LAYER_DETAIL)


## 季節の色と雪を葉の素材に伝える
func _season(mat: Material, color: Color) -> void:
	if mat is ShaderMaterial:
		mat.set_shader_parameter("season", Vector3(color.r, color.g, color.b))
		mat.set_shader_parameter("snow_to", Course.snow_to)


func _put_tree(l: float, d: float, cells: Dictionary, kinds: int, cell: float, keep: bool) -> void:
	if absf(l) < Course.width_at(d) + 3.4:
		return
	var p := Course.point(d, l)
	if _blocked(p.x, p.z, HOUSE_CLEAR) or Course.normal_ld(l, d).y < 0.72:
		return
	var s := _rng.randf_range(0.65, 1.25)
	if absf(l) < 12.0:
		s *= 0.75
	var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.15), s))
	var key := Vector3i(floori(p.x / cell), floori(p.z / cell), _rng.randi() % kinds)
	var solid := absf(l) < TREE_COLLIDE and d > -20.0 and d < Course.road_end
	if not keep and not solid:
		return
	if not cells.has(key):
		cells[key] = []
	cells[key].append(Transform3D(b, p))
	if solid:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.3 * s
		sh.height = 6.0
		cs.shape = sh
		cs.position = p + Vector3.UP * 2.0
		_trunks.add_child(cs)


func _multimesh(mesh: Mesh, xforms: Array, vis_from: float, vis_to: float, shadow: bool, layer: int) -> MultiMeshInstance3D:
	if xforms.is_empty():
		return null
	var c := Vector3.ZERO
	for t: Transform3D in xforms:
		c += t.origin
	c /= xforms.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		var t: Transform3D = xforms[i]
		mm.set_instance_transform(i, Transform3D(t.basis, t.origin - c))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = c
	mi.layers = layer
	mi.visibility_range_begin = vis_from
	mi.visibility_range_end = vis_to
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## 交差させた写真の草むら
func _tuft(rects: Array[Rect2], size: float, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var r := rects[i % rects.size()]
		var a := PI * i / 3.0 + 0.3
		var s := Vector3(cos(a), 0, sin(a)) * size * 0.5
		var h := Vector3(0, size * r.size.y / r.size.x, 0)
		var o := s.cross(Vector3.UP) * 0.25
		var pts := [o - s, o - s + h, o + s + h, o + s]
		var uvs := [r.position + Vector2(0, r.size.y), r.position, r.position + Vector2(r.size.x, 0), r.end]
		for k: int in [0, 1, 2, 0, 2, 3]:
			var shade := 1.15 if k == 1 or k == 2 else 0.6
			st.set_color(Color(shade, shade, shade))
			st.set_normal(Vector3.UP)
			st.set_uv(uvs[k])
			st.add_vertex(pts[k] - Vector3.UP * 0.03)
	var m := st.commit()
	m.surface_set_material(0, mat)
	return m


func _with_material(mesh: Mesh, mat: Material) -> Mesh:
	# 共有リソースを書き換えないよう複製。頂点色が無いので白を補う
	var out := ArrayMesh.new()
	var arr := mesh.surface_get_arrays(0)
	var col := PackedColorArray()
	col.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	col.fill(Color.WHITE)
	arr[Mesh.ARRAY_COLOR] = col
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	out.surface_set_material(0, mat)
	return out


func _grass_material() -> ShaderMaterial:
	var m := Mats.model_foliage("grass_medium_01")
	m.set_shader_parameter("sway", 0.06)
	m.set_shader_parameter("sway_height", 0.5)
	m.set_shader_parameter("up_normal", 0.9)
	m.set_shader_parameter("gain", 1.45)
	m.set_shader_parameter("tint", Color(0.90, 0.91, 0.70))
	m.set_shader_parameter("lod_boost", 0.2)
	m.set_shader_parameter("translucency", 0.6)
	return m


func _grass() -> void:
	var mat := _grass_material()
	_season(mat, _theme.grass)
	var tufts: Array[Mesh] = [
		_tuft([Rect2(0.20, 0.745, 0.30, 0.135), Rect2(0.59, 0.75, 0.19, 0.105)], 0.85, mat),
		_tuft([Rect2(0.03, 0.87, 0.17, 0.105), Rect2(0.24, 0.87, 0.26, 0.11), Rect2(0.57, 0.87, 0.20, 0.115)], 0.72, mat),
	]
	var src := Mats.meshes("grass_medium_01")
	for n: String in ["grass_medium_01_tall_a_LOD0", "grass_medium_01_tall_b_LOD0", "grass_medium_01_small_a_LOD0"]:
		tufts.append(_with_material(src[n], mat))
	var cell := 18.0
	for ci in range(-2, ceili((Course.goal + 134.0) / cell)):
		var buckets := {}
		for i: int in Quality.pick(4200, 1900, 800):
			var d := (ci + _rng.randf()) * cell
			var u := _rng.randf()
			var l := (Course.width_at(d) + 0.2 + 33.0 * pow(u, 1.4)) * (1.0 if _rng.randf() < 0.5 else -1.0)
			var n := _patch.get_noise_2d(l * 6.0, d * 6.0)
			var dens := 1.05 + n * 1.2
			if d > Course.forest_from and d < Course.goal - 180.0:
				dens -= 0.25
			dens *= 1.0 - Course.snow_at(d) # 雪の下に隠れる
			if _rng.randf() > dens or Course.near_gap(d, 0.8):
				continue
			var nn := Course.normal_ld(l, d)
			if nn.y < 0.74:
				continue
			var p := Course.point(d, l)
			if _blocked(p.x, p.z, 5.5):
				continue
			var r := _rng.randf()
			var kind := 0 if r < 0.5 else (1 if r < 0.9 else 2 + _rng.randi() % 3)
			var s: float = _rng.randf_range(0.7, 1.25) * (1.0 if kind < 2 else 1.9) * Quality.pick(1.0, 1.15, 1.35)
			if absf(l) < Course.width_at(d) + 1.6:
				s *= 0.6
			var b := _align(nn, 0.6) * Basis(Vector3.UP, _rng.randf() * TAU)
			var key := Vector2i(kind, 0 if l < 0.0 else 1)
			if not buckets.has(key):
				buckets[key] = []
			buckets[key].append(Transform3D(b.scaled(Vector3.ONE * s), p))
		for key: Vector2i in buckets:
			_multimesh(tufts[key.x], buckets[key], 0.0, (70.0 if key.x < 2 else 40.0) * Quality.pick(1.0, 0.8, 0.55), false, LAYER_GRASS)


func _align(n: Vector3, amount: float) -> Basis:
	var up := Vector3.UP.lerp(n, amount).normalized()
	var x := up.cross(Vector3.BACK).normalized()
	return Basis(x, up, x.cross(up))


func _undergrowth() -> void:
	var fern_mat := Mats.model_foliage("fern_02")
	var s3 := Mats.model_foliage("shrub_03")
	var s4 := Mats.model_foliage("shrub_04")
	for m: ShaderMaterial in [fern_mat, s3, s4]:
		m.set_shader_parameter("sway", 0.03)
		m.set_shader_parameter("sway_height", 0.5)
		m.set_shader_parameter("up_normal", 0.45)
		m.set_shader_parameter("gain", 1.2)
		_season(m, _theme.grass)
	s3.set_shader_parameter("tint", Color(0.8, 0.78, 0.6))
	# [メッシュ, 基準の大きさ, 密度, 森のみ]
	var kinds := []
	for m: Mesh in Mats.meshes("fern_02").values().slice(0, 2):
		kinds.append([_with_material(m, fern_mat), 1.5, 26, true])
	for m: Mesh in Mats.meshes("shrub_03").values().slice(0, 2):
		kinds.append([_with_material(m, s3), 2.0, 6, false])
	kinds.append([_with_material(Mats.first_mesh("shrub_04"), s4), 2.2, 5, false])
	var rock_from := kinds.size()
	kinds.append([Mats.first_mesh("rock_07"), 2.6, 14, false])
	kinds.append([Mats.first_mesh("rock_09"), 6.0, 14, false])
	kinds.append([Mats.first_mesh("namaqualand_boulder_02"), 1.3, 2, false])
	var cell := 30.0
	for ci in range(-1, ceili((Course.goal + 140.0) / cell)):
		for k in kinds.size():
			var spec: Array = kinds[k]
			var xf := []
			for i in ceili(spec[2] * Quality.pick(1.0, 0.7, 0.4)):
				var d := (ci + _rng.randf()) * cell
				var l := (Course.width_at(d) + 1.6 + 30.0 * pow(_rng.randf(), 1.3)) * (1.0 if _rng.randf() < 0.5 else -1.0)
				if spec[3] and (d < Course.forest_from - 30.0 or d > Course.goal - 180.0):
					continue
				if k < rock_from and _rng.randf() < Course.snow_at(d):
					continue
				if Course.near_gap(d, 2.5) or (d > Course.goal - 140.0 and k >= rock_from):
					continue
				var big := k == kinds.size() - 1
				if big and absf(l) < 10.0:
					l = signf(l) * (10.0 + absf(l))
				var p := Course.point(d, l)
				if _blocked(p.x, p.z, 7.0):
					continue
				var s: float = spec[1] * _rng.randf_range(0.6, 1.35)
				var nn := Course.normal_ld(l, d)
				var b := _align(nn, 1.0 if k >= rock_from else 0.4) * Basis(Vector3.UP, _rng.randf() * TAU)
				if k >= rock_from:
					p -= nn * s * 0.02
				xf.append(Transform3D(b.scaled(Vector3.ONE * s), p))
			var mi := _multimesh(spec[0], xf, 0.0, 90.0 if k < rock_from else 160.0, k >= rock_from, LAYER_DETAIL)
			if mi and k >= rock_from and Course.snow_to > 0.0:
				mi.material_overlay = Mats.snow_cap()
