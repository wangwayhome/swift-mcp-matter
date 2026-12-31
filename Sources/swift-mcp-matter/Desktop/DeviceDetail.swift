import SwiftUI

struct DeviceDetail: View {
    @Environment(\.deskLanguage) private var ui
    @ObservedObject var model: DeskModel
    let record: DeviceRecord
    @ViewState private var page = 0

    private var id: UInt64 { record.id }
    private var device: DeviceSnapshot? { model.devices[id] }

    private var connection: some View {
        HStack(spacing: 8) {
            StatusDot(online: model.reachable(id))
            Text(model.reachable(id) ? ui.online : model.loading.contains(id) ? ui.connecting : ui.unconfirmed)
            if let room = record.room { Text("·  \(room)").help(room).layoutPriority(-1) }
            Text("·  \(device?.networkName(in: ui) ?? "Matter")")
        }
    }

    private var permissions: some View {
        HStack(spacing: 8) {
            Label(record.readOnly == true ? ui.readOnly : ui.controllable,
                  systemImage: record.readOnly == true ? "lock" : "slider.horizontal.3")
            Text("·  MCP \(ui.accessTitle(record.effectiveMCPAccess))")
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 15) {
                DeviceGlyph(device: device, size: 56)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.title(record, in: ui)).font(.title.bold()).lineLimit(1).textSelection(.enabled)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { connection; permissions }
                        VStack(alignment: .leading, spacing: 5) { connection; permissions }
                    }.foregroundStyle(.secondary).font(.callout).lineLimit(1)
                }
                Spacer()
                Button(ui.settings, systemImage: "gearshape") { model.editing = record }
                    .disabled(model.busy.contains(id))
            }.padding([.horizontal, .top], 24)
            Picker(ui.details, selection: $page) {
                Text(ui.status).tag(0)
                Text(ui.capabilities).tag(1)
                Text(ui.baseline).tag(4)
                Text(ui.activity).tag(2)
                Text(ui.tests).tag(3)
            }.labelsHidden().pickerStyle(.segmented).padding(.horizontal, 24).padding(.vertical, 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let error = model.errors[id] {
                        Label((device == nil ? ui.readFailed : ui.staleRead) + error.render(ui),
                              systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange).textSelection(.enabled)
                    }
                    if record.attestation == "unverified_test_device" {
                        Label(ui.unverifiedDevice, systemImage: "exclamationmark.shield")
                            .foregroundStyle(.orange)
                    }
                    switch page {
                    case 1: CapabilityPanel(model: model, id: id)
                    case 4: ProfilePanel(model: model, node: id)
                    case 2: ActivityPanel(model: model, id: id)
                    case 3: ReportPanel(model: model, record: record)
                    default:
                        if let device {
                            ForEach(device.warnings, id: \.self) { Text(ui.diagnostic($0)).foregroundStyle(.orange) }
                            ForEach(device.statusEndpoints) { ep in
                                Panel {
                                    HStack {
                                        Text(ui.endpointNumber(ep.id)).font(.headline)
                                        Text(ep.types.map(MatterNames.device).joined(separator: " · "))
                                            .foregroundStyle(.secondary).lineLimit(2)
                                        Spacer()
                                        Text(ui.clusters(ep.clusters.count)).font(.callout).foregroundStyle(.secondary)
                                    }
                                    ReadingGrid(ep: ep)
                                    if record.readOnly != true {
                                        EndpointControls(model: model, id: id, ep: ep)
                                            .disabled(!model.reachable(id) || model.busy.contains(id))
                                    }
                                }
                            }
                            Panel {
                                HStack {
                                    Text(ui.deviceNetwork).font(.headline)
                                    Spacer()
                                    if device.full {
                                        Label(ui.noSlots, systemImage: "info.circle")
                                            .font(.callout).foregroundStyle(.orange)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 7) {
                                    Text([device.vendor, device.product, device.firmware].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  ·  "))
                                    if let label = device.localFabricLabel {
                                        Text(ui.fabricLabel(label)).foregroundStyle(.secondary)
                                    }
                                    Text(ui.nodeDetails(id, record.attestation == "verified" ? ui.verified : ui.unverified, ui.date(device.date), device.latencyMS))
                                        .foregroundStyle(.secondary)
                                }.textSelection(.enabled)
                                if let root = device.endpoints.first(where: { $0.id == 0 }) {
                                    Divider()
                                    ReadingGrid(ep: root)
                                }
                            }
                            ControllerPanel(model: model, id: id)
                        } else if model.loading.contains(id) {
                            ProgressView(ui.readingDevice).frame(maxWidth: .infinity)
                        } else {
                            Button(ui.reload) { Task { await model.refresh(id) } }
                        }
                    }
                }.padding(.horizontal, 24).padding(.bottom, 24).frame(maxWidth: .infinity, alignment: .leading)
            }.id(page)
        }
    }
}

struct ReadingGrid: View {
    @Environment(\.deskLanguage) private var ui
    let ep: EndpointSummary
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 16) {
            ForEach(ep.specs, id: \.key) { spec in
                if let reading = ep.readings[spec.key] {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ui.measurementLabel(spec)).foregroundStyle(.secondary).font(.callout)
                        Text(ui.readingValue(reading, spec: spec)).font(.body.weight(.medium)).monospacedDigit()
                        if let value = reading.number, spec.key == "color_temperature_mireds", value > 0 {
                            Text("\(Int((1_000_000 / value).rounded())) K").font(.caption).foregroundStyle(.secondary)
                        } else if let value = reading.number, spec.key == "level", ep.isLight {
                            Text("\(Int((value / 2.54).rounded()))%").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}
