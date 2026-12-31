# Matter Desk の画面

[English](screenshots.md) · **日本語** · [简体中文](screenshots.zh-CN.md)

[日本語の README に戻る](../README.ja.md) · [ビルド方法](../README.ja.md#ビルド) · [実機での検証結果（中国語）](hardware-verification.md)

Matter Desk 1.3.0 の日本語版の画面を 5 つ紹介します。初回起動時はサイドバー下部の **Language** から **日本語** を選んでください。画像内の機器、部屋、測定値、テスト結果にはサンプルデータを使っています。

[デバイス一覧](#デバイス一覧) · [照明](#照明の操作) · [再生](#購読履歴の再生) · [記録](#複数デバイスの記録) · [安定性](#安定性テスト)

## デバイス一覧

部屋と MCP の権限で機器を絞り込めます。カードには現在の状態、接続方法、コントローラの登録枠が表示されます。上部の購読件数を選ぶと、機器ごとの記録を確認できます。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="screenshots/ja/overview-dark.png">
  <img src="screenshots/ja/overview.png" alt="照明、温湿度センサー、プラグ、ブリッジ、スイッチ、カーテン、ファン、開閉センサーなど 9 台の一覧">
</picture>

[ライトモード](screenshots/ja/overview.png) · [ダークモード](screenshots/ja/overview-dark.png)

## 照明の操作

スライダーで明るさと色温度を調整し、「適用」を押すと設定が機器に送られます。電源ボタンを押した場合はすぐに点灯・消灯します。[Codex から照明を操作する方法](../README.ja.md#自然言語で照明を操作する)も紹介しています。

![Thread 対応照明の電源、明るさ、色温度の操作画面](screenshots/ja/light.png)

## 購読履歴の再生

グラフを選択した時点に固定しても、上部の報告数と保持件数は更新され続けます。記録を開始すると以降の変化を保存できます。[Home Assistant の履歴と比較するコマンド例](replay.md#command-line)もあります。

![温湿度センサーの購読件数、記録の開始ボタン、30 分間の温度グラフ](screenshots/ja/replay.png)

## 複数デバイスの記録

機器を選ぶと、最初に保存できる件数とファイル数が表示されます。記録時間とファイルごとの件数を指定し、開始後は 1 台ずつ停止できます。「フォルダを開く」で記録を開き、分割ファイルの確認や各機器の活動を共通の時間軸にまとめたレポートの出力ができます。[記録コマンドの例](archives.md#command-line)

![機器の選択、上書き済みの件数、初回の記録量、記録時間、ファイルごとの件数](screenshots/ja/archives.png)

## 安定性テスト

対象機器、測定回数、間隔を指定します。結果の行を選ぶと、各回の読み取り時間と中央値、95 パーセンタイル、最大値を確認できます。[検証とレポート作成の例](lab.md#examples)

![読み取り専用の安定性テストと、機器ごとの統計および応答時間の棒グラフ](screenshots/ja/stability.png)
