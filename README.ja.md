# swift-mcp-matter

[English](README.md) · **日本語** · [简体中文](README.zh-CN.md)

**Matter Desk 1.3.0** は、Mac から Matter デバイスを操作するためのネイティブアプリとローカル MCP サーバーです。センサーの履歴をたどったり、Codex や Cursor から照明を操作したりできます。アプリと 36 個の MCP ツールは、Apple の `Matter.framework` を使った同じコントローラを共有します。

[40秒のデモ](#デモ動画) · [ダウンロード](#ビルド済みアプリのダウンロード) · [ビルド](#ビルド) · [ペアリング](#デバイスのペアリング) · [Codex](#codex-との接続) · [Cursor](#cursor-との接続) · [MCP ツール](#mcp-ツール)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/ja/overview-dark.png">
  <img src="docs/screenshots/ja/overview.png" alt="日本語表示の Matter Desk。9 台のデバイスと測定値、部屋と MCP 権限の絞り込み、左下の言語メニュー">
</picture>

*日本語のデバイス一覧（サンプルデータ）*　[ライトモード](docs/screenshots/ja/overview.png) · [ダークモード](docs/screenshots/ja/overview-dark.png) · [5 つの画面を見る →](docs/screenshots.ja.md)

Matter Desk は独立した検証用ツールです。新しいコントローラはテスト用ベンダー ID `0xFFF1` を使用します。Connectivity Standards Alliance の認証や推奨を受けているとは表明していません。

## ビルド済みアプリのダウンロード

**Apple シリコン（arm64）· macOS 15.4 以降 · アドホック署名済み、Apple の公証なし**

1. [GitHub Releases](https://github.com/wangwayhome/swift-mcp-matter/releases) から `Matter-Desk-v1.3.0-macos-arm64.zip` と対応する `.sha256` ファイルをダウンロードします。ZIP がない場合は[ソースからビルド](#ビルド)できます。
2. ダウンロード先のフォルダで `shasum -a 256 -c Matter-Desk-v1.3.0-macos-arm64.zip.sha256` を実行します。入手元を信頼でき、`OK` と表示された場合のみ続行してください。
3. ZIP を展開し、`Matter Desk.app` を「アプリケーション」にドラッグします。初回起動がブロックされた場合は、[システム設定 → プライバシーとセキュリティ → このまま開く](https://support.apple.com/ja-jp/102445) を選びます。または、ターミナルで `xattr -cr "/Applications/Matter Desk.app"` を実行してアプリの拡張属性を消去し、もう一度開いてください。

MCP を使う場合は、同梱の CLI `swift-mcp-matter` を固定の場所に保存し、そのフォルダで `./swift-mcp-matter --version` を実行します。起動がブロックされた場合は「プライバシーとセキュリティ」で CLI を個別に許可します。以下の例の `.build/release/swift-mcp-matter` を CLI の絶対パスに置き換えてください。

## ビルド

macOS 15.4 以降、Swift 6.2 以降、`Matter.framework` を含む macOS SDK が必要です。Apple Command Line Tools または Xcode 26.2 以降を使用できます。開発ツールがない場合は `xcode-select --install` を実行し、インストール後に `swift --version` でバージョンを確認します。

リポジトリのルートで次のコマンドを実行します。アプリと CLI がビルドされ、最後の行に MCP クライアントの設定に使う絶対パスが表示されます。

~~~bash
Scripts/build-app.sh release
open ".build/release/Matter Desk.app"
printf '%s\n' "$PWD/.build/release/swift-mcp-matter"
~~~

初回起動時の表示言語は英語です。サイドバー下部の **Language** またはメニューバーの **Matter Desk → Language** から **English**、**简体中文**、**日本語** を選べます。変更はすぐに反映され、次回も同じ言語で起動します。デバイス名と部屋名は入力したまま表示されます。

CLI だけを使う場合は `swift build -c release` を実行します。ソースを更新したら、再ビルドしてクライアントを再起動してください。

**配布用のパッケージ作成**　`Scripts/package-release.sh` は ZIP を作成・検証し、SHA-256 ファイルと 3 言語のリリースノートを合わせて `.build/release-dist/` に保存します。既定ではアドホック署名を使います。`SIGN_IDENTITY` を指定すると Developer ID で署名し、さらに `NOTARY_PROFILE` を指定すると、対応するキーチェーンのプロファイルを使って ZIP を Apple に公証申請します。GitHub Releases への公開は手動です。`Scripts/package.sh` が `dist/` に作成する検証用パッケージは公開しないでください。

macOS から確認を求められたら、ローカルネットワークへのアクセスを許可します。Mac とデバイスは同じ LAN に接続します。Matter over Thread を使う場合は、LAN から到達できる Thread ボーダールーターも必要です。

CLI は標準入力でリクエストを待つため、MCP クライアントから起動します。単独でコントローラを使用できるプロセスは一度に 1 つです。複数のクライアントで使う場合は、先に Matter Desk を起動してください。各クライアントは同じユーザーだけが使える Unix ソケットを介して個別のセッションを開きます。`matter_status.desktop` でアプリへの接続を確認できます。

## 主な機能

| 目的 | できること |
| --- | --- |
| デバイスの検出 | LAN 上の登録済み機器やペアリングを受け付けている機器を探します。QR コード、手動コード、Multi-Admin による共有に対応しています。 |
| 構成の確認 | エンドポイント、クラスター、属性、コマンド、ファームウェア、ネットワーク状態、ファブリックの空き枠を調べます。個別の属性の読み取りやコマンドの実行もできます。 |
| 操作と権限 | [Codex から照明を操作](#自然言語で照明を操作する)し、結果を読み取ります。照明、プラグ、カーテン、ファン、サーモスタットなどの操作権限をアプリと MCP で個別に設定できます。 |
| 状態の監視 | 温湿度、在室、開閉、電池残量、電力、電力量の変化を購読します。スイッチの切り替え、再起動回数、稼働時間の減少も確認できます。 |
| 記録と再生 | 各デバイスの直近 16,384 件を再生できます。[最大 16 台を同時に記録](docs/archives.md#command-line)し、自動分割したファイルを共通の時間軸で表示します。1 回の記録につき各デバイスで 262,144 件または 64 MiB が上限です。 |
| 履歴の比較 | 同じ購読から作成した複数の記録は、重複する内容を照合してから結合できます。記録やスナップショットを Home Assistant（HA）の履歴 CSV と照合し、[オフラインレポート](docs/replay.md#command-line)を作成できます。 |
| 実機での検証 | 読み取り専用のテスト、応答時間の測定、機能一覧の比較ができます。明示的に照明テストを行う場合は、操作後に元の状態への復帰を試みます。結果は JSON または Markdown で保存できます。 |

## デモ動画

[English](README.md#video-demo) · **日本語** · [English + 日本語](README.zh-CN.md#演示视频)

サンプルデータを使って、照明の調整、温度履歴の再生、複数デバイスの同時記録、応答時間の測定を紹介します。

https://github.com/user-attachments/assets/9b9fcdeb-d3f0-4dba-aefd-9e2fe283faa3

## デスクトップアプリと検証

[画面の解説](docs/screenshots.ja.md) · [実機での検証結果と制約（中国語）](docs/hardware-verification.md)

- **記録と再生**　「アーカイブ」でデバイス、記録時間、ファイルごとの件数を選びます。「現在分のみ」は現在のメモリに残っている分だけを保存します。記録フォルダを開くと、複数ファイルにまたがる再生や HTML 形式での出力ができます。アプリの起動中は `.build/release/swift-mcp-matter --watch-summary` でも件数を確認できます。記録には実際の時刻と測定値が含まれるので、非公開で保管してください。
- **コントローラ**　「デバイス一覧」から「コントローラ一覧」を開き、ベンダーごとの登録数、空き枠、本機の所属を確認します。登録枠に空きがない機器だけに絞り込めます。Markdown で書き出す一覧では名前や識別子の代わりに通し番号を使います。報告値と一覧の件数が合わない場合は未確認のままにします。
- **HA の診断**　⌘O または `.build/release/swift-mcp-matter --inspect-ha diagnostic.json` で 1 台分の診断ファイルをオフラインで確認します。アプリで対象を選ぶと、最新の測定値と比較できます。キャッシュとの差だけでは同期の失敗を判断できません。
- **安定性と機能の比較**　「テストセンター」で応答時間と履歴を確認します。各回の JSON を書き出し、`python3 Scripts/stability_report.py run.json report.html` でグラフに変換できます。「基準と比較」で基準となる機能一覧を保存し、更新後の状態と比較できます。`--compare-profiles before.json after.json` はオフラインで使えます。[コマンド例](docs/lab.md#examples)も参照してください。
- **アクセス権**　デバイスの `read_only` はアプリと MCP の両方からの書き込みを制限します。アプリからの操作を許可しても MCP は `read_only` にできます。`control` では 6 つの `set_*` ツールを使えます。`full` ではさらに任意のコマンド、実機の操作テスト、共有、ローカル登録の削除が可能です。新規ペアリングで書き込みを許可した場合は `control`、旧版で操作可能だった機器は `full` を引き継ぎます。権限の変更はアプリで行います。クライアント側の許可リストも適用されます。

まず Swift と Python 3 のテストを実行し、実機に接続せずに MCP ツールの定義を確認します。

~~~bash
swift test --disable-automatic-resolution
python3 -m unittest discover -s Tests/Scripts
python3 Scripts/verify.py
~~~

実機の検証ではペアリングを済ませ、CLI と同じバージョンのアプリを起動しておきます。レポートには毎回新しいパスを指定してください。

~~~bash
python3 Scripts/verify.py --multi --controllers --profiles --report .build/check.json
~~~

既定では `--schema-only` でプロトコルとツール定義を確認します。`--live` はペアリング済みの機器を読み取ります。`--multi` は複数セッションの購読が独立しているか、`--controllers` はベンダーごとの登録状況、`--profiles` は機能一覧が Inspector の読み取り結果と一致するかを確認します。`--stability-rounds 3 --interval-seconds 5` を追加すると、さらに 3 回測定して履歴を保存します。いずれの検証も操作コマンドを送信しません。

## Codex との接続

**実機での確認**　Codex からローカル MCP サーバー経由で Matter over Thread の照明を点灯・消灯し、操作ごとに状態を読み取りました。同じ照明を Multi-Admin で共有している Home Assistant にも両方の変化が記録されました。

[Codex CLI](https://developers.openai.com/codex/mcp) から Mac 上のサーバーを起動できます。`~/.codex/config.toml` に次の設定を追加し、`command` を `swift-mcp-matter` の絶対パスに置き換えます。すでに同じセクションがある場合は、その内容を編集してください。

~~~toml
[mcp_servers.matter]
command = "/absolute/path/to/swift-mcp-matter/.build/release/swift-mcp-matter"
enabled_tools = ["matter_status", "list_devices", "get_device"]
default_tools_approval_mode = "prompt"
~~~

`codex mcp get matter` で設定を確認します。新しい Codex セッションで `/mcp` を開き、次のように依頼します。

> matter_status と list_devices だけを使ってください。コントローラが動作しているか、ペアリング済みの台数と通信できる台数を教えてください。識別子、名前、パスは省き、機器の状態は変更しないでください。

`running` が `true` でも一覧が空なら、このコントローラのファブリックにはまだ機器がありません。[デバイスをペアリング](#デバイスのペアリング)してください。Application Support に関するエラーが出る場合は、クライアントがコントローラの保存先に書き込めるかを確認します。状態を問い合わせるだけでも初期化時に書き込みが必要な場合があります。

### 自然言語で照明を操作する

上の設定では読み取りだけが可能です。照明を操作する場合は `[mcp_servers.matter]` の `enabled_tools` の行を次の内容に置き換え、`default_tools_approval_mode = "prompt"` はそのままにして Codex を再起動します。

~~~toml
enabled_tools = ["matter_status", "list_devices", "get_device", "set_on_off"]
~~~

`set_on_off` はコンセントなども操作できます。アプリのデバイス設定で対象の照明だけを操作可能にして、MCP 権限を「日常操作」（`control`）にします。消灯している照明を選び、「テスト照明」を `list_devices` で確認した実際の名前に置き換えて、次の指示を 1 つずつ送ります。

> 「テスト照明」を探し、照明であることと、オン・オフできるエンドポイントが 1 つだけであることを確認してください。対象が曖昧なら先に私に確認してください。消灯していれば点灯し、実際の状態を読み取ってください。

> 先ほどの照明を消灯し、もう一度オン・オフの状態を確認してください。明るさと色温度は変えないでください。

同じ機器とエンドポイントに対して `set_on_off` が呼ばれ、各操作の後に `get_device` で状態を読み取ったことを確認します。`action = "on"` の後は `on` が `true`、`action = "off"` の後は `false` になります。`on` が返らない場合、状態は未確認です。

テスト後は `set_on_off` を外して Codex を再起動すると、読み取り専用に戻ります。調光を試す場合は `set_level` を追加して再起動します。対象の照明とエンドポイントを確認してから明るさを 127（約 50%）に設定し、`get_device` で確認します。

## Cursor との接続

Cursor の MCP 設定に次の内容を追加し、絶対パスを置き換えます。この例ではすべてのツールがクライアントに表示されます。

~~~json
{
  "mcpServers": {
    "matter": {
      "command": "/absolute/path/to/swift-mcp-matter/.build/release/swift-mcp-matter"
    }
  }
}
~~~

ログには標準エラー出力を使い、標準出力は MCP 通信専用としています。

## デバイスのペアリング

Home Assistant や Apple ホームに登録済みの機器は、`list_devices` に自動では追加されません。Matter Desk は機器に直接接続するため、Home Assistant の API トークンは不要です。Multi-Admin を使うと、元のペアリングを維持したまま共有できます。

1. 登録済みのプラットフォームでペアリングを許可し、一時コードを発行します。Home Assistant では対象の Matter デバイスのページから[デバイスの共有](https://www.home-assistant.io/integrations/matter/#sharing-a-device-across-platforms)を選び、ダイアログで共有を確定します。
2. Matter Desk の「＋」から一時コードを入力するか、QR コードの画像を選びます。信頼できるローカル MCP クライアントから `commission_device` を呼び、`payload` にコードを文字列として渡すこともできます。既定値は `read_only=true` です。操作を許可する機器だけ明示的に `false` を指定してください。
3. `list_devices` で登録を確認し、返された整数の `node_id` を `get_device` に渡してエンドポイントと状態を確認します。登録枠に空きがない場合は、元のプラットフォームで現在のファブリック一覧を確認してください。複数のコントローラが同じ Test という名前で表示されることがあります。名前や順番だけで判断して削除しないでください。

初めてペアリングする場合、LAN で検出できる機器には QR コードの内容か手動コードを使用できます。Wi-Fi の設定が必要な場合は `wifi_ssid` と `wifi_password`、Thread への初回参加には `thread_dataset_hex` を指定します。認証情報、ペアリングコード、ツールの生の出力をチャットや公開リポジトリに貼り付けないでください。

**Home Assistant での確認**

コントローラごとに別のファブリックを管理するため、同じ機器でもノード ID が異なる場合があります。MCP では本機の `list_devices` が返す `node_id` を使います。[照明の操作例](#自然言語で照明を操作する)を試した後、Home Assistant のデバイスページでスイッチの状態とアクティビティを確認できます。コマンドは Home Assistant を経由せず、本機から機器へ直接届きます。

## MCP ツール

| ツール | 用途 |
| --- | --- |
| `matter_status` | コントローラの動作状況、証明書の情報、ローカルノードを確認します。 |
| `list_operational_devices` | 運用中のサービスを検出します。同じ機器でもファブリックごとに表示される場合があります。 |
| `list_commissionable_devices` | ペアリングを受け付けているデバイスを探します。 |
| `commission_device` | 手動コードまたは QR データでペアリングします。既定では読み取り専用です。 |
| `list_devices` | ペアリング済みの機器と現在の状態を一覧表示します。 |
| `get_device` | 1 台のエンドポイント、測定値、権限を読み取ります。 |
| `inspect_capabilities` | エンドポイントやクラスターを指定して属性と対応コマンドを調べます。 |
| `network_diagnostics` | ネットワークと登録枠を確認します。`include_controllers=true` でベンダー別の件数も取得できます。 |
| `preview_target` | 操作対象と制限事項を、コマンドを送信せずに確認します。 |
| `watch_device` | 現在のセッションでデバイスの購読を開始します。 |
| `get_events` | `after` と任意の `watch_id` を使い、直近 256 件のイベントをページ単位で取得します。 |
| `get_watch_overview` | このセッションで購読中の機器の件数、容量、上限到達までの予測時間をまとめます。 |
| `get_watch_health` | 報告数、値の変化、通信状態の遷移、アクティビティ、保持件数を確認します。 |
| `get_watch_timeline` | `watch_id` と `through` を指定し、1 ページあたり最大 512 件の履歴を読み取ります。 |
| `compare_ha_history` | 選んだ測定項目と `--ha-history-reference` で変換した HA の履歴を比較します。 |
| `stop_watch` | 現在のセッションの購読だけを停止します。 |
| `start_stability_test` | 1 台または `all_devices=true` で全台を対象に、回数を指定して読み取りテストを開始します。 |
| `get_stability_report` | ID を指定して履歴を取得するか、最新の結果を取得します。`details=true` で各回の詳細を含めます。 |
| `stop_stability_test` | このセッションが開始したテストを停止し、途中までの結果を保存します。 |
| `capture_device_profile` | ファイルに保存できる形式で機能一覧を取得します。 |
| `save_device_baseline` | 比較用の基準を機器ごとに最大 6 件まで保存します。 |
| `list_device_baselines` | 機器ごとに保存済みの基準の概要を一覧表示します。 |
| `compare_device_baseline` | 新たに読み取った結果を指定した基準または最新の基準と比較します。 |
| `compare_ha_snapshot` | `--ha-reference` の出力と最新の Matter の読み取り結果を比較します。 |
| `audit_device` | 読み取り専用の確認を 1～10 回実行します。 |
| `run_light_test` | 照明を実際に操作し、元の状態への復帰と結果の確認を試みます。`confirm=true` が必要です。 |
| `set_on_off` | オン、オフ、または現在の状態からの切り替えを行います。 |
| `set_level` | レベルを 0～254、遷移時間を 0.1 秒単位で指定します。 |
| `set_color` | 色相と彩度、またはミレッド単位の色温度を設定します。 |
| `set_cover` | カーテンなどの開閉、停止、開度の指定を行います。 |
| `set_fan` | ファンの出力をパーセントで設定し、結果を読み取ります。 |
| `set_thermostat` | 機器が示す範囲内で在室時の暖房または冷房の設定温度（°C）を指定します。 |
| `read_attribute` | パスを指定して属性を読み取ります。 |
| `invoke_command` | クラスターのコマンドを実行します。管理操作には追加確認が必要です。 |
| `open_commissioning_window` | 180～900 秒間ペアリングを許可します。1.0 以降は `confirm=true` が必須です。結果には機密の設定コードが含まれます。 |
| `forget_device` | `confirm=true` で本機の登録情報だけを削除します。機器側にはファブリックが残る場合があります。 |

## 開発とセキュリティ

- ファブリックの鍵とノード情報は `~/Library/Application Support/SwiftMCPMatter` に保存されます。このディレクトリを公開したり、バージョン管理に含めたり、安易に削除したりしないでください。
- コントローラはテスト用のベンダー ID を使います。デバイス証明の検証は標準で厳格に行います。市販機器の初回登録前に `python3 Scripts/refresh-trust.py` で [CSA の本番 DCL](https://on.dcl.csa-iot.org/dcl/pki/root-certificates) から PAA 証明書と CD 署名用証明書を取得し、コントローラを再起動します。信頼できる試験機だけに限り、アプリから 1 回限りの例外を設定できます。例外は `unverified_test_device` と記録されます。
- 登録済み機器の権限は引き継がれます。新規登録時は読み取り専用です。操作対象が複数あるときは `endpoint` を指定します。汎用コマンドの `command_fields` はフィールド番号を 10 進数で表した JSON オブジェクトの文字列です。バイト列には `base64:` を付けます。
- `acknowledged` は機器からの応答、`verified` は読み取り結果の一致を示します。カーテンなどはまだ動作中の場合があります。照明テストでは `passed` の前に `restored` を確認してください。手順の途中や再読み取り時に想定外の変化を検知すると書き込みを中止します。停電、強制終了、通信断によっては復帰できない場合があります。
- ドアロック、ネットワーク、アクセス権、認証情報を扱う汎用コマンドには `confirm=true` が必要です。クライアントが自動的に指定することもできるため、重要な操作には別途、人による確認を設定してください。
- メモリには機器ごとに直近 16,384 件まで保持します。`get_events` が `gap=true` を返したら、同じ `watch_id` とカーソルで `get_watch_timeline` を試します。それでも欠落がある場合は欠落として記録し、現在の状態を読み直してください。再接続後は購読に参加し直し、購読 ID が変わったらカーソルを初期化します。

## ライセンス

[MIT](LICENSE)
