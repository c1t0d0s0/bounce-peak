class_name Stages
## 全10ステージの定義と、障害物の自動配置。
## 道幅や勾配はステージ番号から連続的に決まり、個性は SPECS の区間と景色で付ける。
## 乱数シード固定なので配置は毎回同じ。

const COUNT := 10
## コースの形を変えたら増やす。古い形でのベストタイムは破棄される
const LAYOUT_VERSION := 2

## sections に書ける区間:
##   narrow 両側が崖の細道 / bridge 木の橋 / jump スキーのジャンプ台 / pipe ハーフパイプ
##   bumps こぶ / puddles 水たまり (減速する) / ice 凍った路面 (曲がりにくい)
## snow は雪のある範囲 (コース全長に対する割合)
const SPECS: Array[Dictionary] = [
	{"name": "はじまりの丘", "theme": "day", "sections": ["bumps", "puddles"], "gaps": 0},
	{"name": "雨上がりの小道", "theme": "mist", "sections": ["puddles", "narrow", "puddles"], "gaps": 1},
	{"name": "紅葉の渓谷", "theme": "autumn", "sections": ["pipe", "bridge"], "gaps": 1},
	{"name": "雪の峠", "theme": "snow", "sections": ["ice", "bumps", "narrow"], "gaps": 1, "snow": [0.0, 2.0]},
	{"name": "ジャンプ台の山", "theme": "day", "sections": ["jump", "puddles", "jump"], "gaps": 1},
	{"name": "夕焼けの尾根", "theme": "sunset", "sections": ["narrow", "bridge", "jump", "narrow"], "gaps": 1},
	{"name": "ハーフパイプの谷", "theme": "autumn", "sections": ["pipe", "bumps", "pipe", "bridge"], "gaps": 2},
	{"name": "吹雪の急坂", "theme": "blizzard", "sections": ["jump", "ice", "bumps", "bridge", "ice"], "gaps": 2, "snow": [0.0, 2.0]},
	{"name": "霧の断崖", "theme": "mist", "sections": ["narrow", "jump", "bridge", "puddles", "narrow"], "gaps": 3},
	{"name": "大滑走", "theme": "sunset", "sections": ["ice", "jump", "pipe", "bridge", "narrow", "jump"], "gaps": 3, "snow": [0.0, 0.36]},
]
const ROLLER_FROM := 4 # 左右に転がる丸太が出始めるステージ
## 障害物の左右の半幅 (m)
const HALF := {"rock": 1.15, "stump": 1.15, "slab": 1.6, "barrier": 0.83, "roller": 0.8}
const JUMP_LENGTH := 150.0


static func title(n: int) -> String:
	return Texts.t("ステージ %d　%s") % [n, Texts.t(SPECS[n - 1].name)]


## 1..10 を 0..1 の難しさに直す
static func level(n: int) -> float:
	return (n - 1) / float(COUNT - 1)


## コース形状のパラメーター
static func shape(n: int) -> Dictionary:
	var t := level(n)
	return {
		"goal": 640.0 + 97.0 * (n - 1),
		"half_width": lerpf(5.8, 4.4, t),
		"slope": lerpf(0.17, 0.255, t),
		"curve": lerpf(0.45, 1.2, t),
		"gap_width": lerpf(5.0, 9.5, t),
		"checkpoint": lerpf(110.0, 175.0, t),
		"berm": lerpf(0.45, 0.2, t),
		"out": lerpf(21.0, 15.0, t),
	}


## 区間を 1 つ作る。width は道の半幅
static func section(type: String, n: int) -> Dictionary:
	var t := level(n)
	match type:
		"narrow":
			return {"type": type, "length": lerpf(45.0, 75.0, t), "width": lerpf(2.9, 1.9, t)}
		"bridge":
			return {"type": type, "length": lerpf(42.0, 66.0, t), "width": lerpf(3.0, 2.0, t)}
		"jump":
			return {"type": type, "length": JUMP_LENGTH, "width": 6.5}
		"pipe":
			return {"type": type, "length": 120.0, "width": 7.0}
		"bumps":
			return {"type": type, "length": 85.0, "wave": 17.0, "height": lerpf(0.9, 1.5, t)}
	return {"type": type, "length": lerpf(60.0, 75.0, t)} # puddles, ice


## 障害物の列を並べる。各列は
##   {d, type: "open"/"jump"/"roller", items: [[左右位置, 種類]...], amp, period, phase}
static func rows(n: int) -> Array[Dictionary]:
	var t := level(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2000 + n * 37
	var hw := Course.half_width
	var spacing := lerpf(62.0, 31.0, pow(t, 0.8))
	var opening := lerpf(4.6, 2.8, t) # 通り抜ける隙間の幅
	var p_jump := lerpf(0.08, 0.24, t)
	var p_roller := lerpf(0.0, 0.26, t) if n >= ROLLER_FROM else 0.0
	var p_wall := lerpf(0.08, 0.36, t)
	var p_pair := 0.22
	var out: Array[Dictionary] = []
	var last := 0.0 # 直前に通る位置。無理な横移動を要求しないための基準
	var since_roller := 99
	var since_jump := 0
	var d := lerpf(58.0, 48.0, t)
	while d < Course.goal - 48.0:
		var free := _free_from(d)
		if free > d:
			d = free
			continue
		var paved := d > Course.asphalt_from + 3.0
		var village := d > Course.goal - 135.0
		var row := {"d": d, "type": "open", "items": []}
		var r := rng.randf()
		since_roller += 1
		since_jump += 1
		var reach := spacing * 0.15
		if village or (n == 1 and out.size() < 2):
			_single(row, rng, paved, hw)
		elif n >= ROLLER_FROM and since_roller > 2 and (r < p_roller or since_roller > 9):
			since_roller = 0
			row.type = "roller"
			row.amp = hw - 1.5
			row.period = lerpf(5.2, 3.4, t) * rng.randf_range(0.95, 1.1)
			row.phase = rng.randf() * TAU
			last = 0.0
		elif n > 1 and since_jump > 2 and (r < p_roller + p_jump or since_jump > 8):
			since_jump = 0
			row.type = "jump"
			if paved:
				var count := ceili((hw + 0.2) * 2.0 / 1.66)
				for i in count:
					row.items.append([(i - (count - 1) * 0.5) * 1.66, "barrier"])
			else:
				row.items.append([0.0, "log"])
		elif r < p_roller + p_jump + p_wall + p_pair:
			var wall := r < p_roller + p_jump + p_wall
			var gap := opening * (1.0 if wall else 1.1) * rng.randf_range(1.0, 1.12)
			var limit := hw - gap * 0.5 - 0.2
			var c := clampf(last + rng.randf_range(-1.0, 1.0) * reach, -limit, limit)
			last = c
			for side: float in [-1.0, 1.0]:
				var x := c + side * gap * 0.5
				while side * x < hw - 0.35:
					var kind := _kind(rng, paved, false)
					var h: float = HALF[kind]
					row.items.append([x + side * h, kind])
					x += side * h * 2.0
					if not wall:
						break
		else:
			_single(row, rng, paved, hw)
		out.append(row)
		d += spacing * rng.randf_range(0.88, 1.16) + (6.0 if row.type == "jump" else 0.0)

	# ハーフパイプの底に岩を置き、壁を登って避けさせる
	for s in Course.sections:
		if s.type != "pipe":
			continue
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var x: float = s.a + 26.0
		while x < s.b - 14.0:
			out.append({"d": x, "type": "open", "items": [[side * rng.randf_range(0.3, 1.3), _kind(rng, x > Course.asphalt_from + 3.0, false)]]})
			side = -side
			x += lerpf(36.0, 25.0, t)
	out.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.d < q.d)
	return out


static func _single(row: Dictionary, rng: RandomNumberGenerator, paved: bool, hw: float) -> void:
	row.items.append([rng.randf_range(-0.55, 0.55) * hw, _kind(rng, paved, true)])


static func _kind(rng: RandomNumberGenerator, paved: bool, allow_slab: bool) -> String:
	if paved:
		return "barrier"
	var r := rng.randf()
	if allow_slab and r < 0.2:
		return "slab"
	return "stump" if r < 0.5 else "rock"


## 区間の中、チェックポイントの直後、道の切れ目の前後には置かない。次に置ける位置を返す
static func _free_from(d: float) -> float:
	for s in Course.sections:
		var after := 45.0 if s.type == "jump" else 22.0
		if d > s.a - 16.0 and d < s.b + after:
			return s.b + after
	for c in Course.checkpoints:
		if c > Course.START and d > c - 6.0 and d < c + 24.0:
			return c + 24.0
	for g in Course.gaps:
		var m := g.y * 0.5 + 27.0
		if d > g.x - m and d < g.x + m:
			return g.x + m
	return d


static func roller_l(row: Dictionary, time: float) -> float:
	return row.amp * sin(TAU * time / row.period + row.phase)


# --- 景色 ---

const THEMES := {
	"day": {},
	"mist": {"saturation": 0.35, "energy": 1.0, "light": 1.4, "light_color": Color(0.95, 0.97, 1.0),
		"fog": Color(0.70, 0.75, 0.80), "fog_density": 0.0042, "sky_fog": 0.55, "grass": Color(0.82, 0.95, 0.85), "tree": Color(0.75, 0.88, 0.85)},
	"autumn": {"light_color": Color(1.0, 0.88, 0.70), "grass": Color(1.45, 0.98, 0.60), "tree": Color(2.5, 1.12, 0.30),
		"fog": Color(0.80, 0.76, 0.72), "fog_density": 0.0006, "leaves": true},
	"sunset": {"horizon": Color(1.35, 0.84, 0.56), "zenith": Color(0.62, 0.62, 0.84), "light": 2.7, "light_color": Color(1.0, 0.74, 0.50),
		"sun_height": 0.30, "fog": Color(0.86, 0.66, 0.54), "fog_density": 0.0008, "grass": Color(1.0, 1.0, 0.85), "ambient": 0.8, "saturation": 1.0},
	"snow": {"saturation": 0.75, "energy": 1.25, "light": 2.0, "light_color": Color(1.0, 0.97, 0.92),
		"fog": Color(0.78, 0.86, 0.95), "fog_density": 0.0012, "snowfall": 0.35},
	"blizzard": {"saturation": 0.2, "energy": 1.0, "light": 1.1, "light_color": Color(0.92, 0.96, 1.0),
		"fog": Color(0.76, 0.80, 0.86), "fog_density": 0.0075, "sky_fog": 0.8, "snowfall": 1.0},
}


static func theme(n: int) -> Dictionary:
	var t := {"saturation": 1.2, "energy": 1.35, "horizon": Color.WHITE, "zenith": Color.WHITE,
		"light": 2.6, "light_color": Color(1.0, 0.95, 0.86), "sun_height": 0.0, "ambient": 0.85,
		"fog": Color(0.62, 0.74, 0.88), "fog_density": 0.00042, "sky_fog": 0.0,
		"grass": Color.WHITE, "tree": Color.WHITE, "snowfall": 0.35}
	t.merge(THEMES[SPECS[n - 1].theme], true)
	return t
