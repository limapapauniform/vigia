import Foundation

/// ZIP sem compressão (método "stored"), suficiente para montar um .docx.
struct ZipWriter {
    private var body = Data()
    private var central = Data()
    private var count: UInt16 = 0

    mutating func add(_ name: String, _ content: Data) {
        let nameData = Data(name.utf8)
        let crc = CRC32.checksum(content)
        let size = UInt32(content.count)
        let offset = UInt32(body.count)

        body.append(le32(0x0403_4b50))
        body.append(le16(20))          // versão necessária
        body.append(le16(0x0800))      // nomes em UTF-8
        body.append(le16(0))           // sem compressão
        body.append(le16(0))           // hora
        body.append(le16(0x21))        // data: 01/01/1980
        body.append(le32(crc))
        body.append(le32(size))
        body.append(le32(size))
        body.append(le16(UInt16(nameData.count)))
        body.append(le16(0))
        body.append(nameData)
        body.append(content)

        central.append(le32(0x0201_4b50))
        central.append(le16(20))
        central.append(le16(20))
        central.append(le16(0x0800))
        central.append(le16(0))
        central.append(le16(0))
        central.append(le16(0x21))
        central.append(le32(crc))
        central.append(le32(size))
        central.append(le32(size))
        central.append(le16(UInt16(nameData.count)))
        central.append(le16(0))
        central.append(le16(0))
        central.append(le16(0))
        central.append(le16(0))
        central.append(le32(0))
        central.append(le32(offset))
        central.append(nameData)

        count += 1
    }

    func finish() -> Data {
        var out = body
        let centralOffset = UInt32(out.count)
        out.append(central)
        out.append(le32(0x0605_4b50))
        out.append(le16(0))
        out.append(le16(0))
        out.append(le16(count))
        out.append(le16(count))
        out.append(le32(UInt32(central.count)))
        out.append(le32(centralOffset))
        out.append(le16(0))
        return out
    }

    private func le16(_ v: UInt16) -> Data { Data([UInt8(v & 0xff), UInt8(v >> 8)]) }
    private func le32(_ v: UInt32) -> Data {
        Data([UInt8(v & 0xff), UInt8((v >> 8) & 0xff), UInt8((v >> 16) & 0xff), UInt8(v >> 24)])
    }
}

enum CRC32 {
    static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func checksum(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for b in data { c = table[Int((c ^ UInt32(b)) & 0xff)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }
}
