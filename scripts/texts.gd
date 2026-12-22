class_name Texts
## 画面の文言。OS やブラウザの言語が日本語なら日本語、それ以外なら英語で表示する。
## 日本語の文言をそのままキーにする。訳し忘れや書式 (%d など) の違いは --checks が知らせる

const EN := {
	# タイトル
	"銀の玉を転がして、麓の村のゴールを目指そう": "Roll the silver ball down to the village goal",
	"番号をタップすると始まります\n画面の左側に親指を置き、左右に動かして移動\n右下のボタンでジャンプ・加速・ブレーキ":
		"Tap a number to start\nSlide your left thumb left and right to steer\nUse the buttons on the right to jump, boost and brake",
	"← → 左右に移動　　スペース ジャンプ　　↑ 加速　　↓ ブレーキ\nR チェックポイントに戻る　　Esc ポーズ":
		"← → Steer    Space Jump    ↑ Boost    ↓ Brake\nR Back to checkpoint    Esc Pause",
	"ステージ %d　前のステージをクリアすると遊べます": "Stage %d: clear the previous stage to unlock",
	"%s　　ベスト %s": "%s    Best %s",
	"\n\n山を作っています…": "\n\nBuilding the mountain...",
	# ポーズと結果
	"ポーズ": "Paused",
	"続ける": "Resume",
	"最初からやり直す": "Restart stage",
	"ステージ選択": "Stage select",
	"ゴール!": "Goal!",
	"次のステージへ": "Next stage",
	"もう一度": "Play again",
	"ベストタイム更新!": "New best time!",
	"ベストタイム  ": "Best time  ",
	"全ステージクリア! おめでとう!\n": "All stages cleared! Congratulations!\n",
	"\n衝突 %d回　　やり直し %d回": "\nHits: %d    Falls: %d",
	# プレイ中
	"ベスト  ": "Best  ",
	"ゴールまで %d m": "%d m to goal",
	"チェックポイント": "Checkpoint",
	"チェックポイントに戻ります": "Back to checkpoint",
	"コースアウト": "Off course",
	"沢に落ちた": "Fell into the stream",
	"谷に落ちた": "Fell into the valley",
	"「戻る」でチェックポイントに戻れます": "Tap Reset to go back to the checkpoint",
	"R キーでチェックポイントに戻れます": "Press R to go back to the checkpoint",
	"飛距離 %.0f m!": "%.0f m jump!",
	"細い道! 両側は崖": "Narrow path! Cliffs on both sides",
	"木の橋! 落ちないように": "Wooden bridge! Don't fall off",
	"ジャンプ台!": "Jump ramp!",
	"ハーフパイプ": "Half-pipe",
	"こぶに注意": "Watch out for bumps",
	"水たまり: 入ると減速": "Puddles slow you down",
	"氷: 曲がりにくい": "Ice: hard to steer",
	# スマホのボタン (丸に収まる長さにする)
	"ジャンプ": "Jump",
	"加速": "Boost",
	"ブレーキ": "Brake",
	"戻る": "Reset",
	# ステージ
	"ステージ %d　%s": "Stage %d: %s",
	"はじまりの丘": "Gentle Hill",
	"雨上がりの小道": "After the Rain",
	"紅葉の渓谷": "Autumn Gorge",
	"雪の峠": "Snowy Pass",
	"ジャンプ台の山": "Jump Ramp Peak",
	"夕焼けの尾根": "Sunset Ridge",
	"ハーフパイプの谷": "Half-Pipe Valley",
	"吹雪の急坂": "Blizzard Slope",
	"霧の断崖": "Misty Cliffs",
	"大滑走": "Grand Descent",
}

static var japanese := _detect()


static func _detect() -> bool:
	if OS.has_feature("web"):
		# ページ (web/shell.html) がブラウザの言語から決めた値に合わせる
		return str(JavaScriptBridge.eval("document.documentElement.lang", true)) == "ja"
	# 開発用: -- --lang en か -- --lang ja で切り替える
	var a := OS.get_cmdline_user_args()
	var i := a.find("--lang")
	if OS.is_debug_build() and i >= 0 and i + 1 < a.size():
		return a[i + 1] == "ja"
	return OS.get_locale_language() == "ja"


static func t(ja: String) -> String:
	return ja if japanese else EN.get(ja, ja)
