import SwiftUI

struct ControllerPanel: View {
    @ObservedObject var model: DeskModel
    let id: UInt64
    @ViewState private var inventory: ControllerInventory?
    @ViewState private var loading = false
    @ViewState private var problem: String?
    @ViewState private var date: Date?

    private func load() async {
        loading = true
        defer { loading = false }
        problem = nil
        do {
            inventory = try await model.controller.controllerInventory(id)
            date = Date()
        } catch {
            problem = error.localizedDescription
            date = nil
            inventory = nil
        }
    }

    var body: some View {
        Panel {
            HStack {
                Text("控制器归属").font(.headline)
                if let date { Text(date.formatted(date: .omitted, time: .standard)).foregroundStyle(.secondary) }
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                Button(inventory == nil ? "核对控制器" : "重新核对") { Task { await load() } }
                    .disabled(loading || !model.reachable(id))
            }
            Text("按设备返回的厂商编号统计授权。一个平台可能占用多个名额，同名 Test 不一定属于同一个平台。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let problem { Text(problem).foregroundStyle(.orange) }
            if let inventory {
                Text("已用 \(inventory.used) / \(inventory.capacity)　剩余 \(inventory.free) 个名额").monospacedDigit()
            }
            ForEach(inventory?.groups ?? []) { row in
                Divider()
                HStack {
                    Text(row.name).fontWeight(.medium)
                    Text(String(format: "0x%04X", row.vendor)).font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if row.includesLocal {
                        Label("含本机 1 项", systemImage: "desktopcomputer").foregroundStyle(Color.accentColor)
                    }
                    Text("\(row.count) 项").monospacedDigit()
                }
            }
            if let inventory, let used = model.devices[id]?.endpoints.first?.readings["commissioned_fabrics"]?.number,
               inventory.used != Int(used) {
                Text("列表与上次读取的占用数不一致，请刷新设备后再核对。").foregroundStyle(.orange)
            }
        }
    }
}
