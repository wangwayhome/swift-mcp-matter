import SwiftUI

struct ControllerPanel: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    let id: UInt64
    @ViewState private var inventory: ControllerInventory?
    @ViewState private var loading = false
    @ViewState private var problem: DeskMessage?
    @ViewState private var date: Date?

    private func load() async {
        loading = true
        defer { loading = false }
        problem = nil
        do {
            inventory = try await model.controller.controllerInventory(id)
            date = Date()
        } catch {
            problem = DeskMessage(error)
            date = nil
            inventory = nil
        }
    }

    var body: some View {
        Panel {
            HStack {
                Text(ui.controllerVendors).font(.headline)
                if let date { Text(ui.date(date)).foregroundStyle(.secondary) }
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                Button(inventory == nil ? ui.checkControllers : ui.recheck) { Task { await load() } }
                    .disabled(loading || !model.reachable(id))
            }
            Text(ui.controllerHelp)
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let problem { Text(problem.render(ui)).foregroundStyle(.orange) }
            if let inventory {
                Text(ui.slotsUsed(inventory.used, inventory.capacity, inventory.free)).monospacedDigit()
            }
            ForEach(inventory?.groups ?? []) { row in
                Divider()
                HStack {
                    Text(row.name).fontWeight(.medium)
                    Text(String(format: "0x%04X", row.vendor)).font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if row.includesLocal {
                        Label(ui.includesLocal, systemImage: "desktopcomputer").foregroundStyle(Color.accentColor)
                    }
                    Text(ui.itemCount(row.count)).monospacedDigit()
                }
            }
            if let inventory, let used = model.devices[id]?.endpoints.first?.readings["commissioned_fabrics"]?.number,
               inventory.used != Int(used) {
                Text(ui.inconsistentSlots).foregroundStyle(.orange)
            }
        }
    }
}
