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

    private let queue = DispatchQueue(label: "dev.swift-mcp-matter.matter")
    private var store: FabricStore?
    private var storage: MatterStorage?
    private var keypair: MatterKeypair?
    private var controller: MTRDeviceController?
    private var commissioningWaiter: CommissioningWaiter?
    private var started = false

    func startIfNeeded() throws {
        if started, controller?.isRunning == true {
            return
        }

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
            Log.info("已创建新的 Matter fabric \(record.fabricID)")
        } catch {
            controller = try factory.createController(onExistingFabric: params)
            Log.info("已加载现有 Matter fabric \(record.fabricID)")
        }

        self.store = store
        self.storage = storage
        self.keypair = keypair
        self.controller = controller
        self.started = true
    }

    func status() throws -> String {
        try startIfNeeded()
        let store = try requireStore()
        let controller = try requireController()
        let record = store.snapshot
        return try MatterJSON.stringify([
            "running": controller.isRunning,
            "fabric_id": record.fabricID,
            "vendor_id": record.vendorID,
            "controller_node_id": controller.controllerNodeID ?? record.controllerNodeID,
            "storage_path": store.rootURL.path,
            "commissioned_nodes": store.knownNodeIDs(),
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
        let duration = max(1.0, min(seconds, 20.0))
        try await Task.sleep(for: .seconds(duration))
        _ = controller.stopBrowseForCommissionables()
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
        threadDatasetHex: String?
    ) async throws -> String {
        try startIfNeeded()
        let store = try requireStore()
        let controller = try requireController()

        let payloadText = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let payload = MTRSetupPayload(payload: payloadText) else {
            throw MatterError.invalidPayload(payloadText)
        }

        let nodeID = try store.allocateNodeID()
        let waiter = CommissioningWaiter(controller: controller)
        commissioningWaiter = waiter
        controller.setDeviceControllerDelegate(waiter, queue: queue)

        do {
            try controller.setupCommissioningSession(with: payload, newNodeID: NSNumber(value: nodeID))
            try await waiter.waitForSession(timeout: 45)

            let params = MTRCommissioningParameters()
            params.deviceAttestationDelegate = waiter
            params.failSafeTimeout = 60
            params.readEndpointInformation = true
            if let wifiSSID, !wifiSSID.isEmpty {
                params.wifiSSID = Data(wifiSSID.utf8)
                params.wifiCredentials = Data((wifiPassword ?? "").utf8)
            }
            if let threadDatasetHex, !threadDatasetHex.isEmpty {
                params.threadOperationalDataset = try Data(hexString: threadDatasetHex)
            }

            try controller.commissionNode(withID: NSNumber(value: nodeID), commissioningParams: params)
            let commissionedID = try await waiter.waitForCompletion(timeout: 90)
            try store.rememberDevice(nodeID: commissionedID, name: name)
            commissioningWaiter = nil

            var result: [String: Any] = [
                "node_id": commissionedID,
                "name": name as Any,
            ]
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

    func listDevices() async throws -> String {
        try startIfNeeded()
        let store = try requireStore()
        var devices: [[String: Any]] = []
        for nodeID in store.knownNodeIDs() {
            do {
                devices.append(try await inspectDeviceObject(nodeID: nodeID))
            } catch {
                devices.append([
                    "node_id": nodeID,
                    "name": store.deviceName(nodeID: nodeID) as Any,
                    "reachable": false,
                    "error": error.localizedDescription,
                ])
            }
        }
        return try MatterJSON.stringify(devices)
    }

    func inspectDevice(nodeID: UInt64) async throws -> String {
        try MatterJSON.stringify(try await inspectDeviceObject(nodeID: nodeID))
    }

    private func inspectDeviceObject(nodeID: UInt64) async throws -> [String: Any] {
        try startIfNeeded()
        let store = try requireStore()
        guard store.knownNodeIDs().contains(nodeID) else {
            throw MatterError.deviceNotFound(nodeID)
        }
        let device = try baseDevice(nodeID: nodeID)
        let basic = MTRBaseClusterBasicInformation(device: device, endpointID: 0, queue: queue)
        let descriptor = MTRBaseClusterDescriptor(device: device, endpointID: 0, queue: queue)

        async let vendorName = optional { try await readString { basic?.readAttributeVendorName(completion: $0) } }
        async let productName = optional { try await readString { basic?.readAttributeProductName(completion: $0) } }
        async let nodeLabel = optional { try await readString { basic?.readAttributeNodeLabel(completion: $0) } }
        async let parts = optional { try await readArray { descriptor?.readAttributePartsList(completion: $0) } }

        let resolvedVendorName = try await vendorName
        let resolvedProductName = try await productName
        let resolvedNodeLabel = try await nodeLabel
        let partIDs = ((try await parts) ?? []).compactMap { ($0 as? NSNumber)?.uint16Value }
        var endpoints: [[String: Any]] = []
        for endpoint in ([0] + partIDs).uniqued() {
            endpoints.append(try await inspectEndpoint(device: device, endpoint: endpoint))
        }

        return [
            "node_id": nodeID,
            "name": store.deviceName(nodeID: nodeID) ?? resolvedNodeLabel ?? resolvedProductName as Any,
            "vendor_name": resolvedVendorName as Any,
            "product_name": resolvedProductName as Any,
            "node_label": resolvedNodeLabel as Any,
            "reachable": true,
            "endpoints": endpoints,
        ]
    }

    func setOnOff(nodeID: UInt64, endpoint: UInt16?, action: String) async throws -> String {
        let endpointID = try await resolveEndpoint(nodeID: nodeID, preferred: endpoint, clusterID: MTRClusterIDType.onOffID.rawValue)
        let device = try baseDevice(nodeID: nodeID)
        guard let cluster = MTRBaseClusterOnOff(device: device, endpointID: NSNumber(value: endpointID), queue: queue) else {
            throw MatterError.clusterUnavailable("endpoint \(endpointID) 不支持 On/Off")
        }
        switch action.lowercased() {
        case "on", "true", "1":
            try await invoke { cluster.on(completion: $0) }
        case "off", "false", "0":
            try await invoke { cluster.off(completion: $0) }
        case "toggle":
            try await invoke { cluster.toggle(completion: $0) }
        default:
            throw MatterError.invalidArgument("action 必须是 on、off 或 toggle")
        }
        let state = try await readNumber { cluster.readAttributeOnOff(completion: $0) }
        return try MatterJSON.stringify([
            "node_id": nodeID,
            "endpoint": endpointID,
            "on": state.boolValue,
        ] as [String: Any])
    }

    func setLevel(nodeID: UInt64, endpoint: UInt16?, level: UInt8, transitionTime: UInt16?) async throws -> String {
        let endpointID = try await resolveEndpoint(nodeID: nodeID, preferred: endpoint, clusterID: MTRClusterIDType.levelControlID.rawValue)
        let device = try baseDevice(nodeID: nodeID)
        guard let cluster = MTRBaseClusterLevelControl(device: device, endpointID: NSNumber(value: endpointID), queue: queue) else {
            throw MatterError.clusterUnavailable("endpoint \(endpointID) 不支持亮度控制")
        }
        let params = MTRLevelControlClusterMoveToLevelParams()
        params.level = NSNumber(value: level)
        params.transitionTime = NSNumber(value: transitionTime ?? 0)
        params.optionsMask = 0
        params.optionsOverride = 0
        try await invoke { cluster.moveToLevel(with: params, completion: $0) }
        let current = try await readNumber { cluster.readAttributeCurrentLevel(completion: $0) }
        return try MatterJSON.stringify([
            "node_id": nodeID,
            "endpoint": endpointID,
            "level": current,
        ] as [String: Any])
    }

    func setColor(
        nodeID: UInt64,
        endpoint: UInt16?,
        hue: UInt8?,
        saturation: UInt8?,
        colorTemperatureMireds: UInt16?
    ) async throws -> String {
        let endpointID = try await resolveEndpoint(nodeID: nodeID, preferred: endpoint, clusterID: MTRClusterIDType.colorControlID.rawValue)
        let device = try baseDevice(nodeID: nodeID)
        guard let cluster = MTRBaseClusterColorControl(device: device, endpointID: NSNumber(value: endpointID), queue: queue) else {
            throw MatterError.clusterUnavailable("endpoint \(endpointID) 不支持颜色控制")
        }

        if let colorTemperatureMireds {
            let params = MTRColorControlClusterMoveToColorTemperatureParams()
            params.colorTemperatureMireds = NSNumber(value: colorTemperatureMireds)
            params.transitionTime = 0
            params.optionsMask = 0
            params.optionsOverride = 0
            try await invoke { cluster.moveToColorTemperature(with: params, completion: $0) }
        } else if let hue, let saturation {
            let params = MTRColorControlClusterMoveToHueAndSaturationParams()
            params.hue = NSNumber(value: hue)
            params.saturation = NSNumber(value: saturation)
            params.transitionTime = 0
            params.optionsMask = 0
            params.optionsOverride = 0
            try await invoke { cluster.moveToHueAndSaturation(with: params, completion: $0) }
        } else {
            throw MatterError.invalidArgument("请提供 hue+saturation，或 color_temperature_mireds")
        }

        var result: [String: Any] = [
            "node_id": nodeID,
            "endpoint": endpointID,
        ]
        if let hue = try? await readNumber({ cluster.readAttributeCurrentHue(completion: $0) }) {
            result["hue"] = hue
        }
        if let saturation = try? await readNumber({ cluster.readAttributeCurrentSaturation(completion: $0) }) {
            result["saturation"] = saturation
        }
        if let mireds = try? await readNumber({ cluster.readAttributeColorTemperatureMireds(completion: $0) }) {
            result["color_temperature_mireds"] = mireds
        }
        return try MatterJSON.stringify(result)
    }

    func readAttribute(nodeID: UInt64, endpoint: UInt16, clusterID: UInt32, attributeID: UInt32) async throws -> String {
        try startIfNeeded()
        let device = try baseDevice(nodeID: nodeID)
        let values: [[String: Any]] = try await withCheckedThrowingContinuation { continuation in
            device.readAttributes(
                withEndpointID: NSNumber(value: endpoint),
                clusterID: NSNumber(value: clusterID),
                attributeID: NSNumber(value: attributeID),
                params: nil,
                queue: queue
            ) { values, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: values ?? [])
                }
            }
        }

        let decoded: [Any] = values.map { item in
            if let error = item[MTRErrorKey] as? NSError {
                return ["error": error.localizedDescription]
            }
            if let data = item[MTRDataKey] as? [String: Any] {
                return MatterJSON.decodeAttributeValue(data)
            }
            return item
        }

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
        if clusterID == MTRClusterIDType.doorLockID.rawValue && !confirm {
            throw MatterError.doorLockRequiresConfirm
        }
        try startIfNeeded()
        let device = try baseDevice(nodeID: nodeID)
        let rawFields = try MatterJSON.parseJSONObject(commandFieldsJSON)
        let commandFields = try MatterJSON.encodeCommandFields(rawFields)
        let values: [[String: Any]] = try await withCheckedThrowingContinuation { continuation in
            device.invokeCommand(
                withEndpointID: NSNumber(value: endpoint),
                clusterID: NSNumber(value: clusterID),
                commandID: NSNumber(value: commandID),
                commandFields: commandFields,
                timedInvokeTimeout: nil,
                queue: queue
            ) { values, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: values ?? [])
                }
            }
        }
        return try MatterJSON.stringify([
            "node_id": nodeID,
            "endpoint": endpoint,
            "cluster_id": clusterID,
            "command_id": commandID,
            "result": values.map(MatterJSON.sanitize),
        ] as [String: Any])
    }

    func openCommissioningWindow(nodeID: UInt64, duration: UInt16) async throws -> String {
        try startIfNeeded()
        let device = try baseDevice(nodeID: nodeID)
        let discriminator = NSNumber(value: UInt16.random(in: 0...4095))
        let payload: MTRSetupPayload = try await withCheckedThrowingContinuation { continuation in
            device.openCommissioningWindow(
                withDiscriminator: discriminator,
                duration: NSNumber(value: duration),
                queue: queue
            ) { payload, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let payload {
                    continuation.resume(returning: payload)
                } else {
                    continuation.resume(throwing: MatterError.underlying("打开配对窗口失败"))
                }
            }
        }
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
        try startIfNeeded()
        let store = try requireStore()
        let controller = try requireController()
        controller.forgetDevice(withNodeID: NSNumber(value: nodeID))
        try store.forgetDevice(nodeID: nodeID)
        return try MatterJSON.stringify([
            "forgotten": true,
            "node_id": nodeID,
            "note": "控制器已忘记该节点。设备本身仍可能保留此 fabric，必要时请恢复出厂设置。",
        ] as [String: Any])
    }

    private func inspectEndpoint(device: MTRBaseDevice, endpoint: UInt16) async throws -> [String: Any] {
        let descriptor = MTRBaseClusterDescriptor(device: device, endpointID: NSNumber(value: endpoint), queue: queue)
        let deviceTypes = ((try? await readArray { descriptor?.readAttributeDeviceTypeList(completion: $0) }) ?? [])
            .compactMap { item -> UInt32? in
                if let structValue = item as? MTRDescriptorClusterDeviceTypeStruct {
                    return structValue.deviceType.uint32Value
                }
                return (item as? NSNumber)?.uint32Value
            }
        let clusters = ((try? await readArray { descriptor?.readAttributeServerList(completion: $0) }) ?? [])
            .compactMap { ($0 as? NSNumber)?.uint32Value }

        var info: [String: Any] = [
            "endpoint": endpoint,
            "device_types": deviceTypes,
            "clusters": clusters,
        ]

        if clusters.contains(MTRClusterIDType.onOffID.rawValue),
           let cluster = MTRBaseClusterOnOff(device: device, endpointID: NSNumber(value: endpoint), queue: queue),
           let onOff = try? await readNumber({ cluster.readAttributeOnOff(completion: $0) }) {
            info["on"] = onOff.boolValue
        }
        if clusters.contains(MTRClusterIDType.levelControlID.rawValue),
           let cluster = MTRBaseClusterLevelControl(device: device, endpointID: NSNumber(value: endpoint), queue: queue),
           let level = try? await readNumber({ cluster.readAttributeCurrentLevel(completion: $0) }) {
            info["level"] = level
        }
        if clusters.contains(MTRClusterIDType.colorControlID.rawValue),
           let cluster = MTRBaseClusterColorControl(device: device, endpointID: NSNumber(value: endpoint), queue: queue) {
            if let hue = try? await readNumber({ cluster.readAttributeCurrentHue(completion: $0) }) {
                info["hue"] = hue
            }
            if let saturation = try? await readNumber({ cluster.readAttributeCurrentSaturation(completion: $0) }) {
                info["saturation"] = saturation
            }
            if let mireds = try? await readNumber({ cluster.readAttributeColorTemperatureMireds(completion: $0) }) {
                info["color_temperature_mireds"] = mireds
            }
        }
        return info
    }

    private func resolveEndpoint(nodeID: UInt64, preferred: UInt16?, clusterID: UInt32) async throws -> UInt16 {
        if let preferred {
            return preferred
        }
        let summary = try await inspectDeviceObject(nodeID: nodeID)
        let endpoints = summary["endpoints"] as? [[String: Any]] ?? []
        for endpoint in endpoints {
            let clusters = endpoint["clusters"] as? [UInt32] ?? []
            if clusters.contains(clusterID), let id = endpoint["endpoint"] as? UInt16 {
                return id
            }
            if clusters.contains(clusterID), let id = endpoint["endpoint"] as? Int {
                return UInt16(id)
            }
        }
        throw MatterError.clusterUnavailable("设备 \(nodeID) 上没有 cluster 0x\(String(clusterID, radix: 16))")
    }

    private func baseDevice(nodeID: UInt64) throws -> MTRBaseDevice {
        MTRBaseDevice(nodeID: NSNumber(value: nodeID), controller: try requireController())
    }

    private func requireController() throws -> MTRDeviceController {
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
    private let controller: MTRDeviceController
    private let lock = NSLock()
    private var sessionContinuation: CheckedContinuation<Void, Error>?
    private var completionContinuation: CheckedContinuation<UInt64, Error>?
    private var sessionResult: Result<Void, Error>?
    private var completionResult: Result<UInt64, Error>?

    init(controller: MTRDeviceController) {
        self.controller = controller
    }

    func waitForSession(timeout: TimeInterval) async throws {
        try await withTimeout(timeout, message: "等待配对会话建立") {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                self.lock.lock()
                if let sessionResult = self.sessionResult {
                    self.lock.unlock()
                    continuation.resume(with: sessionResult)
                    return
                }
                self.sessionContinuation = continuation
                self.lock.unlock()
            }
        }
    }

    func waitForCompletion(timeout: TimeInterval) async throws -> UInt64 {
        try await withTimeout(timeout, message: "等待配对完成") {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UInt64, Error>) in
                self.lock.lock()
                if let completionResult = self.completionResult {
                    self.lock.unlock()
                    continuation.resume(with: completionResult)
                    return
                }
                self.completionContinuation = continuation
                self.lock.unlock()
            }
        }
    }

    func controller(_ controller: MTRDeviceController, commissioningSessionEstablishmentDone error: Error?) {
        finishSession(error.map { .failure($0) } ?? .success(()))
    }

    func controller(_ controller: MTRDeviceController, commissioningComplete error: Error?, nodeID: NSNumber?) {
        if let error {
            finishCompletion(.failure(error))
        } else if let nodeID {
            finishCompletion(.success(nodeID.uint64Value))
        } else {
            finishCompletion(.failure(MatterError.commissioningFailed("未返回 node ID")))
        }
    }

    func controller(_ controller: MTRDeviceController, statusUpdate status: MTRCommissioningStatus) {
        if status == .failed {
            let error = MatterError.commissioningFailed("控制器报告配对失败")
            finishSession(.failure(error))
            finishCompletion(.failure(error))
        }
    }

    func deviceAttestationCompleted(
        for controller: MTRDeviceController,
        opaqueDeviceHandle: UnsafeMutableRawPointer,
        attestationDeviceInfo: MTRDeviceAttestationDeviceInfo,
        error: Error?
    ) {
        if let error {
            Log.info("设备认证未通过，本地控制器将继续配对：\(error.localizedDescription)")
        }
        do {
            try controller.continueCommissioningDevice(opaqueDeviceHandle, ignoreAttestationFailure: true)
        } catch {
            finishCompletion(.failure(error))
        }
    }

    private func finishSession(_ result: Result<Void, Error>) {
        lock.lock()
        sessionResult = result
        let continuation = sessionContinuation
        sessionContinuation = nil
        lock.unlock()
        continuation?.resume(with: result)
    }

    private func finishCompletion(_ result: Result<UInt64, Error>) {
        lock.lock()
        completionResult = result
        let continuation = completionContinuation
        completionContinuation = nil
        lock.unlock()
        continuation?.resume(with: result)
    }
}

private func withTimeout<T: Sendable>(
    _ timeout: TimeInterval,
    message: String,
    operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: .seconds(timeout))
            throw MatterError.timeout(message)
        }
        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}

private func invoke(_ body: (@escaping @Sendable (Error?) -> Void) -> Void) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        body { error in
            if let error {
                continuation.resume(throwing: error)
            } else {
                continuation.resume()
            }
        }
    }
}

private func readNumber(_ body: (@escaping @Sendable (NSNumber?, Error?) -> Void) -> Void) async throws -> NSNumber {
    try await withCheckedThrowingContinuation { continuation in
        body { value, error in
            if let error {
                continuation.resume(throwing: error)
            } else if let value {
                continuation.resume(returning: value)
            } else {
                continuation.resume(throwing: MatterError.underlying("属性值为空"))
            }
        }
    }
}

private func readString(_ body: (@escaping @Sendable (String?, Error?) -> Void) -> Void) async throws -> String {
    try await withCheckedThrowingContinuation { continuation in
        body { value, error in
            if let error {
                continuation.resume(throwing: error)
            } else if let value {
                continuation.resume(returning: value)
            } else {
                continuation.resume(throwing: MatterError.underlying("属性值为空"))
            }
        }
    }
}

private func readArray(_ body: (@escaping @Sendable ([Any]?, Error?) -> Void) -> Void) async throws -> [Any] {
    try await withCheckedThrowingContinuation { continuation in
        body { value, error in
            if let error {
                continuation.resume(throwing: error)
            } else {
                continuation.resume(returning: value ?? [])
            }
        }
    }
}

private func optional<T>(_ body: () async throws -> T) async throws -> T? {
    try? await body()
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

private extension Data {
    init(hexString: String) throws {
        let cleaned = hexString.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ":", with: "")
        guard cleaned.count.isMultiple(of: 2) else {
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
