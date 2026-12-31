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
    @Environment(\.deskLanguage) private var ui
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
                    Text(ui.overview).font(.largeTitle.bold())
                    Spacer()
                    Text(ui.onlineCount(model.online, model.records.count)).foregroundStyle(.secondary)
                        .monospacedDigit()
                    Button(ui.controllers, systemImage: "person.2") { showControllers = true }
                        .help(ui.controllersHelp)
                }
                HStack(spacing: 8) {
                    Button {
                        model.selected = .replay
                    } label: {
                        let overview = model.overview()
                        Label(ui.subscriptions(overview.rows.count, overview.retained), systemImage: "waveform.path.ecg")
                            .monospacedDigit().lineLimit(1)
                    }.buttonStyle(.link).help(ui.subscriptionsHelp)
                    Divider().padding(.horizontal, 5)
                    Label(ui.readOnlyCount(model.records.filter { $0.readOnly == true }.count), systemImage: "lock")
                    Divider().padding(.horizontal, 5)
                    Label(model.trustCount == 0 ? ui.systemTrust : ui.trustRoots(model.trustCount), systemImage: "checkmark.shield")
                }.foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 16) {
                    if rooms != [""] {
                        Picker(ui.room, selection: $room) {
                            Text(ui.allRooms).tag(String?.none)
                            ForEach(rooms, id: \.self) { name in
                                Text(name.isEmpty ? ui.unassigned : name).tag(Optional(name))
                            }
                        }.frame(maxWidth: 210)
                    }
                    Picker("MCP", selection: $access) {
                        Text(ui.allAccess).tag(MCPAccess?.none)
                        ForEach(MCPAccess.allCases, id: \.self) { value in
                            Text(ui.accessTitle(value)).tag(Optional(value))
                        }
                    }.frame(maxWidth: 192)
                    Spacer()
                    if room != nil || access != nil {
                        Button(ui.clearFilters) { room = nil; access = nil }
                        Text(ui.deviceCount(filtered.count)).foregroundStyle(.secondary)
                    }
                }.onChange(of: rooms) { _, next in
                    if let room, !next.contains(room) { self.room = nil }
                }
                if filtered.isEmpty { ContentUnavailableView(ui.noMatchingDevices, systemImage: "line.3.horizontal.decrease") }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 258), spacing: 16)], spacing: 16) {
                    ForEach(filtered) { record in
                        DeviceCard(model: model, record: record)
                    }
                }
                Label(ui.overviewHelp, systemImage: "info.circle")
                    .foregroundStyle(.secondary).font(.callout)
            }
            .padding(26)
        }
        .sheet(isPresented: $showControllers) { ControllerOverview(model: model) }
    }
}

private struct DeviceCard: View {
    @Environment(\.deskLanguage) private var ui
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
                        Text(model.title(record, in: ui)).font(.headline).lineLimit(1)
                        Text([record.room, device?.networkName(in: ui)].compactMap { $0 }.joined(separator: " · "))
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if model.loading.contains(id) {
                        ProgressView().controlSize(.small)
                    } else {
                        StatusDot(online: online)
                    }
                }
                Text(online ? device?.summary(in: ui) ?? ui.online : model.loading.contains(id) ? ui.reading : ui.unconfirmed)
                    .font(.title3.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(online ? .primary : .secondary)
                Divider()
                HStack {
                    Label(record.readOnly == true ? ui.readOnly : "MCP \(ui.accessTitle(record.effectiveMCPAccess))",
                          systemImage: record.readOnly == true ? "lock" : "slider.horizontal.3")
                        .help(record.readOnly == true ? ui.readOnlyHelp : ui.desktopAccess(ui.accessDetail(record.effectiveMCPAccess)))
                    if record.attestation == "unverified_test_device" {
                        Image(systemName: "exclamationmark.shield").foregroundStyle(.orange).help(ui.testDevice)
                    }
                    Spacer()
                    if let usage = device?.fabricUse {
                        let full = device?.full == true
                        Text((full ? ui.fullPrefix : ui.controllerPrefix) + usage).monospacedDigit()
                            .foregroundStyle(full ? Color.orange : .secondary)
                            .help(full ? ui.fullHelp : ui.slotsHelp)
                    }
                    Image(systemName: "chevron.right").font(.caption)
                }.font(.callout).foregroundStyle(.secondary)
            }
            .overlay { RoundedRectangle(cornerRadius: 16).stroke(hovered ? Color.accentColor : .clear, lineWidth: 1.5) }
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(ui.viewDevice(model.title(record, in: ui), online ? ui.online : ui.unconfirmed))
    }
}

struct DevicePreferences: View {
    @Environment(\.deskLanguage) private var ui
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
            Text(ui.localSettings).font(.title2.bold())
            Grid(alignment: .leading, verticalSpacing: 12) {
                GridRow { Text(ui.nameLabel); TextField(ui.defaultName, text: $name) }
                GridRow { Text(ui.room); TextField(ui.optional, text: $room) }
            }.textFieldStyle(.roundedBorder)
            if let message = model.settingsProblem {
                Text(message.render(ui)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Toggle(ui.readOnlyDevice, isOn: $readOnly)
            if !readOnly {
                Picker(ui.clients, selection: $mcpAccess) {
                    ForEach(MCPAccess.allCases, id: \.self) { access in Text(ui.accessTitle(access)).tag(access) }
                }.pickerStyle(.segmented)
            }
            Text(readOnly ? ui.readOnlyExplanation :
                    ui.desktopAccess(ui.accessDetail(mcpAccess)))
                .font(.callout)
                .foregroundStyle(readOnly || mcpAccess != .full ? Color.secondary : .orange)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(ui.cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(ui.save) {
                    saving = true
                    Task {
                        await model.save(record, name: name, room: room, readOnly: readOnly,
                                         mcpAccess: readOnly ? .readOnly : mcpAccess)
                        saving = false
                    }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 508)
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
