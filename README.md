# Bounce Peak

山頂から銀色の金属ボールを転がし、岩や倒木を避けたり跳び越えたりしながら、麓の村のゴールを目指す 3D ゲームです。Godot 4.8 で作っています。

## 遊び方

Godot でこのフォルダの `project.godot` を開き、F5 で実行します。ターミナルからも起動できます。

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

初回はエディターで一度開くか `--headless --import` を付けて実行し、素材を変換してください。

| 操作 | キーボード | ゲームパッド |
|---|---|---|
| 左右 | ← → / A D | 左スティック / 十字キー |
| ジャンプ | スペース | A |
| 加速 | ↑ / W | 右トリガー |
| ブレーキ | ↓ / S | 左トリガー |
| チェックポイントに戻る | R | Y |
| ポーズ | Esc | Start |

- 障害物に当たると弾かれて減速します。
- コースを外れたり沢に落ちたりすると、直前のチェックポイント(旗)から再開します。時計は止まりません。
- 倒木、横一列のバリア、道の切れ目はジャンプで越えます。

## ステージ

全10ステージです。ゴールすると次のステージが開きます。進行状況とステージごとのベストタイムは自動で保存されます。

| | 名前 | 景色 | 特徴 |
|---|---|---|---|
| 1 | はじまりの丘 | 晴れ | こぶ、水たまり |
| 2 | 雨上がりの小道 | 霧 | 水たまり、細道 |
| 3 | 紅葉の渓谷 | 紅葉 | ハーフパイプ、木の橋 |
| 4 | 雪の峠 | 雪 | 氷、こぶ、細道 |
| 5 | ジャンプ台の山 | 晴れ | 大ジャンプ2回、水たまり |
| 6 | 夕焼けの尾根 | 夕焼け | 細道2か所、橋、ジャンプ台 |
| 7 | ハーフパイプの谷 | 紅葉 | ハーフパイプ2か所、こぶ、橋 |
| 8 | 吹雪の急坂 | 吹雪 | ジャンプ台、氷2か所、こぶ、橋 |
| 9 | 霧の断崖 | 霧 | 細道2か所、ジャンプ台、橋、水たまり |
| 10 | 大滑走 | 夕焼け+雪 | 氷、ジャンプ台2つ、ハーフパイプ、橋、細道 |

- **水たまり**: 入ると減速します。
- **氷**: 左右に曲がりにくくなります。
- **細道・橋**: 落ちるとチェックポイントに戻ります。

進むほどコースが長く、道が狭く、坂が急になります。ステージ4からは左右に転がる丸太が出ます。

## 調整する場所

| 変えたいもの | ファイル |
|---|---|
| ステージの長さ・道幅・勾配・切れ目の幅など | `scripts/stages.gd` の `shape()` |
| ステージごとの名前・区間の並び・景色・切れ目の数 | `scripts/stages.gd` の `SPECS` |
| 区間の長さ・幅 | `scripts/stages.gd` の `section()` |
| 季節と天候の色や霧 | `scripts/stages.gd` の `THEMES` |
| 障害物の間隔・種類の割合・配置のシード | `scripts/stages.gd` の `rows()` |
| コースの曲がり方・切れ目の位置 | `scripts/course.gd` |
| ボールの速さ・曲がりやすさ・ジャンプ力 | `scripts/ball.gd` の定数 |
| 木や草の量 | `scripts/scenery.gd` |
| 家の配置 | `scripts/village.gd` の `HOUSES` |
| 空・光・霧 | `scripts/environment.gd` |

## 自動テスト

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path . -- --checks
```

`--checks` の代わりに `--autopilot`(自動操縦で完走)、`--bench`(描画負荷)、`--shots <保存先>`(静止画)も使えます。

`--stage 7 --autopilot` のようにステージを指定できます。`--info` は全ステージの難易度の数値を一覧表示します。

素材の出典は `assets/CREDITS.md` を見てください。

アイコンは `tools/make_icon.gd` で描いています。描き直すときは次を実行します。

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path . -s tools/make_icon.gd
```

## Mac 用アプリのビルド

Godot 4.8 の macOS 用エクスポートテンプレートが必要です。

```bash
mkdir -p build && /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release "macOS" build/BouncePeak.app
```

署名は ad-hoc なので、ほかの人に配布するときは Developer ID での署名と公証が必要です。
