import Foundation

/// Human-readable names for ATA / NVMe SMART attribute identifiers.
///
/// Access a name via `SMARTAttributeNames.name(for: id)`.
/// Unknown IDs return `"Unknown (ID: N)"`.
public enum SMARTAttributeNames {

    // MARK: - Name lookup

    /// Return the human-readable name for the given SMART attribute ID.
    /// - Parameter id: The attribute identifier (0–255).
    /// - Returns: A human-readable string, or `"Unknown (ID: \(id))"` if the
    ///   ID is not recognised.
    public static func name(for id: UInt8) -> String {
        if let known = nameLookup[id] {
            return known
        }
        return "Unknown (ID: \(id))"
    }

    // MARK: - Name database (88 entries)

    private static let nameLookup: [UInt8: String] = {
        var dict: [UInt8: String] = [:]

        // ---- 1–13: widely standardised ATA attributes ----
        dict[1]   = "Raw Read Error Rate"
        dict[2]   = "Throughput Performance"
        dict[3]   = "Spin-Up Time"
        dict[4]   = "Start/Stop Count"
        dict[5]   = "Reallocated Sectors Count"
        dict[6]   = "Read Channel Margin"
        dict[7]   = "Seek Error Rate"
        dict[8]   = "Seek Time Performance"
        dict[9]   = "Power-On Hours"
        dict[10]  = "Spin Retry Count"
        dict[11]  = "Recalibration Retries"
        dict[12]  = "Power Cycle Count"
        dict[13]  = "Soft Read Error Rate"

        // ---- 100–105: SSD / vendor-specific ----
        dict[100] = "Erase/Program Cycles"
        dict[101] = "Wear Leveling Count"
        dict[102] = "Program Fail Count (Total)"
        dict[103] = "Erase Fail Count (Total)"
        dict[104] = "Unexpected Power Loss Count"
        dict[105] = "Used Reserved Block Count (Total)"

        // ---- 160–200: miscellaneous ATA attributes ----
        dict[160] = "Uncorrectable Sector Count"
        dict[161] = "Valid Spare Block Count"
        dict[162] = "Initial Invalid Block Count"
        dict[163] = "Total Erase Count"
        dict[164] = "Maximum Erase Count"
        dict[165] = "Minimum Erase Count"
        dict[166] = "Average Erase Count"
        dict[167] = "SSD Protect Mode Count"
        dict[168] = "SATA PHY Error Count"
        dict[169] = "Remaining Life Percentage"
        dict[170] = "Available Reserved Space"
        dict[171] = "SSD Program Fail Count"
        dict[172] = "SSD Erase Fail Count"
        dict[173] = "Wear Leveling Count (SSD)"
        dict[174] = "Unexpected Power Loss Count (SSD)"
        dict[175] = "Program Fail Count (Chip)"
        dict[176] = "Erase Fail Count (Chip)"
        dict[177] = "Wear Range Delta"
        dict[178] = "Used Reserved Block Count (Chip)"
        dict[179] = "Used Reserved Block Count (Total)"
        dict[180] = "Unused Reserved Block Count (Total)"
        dict[181] = "Program Fail Count (Total)"
        dict[182] = "Erase Fail Count (Total)"
        dict[183] = "SATA Downshift Error Count"
        dict[184] = "End-to-End Error Count"
        dict[185] = "Head Stability"
        dict[186] = "Induced Op-Vibration Detection"
        dict[187] = "Reported Uncorrectable Errors"
        dict[188] = "Command Timeout"
        dict[189] = "High Fly Writes"
        dict[190] = "Airflow Temperature Celsius"
        dict[191] = "G-Sense Error Rate"
        dict[192] = "Power-Off Retract Count"
        dict[193] = "Load/Unload Cycle Count"
        dict[194] = "Temperature Celsius"
        dict[195] = "Hardware ECC Recovered"
        dict[196] = "Reallocation Event Count"
        dict[197] = "Current Pending Sector Count"
        dict[198] = "Off-Line Uncorrectable Sector Count"
        dict[199] = "UltraDMA CRC Error Count"
        dict[200] = "Write Error Rate"

        // ---- 220–255: late-range vendor-specific attributes ----
        dict[220] = "Disk Shift"
        dict[221] = "Mechanical Shock"
        dict[222] = "Loaded Hours"
        dict[223] = "Load/Unload Retry Count"
        dict[224] = "Load Friction"
        dict[225] = "Load/Unload Cycle Count (Vendor)"
        dict[226] = "Load-In Time"
        dict[227] = "Torque Amplification Count"
        dict[228] = "Power-Off Retract Cycle"
        dict[229] = "Magnetic Head Flying Height"
        dict[230] = "Head Amplitude"
        dict[231] = "Temperature (Vendor)"
        dict[232] = "Remaining Life (Endurance)"
        dict[233] = "Media Wearout Indicator"
        dict[234] = "Average Erase Count (Vendor)"
        dict[235] = "Good Block Count"
        dict[236] = "Spindle Motor Current"
        dict[237] = "Head Flying Hours"
        dict[238] = "Read Error Retry Rate"
        dict[239] = "Write Error Retry Rate"
        dict[240] = "Transfer Error Rate"
        dict[241] = "Total LBAs Written"
        dict[242] = "Total LBAs Read"
        dict[243] = "Total LBAs Written (Vendor)"
        dict[244] = "Total LBAs Read (Vendor)"
        dict[245] = "Flash Writes (GiB)"
        dict[246] = "Cumulative Corrected ECC"
        dict[247] = "NAND Writes (GiB)"
        dict[248] = "Write Amplification Factor"
        dict[249] = "Retired Block Count"
        dict[250] = "Read Disturbance Count"
        dict[251] = "Write Disturbance Count"
        dict[252] = "Retention Error Rate"
        dict[253] = "Data Retention"
        dict[254] = "Free Fall Protection"
        dict[255] = "Read/Write Error Rate"

        return dict
    }()
}
