class_name Effects
extends Node3D
## 降る雪・舞う落ち葉と、ボールが上げる水しぶき・雪煙

var _weather: GPUParticles3D
var _spray: GPUParticles3D
var _snowy := false
var _active := false


func setup(theme: Dictionary) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_snowy = Course.snow_to > 0.0
	_active = _snowy or theme.has("leaves")
	if _active:
		var strong: float = theme.snowfall
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(16, 8, 18)
		pm.spread = 25.0
		pm.gravity = Vector3.ZERO
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.2
		pm.turbulence_noise_scale = 4.0
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		pm.angular_velocity_max = 220.0
		if _snowy:
			pm.direction = Vector3(-strong * 2.2, -1.0, 0.4)
			pm.initial_velocity_min = lerpf(2.0, 7.0, strong)
			pm.initial_velocity_max = lerpf(3.5, 12.0, strong)
			pm.scale_min = 0.5
			pm.scale_max = 1.5
			_weather = _emitter(pm, int(3600 * strong), 1.2, 0.075, Color(0.95, 0.97, 1.0, 0.9))
		else:
			pm.direction = Vector3(-0.5, -1.0, 0.2)
			pm.initial_velocity_min = 0.8
			pm.initial_velocity_max = 2.2
			_weather = _emitter(pm, 160, 2.5, 0.13, Color(0.85, 0.36, 0.06))
		_weather.preprocess = 1.0
	var sm := ParticleProcessMaterial.new()
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sm.emission_sphere_radius = 0.45
	sm.direction = Vector3.UP
	sm.spread = 62.0
	sm.initial_velocity_min = 2.0
	sm.initial_velocity_max = 6.0
	sm.gravity = Vector3(0, -11, 0)
	sm.scale_min = 0.4
	sm.scale_max = 1.4
	_spray = _emitter(sm, 260, 0.75, 0.085, Color(0.85, 0.91, 0.97, 0.75))
	_spray.emitting = false


func _emitter(pm: ParticleProcessMaterial, amount: int, life: float, size: float, color: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.amount = int(amount * Quality.pick(1.0, 0.7, 0.35))
	p.lifetime = life
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-80, -60, -80), Vector3(160, 120, 160))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = Scenery.LAYER_DETAIL
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var t := GradientTexture2D.new()
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.gradient = Gradient.new()
	t.gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	t.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	t.width = 32
	t.height = 32
	m.albedo_texture = t
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	p.draw_pass_1 = q
	add_child(p)
	return p


func follow(ball: Ball, cam: Camera3D) -> void:
	if _active:
		var f := -cam.global_basis.z
		_weather.global_position = cam.global_position + Vector3(f.x, 0, f.z).normalized() * 19.0 + Vector3.UP * 2.5
		if _snowy:
			_weather.emitting = Course.snow_at(-cam.global_position.z) > 0.2
	_spray.global_position = ball.global_position + Vector3.DOWN * 0.35
	var snow := _snowy and Course.snow_at(-ball.global_position.z) > 0.5
	_spray.emitting = ball.grounded and ball.linear_velocity.length() > 6.0 and (ball.in_water or (snow and not ball.on_ice))
	_spray.amount_ratio = 1.0 if ball.in_water else 0.35
