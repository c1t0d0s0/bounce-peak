class_name Mats
## 素材の共通ローダー


static func pbr(tex: String, uv_scale := 1.0, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var p := "res://assets/textures/%s_" % tex
	m.albedo_texture = load(p + "diff.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(p + "nor.jpg")
	var arm: Texture2D = load(p + "arm.jpg")
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled = true
	m.ao_texture = arm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func snow_cap() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/snow_cap.gdshader")
	m.set_shader_parameter("snow_to", Course.snow_to)
	return m


static func plain(color: Color, roughness := 0.7, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


static func foliage(diff: String, alpha: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/foliage.gdshader")
	m.set_shader_parameter("diff", load(diff))
	m.set_shader_parameter("alpha_map", load(alpha))
	return m


static func model_foliage(model: String) -> ShaderMaterial:
	var p := "res://assets/models/%s/textures/%s_" % [model, model]
	var m := foliage(p + "diff_1k.jpg", p + "alpha_1k.png")
	m.set_shader_parameter("black_background", true)
	return m


## glTF に含まれるメッシュを名前付きで取り出す
static func meshes(model: String) -> Dictionary[String, Mesh]:
	var out: Dictionary[String, Mesh] = {}
	var root := (load("res://assets/models/%s/%s.gltf" % [model, model]) as PackedScene).instantiate()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		out[n.name] = (n as MeshInstance3D).mesh
	root.free()
	return out


static func first_mesh(model: String) -> Mesh:
	return meshes(model).values()[0]
