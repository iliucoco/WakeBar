<p align="center">
  <img src=".github/assets/wakebar.png" width="108" height="108" alt="WakeBar">
</p>
<h1 align="center">WakeBar</h1>
<p align="center">Mac のメニューバーから, バッテリー駆動時と電源接続時の画面の消灯, スリープ, スクリーンセーバを個別に設定できます.</p>
<p align="center">
  <a href="README.md">简体中文</a> · <a href="README.en.md">English</a> · <strong>日本語</strong>
</p>
<p align="center">
  <a href="https://github.com/iliucoco/WakeBar/releases/latest"><strong>最新版をダウンロード</strong></a> ·
  <a href="https://github.com/iliucoco/WakeBar/releases">リリースノート</a> ·
  <a href="https://github.com/iliucoco/WakeBar/issues">問題を報告</a>
</p>
<p align="center">
  <a href="https://github.com/iliucoco/WakeBar/actions/workflows/build.yml"><img src="https://github.com/iliucoco/WakeBar/actions/workflows/build.yml/badge.svg?branch=main" alt="Build WakeBar"></a>
</p>

## はじめに

1. [Releases](https://github.com/iliucoco/WakeBar/releases/latest) から `WakeBar-*-macOS-universal.zip` をダウンロードします. macOS 14 以降の Apple Silicon 搭載 Mac と Intel 搭載 Mac に対応しています.
2. リリースノートの手順でチェックサムを確認し, ZIP を展開して `WakeBar.app` をアプリケーションフォルダに移動します. Apple Development 証明書で署名していますが, Apple の公証は受けていません. 初回起動がブロックされた場合はリリースノートをご覧ください.
3. WakeBar を起動してメニューバーの太陽のアイコンをクリックします. 緑の点は現在の電源を示します. 設定は選択するとすぐに反映され, パネルの外をクリックするとパネルが閉じます.

## 使い方

| 目的 | 操作 |
| --- | --- |
| 電源接続時は画面をオンに保ち, 外出時は節電する | プリセットで `電源接続時は常時オン, バッテリーでは省電力` を選択します. バッテリー駆動時は無操作の状態が 5 分続くと消灯し, 15 分でスリープします. |
| プレゼン中だけ消灯を防ぐ | `画面をオンに保つ` で時間を選択します. 指定した時間が過ぎるかアプリを終了すると解除され, 元の設定は変わりません. |
| 電源に応じてスクリーンセーバの開始時間を切り替える | 電源ごとに開始時間またはオフを選びます. WakeBar の起動中は電源を抜き差しすると自動で切り替わります. |
| Mac がスリープしない原因を調べる | `スリープを妨げているプロセス` でプロセス名, PID, スリープの種類を確認できます. |

電源, バッテリー残量, 設定, スリープの停止要求が変わるとパネルが更新されます. 右上には最終更新時刻と手動更新ボタンがあります. 表示言語は標準でシステム設定に従い, 地球のアイコンから日本語, 簡体字中国語, 英語を選べます.

> [!WARNING]
> スリープを無効にすると, 蓋を閉じても Mac が動作し続け, 発熱やバッテリーの消耗につながることがあります. WakeBar を終了しても設定は残ります. バッグに入れる前にこの設定をオフにして, Mac がスリープ中または電源オフであることを確認してください.

## ログイン項目と権限

システム設定の `一般 > ログイン項目と機能拡張` で次の項目を個別に管理できます.

- **ログイン時に開く** を有効にすると, ログイン時に WakeBar が自動的に起動します. 設定は任意です.
- **バックグラウンドでの実行を許可** すると, 電源サービスが画面の消灯やスリープの設定を変更できるようになります. 初回は管理者の認証が必要な場合があります. 許可する前でも状態の確認, スクリーンセーバの設定, 画面の一時的な常時表示を利用できます.

[Actions のプレビュー版](https://github.com/iliucoco/WakeBar/actions/workflows/build.yml) は電源サービスを登録しません. 電源設定を変更するには署名済みのリリース版をご利用ください.

## ソースからビルド

Swift 6 対応の Xcode をインストールし, プロジェクトのディレクトリで次のコマンドを実行するとプレビュー版をビルドできます.

```sh
swift test
CODE_SIGN_IDENTITY=- ./build.zsh
```

Apple Development 証明書がある場合は `./build.zsh` で署名済みのアプリをビルドできます. 出力先は `dist/WakeBar.app` です.

[MIT ライセンス](LICENSE) · Copyright (c) 2026 iliucoco
