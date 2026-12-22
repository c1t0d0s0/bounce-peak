class_name Features
extends Node3D
## 区間ごとの造形物: 木の橋、ジャンプ台の標識、水たまり、氷

const PLANK := 0.42


func build() -> void:
	for s in Course.sections:
		if s.type == "bridge":
			_bridge(s)
		elif s.type == "jump":
			_lip(s)
	var water := ShaderMaterial.new()
	water.shader = preload("res://shaders/puddle.gdshader")
	water.set_shader_parameter("waves", Terrain.wave_texture())
	var ice := ShaderMaterial.new()
	ice.shader = preload("res://shaders/ice.gdshader")
	for q in Course.puddles:
		_puddle(q, ice if q.ice else water)


func _puddle(q: Dictionary, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Course.point(q.d, q.l)
	var nx := 16
	var ny := 20
	for j in ny + 1:
		for i in nx + 1:
			var u := Vector2(i / float(nx), j / float(ny)) * 2.0 - Vector2.ONE
			# 外側ほど少し大きめの面に描き、形はシェーダーで切り抜く
			var d: float = q.d + u.y * q.rd * 1.15
			var l: float = q.l + u.x * q.rl * 1.15
			st.set_uv(u * 1.15)
			st.set_normal(Course.normal_ld(l, d))
			st.add_vertex(Course.point(d, l) + Vector3.UP * 0.035 - c)
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			var e := a + nx + 1
			for k: int in [a, e, a + 1, a + 1, e, e + 1]:
				st.add_index(k)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = c
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _deck(d: float, l: float) -> Vector3:
	return Vector3(Course.center_x(d) + l, Course.road_height(d), -d)


func _bridge(s: Dictionary) -> void:
	var w: float = s.width
	var from: float = s.a - 2.0
	var to: float = s.b + 2.0
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://shaders/planks.gdshader")
	var timber := wood.duplicate() as ShaderMaterial
	timber.set_shader_parameter("along_z", true)

	# 踏み板
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.12, PLANK - 0.035)
	box.material = wood
	mm.mesh = box
	mm.instance_count = int((to - from) / PLANK)
	var origin := _deck(from, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.a)
	for i in mm.instance_count:
		var d := from + (i + 0.5) * PLANK
		var f := (_deck(d + 0.2, 0.0) - _deck(d - 0.2, 0.0)).normalized()
		var b := Basis.looking_at(f, Vector3(0, 1, -Course.slope(d)))
		b = b * Basis.from_scale(Vector3(w * 2.0 + rng.randf_range(0.0, 0.18), 1, 1))
		mm.set_instance_transform(i, Transform3D(b, _deck(d, rng.randf_range(-0.05, 0.05)) - b.y * 0.06 - origin))
	var planks := MultiMeshInstance3D.new()
	planks.multimesh = mm
	planks.position = origin
	_add(planks)

	# 縁の角材と橋脚
	var d := from
	while d < to - 0.5:
		var e := minf(d + 2.0, to)
		for side: float in [-1.0, 1.0]:
			_stick(_deck(d, side * w) + Vector3.UP * 0.06, _deck(e, side * w) + Vector3.UP * 0.06, 0.09, timber)
			_stick(_deck(d, side * w * 0.6) + Vector3.DOWN * 0.3, _deck(e, side * w * 0.6) + Vector3.DOWN * 0.3, 0.15, timber)
		d = e
	d = s.a + 7.0
	while d < s.b - 3.0:
		var legs: Array[Vector3] = []
		for side: float in [-1.0, 1.0]:
			var top := _deck(d, side * w * 0.8) + Vector3.DOWN * 0.3
			var foot := Course.point(d, side * (w * 0.8 + 1.6)) + Vector3.DOWN * 1.0
			_stick(top, foot, 0.17, timber)
			legs.append_array([top, foot])
		var h := legs[0].y - legs[1].y
		var n := maxi(int(h / 5.0), 1)
		for i in n: # 筋交い
			var t0 := i / float(n)
			var t1 := (i + 1) / float(n)
			_stick(legs[0].lerp(legs[1], t0), legs[2].lerp(legs[3], t1), 0.08, timber)
			_stick(legs[2].lerp(legs[3], t0), legs[0].lerp(legs[1], t1), 0.08, timber)
		d += 8.0

	# 当たり判定は段差のない一続きの面にする
	var faces := PackedVector3Array()
	d = from
	while d < to:
		var a := [_deck(d, -w), _deck(d, w), _deck(d + 1.0, -w), _deck(d + 1.0, w)]
		faces.append_array([a[0], a[2], a[1], a[1], a[2], a[3]])
		for side in 2: # 側面
			var p: Vector3 = a[side]
			var q: Vector3 = a[side + 2]
			var dn := Vector3.DOWN * 0.5
			faces.append_array([p, q, p + dn, q, q + dn, p + dn])
		d += 1.0
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var body := StaticBody3D.new()
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	body.physics_material_override = pm
	body.add_child(cs)
	add_child(body)


func _add(g: GeometryInstance3D) -> void:
	if Course.snow_to > 0.0:
		g.material_overlay = Mats.snow_cap()
	add_child(g)


func _stick(a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var m := BoxMesh.new()
	m.size = Vector3(r * 2.0, r * 2.0, a.distance_to(b) + r)
	m.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var f := (b - a).normalized()
	mi.transform = Transform3D(Basis.looking_at(f, Vector3.UP if absf(f.y) < 0.95 else Vector3.BACK), (a + b) * 0.5)
	_add(mi)


## ジャンプ台の踏み切り線と両脇の旗
func _lip(s: Dictionary) -> void:
	var d: float = s.a + 52.0
	var band := PlaneMesh.new()
	band.size = Vector2(s.width * 2.0 - 0.6, 1.0)
	var hm := ShaderMaterial.new()
	hm.shader = preload("res://shaders/hazard.gdshader")
	band.material = hm
	var mi := MeshInstance3D.new()
	mi.mesh = band
	mi.position = Course.point(d - 0.8, 0.0) + Vector3.UP * 0.05
	mi.rotation.x = -atan(Course.slope(d - 0.8))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var pole := Mats.plain(Color(0.9, 0.9, 0.9), 0.4)
	var cloth := Mats.plain(Color(0.05, 0.22, 0.75), 0.8)
	for x: float in [12.0, 25.0, 38.0, 51.0]:
		for side: float in [-1.0, 1.0]:
			var p := Course.point(s.a + x, side * (s.width + 0.5))
			_stick(p + Vector3.DOWN * 0.4, p + Vector3.UP * 3.0, 0.04, pole)
			var fm := BoxMesh.new()
			fm.size = Vector3(0.9, 1.5, 0.03)
			fm.material = cloth
			var flag := MeshInstance3D.new()
			flag.mesh = fm
			flag.position = p + Vector3(side * 0.5, 2.2, 0.0)
			add_child(flag)
