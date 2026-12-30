import Foundation
import Matter
import Testing
@testable import swift_mcp_matter

@Test func commandFieldTypes() throws {
    let input = try MatterJSON.parseJSONObject(#"{"0":1,"1":0,"2":true,"3":false,"4":2,"5":-1,"6":0.5,"7":"YQ==","8":"base64:YQ==","9":null}"#)
    let root = try MatterJSON.encodeCommandFields(input)
    let fields = try #require(root[MTRValueKey] as? [[String: Any]])
    let types = fields.compactMap { ($0[MTRDataKey] as? [String: Any])?[MTRTypeKey] as? String }
    #expect(types == [MTRUnsignedIntegerValueType, MTRUnsignedIntegerValueType, MTRBooleanValueType,
                      MTRBooleanValueType, MTRUnsignedIntegerValueType, MTRSignedIntegerValueType,
                      MTRDoubleValueType, MTRUTF8StringValueType, MTROctetStringValueType, MTRNullValueType])
    for key in ["256", "-1", "01", "abc"] {
        #expect(throws: MatterError.self) { try MatterJSON.encodeCommandFields([key: 1]) }
    }
}

@Test func explicitNullAndOptionalNilBothStayJSONNull() throws {
    let absent: String? = nil
    let input: [String: Any] = ["null": NSNull(), "none": absent as Any, "nested": [NSNull()]]
    let json = try MatterJSON.stringify(input)
    let values = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    #expect(values["null"] is NSNull)
    #expect(values["none"] is NSNull)
    #expect((values["nested"] as? [Any])?.first is NSNull)
}
