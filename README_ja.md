# Layer Frame Converter for Aseprite

<img src="./image/screen.png" alt="">


[English](README.md) | 日本語

レイヤーとフレームを相互に変換する Aseprite 用のスクリプトです。

- **Layer > Frame**: 表示中のフレームで選んだレイヤーを、新しいレイヤーの1フレームずつに振り分けます
- **Frame > Layer**: 編集中のレイヤーで選んだフレームを、1フレームずつ新しいレイヤーに振り分けます

元のレイヤーとセルは変更しません。変換は Undo 1回で元に戻せます。

## 動作環境

- Aseprite v1.3.18.6 で動作を確認しています

## インストール

1. このリポジトリから `layer-frame-converter.lua` をダウンロードします
2. Aseprite で `File > Scripts > Open Scripts Folder` を選び、スクリプトフォルダを開きます
3. 開いたフォルダに `layer-frame-converter.lua` を入れます
4. Aseprite で `File > Scripts > Rescan Scripts Folder` を選びます
5. `File > Scripts` に `layer-frame-converter` が表示されれば完了です

よく使う場合は、`Edit > Keyboard Shortcuts` でショートカットキーを割り当てると便利です。

## 使い方

### Layer > Frame

1. 変換したいフレームを表示します
2. タイムラインで、変換したいレイヤーを選びます（複数選ぶときは Shift キーを押しながらクリック）
3. `File > Scripts > layer-frame-converter` を選びます
4. `Mode` を `Layer > Frame` にして、OK を押します

例: レイヤー 1、2、3 を選び、フレーム 2 を表示しているとき（初期設定）

| フレーム | 新しいレイヤーの中身 |
|---|---|
| 2 | レイヤー 1 |
| 3 | レイヤー 2 |
| 4 | レイヤー 3 |

- 振り分け先のフレームが足りないときは、最後のフレームの後ろにフレームを足します
- 新しいレイヤーは、選んだレイヤーのうち一番上のものの上に作ります
- グループを選んだときは、中のレイヤーを見たとおりに合成して1枚として扱います（RGB のスプライトだけ）

### Frame > Layer

1. タイムラインで、変換したいレイヤーを選び、変換したいフレームを選びます（フレーム番号をクリック。複数選ぶときは Shift キーを押しながらクリック）
2. 絵を置きたいフレームを表示します
3. `File > Scripts > layer-frame-converter` を選びます
4. `Mode` を `Frame > Layer` にして、OK を押します

- 新しいレイヤーは、編集中のレイヤーの上に作ります。名前は `<Layer Name>_<元のフレーム番号>` です（例: `convert_3`）
- 新しいレイヤーの絵は、すべて表示中のフレームに置きます

## ダイアログ

| 項目 | 内容 |
|---|---|
| `Mode` | 変換の向き。`Layer > Frame` / `Frame > Layer` |
| `Sort` | 並べる順。Layer > Frame では `Bottom > Top`（下のレイヤーから先のフレームへ）/ `Top > Bottom`。Frame > Layer では `Start > Last`（先頭のフレームを一番下のレイヤーへ）/ `Last > Start` |
| `Hidden` | Layer > Frame で、非表示レイヤーの扱い。`Empty`: 空のフレームにする / `Skip`: 飛ばす / `Show`: 表示されているものとしてコピーする |
| `Start From` | Layer > Frame で、振り分けを始めるフレーム。`Current Frame`: 表示中のフレーム / `1st Frame`: 1フレーム目 |
| `Empty` | Frame > Layer で、空のフレームの扱い。`Empty`: 空のレイヤーを作る / `Skip`: 飛ばす |
| `Layer Group` | Frame > Layer で、新しいレイヤーをグループにまとめるか。グループ名は `Layer Name` |
| `Layer Name` | 新しいレイヤーの名前。初期値は `convert` |

- 今のモードで使わない項目は、使えない状態になります
- ダイアログの値は、前回選んだ値を覚えています

## コピーされるもの

- セルの画像・位置・セルの不透明度をコピーします
- 元のレイヤーの不透明度と合成モードは反映しません。新しいレイヤーの合成モードは Normal です
- タイルマップのレイヤーは、タイルを並べた画像としてコピーします（タイルの反転は扱いません）
- 参照レイヤーは対象外です
