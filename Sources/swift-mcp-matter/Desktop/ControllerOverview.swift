import SwiftUI

/// Requested explicitly from the overview. No background enumeration of other administrators.
struct ControllerOverview: View {
    @ObservedObject var model: DeskModel
    @Environment(\.dismiss) private var dismiss
    @ViewState private var request = 0
    @ViewState private var checked: [UInt64: ControllerCheck] = [:]
    @ViewState private var finished: Date?
    @ViewState private var onlyFull = false

    private struct Request: Equatable {
        let ids: [UInt64]
        let generation: Int
    }

    private var key: Request { Request(ids: model.records.map(\.id), generation: request) }
    private var rows: [ControllerInventory?] { model.records.map { checked[$0.nodeID]?.inventory } }
    private var verified: [ControllerInventory] { rows.compactMap { $0 } }
    private var full: Int { verified.filter { $0.free == 0 }.count }

    private func load(_ selection: Request) async {
        checked = [:]
        finished = nil
        let controller = model.controller
        let ids = selection.ids
        var results: [UInt64: ControllerCheck] = [:]
        for start in stride(from: 0, to: ids.count, by: 3) {
            guard !Task.isCancelled, selection == key else { return }
            let batch = Array(ids[start..<min(start + 3, ids.count)])
            let values = await ControllerCheck.batch(batch) { node in
                try await controller.controllerInventory(node)
            }
            guard !Task.isCancelled, selection == key else { return }
            results.merge(values) { _, new in new }
            checked = results
        }
        guard !Task.isCancelled, selection == key else { return }
        if full == 0 { onlyFull = false }
        finished = Date()
    }

    var body: some View {
        let selection = key
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("控制器总览").font(.title.bold())
                Spacer()
                if let finished {
                    Text(finished.formatted(date: .omitted, time: .standard)).foregroundStyle(.secondary)
                } else { ProgressView().controlSize(.small) }
                Button("重新核对", systemImage: "arrow.clockwise") { request += 1 }.disabled(finished == nil)
            }
            Text("按厂商编号统计设备上的授权。一个平台可能占多个名额，同名 Test 也可能属于不同平台。")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 15) {
                Label("已核实 \(verified.count) / \(model.records.count)", systemImage: "checkmark.circle")
                Text("\(full) 台已满").foregroundStyle(full == 0 ? Color.secondary : .orange)
                Text("\(verified.count - full) 台有空位").foregroundStyle(.secondary)
                if finished != nil && verified.count < model.records.count {
                    Text("\(model.records.count - verified.count) 台未核实").foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("仅看已满", isOn: $onlyFull).toggleStyle(.checkbox).disabled(finished == nil || full == 0)
            }.monospacedDigit()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(model.records.enumerated()), id: \.element.id) { index, record in
                        let data = checked[record.nodeID]?.inventory
                        if !onlyFull || data?.free == 0 {
                            deviceRow(record, index: index, entry: data)
                            Divider()
                        }
                    }
                }
            }
            .background(.background, in: RoundedRectangle(cornerRadius: 12))
            HStack {
                Button("导出全部摘要…") {
                    guard let finished else { return }
                    model.export(name: "matter-controllers.md", text: ControllerInventory.markdown(rows, at: finished))
                }.disabled(finished == nil || rows.isEmpty)
                Text("按序号导出，省略设备名称、地址和标识。").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 766, height: 566)
        .task(id: selection) { await load(selection) }
    }

    @ViewBuilder private func deviceRow(_ record: DeviceRecord, index: Int, entry: ControllerInventory?) -> some View {
        HStack(spacing: 12) {
            Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 15)
            DeviceGlyph(device: model.devices[record.id], size: 36)
            VStack(alignment: .leading, spacing: 6) {
                Text(model.title(record)).fontWeight(.semibold).lineLimit(1)
                if let entry {
                    Text(entry.summary).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let problem = checked[record.nodeID]?.problem {
                    Text("未核实 · \(problem)").font(.callout).foregroundStyle(.orange)
                        .lineLimit(2).help(problem)
                } else if finished != nil {
                    Text("未核实 · 未收到该设备的结果").font(.callout).foregroundStyle(.orange)
                } else {
                    Text("正在核对…").font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            if let entry {
                VStack(alignment: .trailing, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("\(entry.used) / \(entry.capacity)").monospacedDigit()
                        Text(entry.free == 0 ? "已满" : "剩 \(entry.free)")
                            .foregroundStyle(entry.free == 0 ? Color.orange : Color.secondary)
                    }
                    ProgressView(value: Double(entry.used), total: Double(entry.capacity))
                        .tint(entry.free == 0 ? Color.orange : Color.accentColor).frame(width: 104)
                }.accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
    }
}
