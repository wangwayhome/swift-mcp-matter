import SwiftUI

struct DeviceGlyph: View {
    let device: DeviceSnapshot?
    var size: CGFloat = 44
    var body: some View {
        let tint = device?.tint ?? .secondary
        Image(systemName: device?.symbol ?? "sensor")
            .font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.3))
    }
}

struct Overview: View {
    @ObservedObject var model: DeskModel
    @ViewState private var showControllers = false
    @ViewState private var room: String?
    @ViewState private var access: MCPAccess?
    private var rooms: [String] {
        Set(model.records.map { $0.room ?? "" }).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
    private var filtered: [DeviceRecord] {
        model.records.filter { record in
            (room == nil || (record.room ?? "") == room) && (access == nil || record.effectiveMCPAccess == access)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .lastTextBaseline) {
                    Text("设备总览").font(.largeTitle.bold())
                    Spacer()
                    Text("\(model.online) / \(model.records.count) 在线").foregroundStyle(.secondary)
                        .monospacedDigit()
                    Button("控制器总览", systemImage: "person.2") { showControllers = true }
                        .help("只读核对本机设备的控制器名额和厂商")
                }
                HStack(spacing: 8) {
                    Button {
                        model.selected = .replay
                    } label: {
                        let overview = model.overview()
                        Label("\(overview.rows.count) 台订阅中 · 保留 \(overview.retained) 条", systemImage: "waveform.path.ecg")
                            .monospacedDigit().lineLimit(1)
                    }.buttonStyle(.link).help("查看各设备的订阅计数与回放")
                    Divider().padding(.horizontal, 5)
                    Label("\(model.records.filter { $0.readOnly == true }.count) 台只读", systemImage: "lock")
                    Divider().padding(.horizontal, 5)
                    Label(model.trustCount == 0 ? "系统认证" : "\(model.trustCount) 个生产根证书", systemImage: "checkmark.shield")
                }.foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 16) {
                    if rooms != [""] {
                        Picker("房间", selection: $room) {
                            Text("全部房间").tag(String?.none)
                            ForEach(rooms, id: \.self) { name in
                                Text(name.isEmpty ? "未分配" : name).tag(Optional(name))
                            }
                        }.frame(maxWidth: 210)
                    }
                    Picker("MCP", selection: $access) {
                        Text("全部权限").tag(MCPAccess?.none)
                        ForEach(MCPAccess.allCases, id: \.self) { value in
                            Text(value.title).tag(Optional(value))
                        }
                    }.frame(maxWidth: 167)
                    Spacer()
                    if room != nil || access != nil {
                        Button("清除筛选") { room = nil; access = nil }
                        Text("\(filtered.count) 台").foregroundStyle(.secondary)
                    }
                }.onChange(of: rooms) { _, next in
                    if let room, !next.contains(room) { self.room = nil }
                }
                if filtered.isEmpty { ContentUnavailableView("没有匹配的设备", systemImage: "line.3.horizontal.decrease") }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 258), spacing: 16)], spacing: 16) {
                    ForEach(filtered) { record in
                        DeviceCard(model: model, record: record)
                    }
                }
                Label("选择设备可查看端点、实时变化和验收报告。", systemImage: "info.circle")
                    .foregroundStyle(.secondary).font(.callout)
            }
            .padding(26)
        }
        .sheet(isPresented: $showControllers) { ControllerOverview(model: model) }
    }
}

private struct DeviceCard: View {
    @ObservedObject var model: DeskModel
    let record: DeviceRecord
    @ViewState private var hovered = false

    var body: some View {
        let id = record.id
        let device = model.devices[id]
        let online = model.reachable(id)
        Button {
            model.selected = .device(id)
        } label: {
            Panel {
                HStack(spacing: 12) {
                    DeviceGlyph(device: device)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.title(record)).font(.headline).lineLimit(1)
                        Text([record.room, device?.networkName].compactMap { $0 }.joined(separator: " · "))
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if model.loading.contains(id) {
                        ProgressView().controlSize(.small)
                    } else {
                        StatusDot(online: online)
                    }
                }
                Text(online ? device?.summary ?? "在线" : model.loading.contains(id) ? "读取中…" : "未确认在线")
                    .font(.title3.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(online ? .primary : .secondary)
                Divider()
                HStack {
                    Label(record.readOnly == true ? "只读" : "MCP \(record.effectiveMCPAccess.title)",
                          systemImage: record.readOnly == true ? "lock" : "slider.horizontal.3")
                        .help(record.readOnly == true ? "本机与 MCP 均只读" : "桌面可控制。\(record.effectiveMCPAccess.detail)")
                    if record.attestation == "unverified_test_device" {
                        Image(systemName: "exclamationmark.shield").foregroundStyle(.orange).help("实验设备，身份未验证")
                    }
                    Spacer()
                    if let usage = device?.fabricUse {
                        let full = device?.full == true
                        Text((full ? "已满 " : "控制器 ") + usage).monospacedDigit()
                            .foregroundStyle(full ? Color.orange : .secondary)
                            .help(full ? "控制器名额已满。请在原平台核对后再添加其他控制器。" : "已连接控制器和总容量")
                    }
                    Image(systemName: "chevron.right").font(.caption)
                }.font(.callout).foregroundStyle(.secondary)
            }
            .overlay { RoundedRectangle(cornerRadius: 16).stroke(hovered ? Color.accentColor : .clear, lineWidth: 1.5) }
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel("查看 \(model.title(record))，\(online ? "在线" : "未确认在线")")
    }
}

struct DevicePreferences: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: DeskModel
    let record: DeviceRecord
    @ViewState private var name = ""
    @ViewState private var room = ""
    @ViewState private var readOnly = true
    @ViewState private var mcpAccess: MCPAccess = .readOnly
    @ViewState private var saving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("本机设备设置").font(.title2.bold())
            Grid(alignment: .leading, verticalSpacing: 12) {
                GridRow { Text("名称"); TextField("使用设备名称", text: $name) }
                GridRow { Text("房间"); TextField("可留空", text: $room) }
            }.textFieldStyle(.roundedBorder)
            if let message = model.settingsProblem {
                Text(message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Toggle("只读设备", isOn: $readOnly)
            if !readOnly {
                Picker("MCP 客户端", selection: $mcpAccess) {
                    ForEach(MCPAccess.allCases, id: \.self) { access in Text(access.title).tag(access) }
                }.pickerStyle(.segmented)
            }
            Text(readOnly ? "本机应用和 MCP 都只读。其他控制器不受影响。" :
                    "桌面端可控制。\(mcpAccess.detail)")
                .font(.callout)
                .foregroundStyle(readOnly || mcpAccess != .full ? Color.secondary : .orange)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") {
                    saving = true
                    Task {
                        await model.save(record, name: name, room: room, readOnly: readOnly,
                                         mcpAccess: readOnly ? .readOnly : mcpAccess)
                        saving = false
                    }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 460)
        .disabled(saving)
        .onAppear {
            model.settingsProblem = nil
            name = record.name ?? ""
            room = record.room ?? ""
            readOnly = record.readOnly ?? false
            mcpAccess = record.effectiveMCPAccess
        }
    }
}
