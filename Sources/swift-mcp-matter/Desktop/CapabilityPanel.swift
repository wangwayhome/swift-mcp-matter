import SwiftUI

struct CapabilityPanel: View {
    @ObservedObject var model: DeskModel
    let id: UInt64
    @ViewState private var query = ""
    @ViewState private var loading = false
    @ViewState private var endpoint: UInt16?

    private var items: [Capability] { model.capabilities[id] ?? [] }
    private var filtered: [Capability] {
        items.filter { item in
            guard endpoint == nil || endpoint == item.endpoint else { return false }
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if term.isEmpty { return true }
            if item.name.localizedCaseInsensitiveContains(term) ||
                String(item.cluster) == term || String(format: "0x%04X", item.cluster).localizedCaseInsensitiveContains(term) {
                return true
            }
            return item.attributes?.contains { MatterNames.field($0, in: item.cluster).localizedCaseInsensitiveContains(term) } == true ||
                item.commands?.contains { MatterNames.field($0, in: item.cluster, command: true).localizedCaseInsensitiveContains(term) } == true
        }
    }

    private func reload() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        await model.loadCapabilities(id)
    }

    var body: some View {
        Panel {
            HStack {
                TextField("搜索集群、属性、命令或集群编号", text: $query)
                    .textFieldStyle(.roundedBorder)
                Picker("端点", selection: $endpoint) {
                    Text("全部端点").tag(nil as UInt16?)
                    ForEach(Set(items.map(\.endpoint)).sorted(), id: \.self) { ep in
                        Text("端点 \(ep)").tag(Optional(ep))
                    }
                }.labelsHidden().fixedSize()
                Button("重新读取") { Task { await reload() } }.disabled(loading)
            }
            if loading {
                ProgressView("正在读取设备能力…").frame(maxWidth: .infinity)
            } else {
                let results = filtered
                Text("\(results.count) 个集群  ·  \(results.reduce(0) { $0 + ($1.attributes?.count ?? 0) }) 个属性  ·  \(results.reduce(0) { $0 + ($1.commands?.count ?? 0) }) 个接收命令")
                    .font(.headline)
                Text("清单来自设备上报。属性可能只读，此处不发送命令。").foregroundStyle(.secondary)
                if results.isEmpty { Text(items.isEmpty ? "未获取到能力清单" : "没有找到匹配项") }
                ForEach(results) { item in
                    Divider()
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                if let revision = item.revision { Text("版本 \(revision)") }
                                if let map = item.featureMap { Text(String(format: "FeatureMap  0x%08X", map)) }
                            }.foregroundStyle(.secondary)
                            members(item, commands: false)
                            members(item, commands: true)
                        }.textSelection(.enabled).padding(.top, 8)
                    } label: {
                        HStack {
                            Text("EP \(item.endpoint)").foregroundStyle(.secondary).monospacedDigit()
                            Text(item.name).font(.body.weight(.medium)).lineLimit(2)
                            Spacer()
                            Text(String(format: "0x%04X", item.cluster)).font(.system(.callout, design: .monospaced))
                        }
                    }
                }
            }
        }.task { if model.capabilities[id] == nil { await reload() } }
    }

    @ViewBuilder private func members(_ item: Capability, commands: Bool) -> some View {
        let list = commands ? item.commands : item.attributes
        Text(commands ? "接收命令" : "属性").font(.headline)
        if let list {
            if list.isEmpty { Text("无").foregroundStyle(.secondary) }
            ForEach(list, id: \.self) { field in
                HStack(alignment: .firstTextBaseline) {
                    Text(String(format: "0x%04X", field)).foregroundStyle(.secondary)
                    Text(MatterNames.field(field, in: item.cluster, command: commands))
                }.font(.system(.callout, design: .monospaced))
            }
        } else { Text("设备未返回清单").foregroundStyle(.secondary) }
    }
}
