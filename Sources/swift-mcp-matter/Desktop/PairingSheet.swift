import SwiftUI
import CoreImage

struct PairingSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ViewState private var name = ""
    @ViewState private var code = ""
    @ViewState private var testMode = false
    @ViewState private var readOnly = true
    @ViewState private var working = false
    @ViewState private var message: String?
    let didPair: (UInt64) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("添加 Matter 设备", systemImage: "plus.viewfinder").font(.title2.bold())
            Text("在原控制器中共享已联网的设备，生成临时配对码。原有平台可以继续使用。")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, verticalSpacing: 12) {
                GridRow {
                    Text("设备名称")
                    TextField("本机备注，可留空", text: $name)
                }
                GridRow {
                    Text("配对码")
                    SecureField("手动配对码或 MT: 内容", text: $code)
                        .accessibilityLabel("Matter 配对码")
                }
            }.textFieldStyle(.roundedBorder)
            Button("从二维码图片读取…", systemImage: "qrcode.viewfinder") { loadImage() }
            Divider()
            Toggle("只读设备，禁止控制和再次共享", isOn: $readOnly)
            if !readOnly {
                Text("桌面可控制，MCP 默认允许日常控制。配对后可在「设备设置」单独调整。")
                    .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            Toggle("仅本次允许未通过认证的实验设备", isOn: $testMode)
            if testMode {
                Text("设备身份可能未获验证。仅限自己确认过的可信测试样机。")
                    .foregroundStyle(.orange).font(.callout)
            }
            if let message {
                Text(message).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if working { ProgressView().controlSize(.small); Text("正在配对…") }
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("开始配对") { pair() }.keyboardShortcut(.defaultAction)
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(24).frame(width: 470).disabled(working).interactiveDismissDisabled(working)
    }

    private func loadImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let input = CIImage(contentsOf: url),
              let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil),
              let code = (detector.features(in: input) as? [CIQRCodeFeature])?.compactMap(\.messageString).first(where: { $0.hasPrefix("MT:") }) else {
            message = "未识别到 Matter 二维码"
            return
        }
        self.code = code
        message = nil
    }

    private func pair() {
        let payload = code
        let test = testMode
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        working = true
        message = nil
        code = ""
        testMode = false
        Task {
            defer { working = false }
            do {
                let response = try await MatterController.shared.commission(
                    payload: payload, name: label.isEmpty ? nil : label, wifiSSID: nil,
                    wifiPassword: nil, threadDatasetHex: nil, allowTestDevice: test, readOnly: readOnly)
                struct Result: Decodable { let node_id: UInt64 }
                let info = try JSONDecoder().decode(Result.self, from: Data(response.utf8))
                didPair(info.node_id)
                dismiss()
            } catch {
                if case MatterError.invalidPayload = error {
                    message = error.localizedDescription
                } else {
                    message = error.localizedDescription + " 如遇超时或配对失败，请先到原平台核对实时结构和剩余名额，再生成新码重试。"
                }
            }
        }
    }
}
