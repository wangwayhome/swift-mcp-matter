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
                    Label("\(model.records.filter { model.live($0.id) }.count) 台订阅中", systemImage: "waveform.path.ecg")
                    Divider().padding(.horizontal, 5)
                    Label("\(model.records.filter { $0.readOnly == true }.count) 台只读", systemImage: "lock")
                    Divider().padding(.horizontal, 5)
                    Label(model.trustCount == 0 ? "系统认证" : "\(model.trustCount) 个生产根证书", systemImage: "checkmark.shield")
                }.foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 258), spacing: 16)], spacing: 16) {
                    ForEach(model.records) { record in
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
            model.selected = id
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
                    Label(record.readOnly == true ? "只读" : "可控制", systemImage: record.readOnly == true ? "lock" : "slider.horizontal.3")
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
            Text(readOnly ? "本机应用和 MCP 只能读取这台设备的状态。其他控制器不受影响。" :
                    "本机应用和 MCP 可以控制、共享和移除该设备。请确认该设备与负载可安全操作。")
                .font(.callout)
                .foregroundStyle(readOnly ? Color.secondary : .orange)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") {
                    saving = true
                    Task {
                        await model.save(record, name: name, room: room, readOnly: readOnly)
                        saving = false
                    }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 415)
        .disabled(saving)
        .onAppear {
            model.settingsProblem = nil
            name = record.name ?? ""
            room = record.room ?? ""
            readOnly = record.readOnly ?? false
        }
    }
}
