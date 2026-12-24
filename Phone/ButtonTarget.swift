import CoreFoundation
import Foundation

/// Any JSON: a setting's value is a number, a string, a switch, or an object
/// (a button's target, a night light).
enum JSONValue: Codable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() {
            self = .null
        } else if let it = try? value.decode(Bool.self) {
            self = .bool(it)
        } else if let it = try? value.decode(Int.self) {
            self = .int(it)
        } else if let it = try? value.decode(Double.self) {
            self = .double(it)
        } else if let it = try? value.decode(String.self) {
            self = .string(it)
        } else if let it = try? value.decode([JSONValue].self) {
            self = .array(it)
        } else {
            self = .object(try value.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .null: try value.encodeNil()
        case .bool(let it): try value.encode(it)
        case .int(let it): try value.encode(it)
        case .double(let it): try value.encode(it)
        case .string(let it): try value.encode(it)
        case .array(let it): try value.encode(it)
        case .object(let it): try value.encode(it)
        }
    }

    /// From JSONSerialization's reading.
    init(any: Any) {
        switch any {
        case let it as NSNumber:
            if CFGetTypeID(it) == CFBooleanGetTypeID() {
                self = .bool(it.boolValue)
            } else if let whole = Int(exactly: it) {
                self = .int(whole)
            } else {
                self = .double(it.doubleValue)
            }
        case let it as String: self = .string(it)
        case let it as [Any]: self = .array(it.map(JSONValue.init(any:)))
        case let it as [String: Any]: self = .object(it.mapValues(JSONValue.init(any:)))
        default: self = .null
        }
    }

    /// For JSONSerialization.
    var any: Any {
        switch self {
        case .null: return NSNull()
        case .bool(let it): return it
        case .int(let it): return it
        case .double(let it): return it
        case .string(let it): return it
        case .array(let it): return it.map(\.any)
        case .object(let it): return it.mapValues(\.any)
        }
    }

    var bool: Bool? {
        if case .bool(let it) = self { return it }
        return nil
    }

    var int: Int? {
        switch self {
        case .int(let it): return it
        case .double(let it): return Int(it.rounded())
        default: return nil
        }
    }

    var string: String? {
        if case .string(let it) = self { return it }
        return nil
    }

    subscript(key: String) -> JSONValue? {
        if case .object(let it) = self { return it[key] }
        return nil
    }

    /// The object with one field changed; nil if it is no object.
    func with(_ key: String, _ value: JSONValue) -> JSONValue? {
        guard case .object(var it) = self else { return nil }
        it[key] = value
        return .object(it)
    }
}

/// A device's values: by part id, then by setting.
typealias PartValues = [String: [String: JSONValue]]

/// A direct recipient, a choice made by the board, or nothing.
enum ButtonTarget: Equatable {
    case nothing
    case anyone
    case favorites
    case contact(String)

    init(_ value: JSONValue?) {
        if value?["favorites"]?.bool == true {
            self = .favorites
        } else if let id = value?["contact"]?.string {
            self = .contact(id)
        } else if value?["anyone"]?.bool == true {
            self = .anyone
        } else {
            self = .nothing
        }
    }

    var json: JSONValue {
        switch self {
        case .nothing: return .null
        case .favorites: return .object(["favorites": .bool(true)])
        case .anyone: return .object(["anyone": .bool(true)])
        case .contact(let id): return .object(["contact": .string(id)])
        }
    }
}
