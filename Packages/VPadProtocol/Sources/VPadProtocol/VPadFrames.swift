import Foundation

// MARK: - Big-endian byte helpers

extension Data {
    mutating func appendUInt16BE(_ value: UInt16) {
        append(UInt8(truncatingIfNeeded: value >> 8))
        append(UInt8(truncatingIfNeeded: value))
    }

    mutating func appendUInt32BE(_ value: UInt32) {
        append(UInt8(truncatingIfNeeded: value >> 24))
        append(UInt8(truncatingIfNeeded: value >> 16))
        append(UInt8(truncatingIfNeeded: value >> 8))
        append(UInt8(truncatingIfNeeded: value))
    }

    mutating func appendUInt64BE(_ value: UInt64) {
        append(UInt8(truncatingIfNeeded: value >> 56))
        append(UInt8(truncatingIfNeeded: value >> 48))
        append(UInt8(truncatingIfNeeded: value >> 40))
        append(UInt8(truncatingIfNeeded: value >> 32))
        append(UInt8(truncatingIfNeeded: value >> 24))
        append(UInt8(truncatingIfNeeded: value >> 16))
        append(UInt8(truncatingIfNeeded: value >> 8))
        append(UInt8(truncatingIfNeeded: value))
    }

    func readUInt16BE(at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= count else { return nil }
        return withUnsafeBytes { buffer in
            UInt16(bigEndian: buffer.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
        }
    }

    func readUInt32BE(at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= count else { return nil }
        return withUnsafeBytes { buffer in
            UInt32(bigEndian: buffer.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
        }
    }

    func readUInt64BE(at offset: Int) -> UInt64? {
        guard offset >= 0, offset + 8 <= count else { return nil }
        return withUnsafeBytes { buffer in
            UInt64(bigEndian: buffer.loadUnaligned(fromByteOffset: offset, as: UInt64.self))
        }
    }
}

// MARK: - Framing

public struct VPadFrame: Equatable, Sendable {
    public let type: FrameType
    public let body: Data

    public init(type: FrameType, body: Data = Data()) {
        self.type = type
        self.body = body
    }
}

public enum VPadFrameError: Error, Equatable {
    case invalidLength(Int)
    case unknownType(UInt8)
    case malformed
}

public enum VPadFrameCodec {
    public static func wrap(payload: Data) -> Data {
        var output = Data(capacity: 4 + payload.count)
        output.appendUInt32BE(UInt32(payload.count))
        output.append(payload)
        return output
    }

    public static func encode(type: FrameType, body: Data = Data()) -> Data {
        var payload = Data(capacity: 1 + body.count)
        payload.append(type.rawValue)
        payload.append(body)
        return wrap(payload: payload)
    }

    public static func parse(payload: Data) throws -> VPadFrame {
        guard let rawType = payload.first else {
            throw VPadFrameError.malformed
        }
        guard let type = FrameType(rawValue: rawType) else {
            throw VPadFrameError.unknownType(rawType)
        }
        return VPadFrame(type: type, body: Data(payload.dropFirst()))
    }
}

/// Incremental `[4-byte BE length][payload]` decoder. Yields raw payloads so
/// the TCP layer can decide whether to decrypt before calling `parse(payload:)`.
public struct VPadFrameDecoder: Sendable {
    public let maxPayloadLength: Int
    private var buffer = Data()

    public init(maxPayloadLength: Int = VPadConstants.maxFramePayload) {
        self.maxPayloadLength = maxPayloadLength
    }

    public var bufferedByteCount: Int { buffer.count }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: true)
    }

    public mutating func append(_ data: Data) throws -> [Data] {
        buffer.append(data)
        var payloads: [Data] = []
        while buffer.count >= 4 {
            guard let rawLength = buffer.readUInt32BE(at: 0) else { break }
            let length = Int(rawLength)
            guard length > 0, length <= maxPayloadLength else {
                throw VPadFrameError.invalidLength(length)
            }
            guard buffer.count >= 4 + length else { break }
            let payload = buffer.subdata(in: 4..<(4 + length))
            // `Data.removeFirst` advances `startIndex`; rebuild the buffer so
            // subsequent absolute subdata ranges stay 0-based.
            buffer = Data(buffer.dropFirst(4 + length))
            payloads.append(payload)
        }
        return payloads
    }
}

// MARK: - File transfer payloads (§5)

public struct FileHeaderPayload: Equatable, Sendable {
    public let fileName: String
    public let fileSize: UInt64

    public init(fileName: String, fileSize: UInt64) {
        self.fileName = fileName
        self.fileSize = fileSize
    }

    public func encoded() -> Data? {
        guard let nameBytes = fileName.data(using: .utf8),
              !nameBytes.isEmpty,
              nameBytes.count <= VPadConstants.maxFileNameBytes,
              nameBytes.count <= 1_024 else {
            return nil
        }
        var data = Data(capacity: 2 + nameBytes.count + 8)
        data.appendUInt16BE(UInt16(nameBytes.count))
        data.append(nameBytes)
        data.appendUInt64BE(fileSize)
        return data
    }

    public static func decode(_ body: Data) -> FileHeaderPayload? {
        guard let nameLength = body.readUInt16BE(at: 0),
              nameLength > 0,
              nameLength <= 1_024,
              body.count == 2 + Int(nameLength) + 8,
              let fileSize = body.readUInt64BE(at: 2 + Int(nameLength)),
              let fileName = String(data: body.subdata(in: 2..<(2 + Int(nameLength))), encoding: .utf8) else {
            return nil
        }
        return FileHeaderPayload(fileName: fileName, fileSize: fileSize)
    }
}

public struct FileChunkPayload: Equatable, Sendable {
    public let data: Data

    public init(data: Data) {
        self.data = data
    }

    public func encoded() -> Data? {
        guard data.count <= VPadConstants.fileChunkSize else { return nil }
        var output = Data(capacity: 4 + data.count)
        output.appendUInt32BE(UInt32(data.count))
        output.append(data)
        return output
    }

    public static func decode(_ body: Data) -> FileChunkPayload? {
        guard let length = body.readUInt32BE(at: 0) else { return nil }
        let chunkLength = Int(length)
        guard chunkLength <= VPadConstants.fileChunkSize,
              body.count == 4 + chunkLength else {
            return nil
        }
        return FileChunkPayload(data: body.subdata(in: 4..<(4 + chunkLength)))
    }
}

public struct FileTrailerPayload: Equatable, Sendable {
    public let sha256: Data

    public init(sha256: Data) {
        self.sha256 = sha256
    }

    public func encoded() -> Data? {
        sha256.count == 32 ? sha256 : nil
    }

    public static func decode(_ body: Data) -> FileTrailerPayload? {
        body.count == 32 ? FileTrailerPayload(sha256: body) : nil
    }
}

public struct FileStatusPayload: Equatable, Sendable {
    public let status: FileStatus

    public init(status: FileStatus) {
        self.status = status
    }

    public func encoded() -> Data {
        Data([status.rawValue])
    }

    public static func decode(_ body: Data) -> FileStatusPayload? {
        guard body.count == 1, let status = FileStatus(rawValue: body[body.startIndex]) else {
            return nil
        }
        return FileStatusPayload(status: status)
    }
}

// MARK: - Display metrics payload (§4.1)

public struct DisplayDescriptor: Sendable, Codable, Equatable, Identifiable, Hashable {
    public var id: UInt32 { displayID }
    public var displayID: UInt32
    public var name: String
    public var frame: MappingRegion
    public var isMain: Bool

    public init(displayID: UInt32, name: String, frame: MappingRegion, isMain: Bool) {
        self.displayID = displayID
        self.name = name
        self.frame = frame
        self.isMain = isMain
    }
}

public struct DisplayMetricsPayload: Sendable, Codable, Equatable {
    public var displayWidth: Double
    public var displayHeight: Double
    public var displayCount: Int
    public var effectiveMapping: AreaMappingConfiguration
    public var displays: [DisplayDescriptor]
    public var isUserOverrideFromMac: Bool
    public var mappingRevision: UInt64
    public var isAccessibilityTrusted: Bool

    private enum CodingKeys: String, CodingKey {
        case displayWidth
        case displayHeight
        case displayCount
        case effectiveMapping
        case displays
        case isUserOverrideFromMac
        case mappingRevision
        case isAccessibilityTrusted
    }

    public init(
        displayWidth: Double,
        displayHeight: Double,
        displayCount: Int,
        effectiveMapping: AreaMappingConfiguration,
        displays: [DisplayDescriptor] = [],
        isUserOverrideFromMac: Bool = false,
        mappingRevision: UInt64 = 0,
        isAccessibilityTrusted: Bool = true
    ) {
        self.displayWidth = displayWidth
        self.displayHeight = displayHeight
        self.displayCount = displayCount
        self.effectiveMapping = effectiveMapping
        self.displays = displays
        self.isUserOverrideFromMac = isUserOverrideFromMac
        self.mappingRevision = mappingRevision
        self.isAccessibilityTrusted = isAccessibilityTrusted
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.displayWidth = try container.decode(Double.self, forKey: .displayWidth)
        self.displayHeight = try container.decode(Double.self, forKey: .displayHeight)
        self.displayCount = try container.decode(Int.self, forKey: .displayCount)
        self.effectiveMapping = try container.decode(AreaMappingConfiguration.self, forKey: .effectiveMapping)
        self.displays = try container.decodeIfPresent([DisplayDescriptor].self, forKey: .displays) ?? []
        self.isUserOverrideFromMac = try container.decodeIfPresent(Bool.self, forKey: .isUserOverrideFromMac) ?? false
        self.mappingRevision = try container.decodeIfPresent(UInt64.self, forKey: .mappingRevision) ?? 0
        self.isAccessibilityTrusted = try container.decodeIfPresent(Bool.self, forKey: .isAccessibilityTrusted) ?? true
    }
}

// MARK: - File name sanitization

public enum VPadFileNameSanitizer {
    /// Strips path components and control characters. Rejects `..`, absolute paths,
    /// null bytes, and control characters. Returns nil when the remaining name is empty,
    /// a traversal sentinel, or too long.
    public static func sanitize(_ raw: String) -> String? {
        guard !raw.isEmpty else { return nil }

        // Reject null bytes and control characters
        guard !raw.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else {
            return nil
        }

        let normalized = raw.precomposedStringWithCanonicalMapping

        // Reject absolute paths (/ or \) or Windows drive letters (e.g. C:)
        if normalized.hasPrefix("/") || normalized.hasPrefix("\\") {
            return nil
        }
        if normalized.count >= 3,
           let first = normalized.first, first.isLetter,
           normalized[normalized.index(after: normalized.startIndex)] == ":" {
            let third = normalized[normalized.index(normalized.startIndex, offsetBy: 2)]
            if third == "/" || third == "\\" {
                return nil
            }
        }

        // Split by both POSIX and Windows path separators
        let pathSeparators = CharacterSet(charactersIn: "/\\")
        let components = normalized.components(separatedBy: pathSeparators)

        // Reject if any path component is ".." or "."
        if components.contains("..") || components.contains(".") {
            return nil
        }

        // Strip path components by taking the last component
        guard let last = components.last, !last.isEmpty else {
            return nil
        }

        // Forbidden characters within a filename
        let forbidden = CharacterSet(charactersIn: "/\\:\u{0000}").union(.controlCharacters)
        let candidate = last
            .components(separatedBy: forbidden)
            .joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !candidate.isEmpty, candidate != ".", candidate != ".." else {
            return nil
        }
        guard candidate.utf8.count <= VPadConstants.maxFileNameBytes else {
            return nil
        }
        return candidate
    }
}

public struct GestureCatalogEntry: Sendable, Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var summary: String
    public var kind: String

    public init(id: String, name: String, summary: String, kind: String) {
        self.id = id
        self.name = name
        self.summary = summary
        self.kind = kind
    }
}

public struct GestureCatalogPayload: Sendable, Codable, Equatable {
    public var revision: Int
    public var updatedAtEpochMs: Int64
    public var actions: [GestureCatalogEntry]

    public init(revision: Int = 1, updatedAtEpochMs: Int64 = 0, actions: [GestureCatalogEntry] = []) {
        self.revision = revision
        self.updatedAtEpochMs = updatedAtEpochMs
        self.actions = actions
    }
}

public struct MacAppDescriptor: Sendable, Codable, Equatable, Identifiable {
    public var id: String { bundleIdentifier }
    public var bundleIdentifier: String
    public var name: String
    public var isActive: Bool

    public init(bundleIdentifier: String, name: String, isActive: Bool = false) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.isActive = isActive
    }
}

public struct RunningAppsPayload: Sendable, Codable, Equatable {
    public var frontmostBundleIdentifier: String?
    public var apps: [MacAppDescriptor]

    public init(frontmostBundleIdentifier: String? = nil, apps: [MacAppDescriptor] = []) {
        self.frontmostBundleIdentifier = frontmostBundleIdentifier
        self.apps = apps
    }
}
