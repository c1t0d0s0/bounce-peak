class_name Obstacles
extends Node3D
## 障害物・チェックポイント・ゴールを置く。配置は Stages.rows() が決める

const ROLLER_RADIUS := 0.75

var _models := {}
var _flags: Array[StandardMaterial3D] = []
var _cloth: ShaderMaterial
var _rollers: Array = [] # [本体, 列の定義, 基準の向き]
var clock := 0.0 # 転がる丸太の時計。スタートのたびに 0 に戻す


func build() -> void:
	_models = {
		"rock": [Mats.first_mesh("boulder_01"), 1.15],
		"slab": [Mats.first_mesh("namaqualand_boulder_02"), 1.15],
		"stump": [Mats.first_mesh("tree_stump_01"), 1.35],
		"log": [Mats.first_mesh("dead_tree_trunk"), 3.9],
		"barrier": [Mats.first_mesh("concrete_road_barrier_02"), 1.0],
	}
	for k: String in _models:
		_models[k].append((_models[k][0] as Mesh).create_convex_shape(true, true))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for row in Course.rows:
		if row.type == "roller":
			_roller(row)
		for o: Array in row.items:
			_place(row.d, float(o[0]), o[1], rng)
	_physics_process(0.0)
	for i in range(1, Course.checkpoints.size()):
		_checkpoint(Course.checkpoints[i])
	for g in Course.gaps:
		_gap_warning(g)
	_goal()


func _place(d: float, l: float, kind: String, rng: RandomNumberGenerator) -> void:
	var m: Array = _models[kind]
	var body := StaticBody3D.new()
	body.add_to_group("obstacle")
	var n := Course.normal_ld(l, d)
	var s: float = m[1]
	var yaw := 0.0
	if kind == "rock" or kind == "stump":
		yaw = rng.randf() * TAU
		s *= rng.randf_range(0.92, 1.12)
	elif kind == "log":
		yaw = PI if rng.randf() < 0.5 else 0.0
	var x := n.cross(Vector3.BACK).normalized()
	body.transform = Transform3D(Basis(x, n, x.cross(n)) * Basis(Vector3.UP, yaw), Course.point(d, l))
	var mi := MeshInstance3D.new()
	mi.mesh = m[0]
	mi.scale = Vector3.ONE * s
	if Course.snow_at(d) > 0.5:
		mi.material_overlay = Mats.snow_cap()
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var pts: PackedVector3Array = (m[2] as ConvexPolygonShape3D).points
	for i in pts.size():
		pts[i] *= s
	shape.points = pts
	cs.shape = shape
	body.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.35
	pm.friction = 0.5
	body.physics_material_override = pm
	add_child(body)


## 道を左右に転がり続ける丸太
func _roller(row: Dictionary) -> void:
	var body := AnimatableBody3D.new()
	body.add_to_group("obstacle")
	var bark := CylinderMesh.new()
	bark.top_radius = ROLLER_RADIUS
	bark.bottom_radius = ROLLER_RADIUS
	bark.height = 2.2
	bark.radial_segments = 40
	bark.cap_top = false
	bark.cap_bottom = false
	var bm := Mats.pbr("pine_bark", 1.0, Color(1.25, 1.1, 1.0))
	bm.uv1_scale = Vector3(2.0, 1.0, 1.0)
	bark.material = bm
	var ends := CylinderMesh.new()
	ends.top_radius = ROLLER_RADIUS * 0.97
	ends.bottom_radius = ROLLER_RADIUS * 0.97
	ends.height = 2.19
	ends.radial_segments = 40
	var em := ShaderMaterial.new()
	em.shader = preload("res://shaders/wood_end.gdshader")
	ends.material = em
	for m: Mesh in [bark, ends]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = ROLLER_RADIUS
	sh.height = 2.2
	cs.shape = sh
	body.add_child(cs)
	var axis := Vector3(Course.center_dx(row.d), -Course.slope(row.d), -1.0).normalized()
	var x := (Vector3.RIGHT - axis * axis.x).normalized()
	add_child(body)
	_rollers.append([body, row, Basis(x, axis, x.cross(axis))])


func _physics_process(dt: float) -> void:
	clock += dt
	for r: Array in _rollers:
		var row: Dictionary = r[1]
		var l := Stages.roller_l(row, clock)
		var p := Course.point(row.d, 0.0) + Vector3(l, ROLLER_RADIUS, 0.0)
		var base: Basis = r[2]
		(r[0] as AnimatableBody3D).transform = Transform3D(Basis(base.y, l / ROLLER_RADIUS) * base, p)


func _pole(p: Vector3, h: float, r: float, mat: Material) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h + 1.0
	cm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = p + Vector3.UP * (h - 1.0) * 0.5
	add_child(mi)


func _checkpoint(d: float) -> void:
	var mat := Mats.plain(Color(0.9, 0.32, 0.08), 0.8)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flags.append(mat)
	var white := Mats.plain(Color(0.9, 0.9, 0.9), 0.4)
	for sgn: float in [-1.0, 1.0]:
		var p := Course.point(d, sgn * (Course.width_at(d) + 1.0))
		_pole(p, 3.2, 0.045, white)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v: Vector3 in [Vector3(0, 3.15, 0), Vector3(sgn * 1.1, 2.75, 0), Vector3(0, 2.35, 0)]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.position = p
		add_child(mi)


## 道の切れ目の手前に、警告標識と黄黒の帯を置く
func _gap_warning(g: Vector2) -> void:
	var d := g.x - g.y * 0.5 - 1.6
	var pm := PlaneMesh.new()
	pm.size = Vector2(Course.half_width * 2.0 - 1.0, 0.9)
	var hm := ShaderMaterial.new()
	hm.shader = preload("res://shaders/hazard.gdshader")
	pm.material = hm
	var band := MeshInstance3D.new()
	band.mesh = pm
	band.position = Course.point(d, 0.0) + Vector3.UP * 0.04
	band.rotation.x = -atan(Course.slope(d))
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(band)
	var grey := Mats.plain(Color(0.5, 0.5, 0.5), 0.4, 0.6)
	var yellow := Mats.plain(Color(0.95, 0.62, 0.02), 0.5)
	var black := Mats.plain(Color(0.03, 0.03, 0.03), 0.5)
	for sgn: float in [-1.0, 1.0]:
		var sd := g.x - 24.0
		var p := Course.point(sd, sgn * (Course.half_width + 1.1))
		_pole(p, 2.4, 0.05, grey)
		var f := Course.forward(sd)
		var face := Basis.looking_at(f) * Basis(Vector3.BACK, PI / 4.0)
		for s: Array in [[1.25, 0.04, 0.0, black], [1.12, 0.05, 0.01, yellow]]:
			var bm := BoxMesh.new()
			bm.size = Vector3(s[0], s[0], s[1])
			bm.material = s[3]
			var mi := MeshInstance3D.new()
			mi.mesh = bm
			mi.transform = Transform3D(face, p + Vector3.UP * 2.5 - f * (0.07 + float(s[2])))
			add_child(mi)
		var lb := Label3D.new()
		lb.text = "!"
		lb.font_size = 160
		lb.pixel_size = 0.006
		lb.outline_size = 24
		lb.modulate = Color(0.02, 0.02, 0.02)
		lb.outline_modulate = Color(0.02, 0.02, 0.02)
		lb.transform = Transform3D(Basis.looking_at(f), p + Vector3.UP * 2.5 - f * 0.13)
		add_child(lb)


func mark_checkpoint(i: int, done: bool) -> void:
	if i > 0 and i <= _flags.size():
		_flags[i - 1].albedo_color = Color(0.1, 0.6, 0.22) if done else Color(0.9, 0.32, 0.08)


func _goal() -> void:
	var d := Course.goal
	var red := Mats.plain(Color(0.65, 0.05, 0.05), 0.4)
	var w := Course.half_width + 1.0
	for sgn: float in [-1.0, 1.0]:
		_pole(Course.point(d, sgn * w), 6.4, 0.16, red)
	_cloth = ShaderMaterial.new()
	_cloth.shader = preload("res://shaders/checker.gdshader")
	var c := Course.point(d, 0.0)
	var q := BoxMesh.new()
	q.size = Vector3(w * 2.0, 1.5, 0.08)
	q.material = _cloth
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = c + Vector3.UP * 5.5
	add_child(mi)
	var lb := Label3D.new()
	lb.text = "GOAL"
	lb.font_size = 180
	lb.pixel_size = 0.0075
	lb.modulate = Color(0.85, 0.05, 0.05)
	lb.outline_size = 50
	lb.outline_modulate = Color.WHITE
	lb.position = mi.position + Vector3(0, 0, 0.12)
	add_child(lb)
	# 路面のゴールライン
	var line := PlaneMesh.new()
	line.size = Vector2(Course.half_width * 2.0 - 0.8, 1.6)
	var lm := _cloth.duplicate() as ShaderMaterial
	lm.set_shader_parameter("cells", Vector2(16.0, 3.0))
	line.material = lm
	var li := MeshInstance3D.new()
	li.mesh = line
	li.position = c + Vector3.UP * 0.03
	li.rotation.x = -atan(Course.slope(d))
	li.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(li)
