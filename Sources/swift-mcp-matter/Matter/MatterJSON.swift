import Foundation
import Matter

enum MatterJSON {
    static func stringify(_ value: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: sanitize(value), options: [.prettyPrinted, .sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    static func sanitize(_ value: Any) -> Any {
        switch value {
        case let value as String:
            return value
        case let value as NSNumber:
            if CFGetTypeID(value) == CFBooleanGetTypeID() {
                return value.boolValue
            }
            return value
        case let value as Bool:
            return value
        case let value as Int:
            return value
        case let value as UInt64:
            return NSNumber(value: value)
        case let value as Data:
            return value.base64EncodedString()
        case let value as Date:
            return ISO8601DateFormatter().string(from: value)
        case let value as [Any]:
            return value.map(sanitize)
        case let value as [String: Any]:
            return value.mapValues(sanitize)
        case let value as NSArray:
            return value.map(sanitize)
        case let value as NSDictionary:
            var result: [String: Any] = [:]
            for (key, nested) in value {
                result[String(describing: key)] = sanitize(nested)
            }
            return result
        case Optional<Any>.none:
            return NSNull()
        default:
            return String(describing: value)
        }
    }

    static func decodeAttributeValue(_ dataValue: [String: Any]) -> Any {
        guard let type = dataValue[MTRTypeKey] as? String else {
            return dataValue
        }
        switch type {
        case MTRSignedIntegerValueType, MTRUnsignedIntegerValueType, MTRFloatValueType, MTRDoubleValueType:
            return dataValue[MTRValueKey] ?? NSNull()
        case MTRBooleanValueType:
            if let number = dataValue[MTRValueKey] as? NSNumber {
                return number.boolValue
            }
            return dataValue[MTRValueKey] ?? NSNull()
        case MTRUTF8StringValueType:
            return dataValue[MTRValueKey] ?? NSNull()
        case MTROctetStringValueType:
            if let data = dataValue[MTRValueKey] as? Data {
                return data.base64EncodedString()
            }
            return dataValue[MTRValueKey] ?? NSNull()
        case MTRNullValueType:
            return NSNull()
        case MTRStructureValueType:
            let fields = dataValue[MTRValueKey] as? [[String: Any]] ?? []
            var result: [String: Any] = [:]
            for field in fields {
                let tag = String(describing: field[MTRContextTagKey] ?? "?")
                if let nested = field[MTRDataKey] as? [String: Any] {
                    result[tag] = decodeAttributeValue(nested)
                }
            }
            return result
        case MTRArrayValueType:
            let items = dataValue[MTRValueKey] as? [[String: Any]] ?? []
            return items.compactMap { item -> Any? in
                guard let nested = item[MTRDataKey] as? [String: Any] else { return nil }
                return decodeAttributeValue(nested)
            }
        default:
            return dataValue[MTRValueKey] ?? dataValue
        }
    }

    static func encodeCommandFields(_ raw: Any?) throws -> [String: Any] {
        guard let raw else {
            return [
                MTRTypeKey: MTRStructureValueType,
                MTRValueKey: [],
            ]
        }
        if let dictionary = raw as? [String: Any], dictionary[MTRTypeKey] != nil {
            return dictionary
        }
        guard let dictionary = raw as? [String: Any] else {
            throw MatterError.invalidArgument("command_fields 必须是 JSON 对象")
        }
        let fields: [[String: Any]] = try dictionary.keys.sorted().map { key in
            guard let tag = Int(key) else {
                throw MatterError.invalidArgument("command_fields 的键必须是 Matter 字段编号，例如 \"0\"")
            }
            return [
                MTRContextTagKey: tag,
                MTRDataKey: try encodeDataValue(dictionary[key] as Any),
            ]
        }
        return [
            MTRTypeKey: MTRStructureValueType,
            MTRValueKey: fields,
        ]
    }

    static func encodeDataValue(_ value: Any) throws -> [String: Any] {
        switch value {
        case is NSNull:
            return [MTRTypeKey: MTRNullValueType]
        case let value as Bool:
            return [MTRTypeKey: MTRBooleanValueType, MTRValueKey: value]
        case let value as Int:
            if value < 0 {
                return [MTRTypeKey: MTRSignedIntegerValueType, MTRValueKey: value]
            }
            return [MTRTypeKey: MTRUnsignedIntegerValueType, MTRValueKey: value]
        case let value as Double:
            return [MTRTypeKey: MTRDoubleValueType, MTRValueKey: value]
        case let value as String:
            if let data = Data(base64Encoded: value), value.count >= 4, Data(base64Encoded: value) != nil, value.range(of: "^[A-Za-z0-9+/=]+$", options: .regularExpression) != nil, data.count > 0 && value.hasSuffix("=") {
                return [MTRTypeKey: MTROctetStringValueType, MTRValueKey: data]
            }
            return [MTRTypeKey: MTRUTF8StringValueType, MTRValueKey: value]
        case let value as [Any]:
            return [
                MTRTypeKey: MTRArrayValueType,
                MTRValueKey: try value.map { [MTRDataKey: try encodeDataValue($0)] },
            ]
        case let value as [String: Any]:
            return try encodeCommandFields(value)
        default:
            throw MatterError.invalidArgument("不支持的 command_fields 值类型")
        }
    }

    static func parseJSONObject(_ text: String?) throws -> Any? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        guard let data = text.data(using: .utf8) else {
            throw MatterError.invalidArgument("JSON 不是有效的 UTF-8")
        }
        return try JSONSerialization.jsonObject(with: data)
    }
}
