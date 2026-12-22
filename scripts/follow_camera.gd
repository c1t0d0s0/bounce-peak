class_name FollowCamera
extends Camera3D
## ボールの後ろ上方から進行方向を見る追従カメラ。

var target: Ball
var orbit := true # タイトル画面用の旋回
var _dir := Vector3.FORWARD
var _y := 0.0
var _shake := 0.0
var _t := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_cull_mask_value(4, false) # 反射専用の木は直接映さない
	near = 0.1
	far = 4000.0
	fov = 68.0


## 縦長の画面でも道幅が見えるよう、横の画角が狭くなりすぎない縦の画角にする
func _lens(v: float) -> float:
	if not Quality.is_portrait():
		return v
	var s := get_viewport().get_visible_rect().size
	return clampf(rad_to_deg(2.0 * atan(tan(deg_to_rad(v - 14.0) * 0.5) * s.y / s.x)), v, 88.0)


func snap() -> void:
	var p := target.global_position
	_dir = Course.forward(-p.z + 8.0)
	_y = p.y


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _process(dt: float) -> void:
	if target == null:
		return
	_t += dt
	var p := target.get_global_transform_interpolated().origin
	if orbit:
		var a := sin(_t * 0.12) * 0.55 + 0.25
		var o := Vector3(sin(a) * 5.0, 1.7, cos(a) * 5.0)
		var cp := p + o
		cp.y = maxf(cp.y, Course.height_at(cp.x, cp.z) + 0.7)
		look_at_from_position(cp, p + Vector3(0, 0.05, 0) - o * Vector3(1, 0, 1) * 0.3)
		fov = _lens(62.0)
		_dir = Course.forward(-p.z + 8.0)
		_y = p.y
		return
	var v := target.linear_velocity
	var want := Course.forward(-p.z + 10.0)
	var hv := Vector3(v.x, 0, v.z)
	if hv.length() > 3.0 and hv.dot(want) > 0.0:
		want = (want * 0.65 + hv.normalized() * 0.35).normalized()
	_dir = _dir.lerp(want, 1.0 - exp(-4.0 * dt)).normalized()
	_y = lerpf(_y, p.y, 1.0 - exp(-14.0 * dt))
	var sp := v.length()
	var tall := Quality.is_portrait()
	var back := (8.0 if tall else 6.2) + sp * 0.05
	var pos := Vector3(p.x, _y, p.z) - _dir * back + Vector3.UP * (4.4 if tall else 3.3)
	pos.y = maxf(pos.y, Course.height_at(pos.x, pos.z) + 1.0)
	_shake = maxf(_shake - dt * 1.6, 0.0)
	var s := _shake * _shake * 0.35
	var look := Vector3(p.x, _y, p.z) + _dir * 7.0 + Vector3(0, -0.2, 0)
	look += Vector3(sin(_t * 71.0), sin(_t * 83.0), 0) * s
	look_at_from_position(pos, look)
	fov = lerpf(fov, _lens(66.0 + clampf(sp - 8.0, 0.0, 20.0) * 0.7), 1.0 - exp(-3.0 * dt))
