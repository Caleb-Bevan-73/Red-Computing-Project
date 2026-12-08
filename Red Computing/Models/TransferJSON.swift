// Preserves optional JSON extensions and checks input limits before recursive decoding.

import Foundation

/// Bounded, inert JSON values retained for optional transfer extensions.
/// Decimal keeps supported JSON numbers precise (up to 38 significant digits).
nonisolated indirect enum TransferJSON: Codable, Equatable, Sendable {
    case object([String: TransferJSON])
    case array([TransferJSON])
    case string(String)
    case number(Decimal)
    case bool(Bool)
    case null

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() { self = .null }
        else if let string = try? value.decode(String.self) { self = .string(string) }
        else if let bool = try? value.decode(Bool.self) { self = .bool(bool) }
        else if let number = try? value.decode(Decimal.self) { self = .number(number) }
        else if let array = try? value.decode([TransferJSON].self) { self = .array(array) }
        else { self = .object(try value.decode([String: TransferJSON].self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .object(let object): try value.encode(object)
        case .array(let array): try value.encode(array)
        case .string(let string): try value.encode(string)
        case .number(let number): try value.encode(number)
        case .bool(let bool): try value.encode(bool)
        case .null: try value.encodeNil()
        }
    }

    var object: [String: TransferJSON]? { if case .object(let value) = self { value } else { nil } }
    var array: [TransferJSON]? { if case .array(let value) = self { value } else { nil } }
    var string: String? { if case .string(let value) = self { value } else { nil } }
}

/// Preflight before recursive Codable decoding: limits nesting/allocation and
/// rejects duplicate object keys instead of allowing ambiguous last-wins input.
nonisolated struct TransferJSONGuard {
    static let maximumBytes = 262_144
    static let maximumStringBytes = 4_096
    private let bytes: [UInt8]
    private var index = 0
    private var nodes = 0
    private let maximumNodes: Int

    init(data: Data, maximumNodes: Int = 8_192) throws {
        guard !data.isEmpty, data.count <= Self.maximumBytes else { throw BuildTransferError.limit }
        bytes = Array(data)
        self.maximumNodes = maximumNodes
    }

    mutating func validate() throws {
        try value(depth: 0)
        whitespace()
        // One complete JSON value is allowed. After trailing whitespace, any extra
        // bytes (including a second document) make the input malformed.
        guard index == bytes.count else { throw BuildTransferError.malformed }
    }

    private mutating func whitespace() {
        while index < bytes.count, [9, 10, 13, 32].contains(bytes[index]) { index += 1 }
    }

    private mutating func consume(_ byte: UInt8) -> Bool {
        whitespace()
        guard index < bytes.count, bytes[index] == byte else { return false }
        index += 1
        return true
    }

    private mutating func string() throws -> String {
        whitespace()
        guard index < bytes.count, bytes[index] == 34 else { throw BuildTransferError.malformed }
        let start = index
        index += 1
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            // Skip the escaped byte so an escaped quote cannot end the string.
            // JSONDecoder below performs the full escape and Unicode validation.
            if byte == 92 {
                guard index < bytes.count else { throw BuildTransferError.malformed }
                index += 1
            } else if byte == 34 {
                // An escaped character can occupy six source bytes, plus two outer quotes.
                // Check that encoded bound first, then check the actual decoded UTF-8 size below.
                guard index - start <= Self.maximumStringBytes * 6 + 2 else { throw BuildTransferError.limit }
                let result = try JSONDecoder().decode(String.self, from: Data(bytes[start..<index]))
                guard result.utf8.count <= Self.maximumStringBytes else { throw BuildTransferError.limit }
                return result
            }
        }
        throw BuildTransferError.malformed
    }

    private mutating func value(depth: Int) throws {
        // Depth bounds recursive nesting; the node count also bounds very wide,
        // shallow arrays and objects. A byte-size limit alone does not cover both shapes.
        nodes += 1
        guard depth <= 16, nodes <= maximumNodes else { throw BuildTransferError.limit }
        whitespace()
        guard index < bytes.count else { throw BuildTransferError.malformed }
        // Read JSON punctuation directly as UTF-8 bytes: 123/125 are braces,
        // 91/93 are brackets, and 34 is a quotation mark.
        switch bytes[index] {
        case 123:
            index += 1
            var keys = Set<String>()
            if consume(125) { return }
            repeat {
                let key = try string()
                // Keys are checked after unescaping, so equivalent escaped spellings cannot
                // hide a duplicate. Byte 58 is the colon required before the associated value.
                guard keys.insert(key).inserted, consume(58) else { throw BuildTransferError.malformed }
                try value(depth: depth + 1)
                if consume(125) { return }
            } while consume(44)
            throw BuildTransferError.malformed
        case 91:
            index += 1
            if consume(93) { return }
            repeat {
                try value(depth: depth + 1)
                if consume(93) { return }
            } while consume(44)
            throw BuildTransferError.malformed
        case 34:
            _ = try string()
        default:
            let start = index
            // A scalar token ends at JSON whitespace, a comma, or its container's closing
            // bracket/brace. Decimal decoding below validates the complete numeric token.
            while index < bytes.count, ![9, 10, 13, 32, 44, 93, 125].contains(bytes[index]) { index += 1 }
            guard index > start, index - start <= 128 else { throw BuildTransferError.malformed }
            let token = Data(bytes[start..<index])
            let text = String(decoding: token, as: UTF8.self)
            if ["true", "false", "null"].contains(text) { return }
            // Reject unsupported precision instead of rounding retained numeric data.
            let mantissa = text.split(whereSeparator: { $0 == "e" || $0 == "E" }).first ?? ""
            guard mantissa.filter({ $0.isNumber }).count <= 38,
                  (try? JSONDecoder().decode(Decimal.self, from: token)) != nil else {
                throw BuildTransferError.malformed
            }
        }
    }
}
