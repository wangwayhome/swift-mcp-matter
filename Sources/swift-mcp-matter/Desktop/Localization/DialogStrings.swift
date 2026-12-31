extension DeskLanguage {
    // MARK: - DeskModel

    func deviceFallback(_ id: UInt64) -> String {
        text("Device #\(id)",
             "设备 #\(id)",
             "デバイス #\(id)")
    }

    func restoreWarning(_ name: String) -> String {
        text("Couldn’t confirm that “\(name)” returned to its original state. Check the light immediately.",
             "无法确认「\(name)」已恢复，请立即检查灯具的实际状态。",
             "「\(name)」の復元を確認できません。すぐに照明の状態を確認してください。")
    }

    var groupLocation: String {
        text("Choose Where to Save the Multi-Device Archive",
             "选择多设备归档的保存位置",
             "複数デバイスのアーカイブの保存先を選択")
    }

    var groupLocationHelp: String {
        text("A private subfolder will be created. The archive contains real times and readings. Choose a local folder that isn’t shared.",
             "将新建一个私有子目录。归档含实际时间和读数，请选择本机非共享位置。",
             "非公開のサブフォルダを作成します。実際の時刻と測定値が含まれるため、この Mac の共有されていない場所を選択してください。")
    }

    var startArchive: String { text("Start Recording", "开始归档", "記録を開始") }

    var subscriptionChanged: String {
        text("Subscriptions have changed. Select the devices again.",
             "所选设备的订阅已变化，请重新选择",
             "購読状態が変わりました。デバイスを選び直してください。")
    }

    var subscriptionEnded: String {
        text("The subscription ended. Select a device again.",
             "订阅已结束，请重新选择设备",
             "購読が終了しました。デバイスを選び直してください。")
    }

    var readbackMismatch: String {
        text("The device acknowledged the command, but the readback differs from the target. Check its current state.",
             "设备已应答，当前回读与目标不同。请检查最新状态。",
             "デバイスは応答しましたが、読み取った値が目標と異なります。最新の状態を確認してください。")
    }

    // MARK: - ArchiveRecording
    var recordingDestination: String { text("Save Subscription Archive", "保存订阅归档", "購読データを保存") }

    var recordingDestinationHelp: String {
        text("Retained entries will be saved first, followed by new changes. The file includes real times and readings. Choose a new file in a private folder on this Mac.",
             "将先保存当前保留的记录，再追加新变化。文件含实际时间和读数，请选择本机私有目录中的新文件。",
             "保持中の記録を保存してから新しい変化を追記します。実際の時刻と測定値が含まれるため、この Mac の非公開フォルダに新しいファイルを指定してください。")
    }

    // MARK: - ReplayWorkspace

    var chooseReplayJSON: String {
        text("Open Matter Desk Replay JSON",
             "打开 Matter Desk 订阅回放 JSON",
             "Matter Desk の再生用 JSON を開く")
    }

    var localFile: String { text("Local file", "本地文件", "ローカルファイル") }

    var chooseRecording: String {
        text("Open Matter Desk Archive",
             "打开 Matter Desk 连续归档",
             "Matter Desk のアーカイブを開く")
    }

    var changedSource: String {
        text("Archive source changed. Reopen the file or verify the folder.",
             "归档来源已更换，请重新打开文件或核对目录",
             "記録元が変わりました。ファイルを開き直すかフォルダを再確認してください。")
    }

    var changedArchive: String {
        text("The archive changed or became shorter. Reopen the file.",
             "归档已更改或缩短，请重新打开文件",
             "アーカイブの内容または長さが変わりました。ファイルを開き直してください。")
    }

    var chooseHistoryCSV: String {
        text("Choose a CSV downloaded from HA History",
             "选择 HA 历史页下载的 CSV",
             "HA の履歴からダウンロードした CSV を選択")
    }

    var duplicateEntity: String {
        text("This entity is already linked to another measurement. Remove that link first.",
             "此实体已用于另一测量项，请先移除原对应关系。",
             "このエンティティは別の測定項目に使用中です。先に元の対応付けを削除してください。")
    }

    func selectionLimit(_ limit: Int) -> String {
        text("A combined report can contain up to \(limit) measurements.",
             "联合报告最多保留 \(limit) 个测量项。",
             "統合レポートに追加できる測定項目は最大 \(limit) 件です。")
    }

    // MARK: - ArchiveCenter

    var duplicateGroup: String {
        text("A recording is in progress or a device was selected twice.",
             "有正在进行的多设备归档，或选择了重复设备",
             "複数デバイスの記録が進行中か、同じデバイスが重複しています。")
    }

    var recordingFailed: String {
        text("Couldn’t finish recording. Check permissions and free space.",
             "未能完成归档，请检查本机权限和空间",
             "記録を完了できませんでした。アクセス権と空き容量を確認してください。")
    }

    var fileAccessFailed: String {
        text("Can’t access the selected files. Check that they’re complete and available locally.",
             "无法访问所选文件，请确认文件完整且在本机可用",
             "選択したファイルにアクセスできません。ファイルが完全で、この Mac から利用できることを確認してください。")
    }
}
