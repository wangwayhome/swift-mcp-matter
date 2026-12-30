import SwiftUI

struct OperationsView: View {
    @ObservedObject var model: DeskModel
    @ViewState private var filter = 0
    @ViewState private var search = ""

    private func title(_ node: UInt64?) -> String {
        guard let node else { return "—" }
        return model.records.first { $0.id == node }.map(model.title) ?? "未登记设备"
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
                Text("MCP 调用记录").font(.largeTitle.bold())
                Spacer()
                Button("导出 \(items.count) 条…", systemImage: "square.and.arrow.up") {
                    do { model.export(name: "matter-mcp-operations.json", text: try MatterJSON.stringify(items.map(\.json))) }
                    catch { model.alert = error.localizedDescription }
                }.disabled(items.isEmpty)
            }
            Text("仅保留本次运行最近 \(MCPOperationLog.capacity) 条已结束的 MCP 调用。返回成功不代表设备动作完成，验收请查看回读结果。")
                .foregroundStyle(.secondary).lineLimit(3).layoutPriority(1)
            HStack {
                Picker("筛选", selection: $filter) {
                    Text("全部").tag(0)
                    Text("设备写入").tag(1)
                    Text("异常").tag(2)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
                TextField("搜索工具或设备", text: $search).textFieldStyle(.roundedBorder).frame(maxWidth: 265)
                Spacer()
            }
            VStack(spacing: 0) {
                row(nil).font(.callout.weight(.medium)).foregroundStyle(.secondary)
                Divider()
                if items.isEmpty {
                    ContentUnavailableView(model.operations.isEmpty ? "等待 MCP 客户端调用" : "没有符合条件的记录",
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
            Label("不记录参数、返回内容或错误原文。导出仅含时间、工具、结果分类和耗时。", systemImage: "lock")
                .foregroundStyle(.secondary).font(.callout)
        }.padding(24)
    }

    private func row(_ item: MCPOperation?) -> some View {
        HStack(spacing: 12) {
            Text(item?.date.formatted(date: .omitted, time: .standard) ?? "时间")
                .monospacedDigit().frame(width: 78, alignment: .leading)
                .help(item?.date.formatted(date: .abbreviated, time: .standard) ?? "完成时间")
            Group {
                if let item {
                    Text(item.tool).font(.system(.callout, design: .monospaced))
                        .foregroundStyle(item.isWrite ? Color.orange : .primary).help(item.tool)
                } else { Text("工具") }
            }.frame(minWidth: 142, maxWidth: .infinity, alignment: .leading)
            Text(item.map { title($0.node) } ?? "设备")
                .frame(minWidth: 78, idealWidth: 146, maxWidth: 156, alignment: .leading)
                .help(item.map { title($0.node) } ?? "本机设备")
            Text(item?.result.title ?? "结果")
                .foregroundStyle(item == nil || item?.result == .returned ? Color.secondary : .orange)
                .frame(width: 62, alignment: .leading)
            Text(item.map { "\($0.elapsedMS) ms" } ?? "耗时")
                .monospacedDigit().frame(width: 75, alignment: .trailing)
        }.lineLimit(1).padding(.horizontal, 16).padding(.vertical, 9)
    }
}
