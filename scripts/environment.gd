class_name GameEnvironment
extends Node3D
## 空・太陽・霧・トーンマッピング

const SUN_HEADING := Vector2(0.62, 0.42) # ゲーム内の太陽の方位 (x, z)。右後ろから照らす
## sky_4k.hdr の太陽の向き (_find_sun の結果)。WebGL では圧縮した空を読み戻せない
const SKY_SUN := Vector3(0.37652, 0.74095, -0.55608)

var probe: ReflectionProbe
var _sky: ShaderMaterial
var _env: Environment
var _light: DirectionalLight3D
var _sun := Vector3.UP


func build() -> void:
	var tex: Texture2D = load("res://assets/sky/sky_4k.hdr")
	var sun := SKY_SUN if Quality.is_web() else _find_sun(tex.get_image())
	var h := SUN_HEADING.normalized() * Vector2(sun.x, sun.z).length()
	var want := Vector3(h.x, sun.y, h.y)
	# 写真の太陽がこの方位に来るよう空を回す
	var yaw := atan2(sun.x, -sun.z) - atan2(want.x, -want.z)

	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/sky.gdshader")
	mat.set_shader_parameter("panorama", tex)
	mat.set_shader_parameter("yaw", yaw)
	_sky = mat
	var sky := Sky.new()
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128 if Quality.is_phone() else Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	_env = env
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.ssao_enabled = not Quality.is_phone()
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.8
	env.glow_enabled = not Quality.is_phone()
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.3
	env.fog_enabled = true
	env.fog_light_energy = 0.9
	env.fog_sun_scatter = 0.1
	env.fog_aerial_perspective = 0.35
	env.adjustment_enabled = not Quality.is_web() # WebGL では色が濃くなりすぎる
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var light := DirectionalLight3D.new()
	_light = light
	_sun = want
	light.light_angular_distance = 0.5
	light.shadow_enabled = true
	light.directional_shadow_mode = Quality.pick(DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_ORTHOGONAL)
	light.directional_shadow_max_distance = Quality.pick(125.0, 90.0, 45.0)
	light.directional_shadow_split_1 = Quality.pick(0.07, 0.2, 0.2)
	light.directional_shadow_split_2 = 0.19
	light.directional_shadow_split_3 = 0.45
	light.directional_shadow_blend_splits = true
	light.shadow_bias = 0.05
	light.shadow_normal_bias = 1.2
	add_child(light)

	# ボールにだけ効く反射。周囲の地形と木を映す (草は負荷のため除外)
	probe = ReflectionProbe.new()
	probe.size = Vector3(60, 40, 60)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE # 動かすたびに 1 面ずつ撮り直される
	probe.cull_mask = 1 | Scenery.LAYER_PROBE
	probe.reflection_mask = 2
	probe.max_distance = 160.0
	probe.mesh_lod_threshold = 8.0
	probe.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(probe)


## ステージの季節や天候に合わせる
func apply(t: Dictionary) -> void:
	for k: String in ["energy", "saturation", "horizon", "zenith"]:
		var v: Variant = t[k]
		_sky.set_shader_parameter(k, Vector3(v.r, v.g, v.b) if v is Color else v)
	_env.ambient_light_energy = t.ambient
	_env.fog_light_color = t.fog
	_env.fog_density = t.fog_density
	_env.fog_sky_affect = t.sky_fog
	_light.light_color = t.light_color
	_light.light_energy = t.light
	var dir := _sun
	if t.sun_height > 0.0:
		dir.y = t.sun_height
	_light.look_at_from_position(dir, Vector3.ZERO)


## パノラマで最も明るい点を太陽とみなす (sky.gdshader と同じ写像)
func _find_sun(img: Image) -> Vector3:
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	var w := img.get_width()
	var h := img.get_height()
	var best := -1.0
	var at := Vector2.ZERO
	for y in range(0, h / 2, 4):
		for x in range(0, w, 4):
			var c := img.get_pixel(x, y)
			var l := c.r + c.g + c.b
			if l > best:
				best = l
				at = Vector2(x, y)
	var a := (at.x / w - 0.5) * TAU
	var t := at.y / h * PI
	return Vector3(sin(a) * sin(t), cos(t), -cos(a) * sin(t))
