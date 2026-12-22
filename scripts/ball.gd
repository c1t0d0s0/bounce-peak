class_name Ball
extends RigidBody3D
## 銀色の金属ボール。重力で転がり、左右の力・ジャンプ・加減速を受け付ける。

signal jumped
signal hit(strength: float)
signal landed(strength: float)
signal splashed

const RADIUS := 0.6
const STEER_ACCEL := 21.0
const MAX_LATERAL := 10.0
const JUMP_SPEED := 8.6
const PUSH := 3.2
const BRAKE := 9.0
const DRAG := 0.0062
const COYOTE := 0.12
const BUFFER := 0.16

var control := false
var finished := false
var grounded := false
var in_water := false
var on_ice := false
var _since_ground := 1.0
var _jump_buffer := 0.0
var _jump_lock := 0.0
var _hit_cool := 0.0
var _prev_v := Vector3.ZERO
var _teleport: Variant = null
var _metal_mat: ShaderMaterial


func _ready() -> void:
	mass = 10.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.05
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.22
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = RADIUS
	cs.shape = sh
	add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = RADIUS
	sm.height = RADIUS * 2.0
	sm.radial_segments = 96
	sm.rings = 48
	_metal_mat = _metal()
	sm.material = _metal_mat
	mi.mesh = sm
	mi.layers = 2 # 反射プローブに自分自身を映さない
	add_child(mi)


func _metal() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/metal.gdshader")
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	n.fractal_octaves = 5
	var t := NoiseTexture3D.new()
	t.width = 64
	t.height = 64
	t.depth = 64
	t.seamless = true
	t.noise = n
	m.set_shader_parameter("noise_tex", t)
	return m


func _process(_dt: float) -> void:
	_metal_mat.set_shader_parameter("tone", 1.0 - 0.45 * Course.snow_at(-global_position.z))


func teleport(p: Vector3) -> void:
	_teleport = p
	_jump_buffer = 0.0
	freeze = false
	sleeping = false


func _unhandled_input(event: InputEvent) -> void:
	if control and event.is_action_pressed("jump"):
		_jump_buffer = BUFFER


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	if _teleport != null:
		state.transform = Transform3D(Basis.IDENTITY, _teleport)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_teleport = null
		_prev_v = Vector3.ZERO
		_since_ground = 1.0
		reset_physics_interpolation.call_deferred()
		return

	var v := state.linear_velocity
	var was_grounded := _since_ground < 0.05
	var ground_n := Vector3.ZERO
	_hit_cool -= dt
	_jump_lock -= dt
	for i in state.get_contact_count():
		var n := state.get_contact_local_normal(i)
		var body := state.get_contact_collider_object(i) as Node
		var obstacle := body != null and body.is_in_group("obstacle")
		if n.y > 0.55:
			ground_n += n
		# 動く障害物にも対応するため、相手から見た速度で衝撃を測る
		var impact := -(_prev_v - state.get_contact_collider_velocity_at_position(i)).dot(n)
		if n.y <= 0.75 and obstacle and impact > 2.5 and _hit_cool <= 0.0:
			_hit_cool = 0.35
			# はっきり弾き返して減速させる
			var away := Vector3(n.x, 0.0, n.z).normalized()
			v = v * 0.55 + away * clampf(impact * 0.35, 1.5, 6.0) + Vector3.UP * minf(impact * 0.12, 2.0)
			hit.emit(impact)
		elif impact > 3.0 and _hit_cool <= 0.0 and not was_grounded:
			_hit_cool = 0.15
			landed.emit(impact)
	if ground_n != Vector3.ZERO and _jump_lock <= 0.0:
		_since_ground = 0.0
		ground_n = ground_n.normalized()
	else:
		_since_ground += dt
	grounded = _since_ground < 0.05

	var d := -state.transform.origin.z
	var fwd := Course.forward(d)
	var side := Course.right(d)
	var steer := 0.0
	var push := 0.0
	if control:
		steer = Input.get_axis("move_left", "move_right")
		push = Input.get_action_strength("accelerate") * PUSH - Input.get_action_strength("brake") * BRAKE
	var pool := Course.puddle_at(state.transform.origin) if grounded else {}
	var was_wet := in_water
	on_ice = not pool.is_empty() and pool.ice
	in_water = not pool.is_empty() and not pool.ice
	if in_water:
		if not was_wet and v.length() > 4.0:
			splashed.emit()
		v -= v * 0.75 * dt # 水の抵抗
	var grip := 1.0 if grounded else 0.55
	if on_ice:
		grip = 0.3
	elif grounded and Course.snow_at(d) > 0.5:
		grip = 0.85
	var vl := v.dot(side)
	if steer != 0.0:
		var room := clampf(1.0 - vl * signf(steer) / MAX_LATERAL, 0.0, 1.6)
		v += side * steer * STEER_ACCEL * room * grip * dt
	elif control and grounded and not on_ice:
		v -= side * vl * 0.7 * dt
	var vf := v.dot(fwd)
	if push < 0.0 and vf < 1.0:
		push = 0.0
	# 加速は空中でも効く (障害物の手前で止まっても、跳びながら前へ越えられる)
	if not grounded and push > 0.0 and vf < 5.0:
		push *= 3.0
	if grounded or push > 0.0:
		v += fwd * push * dt
	v -= v * v.length() * DRAG * dt
	if finished:
		v -= v * minf(1.6 * dt, 1.0)

	_jump_buffer -= dt
	if _jump_buffer > 0.0 and _since_ground < COYOTE:
		_jump_buffer = 0.0
		_since_ground = 1.0
		_jump_lock = 0.12
		# 斜面に沿った速度は残し、真上に跳ぶ
		v.y = maxf(v.y, -Course.slope(d) * maxf(vf, 0.0)) + JUMP_SPEED
		jumped.emit()
	state.linear_velocity = v
	_prev_v = v
