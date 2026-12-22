class_name Game
extends Node3D
## 全体の進行: タイトル → カウントダウン → プレイ → 結果

signal fell(reason: String, d: float, l: float) # 開発用の記録

enum State {LOADING, TITLE, COUNTDOWN, PLAY, RESPAWN, GOAL}

const PIXELS := 1600.0 * 900.0 # 3D を描く画素数の上限

var state := State.LOADING
var ball: Ball
var cam: FollowCamera
var hud: Hud
var sound: Sound
var obstacles: Obstacles
var env: GameEnvironment
var time := 0.0
var stage := 0
var unlocked := 1 # 遊べるステージの上限
var best := {} # ステージ番号 → ベストタイム
var hits := 0
var falls := 0
var checkpoint := 0
var save_path := "user://progress.cfg"
var _run := 0 # やり直しで古い await を無効にする番号
var _stuck := 0.0
var _level: Node3D
var _probe_frame := 0
var _probe_interval: int = Quality.pick(8, 12, 30)
var _res := 1.0 # 重いときに下げる内部解像度の倍率
var _perf_t := 0.0
var _perf_n := 0
var _perf_last := 0.0 # 解像度を下げる前の fps
var _effects: Effects
var _section := -1 # 最後に案内した区間
var _lift := -1.0 # ジャンプ台から飛び出した位置


func _ready() -> void:
	sound = Sound.new()
	add_child(sound)
	hud = Hud.new()
	add_child(hud)
	hud.start_pressed.connect(start)
	hud.next_pressed.connect(func() -> void: play_stage(stage + 1))
	hud.stage_pressed.connect(play_stage)
	hud.resume_pressed.connect(_set_pause.bind(false))
	hud.title_pressed.connect(to_title)
	if Quality.is_web():
		_setup_web()
	get_window().size_changed.connect(_fit_resolution)
	_fit_resolution()
	_load_progress()
	env = GameEnvironment.new()
	$World.add_child(env)
	env.build()
	ball = Ball.new()
	ball.freeze = true
	ball.jumped.connect(func() -> void: sound.play("jump"))
	ball.hit.connect(_on_hit)
	ball.landed.connect(func(s: float) -> void: sound.play("land", clampf(s - 8.0, -10.0, 3.0)))
	ball.splashed.connect(func() -> void: sound.play("splash", 0.0, randf_range(0.9, 1.1)))
	cam = FollowCamera.new()

	await _build_stage(unlocked)
	to_title()
	if OS.is_debug_build() and not OS.get_cmdline_user_args().is_empty():
		var dev: Node = load("res://scripts/dev_tools.gd").new()
		dev.set("game", self)
		add_child(dev)


## 山全体を作り直す
func _build_stage(n: int) -> void:
	state = State.LOADING
	_run += 1
	get_tree().paused = false
	ball.control = false
	ball.freeze = true
	hud.show_loading(Stages.title(n))
	sound.rolling(0.0, false, "dirt", 1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	var old := _level
	if old:
		old.queue_free()
		await get_tree().process_frame
	stage = n
	Course.setup(n)
	env.apply(Stages.theme(n))
	_level = Node3D.new()
	$World.add_child(_level)
	var terrain := Terrain.new()
	_level.add_child(terrain)
	terrain.build()
	await get_tree().process_frame
	var village := Village.new()
	_level.add_child(village)
	village.build()
	obstacles = Obstacles.new()
	_level.add_child(obstacles)
	obstacles.build()
	var features := Features.new()
	_level.add_child(features)
	features.build()
	_effects = Effects.new()
	_level.add_child(_effects)
	_effects.setup(Stages.theme(n))
	await get_tree().process_frame
	var scenery := Scenery.new()
	scenery.houses = village.positions
	_level.add_child(scenery)
	scenery.build()
	if ball.get_parent() == null: # 最初のステージができてから加える
		ball.position = _spawn_point(0)
		$World.add_child(ball)
		cam.target = ball
		$World.add_child(cam)
		cam.make_current()
	print_verbose("stage %d built in %d ms" % [n, Time.get_ticks_msec() - t0])
	if Quality.is_web():
		_probe_frame = 0 # 新しい景色をすぐに映す
	hud.hide_loading()


func play_stage(n: int) -> void:
	if state == State.LOADING or n < 1 or n > Stages.COUNT:
		return
	if n != stage:
		await _build_stage(n)
	state = State.TITLE
	start()


## 高解像度の全画面でも滑らかに動くよう、3D の内部解像度に上限を設ける
func _fit_resolution() -> void:
	var vp := get_viewport()
	var px := Vector2(get_window().size)
	var limit: float = PIXELS * Quality.pick(1.0, 1.0, 0.65)
	var s := minf(1.0, sqrt(limit / maxf(px.x * px.y, 1.0)))
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 0.99 and not Quality.is_web() else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = s * _res
	if Quality.is_phone():
		# 縦に持ったときは縦長の画面を基準にして、文字とボタンの大きさを保つ
		var base := Vector2i(720, 1280) if Quality.is_portrait() else Vector2i(1280, 720)
		if get_window().content_scale_size != base:
			get_window().content_scale_size = base


func _setup_web() -> void:
	RenderingServer.directional_shadow_atlas_set_size(Quality.pick(4096, 2048, 1024), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(Quality.pick(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_HARD))
	get_viewport().msaa_3d = Viewport.MSAA_2X


## ブラウザのタブや窓から離れたら止める
func _notification(what: int) -> void:
	if Quality.is_web() and what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_auto_pause()


func _auto_pause() -> void:
	if state in [State.COUNTDOWN, State.PLAY, State.RESPAWN] and not get_tree().paused:
		_set_pause(true)


## Web 版: 遅いときは 3D の内部解像度を段階的に下げる。下げても速くならなければ元に戻す
func _tune(dt: float) -> void:
	if state != State.PLAY or get_tree().paused or dt > 0.25:
		_perf_t = 0.0
		_perf_n = 0
		return
	_perf_t += dt
	_perf_n += 1
	if _perf_t < 2.0 or _perf_last == INF:
		return
	var fps := _perf_n / _perf_t
	_perf_t = 0.0
	_perf_n = 0
	if _perf_last > 0.0 and fps < _perf_last * 1.05:
		_res = minf(_res / 0.85, 1.0)
		_perf_last = INF # 画素数が原因ではないので、これ以上は試さない
	elif fps < 52.0 and _res > 0.55:
		_perf_last = fps
		_res *= 0.85
	else:
		_perf_last = 0.0
		return
	_fit_resolution()


func to_title() -> void:
	if state == State.LOADING and _level == null:
		return
	_run += 1
	_set_pause(false)
	state = State.TITLE
	_reset_ball()
	cam.orbit = true
	hud.show_title(stage, unlocked, best)


func start() -> void:
	if state == State.LOADING:
		return
	_run += 1
	var run := _run
	_set_pause(false)
	_reset_ball()
	state = State.COUNTDOWN
	cam.orbit = false
	cam.snap()
	hud.show_play(stage, best.get(stage, 0.0))
	hud.update_play(0.0, 0.0, Course.START)
	for n in [3, 2, 1]:
		hud.big(str(n), 0.5)
		sound.play("count")
		await get_tree().create_timer(0.8, false).timeout
		if run != _run:
			return
	hud.big("GO!", 0.5)
	sound.play("go")
	ball.teleport(_spawn_point(0))
	obstacles.clock = 0.0
	ball.control = true
	state = State.PLAY


func _reset_ball() -> void:
	time = 0.0
	hits = 0
	falls = 0
	checkpoint = 0
	_stuck = 0.0
	_section = -1
	_lift = -1.0
	for i in range(1, Course.checkpoints.size()):
		obstacles.mark_checkpoint(i, false)
	ball.control = false
	ball.finished = false
	ball.linear_velocity = Vector3.ZERO
	ball.freeze = true
	ball.global_transform = Transform3D(Basis.IDENTITY, _spawn_point(0))
	ball.reset_physics_interpolation()


func _spawn_point(i: int) -> Vector3:
	return Course.point(Course.checkpoints[i], 0.0) + Vector3.UP * (Ball.RADIUS + 0.04)


func _set_pause(on: bool) -> void:
	get_tree().paused = on
	hud.show_pause(on)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and state in [State.COUNTDOWN, State.PLAY, State.RESPAWN]:
		_set_pause(not get_tree().paused)
	elif event.is_action_pressed("respawn") and state == State.PLAY and not get_tree().paused:
		_respawn("チェックポイントに戻ります")


func _on_hit(strength: float) -> void:
	if state == State.PLAY:
		hits += 1
	sound.play("hit", clampf(strength - 12.0, -12.0, 3.0), randf_range(0.92, 1.08))
	cam.shake(clampf(strength / 16.0, 0.2, 1.0))


func _process(dt: float) -> void:
	if state == State.LOADING:
		return
	if Quality.is_web():
		_tune(dt)
	# 反射は 6 面の撮影が終わる間隔で更新し、毎フレームの負荷を抑える
	_probe_frame += 1
	# Web 版は景色を作った直後だけ間隔を詰め、映り込みが黒い時間を短くする
	var every := mini(_probe_interval, 12) if _probe_frame < 120 else _probe_interval
	if _probe_frame % every == 0:
		var lead := ball.linear_velocity * dt * every * 0.5
		var nudge := 0.01 * (_probe_frame / every % 2)
		env.probe.global_position = ball.global_position + lead + Vector3.UP * (0.3 + nudge)
	var paused := get_tree().paused
	sound.rolling(0.0 if paused else ball.linear_velocity.length(), ball.grounded and not paused, _surface(), dt)
	_effects.follow(ball, cam)


func _surface() -> String:
	if Course.on_asphalt(ball.global_position) or ball.on_ice:
		return "hard"
	return "snow" if Course.snow_at(-ball.global_position.z) > 0.5 else "dirt"


const ANNOUNCE := {"narrow": "細い道! 両側は崖", "bridge": "木の橋! 落ちないように", "jump": "ジャンプ台!",
	"pipe": "ハーフパイプ", "bumps": "こぶに注意", "puddles": "水たまり: 入ると減速", "ice": "氷: 曲がりにくい"}


## 区間に入る手前で案内し、ジャンプ台では飛距離を測る
func _watch_sections(d: float) -> void:
	for i in range(_section + 1, Course.sections.size()):
		if d > Course.sections[i].a - 22.0:
			_section = i
			hud.toast(ANNOUNCE[Course.sections[i].type])
	for s in Course.sections:
		if s.type != "jump":
			continue
		var lip: float = s.a + 52.0
		if _lift < 0.0 and d > lip and d < lip + 6.0 and not ball.grounded:
			_lift = lip
		elif _lift == lip and ball.grounded and d > lip + 6.0:
			hud.toast(Texts.t("飛距離 %.0f m!") % (d - lip))
			_lift = -1.0


func _physics_process(dt: float) -> void:
	if state == State.LOADING or get_tree().paused:
		return
	if state == State.PLAY or state == State.RESPAWN:
		time += dt
	if state != State.PLAY:
		return
	var p := ball.global_position
	var d := -p.z
	var speed := ball.linear_velocity.length()
	hud.update_play(time, speed, d)

	while checkpoint + 1 < Course.checkpoints.size() and d >= Course.checkpoints[checkpoint + 1]:
		checkpoint += 1
		obstacles.mark_checkpoint(checkpoint, true)
		sound.play("check")
		hud.toast("チェックポイント")

	_watch_sections(d)

	if absf(Course.lateral(p)) > maxf(Course.out_lateral, Course.width_at(d) + 9.0) or p.y < Course.road_height(d) - 14.0 or d < -14.0:
		_respawn("コースアウト")
		return
	if Course.in_gap(d) and p.y < Course.road_height(d) - 1.6:
		_respawn("沢に落ちた")
		return
	if p.y < Course.road_height(d) - 3.5 and (Course.cliff_at(d) > 0.3 or Course.section_at(d, "bridge")):
		_respawn("谷に落ちた")
		return
	if d >= Course.goal:
		_finish()
		return
	_stuck = _stuck + dt if speed < 0.6 else 0.0
	if _stuck > 3.0:
		_stuck = 0.0
		hud.toast("「戻る」でチェックポイントに戻れます" if Quality.is_phone() else "R キーでチェックポイントに戻れます")


func _respawn(message: String) -> void:
	var run := _run
	state = State.RESPAWN
	falls += 1
	fell.emit(message, -ball.global_position.z, Course.lateral(ball.global_position))
	ball.control = false
	sound.play("out")
	hud.toast(message)
	await get_tree().create_timer(0.7, false).timeout
	if run != _run:
		return
	ball.teleport(_spawn_point(checkpoint))
	_lift = -1.0
	# 物理側に位置が反映されるのを待つ
	await get_tree().create_timer(0.05, false, true).timeout
	if run != _run:
		return
	cam.snap()
	ball.control = true
	state = State.PLAY


func _finish() -> void:
	var run := _run
	state = State.GOAL
	ball.control = false
	ball.finished = true
	sound.play("goal")
	var old: float = best.get(stage, 0.0)
	var record := old <= 0.0 or time < old
	var opened := stage == unlocked and stage < Stages.COUNT
	if record:
		best[stage] = time
	if opened:
		unlocked = stage + 1
	if record or opened:
		_save_progress()
	await get_tree().create_timer(1.4, false).timeout
	if run == _run:
		hud.show_result(stage, time, best[stage], record, hits, falls)


func _load_progress() -> void:
	unlocked = 1
	best = {}
	var c := ConfigFile.new()
	if c.load(save_path) != OK:
		return
	unlocked = clampi(int(c.get_value("progress", "unlocked", 1)), 1, Stages.COUNT)
	if int(c.get_value("progress", "layout", 1)) != Stages.LAYOUT_VERSION:
		# コースの形が変わったので記録は別になる。古い記録は別名で残す
		c.save(save_path.get_basename() + "_v%d.cfg" % int(c.get_value("progress", "layout", 1)))
		return
	for n in range(1, Stages.COUNT + 1):
		var t := float(c.get_value("best", str(n), 0.0))
		if t > 0.0:
			best[n] = t


func _save_progress() -> void:
	var c := ConfigFile.new()
	c.set_value("progress", "unlocked", unlocked)
	c.set_value("progress", "layout", Stages.LAYOUT_VERSION)
	for n: int in best:
		c.set_value("best", str(n), best[n])
	var err := c.save(save_path)
	if err != OK:
		push_warning("進行状況を保存できませんでした: %s" % error_string(err))
