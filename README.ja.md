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
| Mac がスリープしない原因を調べる | `スリープを妨げているプロセス` でプロセス名と PID ごとに要求を確認できます. 種類, 理由, 開始時刻, 経過時間, タイムアウトのうち取得できた項目を表示します. 理由にポインタを合わせると原文が表示されます. |
| WakeBar を更新する | `アップデートを確認` で最新の正式版とリリースノートを確認し, `後で` または `更新をダウンロード` を選択します. SHA-256 の検証後, Finder に ZIP が表示されます. WakeBar を終了し, ZIP を展開してアプリケーション内の旧版を置き換えます. |

電源, バッテリー残量, 設定, スリープの停止要求が変わるとパネルが更新されます. 右上の更新ボタンで手動更新もできます. 表示言語は標準でシステム設定に従い, 地球のアイコンから日本語, 簡体字中国語, 英語を選べます. どの言語でもアプリ名は `WakeBar` です.

WakeBar で `スリープを無効にする` をオンにしたときや, 起動時にすでにオンになっているときは, 自動復元が始まります. パネルを閉じていても, 他のアプリが設定をオフにすると WakeBar がオンに戻そうとします. 30 秒以内に再び競合すると, 自動復元を停止して警告を表示します. WakeBar で設定をオフにするか, アプリを終了すると自動復元が停止します. 終了してもシステム設定は残ります.

> [!WARNING]
> スリープを無効にすると, 蓋を閉じても Mac が動作し続け, 発熱やバッテリーの消耗につながることがあります. バッグに入れる前に WakeBar でこの設定をオフにして, Mac がスリープ中または電源オフであることを確認してください.

## 更新の配信元

確認のたびに GitHub Releases に問い合わせます. システムの地域が中国本土の場合は, 初期設定で [jsDelivr CDN](https://cdn.jsdelivr.net) を優先します. 配信元は更新パネルで切り替えられます. GitHub への接続がタイムアウトした場合や接続できない場合は, CDN のマニフェストにあるバージョン付きファイル名と SHA-256 に対する発行元の署名を検証し, キャッシュが古い可能性を表示します. 署名がない場合や無効な場合は更新を提示しません. ダウンロードや検証に失敗するともう一方の配信元から再試行し, キャンセルすると再試行を停止します. インストールは手動です.

## ログイン項目と権限

1. 画面の消灯やスリープの設定を変更するには, パネル下部の **ログイン項目を開く** をクリックします.
2. **アプリのバックグラウンドでのアクティビティ** までスクロールし, **WakeBar.app** の右側のスイッチをオンにします. 以前の macOS では **バックグラウンドでの実行を許可** を探してください. 初回は管理者の認証が必要な場合があります.
3. メニューバーのパネルを開き直します. 許可されると案内が消え, 電源設定を変更できます.

**ログイン時に起動** は任意です. バックグラウンド実行を許可する前でも状態の確認, スクリーンセーバの設定, 画面の一時的な常時表示を利用できます.

## ソースからビルド

Swift 6 対応の Xcode をインストールし, プロジェクトのディレクトリで次のコマンドを実行するとプレビュー版をビルドできます.

```sh
swift test
CODE_SIGN_IDENTITY=- ./build.zsh
```

Apple Development 証明書がある場合は `./build.zsh` で署名済みのプレビュー版をビルドできます. どちらの方法でも `dist/` に `WakeBar-<バージョン>-macOS-universal-preview.zip` と対応する `.zip.sha256` ファイルが生成されます. ZIP を展開してアプリを使用してください.

プレビュー版もリリース版も一時ディレクトリで `WakeBar.app` を作成し, パッケージの作成に成功すると一時ディレクトリを自動で削除します. 出力先は `DIST_DIR` で指定できます.

リリース担当者は更新署名用の秘密鍵がある Mac で `./build.zsh --release` を実行し, ZIP, `SHA256SUMS`, `SHA256SUMS.sig` を同じ GitHub リリースにアップロードします. キーチェーンの `local.coco.WakeBar.UpdateSigning` 項目を安全にバックアップしてください. 鍵の変更前に既存のクライアントで公開鍵を移行する準備が必要です.

[MIT ライセンス](LICENSE) · Copyright (c) 2026 iliucoco
