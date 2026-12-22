class_name Quality
## 動かす環境に合わせた描画の軽さ。Mac 版は FULL で、元の見た目のまま

enum Level {FULL, WEB_PC, WEB_PHONE}

static var level := _detect()


static func _detect() -> Level:
	if not OS.has_feature("web"):
		# 開発用: Mac の上で Web 版の画質と操作を試す (-- --quality phone)
		var a := OS.get_cmdline_user_args()
		var i := a.find("--quality")
		return _named(a[i + 1]) if OS.is_debug_build() and i >= 0 and i + 1 < a.size() else Level.FULL
	# URL の末尾に ?quality=pc か ?quality=phone を付けると手動で選べる
	var asked := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('quality') || ''", true))
	if asked in ["pc", "phone"]:
		return _named(asked)
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return Level.WEB_PHONE
	# iPad の Safari は Mac と名乗るので、タッチの有無で見分ける
	var ipad: Variant = JavaScriptBridge.eval("/Mac/.test(navigator.platform) && navigator.maxTouchPoints > 1", true)
	return Level.WEB_PHONE if ipad else Level.WEB_PC


static func _named(s: String) -> Level:
	return Level.WEB_PHONE if s == "phone" else Level.WEB_PC


static func is_web() -> bool:
	return level != Level.FULL


static func is_phone() -> bool:
	return level == Level.WEB_PHONE


## スマホとタブレットを縦に持っているか
static func is_portrait() -> bool:
	if not is_phone():
		return false
	var px := (Engine.get_main_loop() as SceneTree).root.size
	return px.y > px.x


## 環境ごとの値を選ぶ
static func pick(full: Variant, web_pc: Variant, web_phone: Variant) -> Variant:
	return [full, web_pc, web_phone][level]
