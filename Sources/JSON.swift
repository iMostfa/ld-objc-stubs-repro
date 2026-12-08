import Foundation

public func jsonObject(from text: String) throws -> Any {
    try JSONSerialization.jsonObject(with: Data(text.utf8), options: [])
}

public func jsonText(from object: Any) throws -> String? {
    String(data: try JSONSerialization.data(withJSONObject: object, options: []), encoding: .utf8)
}
