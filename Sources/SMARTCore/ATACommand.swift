import Foundation

/// ATA command parsing utilities.
///
/// Provides static methods for parsing ATA SMART READ DATA and
/// IDENTIFY DEVICE responses.
public enum ATACommand {

    // MARK: - SMART Attribute parsing

    /// Parse an ATA SMART READ DATA response (512 bytes) into
    /// an array of ``SMARTAttribute`` values.
    ///
    /// The 512-byte response is laid out as follows:
    /// - Bytes 0–1: SMART revision word
    /// - Bytes 2–361: 30 attribute entries (12 bytes each)
    /// - Bytes 362–391: 30 threshold values (1 byte each)
    /// - Bytes 392–510: Vendor-specific / offline data collection status
    /// - Byte 511: Data structure checksum
    ///
    /// Each 12-byte attribute entry:
    /// ```
    /// [id: UInt8, flags: UInt16, current: UInt8, worst: UInt8,
    ///  raw: 6 × UInt8, reserved: UInt8]
    /// ```
    ///
    /// Entries whose `id` is `0` are skipped (empty slot).
    ///
    /// - Parameter data: 512-byte SMART READ DATA response.
    /// - Returns: Parsed attributes in order of appearance.
    /// Parse an ATA SMART READ DATA response (512 bytes) into
    /// an array of ``SMARTAttribute`` values, using the thresholds
    /// embedded at bytes 362–391 of the same buffer.
    ///
    /// - Parameter data: 512-byte SMART READ DATA response.
    /// - Returns: Parsed attributes in order of appearance.
    public static func parseSMARTAttributes(_ data: Data) -> [SMARTAttribute] {
        return parseSMARTAttributes(data, separateThresholds: nil)
    }

    /// Parse an ATA SMART READ DATA response (512 bytes) with a separate
    /// 512-byte SMART READ THRESHOLDS response.
    ///
    /// This is the preferred method when both data sources are available
    /// (e.g. when using the `IOATASMARTInterface` plugin), because the
    /// thresholds from `SMARTReadDataThresholds` are authoritative while
    /// the copy embedded in the data response is a convenience copy.
    ///
    /// - Parameters:
    ///   - data: 512-byte SMART READ DATA response.
    ///   - thresholds: 512-byte SMART READ THRESHOLDS response
    ///     (`ata_smart_thresholds_pvt`).
    /// - Returns: Parsed attributes in order of appearance.
    public static func parseSMARTAttributes(
        _ data: Data,
        thresholds separateThresholds: Data
    ) -> [SMARTAttribute] {
        return parseSMARTAttributes(data, separateThresholds: separateThresholds)
    }

    /// Shared implementation: when `separateThresholds` is non-nil it is
    /// parsed as the `ata_smart_thresholds_pvt` structure; otherwise the
    /// embedded thresholds at bytes 362–391 of `data` are used.
    private static func parseSMARTAttributes(
        _ data: Data,
        separateThresholds: Data?
    ) -> [SMARTAttribute] {
        guard data.count >= 512 else { return [] }

        let useSeparate = (separateThresholds?.count ?? 0) >= 512
        var attributes: [SMARTAttribute] = []

        for i in 0 ..< 30 {
            let offset = 2 + i * 12
            guard offset + 11 < data.count else { break }

            let id = data[offset]
            guard id != 0 else { continue }

            // Flags: bytes 1–2, little-endian.
            _ = UInt16(data[offset + 1]) | (UInt16(data[offset + 2]) << 8)

            let current  = UInt32(data[offset + 3])
            let worst    = UInt32(data[offset + 4])
            var rawValue: UInt64 = 0
            for j in 0 ..< 6 {
                rawValue |= UInt64(data[offset + 5 + j]) << (j * 8)
            }

            // Threshold reading strategy:
            //   - If a separate thresholds buffer is provided, read from
            //     the thresholds structure (byte 1 of each 12-byte entry
            //     at offset 2 + i*12).
            //   - Otherwise, use the embedded copy at bytes 362–391 of
            //     the SMART data buffer.
            let threshold: UInt32
            if useSeparate, let thr = separateThresholds {
                // Thresholds structure: [rev:2, (id,threshold,reserved10)*30, …]
                let tOffset = 2 + i * 12 + 1  // threshold byte in this entry
                if tOffset < thr.count {
                    let tID = thr[2 + i * 12]  // id byte of this entry
                    if tID == id || tID == 0 {
                        threshold = UInt32(thr[tOffset])
                    } else {
                        threshold = 0
                    }
                } else {
                    threshold = 0
                }
            } else {
                let fallbackOffset = 362 + i
                threshold = fallbackOffset < data.count ? UInt32(data[fallbackOffset]) : 0
            }

            let name   = SMARTAttributeNames.name(for: id)
            let status = AttrStatus.evaluate(current: current, worst: worst,
                                             threshold: threshold)

            attributes.append(SMARTAttribute(
                id: id,
                name: name,
                current: current,
                worst: worst,
                threshold: threshold,
                rawValue: rawValue,
                status: status
            ))
        }

        return attributes
    }

    // MARK: - IDENTIFY DEVICE parsing

    /// Parse an ATA IDENTIFY DEVICE response (512 bytes).
    ///
    /// Extracts the model number from words 27–46 and serial number
    /// from words 10–19.  ATA strings are stored as big-endian 16-bit
    /// words, so the byte order within each word is swapped for
    /// little-endian hosts.
    ///
    /// - Parameter data: 512-byte IDENTIFY DEVICE response.
    /// - Returns: A `(model, serial)` tuple, or `nil` when the data
    ///   is too short or both strings are empty.
    public static func parseIdentifyData(_ data: Data)
        -> (model: String, serial: String)?
    {
        // Word 46 ends at byte offset 93; we need at least 94 bytes.
        guard data.count >= 94 else { return nil }

        let model  = parseATAString(from: data, startWord: 27, wordCount: 20)
        let serial = parseATAString(from: data, startWord: 10, wordCount: 10)

        let modelTrimmed  = model.trimmingCharacters(in: .whitespaces)
        let serialTrimmed = serial.trimmingCharacters(in: .whitespaces)

        guard !modelTrimmed.isEmpty || !serialTrimmed.isEmpty else { return nil }
        return (modelTrimmed, serialTrimmed)
    }

    // MARK: - Private helpers

    /// Extract a big-endian word-swapped ASCII string from
    /// ATA IDENTIFY data.
    ///
    /// ATA packs each character pair into a 16-bit big-endian word.
    /// On a little-endian host the bytes within each word must be
    /// swapped so the string reads correctly.
    ///
    /// - Parameters:
    ///   - data: Raw IDENTIFY DEVICE buffer.
    ///   - startWord: Zero-based ATA word index to start reading.
    ///   - wordCount: Number of ATA words to read.
    /// - Returns: The decoded ASCII string (may contain trailing spaces).
    private static func parseATAString(from data: Data,
                                       startWord: Int,
                                       wordCount: Int) -> String
    {
        var bytes: [UInt8] = []
        for w in 0 ..< wordCount {
            let wordOffset = (startWord + w) * 2
            guard wordOffset + 1 < data.count else { break }
            // Big-endian word: high byte first, then low byte.
            bytes.append(data[wordOffset + 1])
            bytes.append(data[wordOffset])
        }
        // ATA strings are space-padded; stop at the first null byte
        // when present (common in fragmented / partial buffer fills).
        if let nullIndex = bytes.firstIndex(of: 0) {
            bytes = Array(bytes[..<nullIndex])
        }
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }
}
