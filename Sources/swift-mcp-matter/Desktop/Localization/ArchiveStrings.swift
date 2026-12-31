extension DeskLanguage {
    // MARK: - ArchiveCenterView

    func recordingCount(_ count: Int) -> String {
        text("Recording \(number(count)) device\(count == 1 ? "" : "s")",
             "\(number(count)) 台归档中",
             "\(number(count)) 台を記録中")
    }

    var openDirectory: String { text("Open Folder…", "打开目录…", "フォルダを開く…") }
    var mergeArchives: String { text("Merge Archives…", "合并归档…", "アーカイブを結合…") }
    var groupReplay: String { text("Replay a Multi-Device Archive", "回放多设备归档", "複数デバイスのアーカイブを再生") }

    var groupReplayHelp: String {
        text("Open the folder containing session.json, then click Replay next to a device. Matter Desk checks all parts and preserves connection states and measurement baselines across files.",
             "打开含 session.json 的目录，再点设备行的「回放」。会核对并读取该设备的所有分卷，保留跨卷的连接状态和测量基准。",
             "session.json を含むフォルダを開き、デバイスの行で「再生」をクリックします。すべての分割ファイルを検証し、ファイル間で接続状態と測定基準を引き継ぎます。")
    }

    var mergeTitle: String {
        text("Merge Overlapping Files from One Subscription",
             "合并同一次订阅的重叠文件",
             "同じ購読の重複ファイルを結合")
    }

    var mergeHelp: String {
        text("Choose 2–8 finalized, standalone .matterlog files. After verifying the overlap, save a new file. Files separated by a restart, missing entries or no overlap can’t be merged.",
             "选取 2–8 份已封存的独立 .matterlog 文件。核对重叠部分后另存新文件。重启前后、序号缺失或只有相邻记录都无法合并。",
             "記録が完了した単独の .matterlog ファイルを 2～8 個選択し、重複部分を確認して別名で保存します。再起動をまたぐ場合や、欠番がある場合、重複がない場合は結合できません。")
    }

    var openGroup: String { text("Open a Multi-Device Archive", "打开多设备归档", "複数デバイスのアーカイブを開く") }

    var openGroupHelp: String {
        text("Choose the folder containing session.json to verify the parts for each device.",
             "请选择含 session.json 的目录，将核对每台设备的分卷。",
             "session.json を含むフォルダを選択してください。デバイスごとに分割ファイルを確認します。")
    }

    var checkOverlap: String { text("Verify Overlapping Archives", "核对重叠归档", "アーカイブの重複を確認") }

    var checkOverlapHelp: String {
        text("Choose only files you know are from the same device and subscription. Archives omit device identifiers.",
             "请仅选择你能确认来自同一设备、同一次订阅的文件。归档不含设备标识。",
             "同じデバイスの同じ購読から記録したファイルだけを選択してください。アーカイブにはデバイスの識別子が含まれません。")
    }

    var verify: String { text("Verify", "核对", "確認") }
    var verificationResult: String { text("Verification Result", "核对结果", "確認結果") }
    var cancelMerge: String { text("Cancel Merge", "取消合并", "結合をキャンセル") }
    var saveMerge: String { text("Confirm Same Source & Save As…", "确认同源并另存…", "同じ記録元と確認して別名で保存…") }
    var saveMergedTitle: String { text("Save Merged Archive", "保存合并后的归档", "結合したアーカイブを保存") }

    var saveMergedHelp: String {
        text("The merged file contains actual times and readings. Save it as a new file in a private folder on this Mac.",
             "合并结果含实际时间和读数，请在本机私有目录中另存新文件。",
             "結合結果には実際の時刻と測定値が含まれます。この Mac の非公開フォルダに新しいファイルとして保存してください。")
    }

    func mergeSummary(_ files: Int, _ duplicates: Int, _ total: Int) -> String {
        text("\(files) files · \(number(duplicates)) duplicate\(duplicates == 1 ? "" : "s") verified · \(number(total)) merged \(total == 1 ? "entry" : "entries")",
             "\(files) 份文件 · 已核对 \(number(duplicates)) 条重复记录 · 合并后 \(number(total)) 条",
             "\(files) ファイル · 重複 \(number(duplicates)) 件を確認 · 結合後 \(number(total)) 件")
    }

    func missingRange(_ first: Int, _ last: Int, _ missing: Int) -> String {
        text("#\(first) – #\(last)  ·  \(number(missing)) earlier \(missing == 1 ? "entry" : "entries") missing",
             "#\(first) – #\(last)  ·  更早缺少 \(number(missing)) 条",
             "#\(first) – #\(last)  ·  それ以前の \(number(missing)) 件が欠落")
    }

    var mergeConfirmation: String {
        text("Times, sequence numbers and overlapping data agree. Confirm the files came from the same subscription. The merge saves a new file with actual readings and keeps all originals.",
             "时间、序号和重叠内容一致。请确认这些文件来自同一次订阅。合并会另存含实际读数的新文件，保留所有原件。",
             "時刻、連番、重複部分の内容が一致しています。同じ購読のファイルであることを確認してください。実測値を含む新しいファイルを保存し、元のファイルはすべて残します。")
    }

    var mergeClockWarning: String {
        text("The clock moved backward in a source file. The merged archive still can’t be compared with HA.",
             "原始归档有时钟倒退，合并后仍无法对照 HA。",
             "元の記録で時刻が逆行しているため、結合後も HA と比較できません。")
    }

    var groupRecording: String { text("Recording Multiple Devices", "多设备归档中", "複数デバイスを記録中") }
    var currentGroup: String { text("Current Archive", "本次归档", "今回のアーカイブ") }
    var checkFolder: String { text("Verify Folder", "核对目录", "フォルダを確認") }
    var stopAll: String { text("Stop All & Save", "全部停止并保存", "すべて停止して保存") }
    var dismiss: String { text("Dismiss", "收起", "閉じる") }

    func savedCount(_ count: Int) -> String {
        text("\(self.entries(count)) saved",
             "已保存 \(number(count)) 条",
             "\(number(count)) 件を保存済み")
    }

    func parts(_ count: Int) -> String {
        text("\(number(count)) part\(count == 1 ? "" : "s")",
             "\(number(count)) 卷",
             "\(number(count)) ファイル")
    }

    func estimatedEnd(_ time: String) -> String {
        text("Ends around \(time)",
             "预计结束 \(time)",
             "終了予定 \(time)")
    }

    func fileCount(_ entries: Int, _ parts: Int) -> String {
        text("\(self.entries(entries)) · \(parts) part\(parts == 1 ? "" : "s")",
             "\(number(entries)) 条 · \(parts) 卷",
             "\(number(entries)) 件 · \(parts) ファイル")
    }

    var play: String { text("Replay", "回放", "再生") }

    func playDevice(_ sample: Int) -> String {
        text("Replay device \(sample)",
             "回放设备 \(sample)",
             "デバイス \(sample) を再生")
    }

    var saving: String { text("Saving…", "保存中…", "保存中…") }

    func stopDevice(_ sample: Int) -> String {
        text("Stop recording device \(sample)",
             "停止设备 \(sample) 归档",
             "デバイス \(sample) の記録を停止")
    }

    var waitingForEntries: String { text("Waiting for entries…", "等待读取记录…", "記録を待っています…") }

    func changeCount(_ count: Int) -> String {
        text("\(number(count)) value change\(count == 1 ? "" : "s")",
             "值变化 \(number(count)) 次",
             "値の変化 \(number(count)) 回")
    }

    func missingEntries(_ count: Int) -> String {
        text("\(number(count)) earlier \(count == 1 ? "entry" : "entries") missing",
             "更早缺少 \(number(count)) 条",
             "それ以前の \(number(count)) 件が欠落")
    }

    var folderSnapshot: String { text("Folder Snapshot", "目录快照", "フォルダのスナップショット") }
    var exportGroupHTML: String { text("Multi-Device Activity (HTML)…", "多设备活动 HTML…", "複数デバイスの履歴（HTML）…") }
    var exportGroupJSON: String { text("Folder Summary (JSON)…", "目录摘要 JSON…", "フォルダの概要（JSON）…") }
    var hideSnapshot: String { text("Close Snapshot", "收起快照", "スナップショットを閉じる") }

    func groupCount(_ read: Int, _ total: Int, _ entries: Int) -> String {
        text("\(read) / \(number(total)) devices read · \(self.entries(entries))",
             "已读取 \(read) / \(number(total)) 台 · 共 \(number(entries)) 条",
             "\(number(total)) 台中 \(read) 台を読み取り · 合計 \(number(entries)) 件")
    }

    func groupStats(_ entries: Int, _ parts: Int, _ offline: Int) -> String {
        text("\(self.entries(entries)) · \(parts) part\(parts == 1 ? "" : "s") · \(offline) outage\(offline == 1 ? "" : "s")",
             "\(number(entries)) 条 · \(parts) 卷 · 离线 \(offline) 次",
             "\(number(entries)) 件 · \(parts) ファイル · オフライン \(offline) 回")
    }

    func playArchivedDevice(_ sample: Int) -> String {
        text("Replay archived device \(sample)",
             "回放归档设备 \(sample)",
             "デバイス \(sample) のアーカイブを再生")
    }

    var snapshotHelp: String {
        text("Device numbers reflect the list order at recording time. This snapshot shows the last check. Replay reads the files again.",
             "序号来自录制当时的设备列表。这里只显示核对时的快照，回放时会重新读取文件。",
             "番号は記録時のデバイス一覧の順序です。ここには確認時点の状態が表示され、再生時にファイルを再度読み込みます。")
    }

    var reveal: String { text("Show in Finder", "在访达中显示", "Finder に表示") }
    var groupSetup: String { text("Multi-Device Recording", "多设备连续归档", "複数デバイスの連続記録") }

    func selectedDevices(_ count: Int) -> String {
        text("\(number(count)) selected",
             "已选 \(number(count)) 台",
             "\(number(count)) 台を選択中")
    }

    var first16: String { text("First 16", "前 16 台", "先頭 16 台") }

    var emptyGroup: String {
        text("No devices yet. You can open an archive folder or verify existing files.",
             "当前没有设备。可打开本机归档目录或核对已有文件。",
             "デバイスがありません。保存済みのアーカイブフォルダを開くか、ファイルを確認できます。")
    }

    func availableEntries(_ count: Int) -> String {
        text("\(self.entries(count)) ready",
             "当前可保存 \(number(count)) 条",
             "保存できる記録 \(number(count)) 件")
    }

    func estimatedFiles(_ count: Int) -> String {
        text("·  About \(number(count)) part\(count == 1 ? "" : "s")",
             "·  预计 \(number(count)) 卷",
             "·  約 \(number(count)) ファイル")
    }

    var initialArchive: String { text("First batch for selected devices", "已选设备的首轮记录", "選択したデバイスの初回保存分") }

    func overwrittenEntries(_ count: Int) -> String {
        text("\(number(count)) overwritten",
             "已覆盖 \(number(count)) 条",
             "上書き済み \(number(count)) 件")
    }

    var unsubscribed: String { text("Not subscribed", "未订阅", "未購読") }
    var duration: String { text("Duration", "时长", "記録時間") }
    var snapshotOnly: String { text("Snapshot Only", "仅当前", "現在分のみ") }
    var fiveMinutes: String { text("5 minutes", "5 分钟", "5 分") }
    var oneHour: String { text("1 hour", "1 小时", "1 時間") }
    var sixHours: String { text("6 hours", "6 小时", "6 時間") }
    var twelveHours: String { text("12 hours", "12 小时", "12 時間") }
    var day: String { text("24 hours", "24 小时", "24 時間") }
    var twoDays: String { text("48 hours", "48 小时", "48 時間") }
    var threeDays: String { text("72 hours", "72 小时", "72 時間") }
    var perPart: String { text("Per file", "每卷", "ファイルごと") }
    var chooseLocation: String { text("Choose Folder…", "选择保存位置…", "保存先を選択…") }

    var oneBatchHelp: String {
        text("Save only what each device currently retains and finalize the files immediately.",
             "每台设备只保存当前保留的记录，完成后立即封存。",
             "各デバイスで現在保持している分だけを保存し、すぐに記録を終了します。")
    }

    var continuousGroupHelp: String {
        text("Save existing entries, then append every 15 seconds. Each device is limited to 262,144 entries or 64 MiB and can be stopped separately. Quitting stops recording. It won’t resume automatically.",
             "先保存现有记录，再每 15 秒追加。每台最多 262,144 条或 64 MiB。可单独停止。退出应用会结束归档，重启后不会自动续录。",
             "現在の記録を保存してから 15 秒ごとに追記します。1 台につき上限は 262,144 件または 64 MiB です。個別に停止できます。アプリを終了すると記録が停止し、再起動しても自動では再開されません。")
    }

    var archivePrivacy: String {
        text("Files contain real timestamps and readings. Choose a private local folder. Overwritten entries can’t be recovered from memory.",
             "文件含实际时间和读数，请选择本机私有目录。已覆盖的记录无法从内存补回。",
             "実際の時刻と測定値を含むため、この Mac の非公開フォルダを選んでください。上書きされた記録はメモリから復元できません。")
    }

    // MARK: - ArchivePanel
    var recording: String { text("Recording", "正在归档", "記録中") }
    var recordingResult: String { text("Recording Result", "归档结果", "記録結果") }
    var viewRecordingData: String { text("View Saved Entries", "查看已保存记录", "保存済みの記録を表示") }
    var stopRecording: String { text("Stop Recording", "停止归档", "記録を停止") }

    func savedRange(_ count: Int, _ first: Int, _ last: Int) -> String {
        text("\(self.entries(count)) saved · #\(first) – #\(last)",
             "已保存 \(number(count)) 条 · #\(first) – #\(last)",
             "\(number(count)) 件保存済み · #\(first) – #\(last)")
    }

    func overwrittenBeforeStart(_ count: Int) -> String {
        text("\(self.entries(count)) overwritten before recording began.",
             "启动归档前已有 \(number(count)) 条记录被覆盖。",
             "記録開始前に \(number(count)) 件が上書きされました。")
    }

    var loadingEntries: String {
        text("Reading retained subscription data…",
             "正在读取本次订阅的保留记录…",
             "購読中の保持データを読み込み中…")
    }

    var continuousRecording: String { text("Continuous Recording", "连续归档", "連続記録") }
    var startRecording: String { text("Start Recording…", "开始归档…", "記録を開始…") }

    var recordingHelp: String {
        text("Save retained entries, then append every 15 seconds. The file includes real times and readings. Recording stops if you pause this subscription, quit the app or reach the limit.",
             "先保存当前保留段，再每 15 秒追加新记录。文件含实际时间与读数。暂停该设备订阅、退出应用或达到上限时结束。",
             "保持中の記録を保存してから 15 秒ごとに追記します。実際の時刻と測定値が含まれます。購読の一時停止、アプリの終了、または上限に達した時点で記録を終了します。")
    }

    var unsealed: String {
        text("The file may still be open or recording may have been interrupted. Only complete batches are shown.",
             "文件可能仍在写入或已中断。只显示已写完的批次。",
             "書き込み中、または中断されたファイルです。書き込みが完了した分だけ表示します。")
    }

    func skippedBytes(_ bytes: Int) -> String {
        text(" Skipped \(number(bytes)) trailing byte\(bytes == 1 ? "" : "s").",
             "已跳过末尾 \(number(bytes)) 字节。",
             "末尾の \(number(bytes)) バイトをスキップしました。")
    }

    func archiveRange(_ count: Int, _ first: Int, _ last: Int) -> String {
        text("Archive · \(self.entries(count)) · #\(first) – #\(last)",
             "归档共 \(number(count)) 条 · #\(first) – #\(last)",
             "記録全体 \(number(count)) 件 · #\(first) – #\(last)")
    }

    var noEnd: String { text("No end marker", "尚无结束标记", "終了マーカーなし") }

    func singlePart(_ index: Int) -> String {
        text("Only part \(index) is open. To replay across files, open the parent archive folder in Archives.",
             "当前只打开了第 \(index) 卷。在「归档中心」打开上层归档目录可跨卷回放。",
             "現在は分割ファイル \(index) のみを開いています。連続して再生するには「アーカイブ」で親フォルダを開いてください。")
    }

    func currentRange(_ first: Int, _ last: Int, _ begin: String, _ finish: String) -> String {
        text("Showing #\(first) – #\(last)  ·  \(begin) – \(finish)",
             "当前片段 #\(first) – #\(last)  ·  \(begin) – \(finish)",
             "表示範囲 #\(first) – #\(last)  ·  \(begin) – \(finish)")
    }

    var earliest: String { text("First", "最早", "先頭") }
    var previousPage: String { text("Previous", "上一段", "前へ") }
    var nextPage: String { text("Next", "下一段", "次へ") }
    var latest: String { text("Latest", "最近", "最新") }
    var sequence: String { text("Start number", "起始序号", "開始番号") }
    var locate: String { text("Go", "定位", "移動") }

    func rangeHelp(_ limit: Int) -> String {
        text("Charts and events show up to \(number(limit)) entries at a time. HA comparisons and activity reports use the entire archive.",
             "曲线和事件列表每次显示最多 \(number(limit)) 条。HA 对照和活动报告使用整份归档。",
             "グラフとイベントは一度に最大 \(number(limit)) 件を表示します。HA との比較と履歴レポートにはアーカイブ全体を使用します。")
    }
}
