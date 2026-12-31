import SwiftUI

struct OperationsView: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    @ViewState private var filter = 0
    @ViewState private var search = ""

    private func title(_ node: UInt64?) -> String {
        guard let node else { return "—" }
        return model.records.first { $0.id == node }.map { model.title($0, in: ui) } ?? ui.unknownDevice
    }

    private var visible: [MCPOperation] {
        model.operations.filter { item in
            guard filter != 1 || item.isWrite, filter != 2 || item.result != .returned else { return false }
            return search.isEmpty || item.tool.localizedCaseInsensitiveContains(search)
                || title(item.node).localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        // Keep the split view's minimum size independent of the list's intrinsic height.
        GeometryReader { bounds in
            content.frame(width: bounds.size.width, height: bounds.size.height, alignment: .topLeading)
        }
    }

    private var content: some View {
        let items = visible
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(ui.operations).font(.largeTitle.bold())
                Spacer()
                Button(ui.exportCalls(items.count), systemImage: "square.and.arrow.up") {
                    do { model.export(name: "matter-mcp-operations.json", text: try MatterJSON.stringify(items.map(\.json))) }
                    catch { model.alert = DeskMessage(error) }
                }.disabled(items.isEmpty)
            }
            Text(ui.operationHelp(MCPOperationLog.capacity))
                .foregroundStyle(.secondary).lineLimit(3).layoutPriority(1)
            HStack {
                Picker(ui.filter, selection: $filter) {
                    Text(ui.all).tag(0)
                    Text(ui.writes).tag(1)
                    Text(ui.issues).tag(2)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
                TextField(ui.operationSearch, text: $search).textFieldStyle(.roundedBorder).frame(maxWidth: 265)
                Spacer()
            }
            VStack(spacing: 0) {
                row(nil).font(.callout.weight(.medium)).foregroundStyle(.secondary)
                Divider()
                if items.isEmpty {
                    ContentUnavailableView(model.operations.isEmpty ? ui.waitingForMCP : ui.noCalls,
                                           systemImage: "list.bullet.rectangle")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(items) { item in
                                row(item).accessibilityElement(children: .combine)
                                Divider().padding(.horizontal, 14)
                            }
                        }
                    }.id(filter)
                }
            }.frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                .background(.background, in: RoundedRectangle(cornerRadius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Label(ui.operationPrivacy, systemImage: "lock")
                .foregroundStyle(.secondary).font(.callout)
        }.padding(24)
    }

    private func row(_ item: MCPOperation?) -> some View {
        HStack(spacing: 9) {
            Text(item.map { ui.date($0.date) } ?? ui.time)
                .monospacedDigit().frame(width: 92, alignment: .leading)
                .help(item.map { ui.date($0.date, date: .abbreviated) } ?? ui.completedAt)
            Group {
                if let item {
                    Text(item.tool).font(.system(.callout, design: .monospaced))
                        .foregroundStyle(item.isWrite ? Color.orange : .primary).help(item.tool)
                } else { Text(ui.tool) }
            }.frame(minWidth: 100, maxWidth: .infinity, alignment: .leading)
            Text(item.map { title($0.node) } ?? ui.device)
                .frame(minWidth: 64, idealWidth: 105, maxWidth: 148, alignment: .leading)
                .help(item.map { title($0.node) } ?? ui.localDevices)
            Text(item.map { ui.operationResult($0.result) } ?? ui.result)
                .foregroundStyle(item == nil || item?.result == .returned ? Color.secondary : .orange)
                .frame(width: 76, alignment: .leading)
            Text(item.map { "\($0.elapsedMS) ms" } ?? ui.elapsed)
                .monospacedDigit().frame(width: 68, alignment: .trailing)
        }.lineLimit(1).minimumScaleFactor(0.88).padding(.horizontal, 14).padding(.vertical, 9)
    }
}
