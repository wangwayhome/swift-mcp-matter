import SwiftUI

struct DeviceDetail: View {
    @ObservedObject var model: DeskModel
    let record: DeviceRecord
    @ViewState private var page = 0

    private var id: UInt64 { record.id }
    private var device: DeviceSnapshot? { model.devices[id] }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 15) {
                DeviceGlyph(device: device, size: 56)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.title(record)).font(.title.bold()).lineLimit(1).textSelection(.enabled)
                    HStack(spacing: 8) {
                        StatusDot(online: model.reachable(id))
                        Text(model.reachable(id) ? "在线" : model.loading.contains(id) ? "连接中" : "未确认在线")
                        if let room = record.room { Text("·  \(room)") }
                        Text("·  \(device?.networkName ?? "Matter")")
                        Label(record.readOnly == true ? "只读" : "可控制", systemImage: record.readOnly == true ? "lock" : "slider.horizontal.3")
                        Text("·  MCP \(record.effectiveMCPAccess.title)")
                    }.foregroundStyle(.secondary).font(.callout).lineLimit(1)
                }
                Spacer()
                Button("设备设置", systemImage: "gearshape") { model.editing = record }
                    .disabled(model.busy.contains(id))
            }.padding([.horizontal, .top], 24)
            Picker("详情", selection: $page) {
                Text("状态").tag(0)
                Text("能力").tag(1)
                Text("基线对比").tag(4)
                Text("动态").tag(2)
                Text("验收").tag(3)
            }.labelsHidden().pickerStyle(.segmented).padding(.horizontal, 24).padding(.vertical, 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let error = model.errors[id] {
                        Label((device == nil ? "本次读取失败。" : "本次读取失败，显示上次读数。") + error,
                              systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange).textSelection(.enabled)
                    }
                    if record.attestation == "unverified_test_device" {
                        Label("实验设备，配对时未通过设备认证。", systemImage: "exclamationmark.shield")
                            .foregroundStyle(.orange)
                    }
                    switch page {
                    case 1: CapabilityPanel(model: model, id: id)
                    case 4: ProfilePanel(model: model, node: id)
                    case 2: ActivityPanel(model: model, id: id)
                    case 3: ReportPanel(model: model, record: record)
                    default:
                        if let device {
                            ForEach(device.warnings, id: \.self) { Text($0).foregroundStyle(.orange) }
                            ForEach(device.statusEndpoints) { ep in
                                Panel {
                                    HStack {
                                        Text("端点 \(ep.id)").font(.headline)
                                        Text(ep.types.map(MatterNames.device).joined(separator: " · "))
                                            .foregroundStyle(.secondary).lineLimit(2)
                                        Spacer()
                                        Text("\(ep.clusters.count) 个集群").font(.callout).foregroundStyle(.secondary)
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
                                    Text("设备与网络").font(.headline)
                                    Spacer()
                                    if device.full {
                                        Label("控制器名额已满", systemImage: "info.circle")
                                            .font(.callout).foregroundStyle(.orange)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 7) {
                                    Text([device.vendor, device.product, device.firmware].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  ·  "))
                                    if let label = device.localFabricLabel {
                                        Text("本机控制器标签  \(label)").foregroundStyle(.secondary)
                                    }
                                    Text("节点 \(id)  ·  \(record.attestation == "verified" ? "认证通过" : "未验证")  ·  最近读取 \(device.date.formatted(date: .omitted, time: .standard))  ·  \(device.latencyMS) ms")
                                        .foregroundStyle(.secondary)
                                }.textSelection(.enabled)
                                if let root = device.endpoints.first(where: { $0.id == 0 }) {
                                    Divider()
                                    ReadingGrid(ep: root)
                                }
                            }
                            ControllerPanel(model: model, id: id)
                        } else if model.loading.contains(id) {
                            ProgressView("正在读取设备…").frame(maxWidth: .infinity)
                        } else {
                            Button("重新读取") { Task { await model.refresh(id) } }
                        }
                    }
                }.padding(.horizontal, 24).padding(.bottom, 24).frame(maxWidth: .infinity, alignment: .leading)
            }.id(page)
        }
    }
}

struct ReadingGrid: View {
    let ep: EndpointSummary
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 16) {
            ForEach(ep.specs, id: \.key) { spec in
                if let reading = ep.readings[spec.key] {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(spec.label).foregroundStyle(.secondary).font(.callout)
                        Text(reading.text + spec.unit).font(.body.weight(.medium)).monospacedDigit()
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
