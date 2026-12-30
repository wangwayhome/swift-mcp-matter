import Foundation
import Matter

struct CommissionableDeviceInfo: Sendable {
    var instanceName: String
    var vendorID: UInt16
    var productID: UInt16
    var discriminator: UInt16
    var commissioningMode: Bool
}

actor MatterController {
    static let shared = MatterController()

    let queue = DispatchQueue(label: "dev.swift-mcp-matter.matter")
    private var store: FabricStore?
    private var trust: ProductionTrust?
    private var storage: MatterStorage?
    private var keypair: MatterKeypair?
    private var controller: MTRDeviceController?
    private var commissioningWaiter: CommissioningWaiter?
    private var bridge: LocalBridge?
    func serveDesktopClients() throws {
        try startIfNeeded()
        if bridge == nil { bridge = try LocalBridge() }
    }

    private var started = false
    private(set) var closing = false
    var history = VerificationHistory()
    var stability = StabilityHistory()
    var baselines = BaselineLibrary()
    var stabilityTask: Task<Void, Never>?
    var stabilityOwner: UUID?

    /// A normal quit must not interrupt a light restoration or an in-flight commissioning.
    func finish() async {
        closing = true
        bridge = nil
        stabilityTask?.cancel()
        await stabilityTask?.value
        while !writes.isEmpty || commissioningWaiter != nil {
            await Task.detached { try? await Task.sleep(for: .milliseconds(100)) }.value
        }
        for watch in watches.values { watch.stop() }
        watches.removeAll()
        listeners.removeAll()
        controller?.shutdown()
        if started { MTRDeviceControllerFactory.sharedInstance().stop() }
        started = false
    }

    var writes: Set<UInt64> = []
    var watches: [UInt64: DeviceWatch] = [:]
    var listeners: [UInt64: Set<UUID>] = [:]

    func startIfNeeded() throws {
        if started, controller?.isRunning == true {
            return
        }

        guard !closing else { throw MatterError.notStarted }
        let store = try FabricStore()
        let storage = MatterStorage(directory: try store.storageDirectory())
        let keypair: MatterKeypair
        if let existing = try store.rootKeyData() {
            keypair = try MatterKeypair.restore(from: existing)
        } else {
            keypair = try MatterKeypair.generate()
            try store.saveRootKeyData(try keypair.exportPrivateKey())
        }

        let factory = MTRDeviceControllerFactory.sharedInstance()
        let factoryParams = MTRDeviceControllerFactoryParams(storage: storage)
        let trust = try ProductionTrust.load(in: store.rootURL)
        factoryParams.productAttestationAuthorityCertificates = trust?.paa
        factoryParams.certificationDeclarationCertificates = trust?.cd
        factoryParams.shouldStartServer = true
        try factory.start(factoryParams)

        let record = store.snapshot
        let params = MTRDeviceControllerStartupParams(
            ipk: try store.ipk(),
            fabricID: NSNumber(value: record.fabricID),
            nocSigner: keypair
        )
        params.vendorID = NSNumber(value: record.vendorID)
        params.nodeID = NSNumber(value: record.controllerNodeID)

        let controller: MTRDeviceController
        do {
            controller = try factory.createController(onNewFabric: params)
            Log.info("已创建新的 Matter fabric")
        } catch {
            controller = try factory.createController(onExistingFabric: params)
            Log.info("已加载现有 Matter fabric")
        }

        self.store = store
        self.trust = trust
        self.storage = storage
        self.keypair = keypair
        self.controller = controller
        stability.open(PrivateLabFiles(root: store.rootURL))
        baselines.open(PrivateLabFiles(root: store.rootURL))
        self.started = true
    }

    func customize(_ id: UInt64, name: String, room: String, readOnly: Bool, mcpAccess: MCPAccess) throws {
        guard MCPInvocation.tool == nil else { throw MatterError.invalidArgument("请在本机桌面端修改设备设置") }
        try startIfNeeded()
        guard !writes.contains(id) else { throw MatterError.underlying("设备正在执行操作，请稍后修改") }
        try requireStore().updateDevice(nodeID: id, name: name, room: room, readOnly: readOnly, mcpAccess: mcpAccess)
    }

    func records() throws -> [DeviceRecord] {
        try startIfNeeded()
        return try requireStore().snapshot.devices
    }

    func status() throws -> String {
        try startIfNeeded()
        let store = try requireStore()
        let controller = try requireController()
        let record = store.snapshot
        return try MatterJSON.stringify([
            "running": controller.isRunning,
            "desktop": bridge != nil,
            "production_roots": trust?.paa.count ?? 0,
            "cd_signers": trust?.cd.count ?? 0,
            "trust_updated": trust?.updated as Any,
            "fabric_id": record.fabricID,
            "vendor_id": record.vendorID,
            "controller_node_id": controller.controllerNodeID ?? record.controllerNodeID,
            "storage_path": store.rootURL.path,
            "commissioned_nodes": store.knownNodeIDs(),
            "mcp_access_counts": Dictionary(grouping: record.devices, by: { $0.effectiveMCPAccess.rawValue }).mapValues(\.count),
            "stored_nodes": (controller.nodesWithStoredData).map(\.uint64Value),
        ] as [String: Any])
    }

    func listOperational(seconds: Double) async throws -> String {
        try startIfNeeded()
        let devices = await OperationalBrowser.list(seconds: seconds)
        return try MatterJSON.stringify(devices)
    }

    func listCommissionable(seconds: Double) async throws -> String {
        try startIfNeeded()
        let controller = try requireController()
        let browser = CommissionableBrowser()
        let started = controller.startBrowse(forCommissionables: browser, queue: queue)
        guard started else {
            throw MatterError.underlying("无法开始扫描可配对 Matter 设备")
        }
        defer { _ = controller.stopBrowseForCommissionables() }
        let duration = max(1.0, min(seconds, 20.0))
        try await Task.sleep(for: .seconds(duration))
        let devices = browser.snapshot().map { device in
            [
                "instance_name": device.instanceName,
                "vendor_id": device.vendorID,
                "product_id": device.productID,
                "discriminator": device.discriminator,
                "commissioning_mode": device.commissioningMode,
            ] as [String: Any]
        }
        return try MatterJSON.stringify(devices)
    }

    func commission(
        payload rawPayload: String,
        name: String?,
        wifiSSID: String?,
        wifiPassword: String?,
        threadDatasetHex: String?,
        allowTestDevice: Bool = false,
        readOnly: Bool = true
    ) async throws -> String {
        try startIfNeeded()
        let store = try requireStore()
        let controller = try requireController()

        guard !closing else { throw MatterError.notStarted }
        guard commissioningWaiter == nil else { throw MatterError.commissioningFailed("请等待当前配对完成") }
        let displayName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (displayName?.count ?? 0) <= 80 else { throw MatterError.invalidArgument("设备名称不能超过 80 字") }
        let name = displayName?.isEmpty == true ? nil : displayName
        let wifi = wifiSSID?.isEmpty == false
        let thread = threadDatasetHex?.isEmpty == false
        guard !(wifi && thread), wifi || wifiPassword == nil else {
            throw MatterError.invalidArgument("请检查网络参数，Wi-Fi 和 Thread 首次配网信息不能同时提供")
        }
        let dataset = thread ? try Data(hexString: threadDatasetHex ?? "") : nil
        let trimmed = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        let payloadText = trimmed.hasPrefix("MT:") ? trimmed : trimmed.filter { !$0.isWhitespace && $0 != "-" }
        guard let payload = MTRSetupPayload(payload: payloadText) else {
            throw MatterError.invalidPayload
        }

        let nodeID = try store.allocateNodeID()
        let waiter = CommissioningWaiter(allowTestDevice: allowTestDevice)
        commissioningWaiter = waiter
        controller.setDeviceControllerDelegate(waiter, queue: queue)

        do {
            try controller.setupCommissioningSession(with: payload, newNodeID: NSNumber(value: nodeID))
            try await waiter.session.wait(seconds: 45, operation: "等待配对会话建立")

            let params = MTRCommissioningParameters()
            params.deviceAttestationDelegate = waiter
            params.failSafeTimeout = 60
            params.readEndpointInformation = true
            if let wifiSSID, !wifiSSID.isEmpty {
                params.wifiSSID = Data(wifiSSID.utf8)
                params.wifiCredentials = Data((wifiPassword ?? "").utf8)
            }
            if let dataset { params.threadOperationalDataset = dataset }

            try controller.commissionNode(withID: NSNumber(value: nodeID), commissioningParams: params)
            let commissionedID = try await waiter.completion.wait(seconds: 90, operation: "等待配对完成")
            guard commissionedID == nodeID else {
                throw MatterError.commissioningFailed("配对回调的节点与请求不一致，请检查原平台的已连接结构。")
            }
            try store.rememberDevice(nodeID: commissionedID, name: name, attestation: waiter.attestation, readOnly: readOnly)
            defer { commissioningWaiter = nil }

            var result: [String: Any] = [
                "node_id": commissionedID,
                "attestation": waiter.attestation,
                "read_only": readOnly,
                "mcp_access": (readOnly ? MCPAccess.readOnly : .control).rawValue,
                "name": name as Any,
            ]
            if !readOnly {
                result["fabric_label_set"] = await labelNewFabric(commissionedID)
            }
            if let summary = try? await inspectDeviceObject(nodeID: commissionedID) {
                result["device"] = summary
            }
            return try MatterJSON.stringify(result)
        } catch {
            _ = try? controller.cancelCommissioning(forNodeID: NSNumber(value: nodeID))
            commissioningWaiter = nil
            throw error
        }
    }

    // Label only our newly added fabric so a future Multi-Admin user can identify it.
    private func labelNewFabric(_ id: UInt64) async -> Bool {
        guard let device = try? baseDevice(nodeID: id),
              let cluster = MTRBaseClusterOperationalCredentials(device: device, endpointID: 0, queue: queue) else { return false }
        let params = MTROperationalCredentialsClusterUpdateFabricLabelParams()
        params.label = "Matter Desk"
        let pending = PendingResult<Bool>()
        cluster.updateFabricLabel(with: params) { data, error in
            pending.finish(.success(error == nil && data?.statusCode.intValue == 0))
        }
        return (try? await pending.wait(seconds: 6, operation: "标记本机 Fabric")) ?? false
    }

    func listDevices() async throws -> String {
        try startIfNeeded()
        let devices = try records()
        var results: [[String: Any]] = []
        for start in stride(from: 0, to: devices.count, by: 3) {
            try Task.checkCancellation()
            await withTaskGroup(of: (UInt64, [String: Any]).self) { group in
                for record in devices[start..<min(start + 3, devices.count)] {
                    group.addTask { (record.nodeID, await self.deviceResult(record)) }
                }
                var batch: [(UInt64, [String: Any])] = []
                for await entry in group { batch.append(entry) }
                results += batch.sorted { $0.0 < $1.0 }.map { $0.1 }
            }
        }
        return try MatterJSON.stringify(results)
    }

    private func deviceResult(_ record: DeviceRecord) async -> [String: Any] {
        do { return try await inspectDeviceObject(nodeID: record.nodeID) }
        catch {
            return ["node_id": record.nodeID, "name": record.name as Any, "read_only": record.readOnly ?? false,
                    "mcp_access": record.effectiveMCPAccess.rawValue,
                    "reachable": false, "endpoints": [], "error": error.localizedDescription]
        }
    }

    func inspectDevice(nodeID: UInt64) async throws -> String {
        guard let record = try records().first(where: { $0.nodeID == nodeID }) else {
            throw MatterError.deviceNotFound(nodeID)
        }
        return try MatterJSON.stringify(await deviceResult(record))
    }

    func setOnOff(nodeID: UInt64, endpoint: UInt16?, action: String) async throws -> String {
        try beginWrite(nodeID, .power)
        defer { writes.remove(nodeID) }
        let target: Bool?
        switch action.lowercased() {
        case "on", "true", "1": target = true
        case "off", "false", "0": target = false
        case "toggle": target = nil
        default: throw MatterError.invalidArgument("action 必须是 on、off 或 toggle")
        }
        let before = try await snapshot(nodeID)
        let ep = try before.resolve(6, preferred: endpoint)
        let expected: Bool
        if let target { expected = target }
        else if let current = before.endpoints.first(where: { $0.id == ep })?.readings["on"]?.flag {
            expected = !current
        } else { throw MatterError.underlying("无法确认切换前状态，未发送命令") }
        let device = try baseDevice(nodeID: nodeID)
        try await sendPower(target, device: device, endpoint: ep)
        return try await confirmControl(nodeID, endpoint: ep, device: device, expected: ["on": .flag(expected)])
    }

    func setLevel(nodeID: UInt64, endpoint: UInt16?, level: UInt8, transitionTime: UInt16?) async throws -> String {
        guard level <= 254, transitionTime != UInt16.max else {
            throw MatterError.invalidArgument("亮度应为 0–254，过渡时间应为 0–65534")
        }
        try beginWrite(nodeID, .level)
        defer { writes.remove(nodeID) }
        let ep = try await resolveEndpoint(nodeID: nodeID, preferred: endpoint, clusterID: 8)
        let device = try baseDevice(nodeID: nodeID)
        let transition = transitionTime ?? 0
        try await sendLevel(level, transition: transition, device: device, endpoint: ep)
        return try await confirmControl(nodeID, endpoint: ep, device: device,
                                        expected: ["level": .number(Double(level))], transition: transition)
    }

    func setColor(nodeID: UInt64, endpoint: UInt16?, hue: UInt8?, saturation: UInt8?,
                  colorTemperatureMireds: UInt16?) async throws -> String {
        if let temperature = colorTemperatureMireds {
            guard temperature > 0, temperature < 65535, hue == nil, saturation == nil else {
                throw MatterError.invalidArgument("色温应为 1–65534，不能同时指定色相或饱和度")
            }
        } else if (hue ?? 255) > 254 || (saturation ?? 255) > 254 {
            throw MatterError.invalidArgument("色相和饱和度需同时提供，范围为 0–254")
        }
        try beginWrite(nodeID, .color)
        defer { writes.remove(nodeID) }
        let before = try await snapshot(nodeID)
        let ep = try before.resolve(0x300, preferred: endpoint)
        let readings = before.endpoints.first { $0.id == ep }?.readings ?? [:]
        let capabilities = readings["color_capabilities"]?.number.map(Int.init)
        let device = try baseDevice(nodeID: nodeID)
        let expected: [String: Reading]
        if let temperature = colorTemperatureMireds {
            guard (capabilities ?? 16) & 16 != 0,
                  Double(temperature) >= (readings["min_mireds"]?.number ?? 1),
                  Double(temperature) <= (readings["max_mireds"]?.number ?? 65534) else {
                throw MatterError.invalidArgument("该端点不支持指定色温，未发送命令")
            }
            try await sendTemperature(temperature, device: device, endpoint: ep)
            expected = ["color_temperature_mireds": .number(Double(temperature))]
        } else if let hue, let saturation {
            guard (capabilities ?? 1) & 1 != 0,
                  let cluster = MTRBaseClusterColorControl(device: device, endpointID: NSNumber(value: ep), queue: queue) else {
                throw MatterError.clusterUnavailable("该端点不支持色相和饱和度，未发送命令")
            }
            let params = MTRColorControlClusterMoveToHueAndSaturationParams()
            params.hue = NSNumber(value: hue)
            params.saturation = NSNumber(value: saturation)
            params.transitionTime = 0
            params.optionsMask = 0
            params.optionsOverride = 0
            try await invoke { cluster.moveToHueAndSaturation(with: params, completion: $0) }
            expected = ["hue": .number(Double(hue)), "saturation": .number(Double(saturation))]
        } else { throw MatterError.invalidArgument("请提供有效的颜色参数") }
        return try await confirmControl(nodeID, endpoint: ep, device: device, expected: expected)
    }

    func readAttribute(nodeID: UInt64, endpoint: UInt16, clusterID: UInt32, attributeID: UInt32) async throws -> String {
        try startIfNeeded()
        let device = try baseDevice(nodeID: nodeID)
        let key = AttributeKey(endpoint, clusterID, attributeID)
        let result = try await attributes(device, [key.request])
        guard let value = result.data[key] else {
            throw MatterError.underlying(result.failures[key] ?? "未返回属性值")
        }
        let decoded = [value]
        return try MatterJSON.stringify([
            "node_id": nodeID,
            "endpoint": endpoint,
            "cluster_id": clusterID,
            "attribute_id": attributeID,
            "values": decoded,
        ] as [String: Any])
    }

    func invokeCommand(
        nodeID: UInt64,
        endpoint: UInt16,
        clusterID: UInt32,
        commandID: UInt32,
        commandFieldsJSON: String?,
        confirm: Bool
    ) async throws -> String {
        try beginWrite(nodeID, .invoke)
        defer { writes.remove(nodeID) }
        try CommandPolicy.validate(cluster: clusterID, command: commandID, confirmed: confirm)
        let device = try baseDevice(nodeID: nodeID)
        let rawFields = try MatterJSON.parseJSONObject(commandFieldsJSON)
        let commandFields = try MatterJSON.encodeCommandFields(rawFields)
        let pending = PendingResult<[[String: Any]]>()
        try Task.checkCancellation()
        device.invokeCommand(
                withEndpointID: NSNumber(value: endpoint),
                clusterID: NSNumber(value: clusterID),
                commandID: NSNumber(value: commandID),
                commandFields: commandFields,
                timedInvokeTimeout: nil,
                queue: queue
        ) { values, error in
            if let error { pending.finish(.failure(error)) }
            else { pending.finish(.success(values ?? [])) }
        }
        let values = try await pending.wait(seconds: 18, operation: "等待命令结果，设备可能已执行")
        return try MatterJSON.stringify([
            "node_id": nodeID,
            "endpoint": endpoint,
            "cluster_id": clusterID,
            "command_id": commandID,
            "result": values.map(MatterJSON.sanitize),
        ] as [String: Any])
    }

    func openCommissioningWindow(nodeID: UInt64, duration: UInt16) async throws -> String {
        try beginWrite(nodeID, .share)
        defer { writes.remove(nodeID) }
        guard (180...900).contains(duration) else { throw MatterError.invalidArgument("配对窗口应为 180–900 秒") }
        let device = try baseDevice(nodeID: nodeID)
        let discriminator = NSNumber(value: UInt16.random(in: 0...4095))
        let pending = PendingResult<MTRSetupPayload>()
        device.openCommissioningWindow(
                withDiscriminator: discriminator,
                duration: NSNumber(value: duration),
                queue: queue
        ) { payload, error in
            if let error { pending.finish(.failure(error)) }
            else if let payload { pending.finish(.success(payload)) }
            else { pending.finish(.failure(MatterError.underlying("打开配对窗口失败"))) }
        }
        let payload = try await pending.wait(seconds: 30, operation: "等待打开配对窗口")
        return try MatterJSON.stringify([
            "node_id": nodeID,
            "duration": duration,
            "manual_code": payload.manualEntryCode() as Any,
            "qr_code": payload.qrCodeString() as Any,
            "discriminator": payload.discriminator,
            "setup_passcode": payload.setupPasscode,
        ] as [String: Any])
    }

    func forgetDevice(nodeID: UInt64) throws -> String {
        try beginWrite(nodeID, .forget)
        defer { writes.remove(nodeID) }
        guard stabilityTask == nil || stability.current?.plan.nodes.contains(nodeID) != true else {
            throw MatterError.underlying("请先停止包含此设备的稳定性测试")
        }
        let store = try requireStore()
        let controller = try requireController()
        try store.forgetDevice(nodeID: nodeID)
        history.remove(nodeID)
        do { try baselines.remove(nil, node: nodeID) }
        catch { Log.error("移除设备后的历史基线清理失败") }
        stability.remove(node: nodeID)
        watches.removeValue(forKey: nodeID)?.stop()
        listeners[nodeID] = nil
        controller.forgetDevice(withNodeID: NSNumber(value: nodeID))
        return try MatterJSON.stringify([
            "forgotten": true,
            "node_id": nodeID,
            "note": "控制器已忘记该节点。设备仍可能保留此控制器名额。请在其他平台核对，避免误删使用中的授权。",
        ] as [String: Any])
    }

    func beginWrite(_ nodeID: UInt64, _ operation: DeviceWrite) throws {
        guard !closing else { throw MatterError.notStarted }
        try Task.checkCancellation()
        try authorizeWrite(nodeID, operation)
        guard writes.insert(nodeID).inserted else { throw MatterError.underlying("此设备正在执行其他操作，请稍后再试") }
    }

    func authorizeWrite(_ nodeID: UInt64, _ operation: DeviceWrite? = nil) throws {
        try startIfNeeded()
        guard let record = try requireStore().snapshot.devices.first(where: { $0.nodeID == nodeID }) else {
            throw MatterError.deviceNotFound(nodeID)
        }
        try record.authorize(operation)
    }

    func baseDevice(nodeID: UInt64) throws -> MTRBaseDevice {
        try startIfNeeded()
        guard try requireStore().knownNodeIDs().contains(nodeID) else { throw MatterError.deviceNotFound(nodeID) }
        return MTRBaseDevice(nodeID: NSNumber(value: nodeID), controller: try requireController())
    }

    func requireController() throws -> MTRDeviceController {
        guard let controller, controller.isRunning else { throw MatterError.notStarted }
        return controller
    }

    private func requireStore() throws -> FabricStore {
        guard let store else { throw MatterError.notStarted }
        return store
    }
}

private final class CommissionableBrowser: NSObject, MTRCommissionableBrowserDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var devices: [String: CommissionableDeviceInfo] = [:]

    func controller(_ controller: MTRDeviceController, didFindCommissionableDevice device: MTRCommissionableBrowserResult) {
        lock.lock()
        devices[device.instanceName] = CommissionableDeviceInfo(
            instanceName: device.instanceName,
            vendorID: device.vendorID.uint16Value,
            productID: device.productID.uint16Value,
            discriminator: device.discriminator.uint16Value,
            commissioningMode: device.commissioningMode
        )
        lock.unlock()
    }

    func controller(_ controller: MTRDeviceController, didRemoveCommissionableDevice device: MTRCommissionableBrowserResult) {
        lock.lock()
        devices.removeValue(forKey: device.instanceName)
        lock.unlock()
    }

    func snapshot() -> [CommissionableDeviceInfo] {
        lock.lock()
        defer { lock.unlock() }
        return devices.values.sorted { $0.instanceName < $1.instanceName }
    }
}

private final class CommissioningWaiter: NSObject, MTRDeviceControllerDelegate, MTRDeviceAttestationDelegate, @unchecked Sendable {
    let session = PendingResult<Void>()
    let completion = PendingResult<UInt64>()
    private let allowTestDevice: Bool
    private let lock = NSLock()
    private var verification = "unknown"
    var attestation: String { lock.withLock { verification } }

    init(allowTestDevice: Bool) {
        self.allowTestDevice = allowTestDevice
    }

    func controller(_ controller: MTRDeviceController, commissioningSessionEstablishmentDone error: Error?) {
        session.finish(error.map { .failure($0) } ?? .success(()))
    }

    func controller(_ controller: MTRDeviceController, commissioningComplete error: Error?, nodeID: NSNumber?) {
        if let error {
            completion.finish(.failure(error))
        } else if let nodeID {
            completion.finish(.success(nodeID.uint64Value))
        } else {
            completion.finish(.failure(MatterError.commissioningFailed("未返回 node ID")))
        }
    }

    func controller(_ controller: MTRDeviceController, statusUpdate status: MTRCommissioningStatus) {
        if status == .failed {
            let error = MatterError.commissioningFailed("控制器报告配对失败")
            session.finish(.failure(error))
            completion.finish(.failure(error))
        }
    }

    func deviceAttestationCompleted(
        for controller: MTRDeviceController,
        opaqueDeviceHandle: UnsafeMutableRawPointer,
        attestationDeviceInfo: MTRDeviceAttestationDeviceInfo,
        error: Error?
    ) {
        if error != nil && !allowTestDevice {
            completion.finish(.failure(MatterError.commissioningFailed("设备认证未通过，已停止配对。请确认已同步 CSA 生产证书。仅可信的实验设备可在桌面端单次允许。")))
            return
        }
        lock.withLock { verification = error == nil ? "verified" : "unverified_test_device" }
        do {
            try controller.continueCommissioningDevice(opaqueDeviceHandle, ignoreAttestationFailure: error != nil && allowTestDevice)
        } catch {
            completion.finish(.failure(error))
        }
    }
}

func invoke(_ body: (@escaping @Sendable (Error?) -> Void) -> Void) async throws {
    try Task.checkCancellation()
    let pending = PendingResult<Void>()
    body { error in
        if let error { pending.finish(.failure(error)) }
        else { pending.finish(.success(())) }
    }
    try await pending.wait(seconds: 18, operation: "等待控制回执，设备可能已执行")
}

private extension Data {
    init(hexString: String) throws {
        let cleaned = hexString.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ":", with: "")
        guard !cleaned.isEmpty, cleaned.count.isMultiple(of: 2) else {
            throw MatterError.invalidArgument("thread_dataset_hex 必须是偶数长度的十六进制字符串")
        }
        var data = Data()
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else {
                throw MatterError.invalidArgument("thread_dataset_hex 含有非法字符")
            }
            data.append(byte)
            index = next
        }
        self = data
    }
}
