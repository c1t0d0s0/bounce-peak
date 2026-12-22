class_name Sound
extends Node
## 効果音をすべてコードで合成する

const RATE := 22050
## 舗装路の転がり音の種類。ASPHALT_SOUND を変えると切り替わる
const HARD_ROLL := {
	"heavy": {"rate": 130.0, "contact": 16, "modes": [[150.0, 0.040, 1.0], [235.0, 0.034, 0.9], [390.0, 0.024, 0.6], [640.0, 0.015, 0.3], [1050.0, 0.009, 0.12]]},
	"bowling": {"rate": 150.0, "contact": 9, "modes": [[190.0, 0.036, 0.8], [310.0, 0.030, 1.0], [520.0, 0.022, 0.8], [860.0, 0.014, 0.5], [1420.0, 0.009, 0.28], [2300.0, 0.005, 0.12]]},
	"stone": {"rate": 170.0, "contact": 5, "modes": [[260.0, 0.026, 0.6], [470.0, 0.022, 0.9], [830.0, 0.016, 1.0], [1390.0, 0.011, 0.7], [2250.0, 0.007, 0.4], [3500.0, 0.004, 0.2]]},
}
const ASPHALT_SOUND := "bowling"
var _players: Dictionary[String, AudioStreamPlayer] = {}
var _base_db: Dictionary[String, float] = {}
var _roll_dirt: AudioStreamPlayer
var _roll_asphalt: AudioStreamPlayer
var _roll_snow: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 3
	_roll_dirt = _player(_dirt_loop(), -80.0)
	_roll_asphalt = _player(_asphalt_loop(), -80.0)
	_roll_snow = _player(_snow_loop(), -80.0)
	_roll_snow.play()
	_wind = _player(_noise_loop(3.0, 0.035, 0.0), -80.0)
	_roll_dirt.play()
	_roll_asphalt.play()
	_wind.play()
	_add("jump", _tone([[260, 620]], 0.18, 9.0), -11.0)
	_add("hit", _clang(), -5.0)
	_add("land", _thud(), -8.0)
	_add("splash", _splash(), -9.0)
	_add("count", _tone([[660, 660]], 0.16, 12.0), -10.0)
	_add("go", _tone([[990, 990]], 0.45, 6.0), -9.0)
	_add("check", _tone([[784, 784], [1175, 1175]], 0.14, 10.0), -10.0)
	_add("goal", _tone([[523, 523], [659, 659], [784, 784], [1047, 1047]], 0.2, 5.0), -7.0)
	_add("out", _tone([[420, 170]], 0.4, 5.0), -10.0)


func _add(id: String, stream: AudioStream, db: float) -> void:
	_players[id] = _player(stream, db)
	_base_db[id] = db


func play(id: String, gain := 0.0, pitch := 1.0) -> void:
	var p := _players[id]
	p.volume_db = _base_db[id] + gain
	p.pitch_scale = pitch
	p.play()


func rolling(speed: float, grounded: bool, surface: String, dt: float) -> void:
	var k := 1.0 - exp(-12.0 * dt)
	var r := clampf(speed / 22.0, 0.0, 1.0) if grounded else 0.0
	var asphalt := surface == "hard"
	var snow := surface == "snow"
	_roll_snow.volume_linear = lerpf(_roll_snow.volume_linear, r * 0.75 if snow else 0.0, k)
	_roll_snow.pitch_scale = 0.7 + clampf(speed / 24.0, 0.0, 1.3) * 0.4
	# 路面が変わるところは短くクロスフェードする
	_roll_dirt.volume_linear = lerpf(_roll_dirt.volume_linear, 0.0 if asphalt or snow else r * 0.6, k)
	_roll_asphalt.volume_linear = lerpf(_roll_asphalt.volume_linear, r * 0.95 if asphalt else 0.0, k)
	_roll_dirt.pitch_scale = 0.65 + clampf(speed / 24.0, 0.0, 1.3) * 0.5
	_roll_asphalt.pitch_scale = 0.7 + clampf(speed / 24.0, 0.0, 1.3) * 0.4
	# 風切り音は雑音なので、舗装路では抑えて硬い響きを埋もれさせない
	_wind.volume_linear = lerpf(_wind.volume_linear, 0.06 + clampf(speed / 28.0, 0.0, 1.0) * (0.12 if asphalt else 0.4), k * 0.4)
	_wind.pitch_scale = 0.8 + clampf(speed / 30.0, 0.0, 1.0) * 0.5


func _player(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	add_child(p)
	return p


func _wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(s.size() * 2)
	for i in s.size():
		b.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = b
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = s.size()
	return w


## 土: 低いゴロゴロに、小石を踏むジャリジャリした粒を重ねる
func _dirt_loop() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	raw.resize(int(2.25 * RATE))
	var a := 0.0
	var b := 0.0
	var grain := 0.0
	var g := 0.0
	for i in raw.size():
		a += (_rng.randf_range(-1, 1) - a) * 0.05
		b += (a - b) * 0.08
		if _rng.randf() < 90.0 / RATE: # 1 秒に約 90 粒
			grain = maxf(grain, _rng.randf_range(0.15, 1.0))
		grain *= 0.992
		g += (_rng.randf_range(-1, 1) * grain - g) * 0.4
		raw[i] = b * 5.0 * (1.0 + 0.4 * sin(TAU * 8.0 * i / RATE)) + g * 0.7
	return _loop(raw)


## アスファルト: 硬い玉が硬い床を転がる音。
## 雑音を流し続けると砂のように聞こえるので、路面の凹凸に当たる細かい衝撃の列で
## 玉と床の共鳴を鳴らす (衝撃ごとに短く響き、それがつながってゴロゴロと聞こえる)
func _asphalt_loop(kind := ASPHALT_SOUND) -> AudioStreamWAV:
	var spec: Dictionary = HARD_ROLL[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var hits := PackedFloat32Array()
	hits.resize(int(4.25 * RATE))
	var contact: int = spec.contact # 接触時間 (サンプル)。短いほど硬い
	var t := 0.0
	while true:
		t += -log(1.0 - rng.randf()) / float(spec.rate)
		var start := int(t * RATE)
		if start + contact >= hits.size():
			break
		# 大半は弱く、ときどき強い衝撃。玉の回転に合わせてゆるやかに強弱が付く
		var amp := 0.22 + pow(rng.randf(), 3.0)
		amp *= 1.0 + 0.28 * sin(TAU * 4.5 * t)
		for i in contact:
			hits[start + i] += amp * sin(PI * (i + 0.5) / contact)
	var raw := PackedFloat32Array()
	raw.resize(hits.size())
	for mode: Array in spec.modes: # [周波数 Hz, 響きの長さ 秒, 強さ]
		var r := exp(-1.0 / (float(mode[1]) * RATE))
		var c1 := 2.0 * r * cos(TAU * mode[0] / RATE)
		var c2 := -r * r
		var y1 := 0.0
		var y2 := 0.0
		var part := PackedFloat32Array()
		part.resize(raw.size())
		var power := 0.0
		for i in raw.size():
			var y := hits[i] + c1 * y1 + c2 * y2
			y2 = y1
			y1 = y
			part[i] = y
			power += y * y
		var gain: float = mode[2] / sqrt(power / raw.size())
		for i in raw.size():
			raw[i] += part[i] * gain
	return _loop(raw)


## 雪: こもった低い雑音に、踏みしめるキュッという粒を重ねる
func _snow_loop() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	raw.resize(int(2.25 * RATE))
	var a := 0.0
	var b := 0.0
	var squeak := 0.0
	var f := 600.0
	var ph := 0.0
	for i in raw.size():
		var n := _rng.randf_range(-1, 1)
		a += (n - a) * 0.09
		b += (a - b) * 0.16
		if _rng.randf() < 38.0 / RATE:
			squeak = _rng.randf_range(0.3, 1.0)
			f = _rng.randf_range(480.0, 900.0)
		squeak *= 0.9975
		ph += TAU * f / RATE
		raw[i] = b * 1.6 + (a * 0.8 + sin(ph + a * 6.0) * 0.05) * squeak
	return _loop(raw)


func _splash() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(0.6 * RATE))
	var lp := 0.0
	var hp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var n := _rng.randf_range(-1, 1)
		lp += (n - lp) * lerpf(0.5, 0.12, minf(t * 3.0, 1.0))
		hp += (lp - hp) * 0.03
		s[i] = (lp - hp) * minf(t * 120.0, 1.0) * exp(-t * 8.0) * 1.3 * minf((s.size() - i) / 800.0, 1.0)
	return _wav(s)


func _noise_loop(sec: float, cutoff: float, rumble: float) -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	raw.resize(int((sec + 0.25) * RATE))
	var a := 0.0
	var b := 0.0
	for i in raw.size():
		a += (_rng.randf_range(-1, 1) - a) * cutoff
		b += (a - b) * cutoff * 2.0
		raw[i] = b * (1.0 + rumble * sin(TAU * 9.0 * i / RATE))
	return _loop(raw)


## 末尾 0.25 秒を先頭に重ね、音量をそろえて継ぎ目のないループにする
func _loop(raw: PackedFloat32Array) -> AudioStreamWAV:
	var fade := int(0.25 * RATE)
	var n := raw.size() - fade
	var peak := 0.001
	for v in raw:
		peak = maxf(peak, absf(v))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v := raw[i]
		if i < fade: # 継ぎ目をクロスフェード
			var t := float(i) / fade
			v = v * sqrt(t) + raw[n + i] * sqrt(1.0 - t)
		out[i] = v / peak * 0.8
	return _wav(out, true)


## notes: [[開始Hz, 終了Hz], ...] を順に鳴らす
func _tone(notes: Array, each: float, decay: float) -> AudioStreamWAV:
	var step := int(each * RATE)
	var s := PackedFloat32Array()
	s.resize(step * notes.size() + int(0.5 * RATE))
	for k in notes.size():
		var ph := 0.0
		var n := s.size() - k * step
		for i in n:
			var t := float(i) / RATE
			ph += TAU * lerpf(notes[k][0], notes[k][1], minf(t / each, 1.0)) / RATE
			var env := minf(t * 200.0, 1.0) * exp(-t * decay) * minf((n - i) / 800.0, 1.0)
			s[k * step + i] += (sin(ph) + 0.25 * sin(ph * 2.0)) * env * 0.4
	return _wav(s)


func _clang() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(0.9 * RATE))
	var partials := [[410.0, 7.0, 0.3], [1130.0, 9.0, 0.22], [1870.0, 13.0, 0.15], [2960.0, 18.0, 0.1]]
	for i in s.size():
		var t := float(i) / RATE
		var v := 0.0
		for p: Array in partials:
			v += sin(TAU * p[0] * t) * exp(-t * p[1]) * p[2]
		v += _rng.randf_range(-1, 1) * exp(-t * 60.0) * 0.5 + sin(TAU * 85.0 * t) * exp(-t * 18.0) * 0.5
		s[i] = v * minf((s.size() - i) / 800.0, 1.0)
	return _wav(s)


func _thud() -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(0.35 * RATE))
	var lp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1, 1) - lp) * 0.15
		s[i] = (sin(TAU * (95.0 - 90.0 * t) * t) * 0.7 + lp * 1.2) * exp(-t * 16.0)
	return _wav(s)
