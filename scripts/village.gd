class_name Village
extends Node3D
## 麓の村。漆喰壁と瓦屋根の家を数種類生成して道沿いに並べる。

# [d, 左右位置, 種類, 向きのずれ]。d はゴールが 1180 にあるものとした値で、実際のゴールに合わせてずらす
const HOUSES := [
	[1068, -17, 0, 0.1], [1072, 18, 1, -0.1], [1094, -19, 2, 0.0], [1098, 17, 3, 0.15],
	[1120, -16, 1, -0.08], [1124, 19, 0, 0.05], [1146, -18, 3, 0.1], [1150, 17, 2, -0.1],
	[1176, -21, 0, 0.0], [1178, 21, 1, 0.1], [1206, -17, 2, 0.12], [1208, 17, 3, 0.0],
	[1232, -18, 1, -0.1], [1236, 18, 0, 0.1],
	[1082, -42, 3, 0.5], [1088, 44, 2, -0.4], [1116, -45, 1, 0.2], [1126, 43, 3, 0.3],
	[1156, -44, 2, -0.3], [1164, 46, 0, 0.2], [1192, -46, 3, 0.1], [1200, 42, 1, -0.5],
	[1225, 47, 2, 0.4], [1228, -43, 0, 0.3],
]

const BASE_GOAL := 1180.0

var positions: Array[Vector2] = []


func build() -> void:
	var wood := Mats.plain(Color(0.20, 0.12, 0.07), 0.8)
	var stone := Mats.pbr("rock_face", 0.35, Color(1.1, 1.25, 1.45))
	var glass := Mats.plain(Color(0.05, 0.07, 0.09), 0.08)
	glass.metallic_specular = 0.9
	var frame := Mats.plain(Color(0.85, 0.83, 0.78), 0.6)
	# 幅, 奥行, 階数, 壁の色, 雨戸の色, 屋根の色
	var specs := [
		[9.5, 7.5, 2, Color(1.0, 0.96, 0.86), Color(0.10, 0.25, 0.16), Color(1, 1, 1)],
		[8.0, 7.0, 1, Color(1.0, 0.86, 0.66), Color(0.32, 0.10, 0.07), Color(0.9, 0.85, 0.85)],
		[11.0, 7.5, 1, Color(0.96, 0.95, 0.92), Color(0.12, 0.2, 0.35), Color(0.75, 0.72, 0.72)],
		[8.0, 8.0, 2, Color(0.95, 0.80, 0.70), Color(0.22, 0.15, 0.09), Color(1.0, 0.92, 0.88)],
	]
	var meshes: Array[ArrayMesh] = []
	for s: Array in specs:
		meshes.append(_house(s, [Mats.pbr("white_plaster_rough_01", 0.35, s[3] * Color(1.65, 1.78, 2.05)), _roof(s[5]), wood, glass, frame, Mats.plain(s[4], 0.7), stone]))
	for h: Array in HOUSES:
		var l := float(h[1])
		var p := Course.point(float(h[0]) - BASE_GOAL + Course.goal, l)
		var s: Array = specs[h[2]]
		# 四隅で一番高い地面に合わせる (低い側は石の基礎が埋める)
		for cx: float in [-0.5, 0.5]:
			for cz: float in [-0.5, 0.5]:
				p.y = maxf(p.y, Course.height_at(p.x + cx * s[1], p.z + cz * s[0]))
		var body := StaticBody3D.new()
		body.add_to_group("obstacle")
		body.position = p
		# 玄関 (+Z) を道に向ける
		body.rotation.y = (PI * 0.5 if l < 0.0 else -PI * 0.5) + float(h[3])
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[h[2]]
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(s[0], 8.0, s[1])
		cs.shape = box
		cs.position.y = 3.0
		body.add_child(cs)
		add_child(body)
		positions.append(Vector2(p.x, p.z))
	_fences(wood)


# --- 家のメッシュ ---

enum {WALL, ROOF, WOOD, GLASS, FRAME, SHUTTER, STONE}
var _st: Array[SurfaceTool] = []


func _quad(k: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# a,b,c,d は外側から見て 左下, 右下, 右上, 左上
	var n := (b - a).cross(d - a).normalized()
	var u := (b - a).normalized()
	var v := n.cross(u)
	var st := _st[k]
	for p: Vector3 in [a, d, c, a, c, b]:
		st.set_normal(n)
		st.set_uv(Vector2((p - a).dot(u) + a.x + a.z, -p.y if k == WALL else -(p - a).dot(v)))
		st.add_vertex(p)


func _box(k: int, c: Vector3, s: Vector3, basis := Basis.IDENTITY) -> void:
	var h := s * 0.5
	var v: Array[Vector3] = []
	for i in 8:
		v.append(c + basis * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	_quad(k, v[4], v[5], v[7], v[6])
	_quad(k, v[1], v[0], v[2], v[3])
	_quad(k, v[5], v[1], v[3], v[7])
	_quad(k, v[0], v[4], v[6], v[2])
	_quad(k, v[6], v[7], v[3], v[2])
	_quad(k, v[0], v[1], v[5], v[4])


## 壁面 (中心 c、法線まわりの基底 b) に窓を付ける
func _window(c: Vector3, b: Basis, w: float, h: float, shutters: bool) -> void:
	_box(GLASS, c + b * Vector3(0, 0, 0.01), Vector3(w, h, 0.04), b)
	var f := 0.09
	for s: float in [-1.0, 1.0]:
		_box(FRAME, c + b * Vector3(s * w * 0.5, 0, 0.04), Vector3(f, h + f, 0.12), b)
		_box(FRAME, c + b * Vector3(0, s * h * 0.5, 0.04), Vector3(w + f, f, 0.12), b)
		if shutters:
			var sc := c + b * Vector3(s * (w * 0.75 + 0.08), 0, 0.04)
			_box(SHUTTER, sc, Vector3(w * 0.5, h + 0.1, 0.05), b)
			for i in 5:
				_box(SHUTTER, sc + b * Vector3(0, (i - 2) * h * 0.18, 0.035), Vector3(w * 0.4, h * 0.1, 0.03), b)
	_box(FRAME, c + b * Vector3(0, 0, 0.03), Vector3(0.05, h, 0.06), b)
	_box(FRAME, c + b * Vector3(0, h * 0.12, 0.03), Vector3(w, 0.05, 0.06), b)
	_box(STONE, c + b * Vector3(0, -h * 0.5 - 0.09, 0.09), Vector3(w + 0.3, 0.1, 0.24), b)


func _house(s: Array, mats: Array) -> ArrayMesh:
	_st.clear()
	for i in mats.size():
		var t := SurfaceTool.new()
		t.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st.append(t)
	var w: float = s[0]
	var dp: float = s[1]
	var floors: int = s[2]
	var y0 := 0.35
	var y1 := y0 + 2.8 * floors
	var ridge := y1 + dp * 0.5 * 0.75
	var x := w * 0.5
	var z := dp * 0.5
	_box(STONE, Vector3(0, -0.85, 0), Vector3(w + 0.25, 2.4, dp + 0.25))
	_quad(WALL, Vector3(-x, y0, z), Vector3(x, y0, z), Vector3(x, y1, z), Vector3(-x, y1, z))
	_quad(WALL, Vector3(x, y0, -z), Vector3(-x, y0, -z), Vector3(-x, y1, -z), Vector3(x, y1, -z))
	_quad(WALL, Vector3(x, y0, z), Vector3(x, y0, -z), Vector3(x, y1, -z), Vector3(x, y1, z))
	_quad(WALL, Vector3(-x, y0, -z), Vector3(-x, y0, z), Vector3(-x, y1, z), Vector3(-x, y1, -z))
	# 妻壁の三角
	for sg: float in [-1.0, 1.0]:
		var n := Vector3(sg, 0, 0)
		var tri := [Vector3(sg * x, y1, sg * z), Vector3(sg * x, ridge, 0), Vector3(sg * x, y1, -sg * z)]
		for p: Vector3 in tri:
			_st[WALL].set_normal(n)
			_st[WALL].set_uv(Vector2(p.z, -p.y))
			_st[WALL].add_vertex(p)
	# 屋根 (軒の出あり)
	var run := z + 0.65
	var ang := atan(0.75)
	var len := run / cos(ang)
	for sg: float in [-1.0, 1.0]:
		var b := Basis(Vector3.RIGHT, ang * sg)
		var mid := Vector3(0, ridge + 0.1, 0) + b * Vector3(0, 0, sg * len * 0.5)
		_box(ROOF, mid, Vector3(w + 1.1, 0.16, len), b)
		_box(WOOD, mid - b * Vector3(0, 0.13, 0), Vector3(w + 1.0, 0.1, len - 0.1), b)
		for ex: float in [-1.0, 1.0]:
			_box(WOOD, mid + b * Vector3(ex * (w * 0.5 + 0.55), -0.05, 0), Vector3(0.07, 0.3, len), b)
		# 軒どい
		_box(WOOD, mid + b * Vector3(0, -0.08, sg * len * 0.5), Vector3(w + 1.1, 0.14, 0.1), b)
	_box(ROOF, Vector3(0, ridge + 0.2, 0), Vector3(w + 1.12, 0.16, 0.34))
	# 煙突
	_box(WALL, Vector3(w * 0.27, ridge - 0.1, -z * 0.4), Vector3(0.75, 2.6, 0.75))
	_box(STONE, Vector3(w * 0.27, ridge + 1.25, -z * 0.4), Vector3(0.95, 0.14, 0.95))
	# 柱と梁
	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			_box(WOOD, Vector3(cx * x, (y0 + y1) * 0.5, cz * z), Vector3(0.2, y1 - y0, 0.2))
	if floors > 1:
		for cz: float in [-1.0, 1.0]:
			_box(WOOD, Vector3(0, y0 + 2.8, cz * z), Vector3(w, 0.2, 0.12))
		for cx: float in [-1.0, 1.0]:
			_box(WOOD, Vector3(cx * x, y0 + 2.8, 0), Vector3(0.12, 0.2, dp))
	# 玄関
	var front := Basis.IDENTITY
	_box(WOOD, Vector3(0, y0 + 1.05, z + 0.02), Vector3(1.15, 2.1, 0.1))
	_box(SHUTTER, Vector3(0, y0 + 1.03, z + 0.07), Vector3(0.95, 1.95, 0.06))
	for i in 2:
		_box(WOOD, Vector3(0, y0 + 0.6 + i * 0.85, z + 0.11), Vector3(0.65, 0.6, 0.03))
	_box(STONE, Vector3(0, 0.1, z + 0.6), Vector3(1.7, 0.4, 1.0))
	_box(ROOF, Vector3(0, y0 + 2.45, z + 0.5), Vector3(2.0, 0.1, 1.2), Basis(Vector3.RIGHT, 0.35))
	for e: float in [-0.85, 0.85]:
		_box(WOOD, Vector3(e, y0 + 2.2, z + 0.4), Vector3(0.08, 0.08, 0.9), Basis(Vector3.RIGHT, 0.6))
	# 窓
	var back := Basis(Vector3.UP, PI)
	for fl in floors:
		var wy := y0 + 1.5 + fl * 2.8
		for cx: float in [-0.31, 0.31]:
			_window(Vector3(cx * w, wy, z), front, 1.0, 1.25, true)
			_window(Vector3(cx * w, wy, -z), back, 1.0, 1.25, true)
		if fl > 0:
			_window(Vector3(0, wy, z), front, 0.9, 1.2, false)
		for sg: float in [-1.0, 1.0]:
			_window(Vector3(sg * x, wy, 0), Basis(Vector3.UP, sg * PI * 0.5), 1.0, 1.25, true)
	for sg: float in [-1.0, 1.0]:
		_window(Vector3(sg * x, y1 + 0.95, 0), Basis(Vector3.UP, sg * PI * 0.5), 0.7, 0.8, false)
	var mesh := ArrayMesh.new()
	for i in mats.size():
		_st[i].generate_tangents()
		_st[i].commit(mesh)
		mesh.surface_set_material(i, mats[i])
	return mesh


## 道沿いの木の柵
func _fences(wood: Material) -> void:
	_st.clear()
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st.append(t)
	var body := StaticBody3D.new()
	body.add_to_group("obstacle")
	add_child(body)
	var shift := Course.goal - BASE_GOAL
	var d := 1062.0 + shift
	while d < 1250.0 + shift:
		for sg: float in [-1.0, 1.0]:
			if absf(fmod(d - shift, 26.0) - 13.0) < 3.0 or absf(d - Course.goal) < 3.0:
				continue # 家への入り口
			var a := Course.point(d, sg * 8.2)
			var b := Course.point(d + 2.0, sg * 8.2)
			_box(0, a + Vector3.UP * 0.4, Vector3(0.11, 1.2, 0.11))
			var dir := b - a
			var bs := Basis.looking_at(dir.normalized())
			for h: float in [0.4, 0.8]:
				_box(0, (a + b) * 0.5 + Vector3.UP * h, Vector3(0.05, 0.12, dir.length()), bs)
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.12, 1.6, dir.length() + 0.1)
			cs.shape = shape
			cs.transform = Transform3D(bs, (a + b) * 0.5 + Vector3.UP * 0.6)
			body.add_child(cs)
		d += 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = t.commit()
	mi.material_override = Mats.plain(Color(0.42, 0.32, 0.22), 0.85)
	add_child(mi)


func _roof(tint: Color) -> Material:
	if Course.snow_at(Course.goal) > 0.5: # 雪の積もった屋根
		return Mats.pbr("white_plaster_rough_01", 0.35, Color(1.75, 1.95, 2.35))
	return Mats.pbr("clay_roof_tiles_02", 0.4, tint)
