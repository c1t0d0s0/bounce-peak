class_name TreeBuilder
## 写真の樹皮と枝葉を使った針葉樹メッシュの生成

# 枝葉テクスチャ内の切り出し範囲 (u0, v0, u1, v1)。下端中央が枝の付け根
const TWIGS: Array[Rect2] = [
	Rect2(0.300, 0.395, 0.350, 0.382),
	Rect2(0.630, 0.445, 0.330, 0.386),
	Rect2(0.648, 0.035, 0.292, 0.335),
]
# 付け根の u 位置 (切り出し範囲内の割合)
const STEMS: Array[float] = [0.52, 0.48, 0.55]


## lod 0: 近景, 1: 中景, 2: 遠景
static func build(height: float, spread: float, bare: float, rng_seed: int, lod: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var mesh := ArrayMesh.new()
	_trunk(mesh, height, lod, rng)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var whorls: int = [26, 16, 9][lod]
	for i in whorls:
		var t := (i + rng.randf() * 0.5) / whorls
		var y := lerpf(height * bare, height * 0.97, pow(t, 0.92))
		var length := spread * pow(1.0 - t, 0.8) * rng.randf_range(0.85, 1.1) + 0.35
		if t < 0.12:
			length *= 0.75
		var count: int = [7, 6, 5][lod]
		if t > 0.8:
			count = maxi(count - 2, 3)
		var base := rng.randf() * TAU
		for j in count:
			var a := base + TAU * j / count + rng.randf_range(-0.25, 0.25)
			var droop := lerpf(-0.38, 0.45, t) + rng.randf_range(-0.12, 0.12)
			_branch(st, y, a, droop, length * rng.randf_range(0.8, 1.1), t, lod, rng)
	# 梢
	for j in 3:
		_card(st, Vector3(0, height * 0.93, 0), Vector3.UP, Vector3(cos(j * 2.1), 0, sin(j * 2.1)), 1.1, 0.8, 2, height, 1.0)
	st.commit(mesh)
	var m := Mats.foliage("res://assets/textures/twig_diff.png", "res://assets/textures/twig_alpha.png")
	m.set_shader_parameter("sway", 0.16)
	m.set_shader_parameter("sway_height", height)
	m.set_shader_parameter("gain", 1.25)
	m.set_shader_parameter("translucency", 0.35)
	mesh.surface_set_material(1, m)
	return mesh


static func _trunk(mesh: ArrayMesh, height: float, lod: int, rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg: int = [12, 7, 4][lod]
	var rings: int = [8, 4, 2][lod]
	var r0 := height * 0.02 + 0.05
	var bend := Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2))
	for i in rings + 1:
		var t := float(i) / rings
		var y := lerpf(-0.8, height * 0.96, t)
		var r := r0 * (1.0 - t * 0.94)
		if i == 0:
			r *= 1.45
		var c := bend * sin(t * PI)
		for j in seg + 1:
			var a := TAU * j / seg
			st.set_normal(Vector3(cos(a), 0.1, sin(a)).normalized())
			st.set_uv(Vector2(float(j) / seg * 1.0, -y / 2.2))
			st.add_vertex(Vector3(cos(a) * r + c.x, y, sin(a) * r + c.y))
	for i in rings:
		for j in seg:
			var a := i * (seg + 1) + j
			var b := a + seg + 1
			for k: int in [a, a + 1, b, b, a + 1, b + 1]:
				st.add_index(k)
	st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_material(0, Mats.pbr("pine_bark", 1.0, Color(0.85, 0.8, 0.75)))


static func _branch(st: SurfaceTool, y: float, a: float, droop: float, length: float, t: float, lod: int, rng: RandomNumberGenerator) -> void:
	var out := Vector3(cos(a), 0, sin(a))
	var dir := (out + Vector3.UP * droop).normalized()
	var side := out.cross(Vector3.UP).normalized()
	var origin := Vector3(0, y, 0)
	if lod > 0 or length < 1.0:
		_card(st, origin, dir, (side + Vector3.UP * rng.randf_range(-0.4, 0.4)).normalized(), length * 1.15, length * (1.0 if lod < 2 else 1.5), rng.randi() % 2, y, lerpf(0.75, 1.05, t))
		return
	# 近景は 1 本の枝を小枝の集まりで作る
	var n := clampi(int(length / 0.62), 2, 5)
	for i in n:
		var s := (i + 0.35) / n
		var p := origin + dir * length * s + Vector3.DOWN * s * s * length * 0.12
		var size := clampf(length * 0.5, 0.75, 1.5) * lerpf(1.1, 0.85, s)
		var shade := lerpf(0.45, 1.1, s)
		for sgn: float in [-1.0, 1.0]:
			var d2 := (dir * 0.75 + side * sgn * 0.75 + Vector3.UP * rng.randf_range(-0.3, 0.12)).normalized()
			var s2 := (dir.cross(Vector3.UP) + Vector3.UP * rng.randf_range(-0.5, 0.5) - dir * sgn * 0.5).normalized()
			_card(st, p, d2, s2, size, size * 0.9, rng.randi() % 3, y, shade)
	_card(st, origin + dir * length * 0.68 + Vector3.DOWN * length * 0.06, dir, side, length * 0.42, length * 0.4, rng.randi() % 3, y, 1.1)


static func _card(st: SurfaceTool, p: Vector3, dir: Vector3, side: Vector3, length: float, width: float, kind: int, y: float, shade: float) -> void:
	var r := TWIGS[kind]
	var stem := STEMS[kind]
	side = (side - dir * side.dot(dir)).normalized()
	var a := p - side * width * stem
	var b := p + side * width * (1.0 - stem)
	var tip := dir * length + Vector3.DOWN * length * 0.08
	var pts := [a, a + tip, b + tip, b]
	var uvs := [r.position + Vector2(0, r.size.y), r.position, r.position + Vector2(r.size.x, 0), r.end]
	for k: int in [0, 1, 2, 0, 2, 3]:
		var v: Vector3 = pts[k]
		# 円錐の外向き法線で、木全体がふっくら陰影付けされるようにする
		var nn := Vector3(v.x, 0, v.z).normalized() + Vector3.UP * (0.55 + (v.y - y) * 0.2)
		st.set_normal(nn.normalized())
		st.set_color(Color(shade, shade, shade))
		st.set_uv(uvs[k])
		st.add_vertex(v)
