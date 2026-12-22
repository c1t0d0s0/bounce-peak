class_name TouchControls
extends Control
## スマホとタブレット用の画面操作。左手の親指で左右に動かすスティックと、右手のボタン。
## InputMap の操作として伝わり、複数の指で同時に使える

const COLOR := Color(0.03, 0.06, 0.09, 0.38)
const COLOR_ON := Color(1, 1, 1, 0.5)
const LINE := Color(1, 1, 1, 0.55)
## スティック: 親指を置いた所が中心になり、REACH まで動かすと最大になる
const REACH := 78.0
const DEAD := 0.08 # 指のわずかな揺れは無視する
const BASE_RADIUS := 112.0
const KNOB_RADIUS := 52.0
const STICK_REST := Vector2(190, -160) # 触れていないときの位置 (左下から)
const STICK_REST_TALL := Vector2(180, -200)
## [操作, 表示, 縦の基準 (0=上 1=下), 右端からの位置, 縦に持ったときの位置, 半径]
const BUTTONS := [
	["jump", "ジャンプ", 1.0, Vector2(-126, -134), Vector2(-112, -196), 90.0],
	["accelerate", "加速", 1.0, Vector2(-318, -112), Vector2(-290, -150), 66.0],
	["brake", "ブレーキ", 1.0, Vector2(-262, -262), Vector2(-246, -314), 58.0],
	["pause", "II", 0.0, Vector2(-62, 58), Vector2(-62, 58), 42.0],
	["respawn", "戻る", 0.0, Vector2(-168, 58), Vector2(-168, 58), 42.0],
]

var _fingers: Dictionary[int, int] = {} # 指 → 押しているボタン
var _stick := -1 # スティックを動かしている指
var _origin := Vector2.ZERO
var _steer := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	visibility_changed.connect(_release_all)


func _tall() -> bool:
	return size.y > size.x


func center(i: int) -> Vector2:
	var b: Array = BUTTONS[i]
	var offset: Vector2 = b[4] if _tall() else b[3]
	return size * Vector2(1.0, b[2]) + offset


func stick_rest() -> Vector2:
	return Vector2(0.0, size.y) + (STICK_REST_TALL if _tall() else STICK_REST)


func _button_at(p: Vector2) -> int:
	var best := -1
	var nearest := 16.0 # 見た目より少し広く受け付け、重なる所は近い方にする
	for i in BUTTONS.size():
		var d := p.distance_to(center(i)) - float(BUTTONS[i][5])
		if d < nearest:
			nearest = d
			best = i
	return best


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		_lift(event.index)
		if event.pressed and not event.canceled:
			_put(event.index, event.position)
	elif event is InputEventScreenDrag and event.index == _stick:
		_slide(event.position)


func _put(finger: int, p: Vector2) -> void:
	var i := _button_at(p)
	if i >= 0:
		var held := _fingers.values().has(i)
		_fingers[finger] = i
		if not held:
			_send(BUTTONS[i][0], true)
	elif _stick < 0 and p.x < size.x * 0.5 and p.y > size.y * 0.3:
		_stick = finger
		_origin = p
	queue_redraw()


func _slide(p: Vector2) -> void:
	# 端を越えたら中心が付いてくるので、逆へ動かすとすぐに切り返せる
	_origin.x = clampf(_origin.x, p.x - REACH, p.x + REACH)
	var x := (p.x - _origin.x) / REACH
	_set_steer(signf(x) * maxf(absf(x) - DEAD, 0.0) / (1.0 - DEAD))
	queue_redraw()


func _lift(finger: int) -> void:
	if finger == _stick:
		_stick = -1
		_set_steer(0.0)
	elif _fingers.has(finger):
		var i := _fingers[finger]
		_fingers.erase(finger)
		if not _fingers.values().has(i):
			_send(BUTTONS[i][0], false)
	queue_redraw()


func _set_steer(x: float) -> void:
	_steer = x
	for a: Array in [["move_left", -x], ["move_right", x]]:
		if a[1] > 0.0:
			Input.action_press(a[0], a[1])
		else:
			Input.action_release(a[0])


func _send(action: String, pressed: bool) -> void:
	# 次のフレームを待たずに伝える
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	get_viewport().push_input(e, true)


func _release_all() -> void:
	if is_visible_in_tree():
		return
	for f: int in _fingers.keys():
		_lift(f)
	if _stick >= 0:
		_lift(_stick)


func _draw() -> void:
	var on := _stick >= 0
	var c := _origin if on else stick_rest()
	_disc(c, BASE_RADIUS, COLOR)
	for s: float in [-1.0, 1.0]: # 左右の矢じり
		var tip := c + Vector2(s * (BASE_RADIUS - 14.0), 0.0)
		draw_polyline([tip + Vector2(-s * 14.0, -16.0), tip, tip + Vector2(-s * 14.0, 16.0)], Color.WHITE, 5.0, true)
	_disc(c + Vector2(_steer * REACH, 0.0), KNOB_RADIUS, COLOR_ON if on else Color(1, 1, 1, 0.28))
	var font := get_theme_default_font()
	for i in BUTTONS.size():
		var p := center(i)
		var r: float = BUTTONS[i][5]
		_disc(p, r, COLOR_ON if _fingers.values().has(i) else COLOR)
		var text := Texts.t(BUTTONS[i][1])
		var fs := 28 if r > 60.0 else 22
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var y := p.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		draw_string(font, Vector2(p.x - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _disc(c: Vector2, r: float, color: Color) -> void:
	draw_circle(c, r, color, true, -1.0, true)
	draw_arc(c, r, 0.0, TAU, 64, LINE, 2.5, true)
