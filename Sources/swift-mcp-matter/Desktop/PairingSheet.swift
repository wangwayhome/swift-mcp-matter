import SwiftUI
import CoreImage

struct PairingSheet: View {
    @Environment(\.deskLanguage) private var ui
    @Environment(\.dismiss) private var dismiss
    @ViewState private var name = ""
    @ViewState private var code = ""
    @ViewState private var testMode = false
    @ViewState private var readOnly = true
    @ViewState private var working = false
    @ViewState private var message: DeskMessage?
    let didPair: (UInt64) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(ui.pairDevice, systemImage: "plus.viewfinder").font(.title2.bold())
            Text(ui.pairInstructions)
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, verticalSpacing: 12) {
                GridRow {
                    Text(ui.deviceName)
                    TextField(ui.namePlaceholder, text: $name)
                }
                GridRow {
                    Text(ui.pairingCode)
                    SecureField(ui.payloadPlaceholder, text: $code)
                        .accessibilityLabel(ui.pairingCodeLabel)
                }
            }.textFieldStyle(.roundedBorder)
            Button(ui.readQR, systemImage: "qrcode.viewfinder") { loadImage() }
            Divider()
            Toggle(ui.pairReadOnly, isOn: $readOnly)
            if !readOnly {
                Text(ui.writableHelp)
                    .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            Toggle(ui.allowTest, isOn: $testMode)
            if testMode {
                Text(ui.testWarning)
                    .foregroundStyle(.orange).font(.callout)
            }
            if let message {
                Text(message.render(ui)).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if working { ProgressView().controlSize(.small); Text(ui.pairing) }
                Spacer()
                Button(ui.cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(ui.pair) { pair() }.keyboardShortcut(.defaultAction)
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(24).frame(width: 506).disabled(working).interactiveDismissDisabled(working)
    }

    private func loadImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let input = CIImage(contentsOf: url),
              let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil),
              let code = (detector.features(in: input) as? [CIQRCodeFeature])?.compactMap(\.messageString).first(where: { $0.hasPrefix("MT:") }) else {
            message = DeskMessage { $0.missingQR }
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
                    message = DeskMessage(error)
                } else {
                    let cause = DeskMessage(error)
                    message = DeskMessage { cause.render($0) + $0.retryPair }
                }
            }
        }
    }
}
