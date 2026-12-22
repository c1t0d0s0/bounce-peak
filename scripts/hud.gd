class_name Hud
extends CanvasLayer
## 画面表示。タイトル・プレイ中・ポーズ・結果

signal start_pressed
signal next_pressed
signal stage_pressed(n: int)
signal resume_pressed
signal title_pressed

var _play: Control
var _time: Label
var _best: Label
var _speed: Label
var _center: Label
var _toast: Label
var _bar: ProgressBar
var _dist: Label
var _title: Control
var _title_info: Label
var _stage_buttons: Array[Button] = []
var _stage_name: Label
var _loading: Control
var _loading_label: Label
var _next: Button
var _result_title: Label
var _pause: Control
var _result: Control
var _result_time: Label
var _result_info: Label
var _toast_tween: Tween
var _center_tween: Tween
var _touch: TouchControls
var _title_gap: Control


static func fmt(t: float) -> String:
	if t <= 0.0:
		return "--:--.--"
	var cs := int(t * 100.0)
	return "%d:%02d.%02d" % [cs / 6000, cs / 100 % 60, cs % 100]


static func japanese_font() -> Font:
	if Quality.is_web(): # ブラウザでは OS のフォントを使えない
		return load("res://assets/fonts/NotoSansJP-Bold-subset.otf")
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Hiragino Sans", "Hiragino Kaku Gothic ProN", "Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	f.font_weight = 600
	return f


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = japanese_font()
	th.default_font_size = 22
	root.theme = th
	add_child(root)
	_build_play(root)

	_title = _screen(root, 0.12)
	var tb := _column(_title)
	_label(tb, "BOUNCE PEAK", 76)
	_label(tb, "銀の玉を転がして、麓の村のゴールを目指そう", 24)
	_title_gap = _gap(tb, 300) # ボールが見えるよう空ける
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	tb.add_child(grid)
	for n in range(1, Stages.COUNT + 1):
		var sb := _button(grid, str(n), func() -> void: stage_pressed.emit(n))
		sb.custom_minimum_size = Vector2(122, 72) if Quality.is_phone() else Vector2(104, 50)
		sb.focus_entered.connect(_describe.bind(n))
		sb.mouse_entered.connect(_describe.bind(n))
		_stage_buttons.append(sb)
	_title_info = _label(tb, "", 22)
	_label(tb, "番号をタップすると始まります\n画面の左側に親指を置き、左右に動かして移動\n右下のボタンでジャンプ・加速・ブレーキ" if Quality.is_phone() else "← → 左右に移動　　スペース ジャンプ　　↑ 加速　　↓ ブレーキ\nR チェックポイントに戻る　　Esc ポーズ", 18)

	_pause = _screen(root, 0.45)
	var pb := _column(_pause)
	_label(pb, "ポーズ", 52)
	_gap(pb, 12)
	_button(pb, "続ける", resume_pressed.emit)
	_button(pb, "最初からやり直す", start_pressed.emit)
	_button(pb, "ステージ選択", title_pressed.emit)

	_result = _screen(root, 0.3)
	var gb := _column(_result)
	_result_title = _label(gb, "", 30)
	_label(gb, "ゴール!", 64)
	_result_time = _label(gb, "", 56)
	_result_info = _label(gb, "", 22)
	_gap(gb, 12)
	_next = _button(gb, "次のステージへ", next_pressed.emit)
	_button(gb, "もう一度", start_pressed.emit)
	_button(gb, "ステージ選択", title_pressed.emit)

	_loading = _screen(root, 1.0)
	_loading_label = _label(_column(_loading), "", 28)
	for s: Control in [_title, _pause, _result, _loading]:
		s.hide()
	if Quality.is_phone():
		root.resized.connect(_layout)
		_layout()


## 持ち替えに合わせ、縦長では上の進み具合の棒を縮め、タイトルの間隔を広げる
func _layout() -> void:
	var tall := Quality.is_portrait()
	var w := 125.0 if tall else 190.0
	_offsets(_bar, -w, 30, w, 38)
	_title_gap.custom_minimum_size.y = 380.0 if tall else 200.0


func _build_play(root: Control) -> void:
	_play = Control.new()
	_play.set_anchors_preset(Control.PRESET_FULL_RECT)
	_play.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_play)
	_time = _label(_play, "0:00.00", 40)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_time.position = Vector2(28, 18)
	_best = _label(_play, "", 18)
	_best.position = Vector2(30, 70)
	_stage_name = _label(_play, "", 18)
	_stage_name.position = Vector2(30, 98)
	_speed = _label(_play, "", 40)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_offsets(_speed, -320, -74, -28, -18)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.4)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(1, 1, 1, 0.95)
	fg.set_corner_radius_all(4)
	_bar.add_theme_stylebox_override("background", bg)
	_bar.add_theme_stylebox_override("fill", fg)
	_bar.add_theme_font_size_override("font_size", 1)
	_play.add_child(_bar)
	_offsets(_bar, -190, 30, 190, 38)
	_dist = _label(_play, "", 18)
	_dist.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_offsets(_dist, -190, 44, 190, 70)
	_center = _label(_play, "", 120)
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_offsets(_center, 0, 0, 0, -160)
	_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast = _label(_play, "", 28)
	_toast.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_offsets(_toast, 0, 112, 0, 152)
	_toast.modulate.a = 0.0
	if Quality.is_phone():
		_touch = TouchControls.new()
		_play.add_child(_touch)
		_speed.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_offsets(_speed, -160, 70, 160, 122)
		_offsets(_toast, 0, 132, 0, 172)
	_play.hide()


func _offsets(c: Control, l: float, t: float, r: float, b: float) -> void:
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


func _label(parent: Control, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = Texts.t(text)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 6)
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = Texts.t(text)
	b.custom_minimum_size = Vector2(340, 80) if Quality.is_phone() else Vector2(300, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for s: Array in [["normal", Color(0.07, 0.10, 0.13, 0.72)], ["hover", Color(0.15, 0.22, 0.28, 0.85)], ["pressed", Color(0.04, 0.06, 0.08, 0.9)], ["disabled", Color(0.07, 0.10, 0.13, 0.35)]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = s[1]
		sb.set_corner_radius_all(8)
		b.add_theme_stylebox_override(s[0], sb)
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = Color.WHITE
	f.set_border_width_all(2)
	f.set_corner_radius_all(8)
	b.add_theme_stylebox_override("focus", f)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _open(screen: Control) -> void:
	screen.show()
	for b: Button in screen.find_children("*", "Button", true, false):
		if b.visible and not b.disabled:
			b.grab_focus()
			return


func _screen(root: Control, dim: float) -> Control:
	var c := ColorRect.new()
	c.color = Color(0.02, 0.05, 0.08, dim)
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	return c


func _column(parent: Control) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	cc.add_child(v)
	return v


func _gap(parent: Control, h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	parent.add_child(c)
	return c


var _best_times := {}


func _describe(n: int) -> void:
	if _stage_buttons[n - 1].disabled:
		_title_info.text = Texts.t("ステージ %d　前のステージをクリアすると遊べます") % n
	else:
		_title_info.text = Texts.t("%s　　ベスト %s") % [Stages.title(n), fmt(_best_times.get(n, 0.0))]


func show_loading(stage_title: String) -> void:
	for c: Control in [_play, _title, _pause, _result]:
		c.hide()
	_loading_label.text = stage_title + Texts.t("\n\n山を作っています…")
	_loading.show()


func hide_loading() -> void:
	_loading.hide()


func show_title(stage: int, unlocked: int, best: Dictionary) -> void:
	_play.hide()
	_pause.hide()
	_result.hide()
	_best_times = best
	for i in _stage_buttons.size():
		var b := _stage_buttons[i]
		b.disabled = i + 1 > unlocked
		b.focus_mode = Control.FOCUS_NONE if b.disabled else Control.FOCUS_ALL
		b.text = str(i + 1) + (" ✓" if best.has(i + 1) else "")
	_title.show()
	_stage_buttons[mini(stage, unlocked) - 1].grab_focus()
	_describe(mini(stage, unlocked))


func show_play(stage: int, best: float) -> void:
	_title.hide()
	_pause.hide()
	_result.hide()
	_center.text = ""
	_toast.modulate.a = 0.0
	_best.text = Texts.t("ベスト  ") + fmt(best)
	_stage_name.text = Stages.title(stage)
	_play.show()


func show_pause(on: bool) -> void:
	if _touch:
		_touch.visible = not on
	if on:
		_open(_pause)
	else:
		_pause.hide()


func result_visible() -> bool:
	return _result.visible


func show_result(stage: int, time: float, best: float, record: bool, hits: int, falls: int) -> void:
	_play.hide()
	_result_time.text = fmt(time)
	_result_title.text = Stages.title(stage)
	_next.visible = stage < Stages.COUNT
	var head := Texts.t("ベストタイム更新!") if record else Texts.t("ベストタイム  ") + fmt(best)
	if stage == Stages.COUNT:
		head = Texts.t("全ステージクリア! おめでとう!\n") + head
	_result_info.text = head + Texts.t("\n衝突 %d回　　やり直し %d回") % [hits, falls]
	_open(_result)


func update_play(time: float, speed: float, d: float) -> void:
	_time.text = "0:00.00" if time <= 0.0 else fmt(time)
	_speed.text = "%d km/h" % roundi(speed * 3.6)
	_bar.value = clampf((d - Course.START) / (Course.goal - Course.START) * 100.0, 0.0, 100.0)
	_dist.text = Texts.t("ゴールまで %d m") % maxi(ceili(Course.goal - d), 0)


func big(text: String, hold: float) -> void:
	_center.text = text
	_center.modulate.a = 1.0
	if _center_tween:
		_center_tween.kill()
	_center_tween = create_tween()
	_center_tween.tween_interval(hold)
	_center_tween.tween_property(_center, "modulate:a", 0.0, 0.25)


func toast(text: String) -> void:
	_toast.text = Texts.t(text)
	_toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.3)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)
