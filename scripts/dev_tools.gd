extends Node
## 開発用の自動テスト。例: Godot --path . -- --autopilot
##   --stage N                   対象のステージ (ほかの引数と組み合わせる)
##   --info                      全ステージの難易度の数値を表示
##   --autopilot --sloppy SEED   反応が遅く狙いのぶれる操縦 (人の腕前の目安)
##   --autopilot --fast           ずっと加速し続ける操縦
##   --shots DIR [--at 100,250]  コース各所の静止画を保存して終了
##   --autopilot [--film DIR]    実際の入力アクションで自動操縦し、結果を表示して終了
##   --bench                     描画要素ごとの負荷を測る
##   --noinput                   無操作で 60 秒転がして結果を表示
##   --checks                    操作・復帰・ポーズ・再スタート・衝突の動作確認

var game: Game
var _args: Dictionary = {}
var _running := false
var _t := 0.0
var _next_film := 1.0
var _frames := 0
var _worst := 0.0
var _rng := RandomNumberGenerator.new()
var _aim_row := -1.0
var _aim_error := 0.0
var _time_error := 0.0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i].begins_with("--"):
			_args[a[i]] = a[i + 1] if i + 1 < a.size() and not a[i + 1].begins_with("--") else ""
	game.save_path = "user://test_progress.cfg" # 本物の記録には触れない
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _args.has("--info"):
		_info()
		return
	if _args.has("--sloppy"):
		_rng.seed = int(_args["--sloppy"]) * 7919
	if _args.has("--stage"):
		await game._build_stage(int(_args["--stage"]))
		game.to_title()
	await _wait(1.5)
	if _args.has("--shots"):
		await _shots(_args["--shots"])
	elif _args.has("--bench"):
		await _bench()
	elif _args.has("--checks"):
		await _checks()
	elif _args.has("--autopilot") or _args.has("--noinput"):
		game.ball.hit.connect(_log_hit)
		game.fell.connect(func(why: String, d: float, l: float) -> void: print("fall %s d=%.0f l=%.1f" % [why, d, l]))
		game.start()
		_running = true


func _measure(label: String) -> void:
	await _wait(0.4)
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var gpu := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 1500000:
		await get_tree().process_frame
		n += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	print("%-22s %.1f ms  gpu %.1f ms  prims %.2fM" % [label, 1500.0 / n, gpu / n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])


func _bench() -> void:
	game.start()
	game.ball.global_position = Course.point(Course.goal * 0.4, 0) + Vector3.UP * 0.6
	game.cam.snap()
	game._run += 1
	var vp := get_viewport()
	await _measure("base")
	game.env.probe.hide()
	await _measure("- probe")
	var light: DirectionalLight3D = game.env.find_children("*", "DirectionalLight3D", true, false)[0]
	light.shadow_enabled = false
	await _measure("- shadow")
	for m: GeometryInstance3D in game.get_node("World").find_children("*", "MultiMeshInstance3D", true, false):
		if m.layers == 4:
			m.hide()
	await _measure("- grass")
	var we: WorldEnvironment = game.env.find_children("*", "WorldEnvironment", true, false)[0]
	we.environment.ssao_enabled = false
	await _measure("- ssao")
	vp.msaa_3d = Viewport.MSAA_DISABLED
	await _measure("- msaa")
	for m: GeometryInstance3D in game.get_node("World").find_children("*", "MultiMeshInstance3D", true, false):
		m.hide()
	await _measure("- trees etc")
	get_tree().quit()


func _log_hit(s: float) -> void:
	print("hit d=%.0f l=%.1f s=%.1f" % [-game.ball.position.z, Course.lateral(game.ball.position), s])


func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path, 0.9)


func _view(path: String, from: Vector3, to: Vector3) -> void:
	game.cam.look_at_from_position(from, to)
	await _wait(0.5)
	await _snap(path)


func _shots(dir: String) -> void:
	var list: Array = []
	for i in 10:
		list.append(6.0 + (Course.goal - 20.0) * i / 9.0)
	if _args.has("--at"):
		list = Array((_args["--at"] as String).split(","))
	else:
		await _snap(dir + "/title.jpg")
	game.hud.hide()
	game.cam.set_process(false)
	game.cam.fov = 70.0
	for s: Variant in list:
		var d := float(s)
		var p := Course.point(d, 0.0) + Vector3.UP * Ball.RADIUS
		p.y = maxf(p.y, Course.road_height(d) + Ball.RADIUS)
		game.ball.global_transform = Transform3D(Basis(Vector3(1, 1, 0).normalized(), d), p)
		game.ball.reset_physics_interpolation()
		var f := Course.forward(d + 8.0)
		await _view("%s/d%04d.jpg" % [dir, int(d)], p - f * 6.8 + Vector3.UP * 3.2, p + f * 7.0)
	if not _args.has("--at"):
		await _view(dir + "/house.jpg", Course.point(Course.goal - 30.0, -9.0) + Vector3.UP * 2.2, Course.point(Course.goal - 34.0, -18.0) + Vector3.UP * 2.6)
		await _view(dir + "/village.jpg", Course.point(Course.goal - 150.0, 25.0) + Vector3.UP * 20.0, Course.point(Course.goal - 30.0, 0.0))
		var b := game.ball.position
		await _view(dir + "/ball.jpg", b + Vector3(-0.8, 0.8, 2.0), b)
	get_tree().quit()


func _process(dt: float) -> void:
	if not _running or game.state == Game.State.COUNTDOWN:
		return
	_frames += 1
	_t += dt
	if _t > 1.0:
		_worst = maxf(_worst, dt)
	if _args.has("--film") and _t > _next_film:
		_next_film += 1.0
		_snap("%s/f%03d.jpg" % [_args["--film"], int(_t)])
	var limit := 60.0 if _args.has("--noinput") else 200.0
	if game.state == Game.State.GOAL or _t > limit:
		_running = false
		print("RESULT stage=%d state=%s time=%.2f d=%.0f hits=%d falls=%d fps=%.0f worst_ms=%.1f" % [game.stage, Game.State.keys()[game.state], game.time, -game.ball.position.z, game.hits, game.falls, _frames / _t, _worst * 1000.0])
		await _wait(2.5)
		if _args.has("--film"):
			await _snap(_args["--film"] + "/result.jpg")
		get_tree().quit()


func _physics_process(_dt: float) -> void:
	if _running and _args.has("--autopilot") and game.state == Game.State.PLAY:
		_drive()


func _axis(x: float) -> void:
	if x < 0.0:
		Input.action_press("move_left", -x)
		Input.action_release("move_right")
	else:
		Input.action_press("move_right", x)
		Input.action_release("move_left")


func _tap_action(action: String) -> void:
	for on: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = on
		Input.parse_input_event(e)


func _drive() -> void:
	var b := game.ball
	var d := -b.position.z
	var l := Course.lateral(b.position)
	var v := b.linear_velocity
	var speed := v.length()
	var sloppy := _args.has("--sloppy")
	# 次の障害物の列を調べ、空いている位置か、塞がっていればジャンプを選ぶ
	var row := {}
	for r in Course.rows:
		if r.d > d + 0.5:
			row = r
			break
	var next_gap := INF
	for g in Course.gaps:
		if g.x > d:
			next_gap = minf(next_gap, g.x)
	var key := minf(row.get("d", INF), next_gap)
	if sloppy and key != _aim_row: # 列ごとに狙いとタイミングのずれを決める
		_aim_row = key
		_aim_error = _rng.randfn(0.0, 0.65)
		_time_error = _rng.randfn(0.0, 0.13)
	if sloppy and speed < 1.0 and Engine.get_physics_frames() % 60 == 0: # 止まったら狙い直す
		_aim_error = _rng.randfn(0.0, 0.65)
	var target := 0.0
	var jump_at := next_gap
	if not row.is_empty() and row.d - d < (26.0 if sloppy else 45.0):
		var items: Array = row.items.duplicate()
		if row.type == "roller":
			var eta: float = (row.d - d) / maxf(speed, 6.0)
			for k: float in [-0.12, 0.0, 0.12]:
				items.append([Stages.roller_l(row, game.obstacles.clock + eta + k), "roller"])
		var best := INF
		var reach := Course.width_at(row.d) - 0.9
		for i in 81:
			var c := lerpf(-reach, reach, i / 80.0)
			var clear := INF
			for o: Array in items:
				var half: float = 99.0 if o[1] == "log" else Stages.HALF[o[1]]
				clear = minf(clear, absf(c - o[0]) - half - Ball.RADIUS)
			if clear > 0.12:
				var cost := absf(c - l) * 0.5 + absf(c) * 0.25 + maxf(0.8 - clear, 0.0) * 6.0
				if cost < best:
					best = cost
					target = c
		if best == INF:
			jump_at = minf(jump_at, row.d)
		elif sloppy:
			target += _aim_error
	if jump_at - d < speed * (0.50 + (_time_error if sloppy else 0.0)) and jump_at - d > 2.0 and b.grounded:
		_tap_action("jump")
	var t := 0.35
	var bend := Course.center_dx(d + speed * t) - Course.center_dx(d)
	var lat_v := v.x + Course.center_dx(d) * v.z
	_axis(clampf((target - l) * 0.6 - lat_v * 0.3 + bend * speed * 0.35, -1.0, 1.0))
	if speed < 15.0 or _args.has("--fast"):
		Input.action_press("accelerate")
	else:
		Input.action_release("accelerate")


## 難しさを表す数値の一覧
func _info() -> void:
	print("St 長さ 道幅 勾配% 列 列/100m 平均隙間m 丸太 ジャンプ 切れ目 最大幅 CP")
	for n in range(1, Stages.COUNT + 1):
		Course.setup(n)
		var jumps := 0
		var rollers := 0
		var free := 0.0
		var opens := 0
		for r in Course.rows:
			if r.type == "jump":
				jumps += 1
			elif r.type == "roller":
				rollers += 1
			else:
				opens += 1
				# 最も広い連続した空き幅
				var items: Array = r.items.duplicate()
				items.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
				var x := -Course.half_width
				var widest := 0.0
				for o: Array in items:
					widest = maxf(widest, o[0] - Stages.HALF[o[1]] - x)
					x = o[0] + Stages.HALF[o[1]]
				free += maxf(widest, Course.half_width - x)
		var gap := 0.0
		for g in Course.gaps:
			gap = maxf(gap, g.y)
		var drop := -Course.road_height(Course.goal) / Course.goal * 100.0
		print("%2d %4d %4.1f %5.1f %3d %5.2f %5.2f %3d %3d %3d %4.1f %3d" % [n, Course.goal, Course.half_width * 2.0, drop, Course.rows.size(), Course.rows.size() / Course.goal * 100.0, free / maxi(opens, 1), rollers, jumps, Course.gaps.size(), gap, Course.checkpoints.size()])
	for n in range(1, Stages.COUNT + 1):
		Course.setup(n)
		print("%2d %s" % [n, Course.sections.map(func(s: Dictionary) -> String: return "%s %d-%d" % [s.type, s.a, s.b])], " gaps ", Course.gaps, " cp ", Course.checkpoints.map(func(c: float) -> int: return int(c)))
	get_tree().quit()


## 指定した種類の最初の列の位置
func _find_row(type: String, from := 0.0) -> Dictionary:
	for r in Course.rows:
		if r.type == type and r.d > from:
			return r
	return {}


func _find_section(type: String) -> Dictionary:
	for q in Course.sections:
		if q.type == type:
			return q
	return {}


## 区間や切れ目から離れた、ふつうの道の位置
func _plain(from: float, step := 1.0) -> float:
	var d := from
	while true:
		var ok := not Course.near_gap(d, 25.0)
		for q in Course.sections:
			ok = ok and (d < q.a - 25.0 or d > q.b + 25.0)
		if ok:
			return d
		d += step
	return d


## 置いて、前向きの速度を与える
func _launch(d: float, l: float, speed: float) -> void:
	game.ball.teleport(Vector3(Course.center_x(d) + l, maxf(Course.road_height(d), Course.height_ld(l, d)) + 0.64, -d))
	await _wait(0.04)
	game.ball.linear_velocity = (Course.forward(d) * Vector3(1, 0, 1) + Vector3.DOWN * Course.slope(d)).normalized() * speed


func _expect(label: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + label)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _air() -> float:
	var p := game.ball.position
	return p.y - Course.height_at(p.x, p.z) - Ball.RADIUS


## Web 版に同梱するフォントに、画面に出す文字がそろっているか
func _check_font() -> void:
	var font: FontFile = load("res://assets/fonts/NotoSansJP-Bold-subset.otf")
	var comment := RegEx.create_from_string("#.*")
	var missing := {}
	for f: String in ["hud", "game", "stages", "touch_controls", "texts"]:
		var text := comment.sub(FileAccess.get_file_as_string("res://scripts/%s.gd" % f), "", true)
		for i in text.length():
			if text.unicode_at(i) >= 32 and not font.has_char(text.unicode_at(i)):
				missing[text[i]] = true
	_expect("Web 用フォントに全文字がある %s" % "".join(missing.keys()), missing.is_empty())


## 画面に出す日本語がすべて英訳表にあり、%d などの書式も同じか
func _check_texts() -> void:
	var comment := RegEx.create_from_string("#.*")
	var literal := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	var kana := RegEx.create_from_string("[\\x{3000}-\\x{9fff}]")
	var spec := RegEx.create_from_string("%[0-9.]*[a-z]")
	var specs := func(s: String) -> Array: return spec.search_all(s).map(func(m: RegExMatch) -> String: return m.get_string())
	var used := {}
	for f: String in ["hud", "game", "stages", "touch_controls"]:
		for line in FileAccess.get_file_as_string("res://scripts/%s.gd" % f).split("\n"):
			if line.contains("push_warning"):
				continue
			for m in literal.search_all(comment.sub(line, "", true)):
				if kana.search(m.get_string(1)):
					used[m.get_string(1).c_unescape()] = true
	var missing := used.keys().filter(func(s: String) -> bool: return not Texts.EN.has(s))
	var stale := Texts.EN.keys().filter(func(s: String) -> bool: return not used.has(s))
	var wrong := Texts.EN.keys().filter(func(s: String) -> bool: return specs.call(s) != specs.call(Texts.EN[s]))
	_expect("英訳がそろっている (%d 件, 不足 %s, 余り %s, 書式違い %s)" % [used.size(), missing, stale, wrong], used.size() > 40 and missing.is_empty() and stale.is_empty() and wrong.is_empty())
	var before := Texts.japanese
	Texts.japanese = true
	var ja := Stages.title(4)
	Texts.japanese = false
	var en := Stages.title(4)
	Texts.japanese = before
	_expect("言語で表示が変わる (%s / %s)" % [ja, en], ja == "ステージ 4　雪の峠" and en == "Stage 4: Snowy Pass")


func _touch(finger: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = p
	e.pressed = pressed
	Input.parse_input_event(e)


func _frames_pass(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _drag(finger: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = p
	Input.parse_input_event(e)


## スマホ用の操作: 左のスティックと右のボタンの同時操作、切り返し、隠したときの解放
func _check_touch() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var pad := TouchControls.new()
	layer.add_child(pad)
	await _frames_pass(3)
	var to_screen := pad.get_viewport().get_screen_transform()
	var at := pad.stick_rest() + Vector2(30, -40) # 置いた所が中心になる
	var reach := TouchControls.REACH
	_touch(0, to_screen * at, true)
	_touch(1, to_screen * pad.center(1), true)
	await _frames_pass(3)
	_expect("タッチ: 親指を置いただけでは曲がらず、加速は同時に押せる", Input.get_axis("move_left", "move_right") == 0.0 and Input.is_action_pressed("accelerate"))
	_drag(0, to_screen * (at + Vector2(reach * 0.5, 0)))
	await _frames_pass(3)
	var half := Input.get_axis("move_left", "move_right")
	_drag(0, to_screen * (at + Vector2(reach * 3.0, 50)))
	await _frames_pass(3)
	var full := Input.get_axis("move_left", "move_right")
	_expect("タッチ: 動かした量だけ右に曲がる (半分 %.2f, 端 %.2f)" % [half, full], half > 0.3 and half < 0.7 and is_equal_approx(full, 1.0))
	_drag(0, to_screen * (at + Vector2(reach * 1.5, 50)))
	await _frames_pass(3)
	var back := Input.get_axis("move_left", "move_right")
	_expect("タッチ: 端を越えた所からでもすぐ左に切り返せる (%.2f)" % back, back < -0.3)
	_touch(1, to_screen * pad.center(1), false)
	await _frames_pass(3)
	_expect("タッチ: 加速を離しても左右はそのまま", Input.is_action_pressed("move_left") and not Input.is_action_pressed("accelerate"))
	pad.hide()
	await _frames_pass(3)
	_expect("タッチ: 隠れると押しっぱなしにならない", Input.get_axis("move_left", "move_right") == 0.0)
	layer.queue_free()


func _checks() -> void:
	var b := game.ball
	_check_font()
	_check_texts()
	await _check_touch()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game._load_progress()
	game.to_title()
	_expect("最初はステージ1だけ遊べる", game.unlocked == 1 and not game.hud._stage_buttons[0].disabled and game.hud._stage_buttons[1].disabled)
	game.play_stage(9) # 仕掛けがひと通りあるステージで確認
	while game.state == Game.State.LOADING:
		await get_tree().process_frame
	game.to_title()
	_expect("未解放のステージに居てもタイトルでは解放済みを選ぶ", game.hud._stage_buttons[0].has_focus())
	game.unlocked = 9
	game.to_title()
	await _wait(0.2)
	_tap(KEY_ENTER)
	await _wait(0.2)
	_expect("タイトルで Enter を押すとカウントダウンになる", game.state == Game.State.COUNTDOWN)
	await _wait(2.6)
	_expect("カウントダウン後に操作可能", game.state == Game.State.PLAY and b.control)
	await _wait(1.5)
	_key(KEY_RIGHT, true)
	await _wait(0.5)
	_key(KEY_RIGHT, false)
	var l := Course.lateral(b.position)
	_expect("→ で右に動く (l=%.2f)" % l, l > 0.3)
	_key(KEY_A, true)
	await _wait(1.0)
	_key(KEY_A, false)
	_expect("A で左に動く (l=%.2f)" % Course.lateral(b.position), Course.lateral(b.position) < l)

	b.teleport(Course.point(20, 0) + Vector3.UP * 0.65)
	await _wait(0.6)
	_tap(KEY_SPACE)
	var top := 0.0
	var vy_after := 0.0
	for i in 120:
		await get_tree().physics_frame
		top = maxf(top, _air())
		if i == 45:
			_tap(KEY_SPACE)
		if i == 55:
			vy_after = b.linear_velocity.y
	_expect("ジャンプの高さ %.2fm" % top, top > 1.5 and top < 4.0)
	_expect("空中では二段ジャンプしない (vy=%.1f)" % vy_after, vy_after < 5.0)

	for c: Array in [["土の道", _plain(Course.asphalt_from - 25.0, -1.0), 0.0, false], ["舗装路", _plain(Course.asphalt_from + 8.0), 1.0, true], ["舗装路の路肩", _plain(Course.asphalt_from + 8.0), Course.half_width + 1.5, false]]:
		b.teleport(Course.point(c[1], c[2]) + Vector3.UP * 0.62)
		await _wait(0.05)
		b.linear_velocity = Course.forward(c[1]) * 10.0
		await _wait(0.45)
		var dirt := game.sound._roll_dirt.volume_linear
		var asphalt := game.sound._roll_asphalt.volume_linear
		_expect("転がり音: %s (土 %.2f / 舗装 %.2f)" % [c[0], dirt, asphalt], (asphalt > dirt * 5.0) if c[3] else (dirt > asphalt * 5.0))
	for p: Array in [["土", game.sound._roll_dirt], ["舗装", game.sound._roll_asphalt]]:
		var w: AudioStreamWAV = p[1].stream
		var sum := 0.0
		var zc := 0
		var prev := 0
		var cnt := w.data.size() / 2
		for i in cnt:
			var s := w.data.decode_s16(i * 2)
			sum += float(s) * s
			if (s < 0) != (prev < 0):
				zc += 1
			prev = s
		print("INFO 音色 %s: 実効値 %.3f, ゼロ交差 %.0f回/秒" % [p[0], sqrt(sum / cnt) / 32768.0, zc * float(w.mix_rate) / cnt])

	b.teleport(Course.point(_find_row("jump").d - 3.0, 0) + Vector3.UP * 0.65)
	await _wait(2.0)
	var d0 := -b.position.z
	_key(KEY_W, true)
	_tap(KEY_SPACE)
	await _wait(1.5)
	_key(KEY_W, false)
	_expect("倒木の前で止まっても ↑ とジャンプで越えられる (d=%.1f → %.1f)" % [d0, -b.position.z], d0 < _find_row("jump").d and -b.position.z > _find_row("jump").d + 1.5)

	var wall: float = _find_row("jump", Course.asphalt_from).d
	b.teleport(Course.point(wall - 10.0, 0.83) + Vector3.UP * 0.65)
	await _wait(0.05)
	b.linear_velocity = Course.forward(wall - 10.0) * 18.0
	var h := game.hits
	var slowest := INF
	for i in 300:
		await get_tree().physics_frame
		slowest = minf(slowest, b.linear_velocity.length()) if game.hits > h else INF
	_expect("障害物に当たると弾かれて減速 (最低 %.1fm/s)" % slowest, game.hits > h and slowest < 10.0)

	var roller := _find_row("roller")
	var h2 := game.hits
	b.teleport(Course.point(roller.d, 0.0) + Vector3.UP * 3.0)
	for i in 600: # 丸太の通り道に留まり、横から当てられる
		await get_tree().physics_frame
		if game.hits > h2:
			break
		if i % 30 == 29:
			b.teleport(Course.point(roller.d, 0.0) + Vector3.UP * 0.65)
	_expect("転がる丸太が横からボールに当たる", game.hits > h2)

	var br := _find_section("bridge")
	await _launch(br.a + 8.0, 0.0, 8.0)
	await _wait(0.8)
	_expect("橋の上を転がれる (床から %.2fm)" % (b.position.y - Course.road_height(-b.position.z) - Ball.RADIUS), absf(b.position.y - Course.road_height(-b.position.z) - Ball.RADIUS) < 0.12 and game.sound._roll_asphalt.volume_linear > 0.02)
	var falls0 := game.falls
	b.teleport(Vector3(Course.center_x(br.a + 20.0) + br.width + 1.5, Course.road_height(br.a + 20.0) + 0.5, -br.a - 20.0))
	await _wait(2.2)
	_expect("橋から落ちると戻される", game.falls == falls0 + 1 and game.state == Game.State.PLAY)
	var nr := _find_section("narrow")
	b.teleport(Course.point(nr.a + 25.0, nr.width + 3.0) + Vector3.UP)
	await _wait(3.2)
	_expect("細道の崖から落ちると戻される", game.falls == falls0 + 2 and game.state == Game.State.PLAY)
	var jp := _find_section("jump")
	await _launch(jp.a + 25.0, 0.0, 16.0)
	var far := 0.0
	var high := 0.0
	for i in 480:
		await get_tree().physics_frame
		var dd := -b.position.z
		if dd > jp.a + 54.0:
			high = maxf(high, _air())
			if b.grounded:
				far = dd - jp.a - 52.0
				break
	_expect("ジャンプ台で飛ぶ (飛距離 %.0fm, 高さ %.1fm)" % [far, high], far > 20.0 and far < 80.0)
	var slow := []
	for wet: bool in [false, true]:
		var q: Dictionary = Course.puddles[2]
		await _launch(q.d - q.rd, q.l if wet else -q.l * 1.2, 14.0)
		while -b.position.z < q.d + q.rd:
			await get_tree().physics_frame
		slow.append(b.linear_velocity.length())
	_expect("水たまりで減速する (乾いた所 %.1f, 水 %.1f m/s)" % slow, slow[1] < slow[0] - 1.0)

	var cp := game.checkpoint
	_expect("チェックポイント更新 (%d)" % cp, cp >= 3)
	var gp := Course.gaps[-1].x
	for c in Course.checkpoints:
		if c < gp:
			cp = maxi(cp, Course.checkpoints.find(c))
	b.teleport(Course.point(gp, 0) + Vector3.UP * 1.0)
	await _wait(1.9)
	_expect("沢に落ちると直前のチェックポイントに戻る (d=%.0f)" % -b.position.z, game.falls >= 1 and absf(-b.position.z - Course.checkpoints[cp]) < 6.0)
	b.teleport(Course.point(Course.goal * 0.5, Course.out_lateral + 2.0) + Vector3.UP * 1.0)
	await _wait(1.3)
	_expect("コースアウトで復帰", game.falls >= 2 and absf(Course.lateral(b.position)) < 2.0)
	_tap(KEY_R)
	await _wait(1.2)
	_expect("R で復帰", game.falls >= 3 and game.state == Game.State.PLAY)

	_tap(KEY_ESCAPE)
	await _wait(0.2)
	var t := game.time
	var pos := b.position
	await _wait(0.5)
	_expect("ポーズ中は時間もボールも止まる", get_tree().paused and game.time == t and b.position == pos)
	_tap(KEY_ESCAPE)
	await _wait(0.3)
	_expect("ポーズ解除", not get_tree().paused and game.time > t)

	game.best.erase(9)
	b.teleport(Course.point(Course.goal - 4.0, 0) + Vector3.UP * 0.65)
	await _wait(0.1)
	b.linear_velocity = Course.forward(Course.goal - 4.0) * 12.0
	await _wait(2.5)
	_expect("ゴールで結果画面とベスト記録", game.state == Game.State.GOAL and game.best.has(9) and game.hud.result_visible())
	var saved: float = game.best[9]
	game.best = {}
	game.unlocked = 1
	game._load_progress()
	_expect("記録と解放状況がファイルに保存され読み戻せる (%.2f, ステージ%dまで)" % [game.best.get(9, 0.0), game.unlocked], is_equal_approx(game.best.get(9, 0.0), saved) and game.unlocked == 10)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	_tap(KEY_ENTER)
	await _wait(0.5)
	while game.state == Game.State.LOADING:
		await get_tree().process_frame
	await _wait(0.2)
	_expect("結果画面の「次のステージへ」でステージ10が始まる", game.stage == 10 and Course.stage == 10 and game.state == Game.State.COUNTDOWN and game.time == 0.0 and game.checkpoint == 0 and -b.position.z < 10.0)
	await _wait(4.0)
	var turned := []
	for q: Dictionary in [{"d": 60.0, "l": 0.0}, Course.puddles[1]]: # 同じ操作で、普通の雪道と氷の曲がり方を比べる
		await _launch(q.d - 1.0, q.l, 6.0)
		var side0 := Course.lateral(b.position)
		var dir := -signf(q.l) if q.l != 0.0 else 1.0
		_axis(dir)
		await _wait(0.35)
		_axis(0.0)
		turned.append(absf(Course.lateral(b.position) - side0))
	_expect("氷の上では曲がりにくい (雪道 %.2f, 氷 %.2f m)" % turned, turned[1] < turned[0] * 0.6)
	_expect("次のステージで転がり出す (d=%.1f)" % -b.position.z, game.state == Game.State.PLAY and b.linear_velocity.length() > 0.3)
	get_tree().quit()
