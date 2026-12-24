import CoreFoundation
import Foundation

public enum AttributeValue: Equatable, Sendable {
    case string(String)
    case bool(Bool)
    case int(Int)

    public static func scalar(_ raw: CFTypeRef?) -> AttributeValue? {
        guard let raw else { return nil }
        if CFGetTypeID(raw) == CFBooleanGetTypeID() {
            return .bool(CFBooleanGetValue(unsafeDowncast(raw, to: CFBoolean.self)))
        }
        if let string = raw as? String { return .string(string) }
        if let int = raw as? Int { return .int(int) }
        return nil
    }
}
