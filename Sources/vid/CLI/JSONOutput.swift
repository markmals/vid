import Foundation

#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#elseif canImport(Musl)
    import Musl
#endif

/// Writes JSON documents: indented for a terminal, one compact line otherwise.
///
/// Keys are sorted so that output is byte-for-byte stable across platforms.
enum JSONOutput {
    static func write(_ document: some Encodable, to handle: FileHandle = .standardOutput) throws {
        handle.write(try encoded(document, pretty: isatty(handle.fileDescriptor) != 0))
    }

    static func encoded(_ document: some Encodable, pretty: Bool) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        if pretty {
            encoder.outputFormatting.insert(.prettyPrinted)
        }
        var data = try encoder.encode(document)
        data.append(UInt8(ascii: "\n"))
        return data
    }
}
