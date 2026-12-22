class_name Course
## コース形状の定義。d = スタートからの前進距離(-Z方向)、l = 道の中心からの左右距離(+X が右)。
## 地形・配置・復帰処理はすべてこの関数群を参照する。setup(n) でステージを切り替える。

const START := 6.0
const D_MIN := -400
const EDGE := 14.0 # 区間の前後で形をなじませる長さ

static var stage := 0
static var goal := 1000.0
static var road_end := 1120.0
static var half_width := 5.0 # 標準の半幅。場所ごとの値は width_at()
static var forest_from := 300.0
static var asphalt_from := 580.0
static var out_lateral := 20.0
static var snow_from := 0.0
static var snow_to := -9999.0
static var d_max := 2500
## 特殊な区間 {type, a, b, ...}。a..b が区間の範囲
static var sections: Array[Dictionary] = []
## 道の切れ目 (中心 d, 幅)
static var gaps: Array[Vector2] = []
static var checkpoints: Array[float] = []
static var rows: Array[Dictionary] = []
## 水たまりと氷 {d, l, rd, rl, ice}
static var puddles: Array[Dictionary] = []
static var _slope := 0.2
static var _curve := 1.0
static var _berm := 0.4
static var _phase := Vector2.ZERO
# 1m ごとの表: 高さ、半幅、細道の度合い、ハーフパイプの度合い
static var _h := PackedFloat32Array()
static var _w := PackedFloat32Array()
static var _cx := PackedFloat32Array()
static var _cliff := PackedFloat32Array()
static var _pipe := PackedFloat32Array()
static var _hills: FastNoiseLite
static var _detail: FastNoiseLite
static var _far: FastNoiseLite


static func setup(n: int) -> void:
	stage = n
	var c := Stages.shape(n)
	var spec := Stages.SPECS[n - 1]
	goal = c.goal
	road_end = goal + 120.0
	half_width = c.half_width
	forest_from = goal * 0.30
	asphalt_from = goal * 0.58
	out_lateral = c.out
	d_max = int(goal) + 1520
	_slope = c.slope
	_curve = c.curve
	_berm = c.berm
	snow_from = -9999.0
	snow_to = -9999.0
	if spec.has("snow"):
		snow_to = goal * float(spec.snow[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 500 + n * 91
	_phase = Vector2(rng.randf() * TAU, rng.randf() * TAU)
	_hills = _make_noise(11 + n, 0.012, 4)
	_detail = _make_noise(23, 0.16, 3)
	_far = _make_noise(5, 0.0021, 5)
	_place_sections(n, spec.sections, rng)
	_place_gaps(spec.gaps, c.gap_width, rng)
	_place_checkpoints(c.checkpoint)
	_build_tables()
	_place_puddles(rng)
	rows = Stages.rows(n)


static func _place_sections(n: int, types: Array, rng: RandomNumberGenerator) -> void:
	sections.clear()
	var total := 0.0
	for type: String in types:
		var s := Stages.section(type, n)
		sections.append(s)
		total += s.length
	# 余った長さを区間のあいだに割り振る
	var first := 92.0
	var free := goal - 195.0 - first - total
	var weights: Array[float] = []
	var sum := 0.0
	for i in types.size() + 1:
		var w := rng.randf_range(0.75, 1.25) * (0.35 if i == 0 else 1.0)
		weights.append(w)
		sum += w
	var d := first
	for i in sections.size():
		d += free * weights[i] / sum
		sections[i].a = roundf(d)
		d += sections[i].length
		sections[i].b = sections[i].a + sections[i].length


static func _place_gaps(count: int, width: float, rng: RandomNumberGenerator) -> void:
	gaps.clear()
	for i in 400:
		if gaps.size() >= count:
			break
		var d := roundf(rng.randf_range(goal * 0.3, goal - 170.0))
		var ok := true
		for s in sections:
			if d > s.a - 30.0 and d < s.b + (60.0 if s.type == "jump" else 42.0):
				ok = false
		for g in gaps:
			if absf(d - g.x) < 90.0:
				ok = false
		if ok:
			gaps.append(Vector2(d, width * rng.randf_range(0.9, 1.0)))
	gaps.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)


static func _place_checkpoints(interval: float) -> void:
	checkpoints.assign([START])
	var d := START + interval
	while true:
		for i in 6: # 切れ目の直前では助走が足りず、区間の中では危ないので、越えた先に置く
			for g in gaps:
				if d > g.x - 45.0 and d < g.x + 30.0:
					d = g.x + 30.0
			for s in sections:
				if d > s.a - 6.0 and d < s.b + 12.0:
					d = s.b + 12.0
		if d > goal - 70.0:
			break
		checkpoints.append(d)
		d += interval


static func _place_puddles(rng: RandomNumberGenerator) -> void:
	puddles.clear()
	for s in sections:
		if s.type != "puddles" and s.type != "ice":
			continue
		var ice: bool = s.type == "ice"
		var d: float = s.a + 8.0
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		while d < s.b - 5.0:
			var rl := rng.randf_range(0.42, 0.62) * half_width
			var rd := rng.randf_range(3.0, 4.6) * (1.5 if ice else 1.0)
			puddles.append({"d": d, "l": side * (half_width - rl * rng.randf_range(0.75, 1.1)), "rd": rd, "rl": rl, "ice": ice})
			side = -side if rng.randf() < 0.8 else side
			d += rd * 2.0 + rng.randf_range(2.0, 5.0)


static func _build_tables() -> void:
	var n := d_max - D_MIN + 2
	_h = PackedFloat32Array()
	_h.resize(n)
	_w = PackedFloat32Array()
	_w.resize(n)
	_w.fill(half_width)
	_cliff = PackedFloat32Array()
	_cliff.resize(n)
	_pipe = PackedFloat32Array()
	_pipe.resize(n)
	for s in sections:
		for d in range(int(s.a - EDGE), int(s.b + EDGE) + 1):
			var f := smoothstep(s.a - EDGE, s.a, d) * (1.0 - smoothstep(s.b, s.b + EDGE, d))
			var i := d - D_MIN
			if s.has("width"):
				_w[i] = lerpf(half_width, s.width, f)
			if s.type == "narrow":
				_cliff[i] = f
			elif s.type == "pipe":
				_pipe[i] = f
	# 中心線。ジャンプ台から着地までは曲がらないよう、向きを固定して積分する
	_cx = PackedFloat32Array()
	_cx.resize(n)
	for d in range(0, d_max + 1):
		var dx := _raw_center(d + 1.0) - _raw_center(d)
		for s in sections:
			if s.type == "jump" and d > s.a and d < s.b:
				var f := smoothstep(s.a, s.a + 30.0, d) * (1.0 - smoothstep(s.b - 35.0, s.b, d))
				var hold := _raw_center(s.a + 31.0) - _raw_center(s.a + 30.0)
				dx = lerpf(dx, hold, f)
		_cx[d + 1 - D_MIN] = _cx[d - D_MIN] + dx
	var y := 0.0
	for d in range(0, d_max + 1):
		# 1m の中の平均勾配で積分する
		y -= (slope(d + 0.25) + slope(d + 0.75)) * 0.5
		_h[d + 1 - D_MIN] = y
	y = 0.0
	for d in range(-1, D_MIN - 1, -1):
		y += slope(d + 0.5)
		_h[d - D_MIN] = y


static func _make_noise(noise_seed: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = noise_seed
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


static func _lut(t: PackedFloat32Array, d: float) -> float:
	var f := clampf(d, D_MIN, d_max) - D_MIN
	var i := int(f)
	return lerpf(t[i], t[i + 1], f - i)


## 下り勾配 (1m 進むごとに下がる高さ)
static func slope(d: float) -> float:
	if d < 0.0:
		return lerpf(-0.5, 0.1, smoothstep(-90.0, -15.0, d))
	var s := _slope + 0.045 * sin(d / 47.0 + _phase.x) + 0.025 * sin(d / 23.0 + _phase.y)
	s = lerpf(0.10, s, smoothstep(0.0, 50.0, d))
	s = lerpf(s, 0.045, smoothstep(goal - 140.0, goal - 60.0, d))
	s = lerpf(s, 0.0, smoothstep(goal - 10.0, goal + 50.0, d))
	for q in sections:
		if d <= q.a or d >= q.b:
			continue
		var x: float = d - q.a
		match q.type:
			"bumps":
				s -= q.height * PI / q.wave * sin(TAU * x / q.wave)
			"puddles": # 水がたまるよう平らにする
				s = lerpf(s, 0.07, smoothstep(0.0, 10.0, x) * (1.0 - smoothstep(q.length - 8.0, q.length, x)))
			"jump": # 急な助走 → 反り上がり → 段差 → 長い着地斜面
				if x < 52.0:
					s = lerpf(lerpf(s, 0.48, smoothstep(0.0, 12.0, x)), -0.22, smoothstep(40.0, 49.0, x))
				elif x < 54.0:
					s = 2.4
				else:
					s = lerpf(0.42, s, smoothstep(118.0, 150.0, x))
	return s


static func center_x(d: float) -> float:
	return _lut(_cx, d)


static func _raw_center(d: float) -> float:
	var f := smoothstep(0.0, 130.0, d) * (1.0 - smoothstep(goal - 170.0, goal - 50.0, d))
	return f * _curve * (30.0 * sin(d / 85.0 + _phase.x) + 7.0 * sin(d / 33.0 + _phase.y))


static func center_dx(d: float) -> float:
	return (center_x(d + 0.5) - center_x(d - 0.5))


static func road_height(d: float) -> float:
	return _lut(_h, d)


## その地点の道の半幅
static func width_at(d: float) -> float:
	return _lut(_w, d)


static func cliff_at(d: float) -> float:
	return _lut(_cliff, d)


## 雪の積もり具合 0..1 (シェーダーの snow_amount と同じ式)
static func snow_at(d: float) -> float:
	return smoothstep(snow_from - 25.0, snow_from + 25.0, d) * (1.0 - smoothstep(snow_to - 50.0, snow_to + 50.0, d))


static func height_ld(l: float, d: float) -> float:
	var a := absf(l)
	var x := center_x(d) + l
	var base := road_height(d)
	var w := width_at(d)
	var cliff := cliff_at(d)
	var pipe := _lut(_pipe, d)
	var village := smoothstep(goal - 160.0, goal - 60.0, d)
	var summit := 1.0 - smoothstep(10.0, 170.0, d)
	var e := maxf(a - w - 0.8, 0.0)
	var shoulder := e * e / (e + 5.0)
	var tilt := clampf(1.6 * sin(d / 120.0 - 0.6 + _phase.y), -1.0, 1.0)
	var k := lerpf(signf(l) * tilt * 0.55, -0.42, summit) * (1.0 - village)
	k = lerpf(k, -0.5, cliff)
	var y := base + k * 130.0 * (1.0 - exp(-shoulder / 130.0))
	y -= cliff * 11.0 * smoothstep(0.0, 8.0, e)
	if pipe > 0.0:
		var pa := minf(a, w + 1.0)
		y += pipe * 0.075 * pa * pa * (1.0 - smoothstep(14.0, 70.0, a))
	y += _hills.get_noise_2d(x, d) * 11.0 * smoothstep(2.0, 45.0, e) * (1.0 - 0.93 * village)
	y += _detail.get_noise_2d(x, d) * 0.45 * smoothstep(0.0, 4.0, e) * (1.0 - 0.6 * village)
	# 道の縁の土手。ゆっくり外れたボールを少しだけ押し戻す
	var b := (a - w - 1.0) / 0.9
	y += _berm * exp(-b * b) * (1.0 - village) * (1.0 - cliff) * (1.0 - smoothstep(asphalt_from - 10.0, asphalt_from + 20.0, d) * 0.5)
	# 遠景: 谷底から立ち上がる山並み
	var t := maxf(smoothstep(170.0, 620.0, e), smoothstep(goal + 240.0, goal + 920.0, d))
	if t > 0.0:
		var m := _far.get_noise_2d(x, d) * 0.5 + 0.5
		var dist := maxf(e - 250.0, d - goal - 320.0)
		var far := _h[_h.size() - 1] + m * m * 330.0 * smoothstep(0.0, 900.0, dist) + m * 25.0
		y = lerpf(y, far, t)
	for g in gaps:
		var dd := absf(d - g.x)
		if dd < g.y:
			var f := clampf((g.y * 0.5 - dd) / 0.9 + 0.5, 0.0, 1.0) * (1.0 - smoothstep(22.0, 34.0, a))
			y = lerpf(y, minf(y, road_height(g.x) - 3.6), f)
	for s in sections: # 橋の下の谷
		if s.type == "bridge" and d > s.a - 1.0 and d < s.b + 1.0:
			var f := clampf(minf(d - s.a, s.b - d) / 5.0 + 0.2, 0.0, 1.0) * (1.0 - smoothstep(34.0, 60.0, a))
			y = lerpf(y, bridge_floor(s), f)
	return y


## 橋の下の谷底の高さ
static func bridge_floor(s: Dictionary) -> float:
	return road_height(s.b) - 9.0


static func height_at(x: float, z: float) -> float:
	return height_ld(x - center_x(-z), -z)


static func point(d: float, l: float) -> Vector3:
	return Vector3(center_x(d) + l, height_ld(l, d), -d)


static func lateral(p: Vector3) -> float:
	return p.x - center_x(-p.z)


## 道の進行方向 (水平)
static func forward(d: float) -> Vector3:
	return Vector3(center_dx(d), 0.0, -1.0).normalized()


static func right(d: float) -> Vector3:
	return Vector3(1.0, 0.0, center_dx(d)).normalized()


static func normal_ld(l: float, d: float) -> Vector3:
	var p := point(d, l)
	var u := Vector3(p.x + 0.8, height_at(p.x + 0.8, p.z), p.z) - p
	var v := Vector3(p.x, height_at(p.x, p.z + 0.8), p.z + 0.8) - p
	return v.cross(u).normalized()


static func section_at(d: float, type: String) -> bool:
	for s in sections:
		if s.type == type and d >= s.a and d <= s.b:
			return true
	return false


## 硬い路面の上か (舗装路と橋。雪の上や、路肩の土や草は含まない)
static func on_asphalt(p: Vector3) -> bool:
	var d := -p.z
	if section_at(d, "bridge"):
		return true
	return d >= asphalt_from and d < road_end and absf(lateral(p)) < width_at(d) and snow_at(d) < 0.5


## 乗っている水たまりか氷。無ければ空
static func puddle_at(p: Vector3) -> Dictionary:
	var d := -p.z
	for q in puddles:
		if absf(d - q.d) < q.rd:
			var u: float = (d - q.d) / q.rd
			var v: float = (lateral(p) - q.l) / q.rl
			if u * u + v * v < 0.9:
				return q
	return {}


static func in_gap(d: float) -> bool:
	for g in gaps:
		if absf(d - g.x) < g.y * 0.5 + 0.5:
			return true
	return false


## 道の切れ目や橋の谷に近いか (草木を置かない場所)
static func near_gap(d: float, margin: float) -> bool:
	for g in gaps:
		if absf(d - g.x) < g.y * 0.5 + margin:
			return true
	for s in sections:
		if s.type == "bridge" and d > s.a - margin and d < s.b + margin:
			return true
	return false
