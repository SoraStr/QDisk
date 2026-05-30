import Foundation

/// NVMe command parsing utilities.
///
/// Provides a static method for parsing the NVMe SMART / Health
/// Information Log (Log Identifier 0x02, 512 bytes).
///
/// ## Normalized values
///
/// NVMe does not use the ATA normalized-value scheme (100 = perfect,
/// decreasing = degrading).  We compute meaningful ``current``,
/// ``worst``, and ``threshold`` values for each field so the UI can
/// display them consistently alongside ATA attributes:
///
/// | Field               | Current              | Threshold     |
/// |---------------------|----------------------|---------------|
/// | Critical Warning    | 100 if OK, 0 if warn | 1             |
/// | Temperature         | raw (°C)             | 70            |
/// | Available Spare     | raw (%)              | 10            |
/// | Percentage Used     | 100 − raw (%)        | 90            |
/// | Unsafe Shutdowns    | 100 if 0, else ↓     | 1             |
/// | Media Errors        | 100 if 0, else ↓     | 1             |
/// | Error Log Entries   | 100 if 0, else ↓     | 1             |
/// | Counters (other)    | raw (display only)   | 0             |
public enum NVMeCommand {

    // MARK: - Synthetic attribute IDs

    /// Synthetic attribute IDs for NVMe log fields.
    /// Values start at 200 to avoid collisions with standard ATA IDs.
    private enum ID: UInt8 {
        case criticalWarning      = 200
        case temperature          = 201
        case availableSpare       = 202
        case availableSpareThresh = 203
        case percentageUsed       = 204
        case dataUnitsRead        = 205
        case dataUnitsWritten     = 206
        case hostReadCommands     = 207
        case hostWriteCommands    = 208
        case controllerBusyTime   = 209
        case powerCycles          = 210
        case powerOnHours         = 211
        case unsafeShutdowns      = 212
        case mediaErrors          = 213
        case errorLogEntries      = 214
    }

    // MARK: - Log page parsing

    /// Parse an NVMe SMART / Health Information Log page (512 bytes).
    ///
    /// | Offset | Field                            | Width    |
    /// |--------|----------------------------------|----------|
    /// | 0      | Critical Warning                 | 1 byte   |
    /// | 1–2    | Composite Temperature (Kelvin)   | 2 bytes  |
    /// | 3      | Available Spare (%)              | 1 byte   |
    /// | 4      | Available Spare Threshold (%)    | 1 byte   |
    /// | 5      | Percentage Used                  | 1 byte   |
    /// | 32–47  | Data Units Read                  | 8 bytes  |
    /// | 48–63  | Data Units Written               | 8 bytes  |
    /// | 64–79  | Host Read Commands               | 8 bytes  |
    /// | 80–95  | Host Write Commands              | 8 bytes  |
    /// | 96–111 | Controller Busy Time (minutes)   | 8 bytes  |
    /// | 112–127| Power Cycles                     | 8 bytes  |
    /// | 128–143| Power On Hours                   | 8 bytes  |
    /// | 144–159| Unsafe Shutdowns                 | 8 bytes  |
    /// | 160–175| Media & Data Integrity Errors    | 8 bytes  |
    /// | 176–191| Error Info Log Entries           | 8 bytes  |
    ///
    /// - Parameter data: 512-byte NVMe health log page.
    /// - Returns: Array of ``SMARTAttribute`` values.
    public static func parseSMARTLogPage(_ data: Data) -> [SMARTAttribute] {
        guard data.count >= 512 else { return [] }

        var attributes: [SMARTAttribute] = []
        let tempK = UInt16(data[1]) | (UInt16(data[2]) << 8)
        let tempC = UInt8(tempK > 273 ? min(tempK - 273, 255) : 0)
        let spare = data[3]
        let spareThresh = data[4]
        let pctUsed = data[5]

        // ── Critical Warning ──
        let cw = data[0]
        attributes.append(SMARTAttribute(
            id: ID.criticalWarning.rawValue,
            name: L10n.attrCriticalWarning,
            current: cw == 0 ? 100 : 0,
            worst: cw == 0 ? 100 : 0,
            threshold: 1,
            rawValue: UInt64(cw),
            direction: .higherIsBetter
        ))

        // ── Temperature (Kelvin → Celsius).  Lower is better. ──
        let tempC32 = UInt32(tempC)
        attributes.append(SMARTAttribute(
            id: ID.temperature.rawValue,
            name: L10n.attrTemperature,
            current: tempC32, worst: tempC32, threshold: 70,
            rawValue: UInt64(tempC),
            direction: .lowerIsBetter
        ))

        // ── Available Spare (%) ──
        let thresholdSpare = UInt32(spareThresh > 0 ? spareThresh : 10)
        attributes.append(SMARTAttribute(
            id: ID.availableSpare.rawValue,
            name: L10n.attrAvailableSpare,
            current: UInt32(spare), worst: UInt32(spare),
            threshold: thresholdSpare,
            rawValue: UInt64(spare),
            direction: .higherIsBetter
        ))

        // ── Percentage Used → Remaining Life (100 = new) ──
        let remaining = UInt32(100 - min(pctUsed, 100))
        attributes.append(SMARTAttribute(
            id: ID.percentageUsed.rawValue,
            name: L10n.attrPercentageUsed,
            current: remaining, worst: remaining, threshold: 10,
            rawValue: UInt64(pctUsed),
            direction: .higherIsBetter
        ))

        // ── Monotonic counters (informational, threshold = 0) ──
        let counters: [(ID, String, Int)] = [
            (.dataUnitsRead,    L10n.attrDataUnitsRead,    32),
            (.dataUnitsWritten, L10n.attrDataUnitsWritten, 48),
            (.hostReadCommands, L10n.attrHostReadCommands, 64),
            (.hostWriteCommands,L10n.attrHostWriteCommands,80),
            (.controllerBusyTime,L10n.attrCtrlBusyTime,    96),
            (.powerCycles,      L10n.attrPowerCycles,      112),
            (.powerOnHours,     L10n.attrPowerOnHours,     128),
        ]
        for (id, name, offset) in counters {
            let v = readLE64(data, at: offset)
            let d = UInt32(v)  // full value, no 255 cap
            attributes.append(SMARTAttribute(
                id: id.rawValue, name: name,
                current: d, worst: d, threshold: 0,
                rawValue: v,
                direction: .higherIsBetter
            ))
        }

        // ── Error-counters: raw count, lower = better, fault when ≥ threshold ──
        let errorAttrs: [(ID, String, Int)] = [
            (.unsafeShutdowns, L10n.attrUnsafeShutdowns, 144),
            (.mediaErrors,     L10n.attrMediaErrors,     160),
            (.errorLogEntries, L10n.attrErrorLogEntries, 176),
        ]
        for (id, name, offset) in errorAttrs {
            let v = readLE64(data, at: offset)
            let d = UInt32(v)
            attributes.append(SMARTAttribute(
                id: id.rawValue, name: name,
                current: d, worst: d, threshold: 1,
                rawValue: v,
                direction: .lowerIsBetter
            ))
        }

        return attributes
    }

    // MARK: - Private helpers

    /// Read a little-endian 64-bit unsigned integer from `data`
    /// starting at `offset`.
    private static func readLE64(_ data: Data, at offset: Int) -> UInt64 {
        var value: UInt64 = 0
        for i in 0 ..< 8 {
            guard offset + i < data.count else { break }
            value |= UInt64(data[offset + i]) << (i * 8)
        }
        return value
    }
}
