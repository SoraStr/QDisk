import Foundation
import IOKit

/// Discovers block storage devices via IOKit and reads SMART attributes
/// using the proper IOKit plugin interfaces (`IOATASMARTInterface` /
/// `IONVMeSMARTInterface`), matching the approach used by smartmontools.
///
/// ## Architecture
///
/// 1. **Plugin interface** — uses `IOCreatePlugInInterfaceForService` +
///    COM vtable calls to the official Apple SMART user-client plugins.
///    This provides *full* SMART data but typically requires **root**
///    privileges (`sudo`).
/// 2. **IORegistry properties** — a fallback that reads NVMe health
///    indicators from the device tree.  Available without root, but
///    exposes only a subset of data (Critical Warning, Temperature,
///    Available Spare, Percentage Used, etc.).
///
/// > **Note:** On macOS, detailed SMART attributes require elevated
/// > privileges.  Without root, only the limited IORegistry fallback
/// > is available.
public class SMARTService {

    public init() {}

    // MARK: - Device discovery

    /// Discover all storage devices by matching `IOMedia` entries,
    /// then walking up to parent devices for SMART info.
    ///
    /// - Returns: Array of ``DiskInfo``, sorted by BSD name.
    public func discoverDevices() -> [DiskInfo] {
        var devices: [DiskInfo] = []
        var iterator: io_iterator_t = 0

        guard let matching = IOServiceMatching("IOMedia") else {
            return devices
        }

        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching,
                                           &iterator) == KERN_SUCCESS else {
            return devices
        }
        defer { IOObjectRelease(iterator) }

        while true {
            let media = IOIteratorNext(iterator)
            guard media != 0 else { break }

            if let info = diskInfoFromMedia(media) {
                if !devices.contains(where: { $0.bsdName == info.bsdName }) {
                    devices.append(info)
                }
            }
            IOObjectRelease(media)
        }

        return devices.sorted { d1, d2 in
            let n1 = extractDiskNumber(d1.bsdName)
            let n2 = extractDiskNumber(d2.bsdName)
            if n1 != n2 { return n1 < n2 }
            return d1.bsdName < d2.bsdName
        }
    }

    // MARK: - SMART attribute reading

    /// Read SMART attributes for a device by BSD name.
    ///
    /// **Priority order:**
    /// 1. NVMe plugin interface (full `nvme_smart_log`, needs root)
    /// 2. ATA plugin interface (full `ata_smart_values`, needs root)
    /// 3. IORegistry property extraction (limited, no root needed)
    ///
    /// - Returns: Array of ``SMARTAttribute`` values.
    public func readSMARTAttributes(for bsdName: String) -> [SMARTAttribute] {
        // 1. Try NVMe plugin interface.
        if let attrs = readNVMeAttributes(bsdName: bsdName) {
            return attrs
        }

        // 2. Try ATA plugin interface.
        if let attrs = readATAAttributes(bsdName: bsdName) {
            return attrs
        }

        // 3. Fallback: comprehensive IORegistry property scan.
        return readAttributesFromIORegistry(bsdName: bsdName)
    }

    /// Check SMART status (failing / healthy).
    ///
    /// - Returns: ``SMARTStatus``, or `.unknown` if unavailable.
    public func checkSMARTStatus(for bsdName: String) -> SMARTStatus {
        // Try NVMe plugin: check Critical Warning byte.
        if let iface = SMARTInterface(bsdName: bsdName, type: .nvme) {
            if let smartLog = iface.nvmeReadSmartLog(), smartLog.count > 0 {
                return smartLog[0] == 0 ? .passed : .failing
            }
        }

        // Try ATA plugin: SMART RETURN STATUS.
        if let iface = SMARTInterface(bsdName: bsdName, type: .ata) {
            if let failing = iface.ataReturnStatus() {
                return failing ? .failing : .passed
            }
        }

        // Fallback: check IORegistry "SMART Status" property.
        if let media = findIOMedia(bsdName: bsdName) {
            defer { IOObjectRelease(media) }
            let chain = walkParentChain(media, maxDepth: 8)
            for (_, props) in chain {
                if let s = props["SMART Status"] as? String {
                    return SMARTStatus.fromString(s)
                }
            }
        }

        return .unknown
    }

    // MARK: - Diagnostic

    /// Return diagnostic information for the given device.
    /// Shows what each step of the SMART reading pipeline returned.
    public func diagnose(bsdName: String) -> [String] {
        var messages: [String] = []
        messages.append("=== 诊断 \(bsdName) ===")

        // Plugin diagnosis
        messages.append(contentsOf: SMARTInterface.diagnose(bsdName: bsdName))

        // IORegistry fallback
        messages.append("--- IORegistry 回退路径 ---")
        guard let media = findIOMedia(bsdName: bsdName) else {
            messages.append("❌ 找不到 IOMedia")
            return messages
        }
        defer { IOObjectRelease(media) }

        let chain = walkParentChain(media, maxDepth: 8)
        let attrs = extractNVMeProperties(chain: chain)
        messages.append("从 IORegistry 提取到 \(attrs.count) 个属性:")
        for attr in attrs {
            messages.append("  [ID \(attr.id)] \(attr.name) = \(attr.rawValue)")
        }

        // Check what properties exist at each level
        for (cname, props) in chain {
            let smartKeys = props.keys.filter {
                $0.lowercased().contains("smart") ||
                $0.lowercased().contains("nvme") ||
                $0.lowercased().contains("temperature") ||
                $0.lowercased().contains("warning") ||
                $0.lowercased().contains("spare") ||
                $0.lowercased().contains("nand") ||
                $0.lowercased().contains("life")
            }
            if !smartKeys.isEmpty {
                messages.append("  节点 \(cname) 相关属性: \(smartKeys.sorted().joined(separator: ", "))")
            }
        }

        return messages
    }

    // MARK: - Private: Plugin-based reading

    private func readNVMeAttributes(bsdName: String) -> [SMARTAttribute]? {
        guard let iface = SMARTInterface(bsdName: bsdName, type: .nvme) else {
            return nil
        }
        // NOTE: iface deinits and releases resources on scope exit.
        guard let smartLog = iface.nvmeReadSmartLog() else { return nil }
        return NVMeCommand.parseSMARTLogPage(smartLog)
    }

    private func readATAAttributes(bsdName: String) -> [SMARTAttribute]? {
        guard let iface = SMARTInterface(bsdName: bsdName, type: .ata) else {
            return nil
        }
        // NOTE: iface deinits and releases resources on scope exit.
        guard let all = iface.ataReadAll() else { return nil }
        return ATACommand.parseSMARTAttributes(all.attributes,
                                                thresholds: all.thresholds)
    }

    // MARK: - Private: IORegistry fallback

    /// Comprehensive IORegistry property scanner.  Walks the entire
    /// parent chain and extracts ALL NVMe-SMART-relevant properties
    /// into ``SMARTAttribute`` values.
    ///
    /// Unlike the plugin interface, this does NOT require root
    /// privileges, but the data available is limited to what the
    /// kernel driver exposes as IORegistry properties.
    private func readAttributesFromIORegistry(bsdName: String) -> [SMARTAttribute] {
        guard let media = findIOMedia(bsdName: bsdName) else { return [] }
        defer { IOObjectRelease(media) }

        let chain = walkParentChain(media, maxDepth: 8)
        return extractNVMeProperties(chain: chain)
    }

    // MARK: - Private: Discovery

    private func diskInfoFromMedia(_ media: io_object_t) -> DiskInfo? {
        guard let mediaProps = ioregProps(media) else { return nil }

        let bsdName = (mediaProps["BSD Name"] as? String) ?? ""
        guard !bsdName.isEmpty else { return nil }

        let size = (mediaProps["Size"] as? Int64)
                ?? (mediaProps["Size"] as? NSNumber)?.int64Value ?? 0

        let chain = walkParentChain(media, maxDepth: 6)

        var model = ""
        var serial = ""
        var deviceProtocol = "Unknown"
        var isInternal = false
        var smartCapable = false
        var smartStatus = SMARTStatus.unknown

        for (_, props) in chain {
            if let charDict = props["Device Characteristics"] as? [String: Any] {
                if model.isEmpty { model = (charDict["Product Name"] as? String) ?? "" }
                if serial.isEmpty { serial = (charDict["Serial Number"] as? String) ?? "" }
            }
            if model.isEmpty { model = (props["Model"] as? String) ?? (props["Model Number"] as? String) ?? "" }
            if serial.isEmpty { serial = (props["Serial Number"] as? String) ?? "" }

            if !smartCapable {
                smartCapable = (props["NVMe SMART Capable"] as? Bool)
                            ?? (props["SMART Capable"] as? Bool)
                            ?? false
            }

            if smartStatus == .unknown, let s = props["SMART Status"] as? String {
                smartStatus = SMARTStatus.fromString(s)
            }

            if let protoDict = props["Protocol Characteristics"] as? [String: Any] {
                if deviceProtocol == "Unknown" {
                    deviceProtocol = (protoDict["Physical Interconnect"] as? String) ?? "Unknown"
                }
                if !isInternal {
                    let loc = (protoDict["Physical Interconnect Location"] as? String) ?? ""
                    isInternal = (loc == "Internal")
                }
            }
            if !isInternal {
                let loc = (props["Physical Interconnect Location"] as? String) ?? ""
                isInternal = isInternal || (loc == "Internal")
            }
        }

        if smartCapable && smartStatus == .unknown { smartStatus = .passed }

        if !isInternal {
            let removable = (mediaProps["Removable"] as? Bool) ?? true
            let ejectable = (mediaProps["Ejectable"] as? Bool) ?? true
            if (!removable && !ejectable) || bsdName == "disk0" {
                isInternal = true
            }
        }

        if deviceProtocol == "Unknown" {
            deviceProtocol = guessProtocol(fromChain: chain)
        }

        if model.isEmpty {
            var nameBuf = [CChar](repeating: 0, count: 256)
            if IORegistryEntryGetName(media, &nameBuf) == KERN_SUCCESS {
                let n = String(cString: nameBuf)
                if !n.contains("Media") { model = n }
            }
        }

        return DiskInfo(
            bsdName: bsdName,
            model: model,
            serial: serial,
            capacity: Int64(size),
            deviceProtocol: deviceProtocol,
            isInternal: isInternal,
            smartCapable: smartCapable,
            smartStatus: smartStatus
        )
    }

    // MARK: - Private: Parent chain walking

    /// Walk up the parent chain, returning an array of (class_name, properties).
    func walkParentChain(_ entry: io_object_t, maxDepth: Int) -> [(String, [String: Any])] {
        var result: [(String, [String: Any])] = []
        var current = entry
        var ownsCurrent = false

        for _ in 0..<maxDepth {
            var cname = [CChar](repeating: 0, count: 256)
            IOObjectGetClass(current, &cname)
            let className = String(cString: cname)

            var cfProps: Unmanaged<CFMutableDictionary>?
            var props: [String: Any] = [:]
            if IORegistryEntryCreateCFProperties(current, &cfProps, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let p = cfProps?.takeRetainedValue() as? [String: Any] {
                props = p
            }

            result.append((className, props))

            var parent: io_object_t = 0
            guard IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent) == KERN_SUCCESS,
                  parent != 0 else { break }
            if ownsCurrent { IOObjectRelease(current) }
            current = parent
            ownsCurrent = true
        }
        if ownsCurrent { IOObjectRelease(current) }
        return result
    }

    private func guessProtocol(fromChain chain: [(String, [String: Any])]) -> String {
        for (cname, _) in chain {
            if cname.contains("NVMe") { return "NVMe" }
            if cname.contains("AHCI") || cname.contains("SATA") { return "SATA" }
            if cname.contains("USB") { return "USB" }
        }
        for (_, props) in chain {
            if let pd = props["Protocol Characteristics"] as? [String: Any],
               let pi = pd["Physical Interconnect"] as? String {
                return pi
            }
            if let pi = props["Physical Interconnect"] as? String {
                return pi
            }
        }
        return "Unknown"
    }

    // MARK: - Private: IOKit helpers

    private func ioregProps(_ entry: io_object_t) -> [String: Any]? {
        var cfProps: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(entry, &cfProps,
                                                kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = cfProps?.takeRetainedValue() as? [String: Any]
        else { return nil }
        return props
    }

    private func findIOMedia(bsdName: String) -> io_object_t? {
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else {
            return nil
        }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        let entry = IOIteratorNext(iterator)
        return entry != 0 ? entry : nil
    }

    /// Extract ALL NVMe health-related properties from the IORegistry
    /// chain.  Scans every node in the chain for known NVMe SMART
    /// property names so nothing is missed.
    private func extractNVMeProperties(chain: [(String, [String: Any])]) -> [SMARTAttribute] {
        var attrs: [SMARTAttribute] = []
        var attrID: UInt8 = 1
        var seen = Set<String>()

        func add(_ name: String, raw: UInt64, current: UInt32 = 0,
                 worst: UInt32 = 0, threshold: UInt32 = 0) {
            guard !seen.contains(name) else { return }
            seen.insert(name)
            attrs.append(SMARTAttribute(id: attrID, name: name,
                          current: current, worst: worst,
                          threshold: threshold, rawValue: raw))
            attrID += 1
        }

        /// Map of known NVMe SMART IORegistry property names to display names.
        let knownKeys: [String: (displayName: String, type: PropType)] = [
            "SMART Capable":              ("SMART Support", .bool),
            "NVMe SMART Capable":          ("NVMe SMART Support", .bool),
            "SMART Status":                ("SMART Status", .string),
            "Critical Warning":            ("Critical Warning", .number),
            "Composite Temperature":       ("Temperature", .tempK),
            "Temperature":                 ("Temperature", .tempK),
            "Available Spare":             ("Available Spare", .number),
            "Available Spare Threshold":   ("Available Spare Threshold", .number),
            "Percentage Used":             ("Percentage Used", .number),
            "Data Units Read":             ("Data Units Read", .number),
            "Data Units Written":          ("Data Units Written", .number),
            "Host Read Commands":          ("Host Read Commands", .number),
            "Host Write Commands":         ("Host Write Commands", .number),
            "Controller Busy Time":        ("Controller Busy Time", .number),
            "Power Cycles":                ("Power Cycles", .number),
            "Power On Hours":              ("Power On Hours", .number),
            "Unsafe Shutdowns":            ("Unsafe Shutdowns", .number),
            "Media and Data Integrity Errors": ("Media Errors", .number),
            "Number of Error Information Log Entries": ("Error Log Entries", .number),
            "Warning Composite Temperature Time": ("Warning Temp Time", .number),
            "Critical Composite Temperature Time": ("Critical Temp Time", .number),
            "Temperature Sensor 1":        ("Temperature Sensor 1", .tempK),
            "Temperature Sensor 2":        ("Temperature Sensor 2", .tempK),
            "Temperature Sensor 3":        ("Temperature Sensor 3", .tempK),
            "Temperature Sensor 4":        ("Temperature Sensor 4", .tempK),
            "Temperature Sensor 5":        ("Temperature Sensor 5", .tempK),
            "Temperature Sensor 6":        ("Temperature Sensor 6", .tempK),
            "Temperature Sensor 7":        ("Temperature Sensor 7", .tempK),
            "Temperature Sensor 8":        ("Temperature Sensor 8", .tempK),
            "Life Percentage Used":        ("Life Used", .number),
            "Firmware Revision":           ("Firmware Revision", .string),
            "NVMe Revision Supported":     ("NVMe Revision", .string),
            "AppleNANDStatus":             ("NAND Health", .string),
            "NANDStatus":                  ("NAND Health", .string),
            "ThermalThrottlingSupported":  ("Thermal Throttling", .bool),
            "Model":                       ("Model", .string),
            "Model Number":                ("Model Number", .string),
            "Serial Number":               ("Serial Number", .string),
            "Product Revision Level":      ("Firmware Rev", .string),
            "IOHDACodecFunctionGroupType":  ("", .skip),  // ignore noise
        ]

        /// Properties that are likely binary data, not simple numbers.
        let binaryKeys: Set<String> = [
            "Data Units Read", "Data Units Written",
            "Host Read Commands", "Host Write Commands",
            "Controller Busy Time", "Power Cycles", "Power On Hours",
            "Unsafe Shutdowns", "Media and Data Integrity Errors",
            "Number of Error Information Log Entries",
            "Warning Composite Temperature Time",
            "Critical Composite Temperature Time",
        ]

        enum PropType { case number, bool, string, tempK, skip }

        // Scan every node in the chain.
        for (_, props) in chain {
            for (key, value) in props {
                guard let entry = knownKeys[key] else { continue }
                guard entry.type != .skip else { continue }

                if seen.contains(entry.displayName) { continue }

                switch entry.type {
                case .number:
                    if let num = value as? UInt64 {
                        add(entry.displayName, raw: num)
                    } else if let num = value as? NSNumber {
                        add(entry.displayName, raw: num.uint64Value)
                    } else if let data = value as? Data, binaryKeys.contains(key) {
                        // Binary-encoded counter fields
                        let raw = data.withUnsafeBytes { ptr in
                            ptr.loadUnaligned(as: UInt64.self)
                        }
                        add(entry.displayName, raw: raw)
                    }
                case .bool:
                    if let b = value as? Bool {
                        add(entry.displayName, raw: b ? 1 : 0, current: b ? 100 : 0)
                    }
                case .string:
                    if let s = value as? String, !s.isEmpty {
                        add(entry.displayName, raw: 0, current: 100)
                    }
                case .tempK:
                    if let num = value as? UInt64 {
                        let tempC = num > 273 ? num - 273 : num
                        add(entry.displayName, raw: tempC)
                    } else if let num = value as? NSNumber {
                        let raw = num.uint64Value
                        let tempC = raw > 273 ? raw - 273 : raw
                        add(entry.displayName, raw: tempC)
                    }
                case .skip:
                    break
                }
            }
        }

        if attrs.isEmpty {
            attrs.append(SMARTAttribute(id: 0,
                name: L10n.noAttributesAccessible,
                current: 0, worst: 0, threshold: 0, rawValue: 0))
            attrs.append(SMARTAttribute(id: 0,
                name: L10n.needRoot,
                current: 0, worst: 0, threshold: 0, rawValue: 0))
            attrs.append(SMARTAttribute(id: 0,
                name: L10n.runWithSudo,
                current: 0, worst: 0, threshold: 0, rawValue: 0))
        }

        return attrs
    }

    // MARK: - Helpers

    private func extractDiskNumber(_ name: String) -> Int {
        let digits = name.dropFirst(4).prefix(while: { $0.isNumber })
        return Int(digits) ?? 0
    }
}
