class_name Terrain
extends Node3D
## 道に沿って歪ませた格子から地形メッシュと衝突形状を作る。道の近くは細かく、遠景ほど粗い。

const CHUNK := 60
const COLLISION_LATERAL := 48.0


func build() -> void:
	var cols := PackedFloat32Array([0.0])
	var l := 0.0
	var step := 0.6
	while l < 1500.0:
		if l > 8.0:
			step *= 1.14
		l += step
		cols.append(l)
		cols.insert(0, -l)
	var rows := PackedFloat32Array()
	var d := float(Course.D_MIN)
	while d < Course.d_max:
		rows.append(d)
		if d < -40.0:
			d += 10.0
		elif d < Course.road_end:
			d += 1.0
		else:
			d += minf(1.0 + (d - Course.road_end) * 0.05, 25.0)

	var nc := cols.size()
	var nr := rows.size()
	var pos := PackedVector3Array()
	pos.resize(nc * nr)
	for r in nr:
		for c in nc:
			pos[r * nc + c] = Course.point(rows[r], cols[c])
	var nrm := PackedVector3Array()
	nrm.resize(nc * nr)
	for r in nr:
		var r0 := maxi(r - 1, 0) * nc
		var r1 := mini(r + 1, nr - 1) * nc
		for c in nc:
			var u := pos[r * nc + mini(c + 1, nc - 1)] - pos[r * nc + maxi(c - 1, 0)]
			var v := pos[r0 + c] - pos[r1 + c]
			nrm[r * nc + c] = v.cross(u).normalized()

	var mat := _material()
	var body := StaticBody3D.new()
	body.name = "Ground"
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	body.physics_material_override = pm
	add_child(body)

	var r_start := 0
	while r_start < nr - 1:
		var r_end := mini(r_start + CHUNK, nr - 1)
		_chunk(pos, nrm, cols, rows, r_start, r_end, mat, body)
		r_start = r_end
	_water()


func _chunk(pos: PackedVector3Array, nrm: PackedVector3Array, cols: PackedFloat32Array,
		rows: PackedFloat32Array, r0: int, r1: int, mat: Material, body: StaticBody3D) -> void:
	var nc := cols.size()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array() # 道の半幅、道を描かない度合い (橋の下)
	for r in range(r0, r1 + 1):
		var w := Vector2(Course.width_at(rows[r]), 1.0 if Course.section_at(rows[r], "bridge") else 0.0)
		for c in nc:
			uv.append(Vector2(cols[c], rows[r]))
			uv2.append(w)
	var vs := pos.slice(r0 * nc, (r1 + 1) * nc)
	var idx := PackedInt32Array()
	var faces := PackedVector3Array()
	var collide := rows[r1] > -40.0 and rows[r0] < Course.road_end + 60.0
	for r in r1 - r0:
		for c in nc - 1:
			var a := r * nc + c
			var b := a + 1
			var e := a + nc
			var f := e + 1
			# 奥(-Z)へ進む行なので、上から見て時計回りに並べる
			idx.append_array([a, e, b, b, e, f])
			if collide and absf(cols[c]) < COLLISION_LATERAL:
				faces.append_array([vs[a], vs[e], vs[b], vs[b], vs[e], vs[f]])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = nrm.slice(r0 * nc, (r1 + 1) * nc)
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if collide:
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)


func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/terrain.gdshader")
	var sets := {"grass": "leafy_grass", "forest": "stony_dirt_path", "dirt": "forest_ground_04",
		"rock": "rock_face", "asphalt": "asphalt_02"}
	for k: String in sets:
		for s: String in ["diff", "nor", "arm"]:
			if Quality.is_web() and not (s == "diff" or s == "nor" and k in ["dirt", "rock"]):
				continue # Web 版のシェーダーは使わず、書き出しにも含めない
			m.set_shader_parameter("%s_%s" % [k, s], load("res://assets/textures/%s_%s.jpg" % [sets[k], s]))
	var n := FastNoiseLite.new()
	n.frequency = 0.012
	n.fractal_octaves = 5
	var nt := NoiseTexture2D.new()
	nt.noise = n
	nt.seamless = true
	nt.generate_mipmaps = true
	m.set_shader_parameter("macro_noise", nt)
	m.set_shader_parameter("grass_tint", Stages.theme(Course.stage).grass)
	m.set_shader_parameter("snow_to", Course.snow_to)
	m.set_shader_parameter("asphalt_from", Course.asphalt_from)
	m.set_shader_parameter("forest_from", Course.forest_from)
	m.set_shader_parameter("goal", Course.goal)
	m.set_shader_parameter("road_end", Course.road_end)
	return m


## 道の切れ目を流れる沢
func _water() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/water.gdshader")
	mat.set_shader_parameter("waves", wave_texture())
	# [位置, 水面の高さ, 幅, 長さ]
	var pools := []
	for g in Course.gaps:
		pools.append([g.x, Course.road_height(g.x) - 3.0, 62.0, g.y + 1.0])
	for s in Course.sections:
		if s.type == "bridge":
			pools.append([(s.a + s.b) * 0.5, Course.bridge_floor(s) + 0.6, 78.0, s.length - 4.0])
	for g: Array in pools:
		var pm := PlaneMesh.new()
		pm.size = Vector2(g[2], g[3])
		pm.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.position = Vector3(Course.center_x(g[0]), g[1], -g[0])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


static func wave_texture() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	var nt := NoiseTexture2D.new()
	nt.noise = n
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 4.0
	return nt
