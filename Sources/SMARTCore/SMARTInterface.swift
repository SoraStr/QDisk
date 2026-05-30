import Foundation
import IOKit

// MARK: - Error types

/// Describes why the SMART plugin interface failed to initialise.
public enum SMARTInterfaceError: Error, CustomStringConvertible {
    case deviceNotFound(bsdName: String)
    case noSMARTCapableParent(bsdName: String)
    case pluginCreationFailed(kr: kern_return_t)
    case pluginInnerNull
    case queryInterfaceFailed(kr: kern_return_t)
    case smartReadFailed(kr: kern_return_t)
    case notApplicable(reason: String)

    public var description: String {
        switch self {
        case .deviceNotFound(let name):
            return "Device not found: \(name)"
        case .noSMARTCapableParent(let name):
            return "No SMART-capable parent found for: \(name)"
        case .pluginCreationFailed(let kr):
            return "IOCreatePlugInInterfaceForService failed: 0x\(String(kr, radix: 16))"
        case .pluginInnerNull:
            return "Plugin inner pointer is null"
        case .queryInterfaceFailed(let kr):
            return "QueryInterface failed: 0x\(String(kr, radix: 16))"
        case .smartReadFailed(let kr):
            return "SMART read failed: 0x\(String(kr, radix: 16))"
        case .notApplicable(let reason):
            return "Not applicable: \(reason)"
        }
    }
}

// MARK: - UUID Constants

enum SMARTUUIDs {

    // ── kIOCFPlugInInterfaceID ──────────────────────────────────────
    static let cfPlugInInterface: CFUUID = makeUUID([
        0xC2, 0x44, 0xE8, 0x58, 0x10, 0x9C, 0x11, 0xD4,
        0x91, 0xD4, 0x00, 0x50, 0xE4, 0xC6, 0x42, 0x6F,
    ])

    // ── kIOATASMARTUserClientTypeID ─────────────────────────────────
    static let ataUserClientType: CFUUID = makeUUID([
        0x08, 0xAB, 0xE2, 0x1A, 0x50, 0xCA, 0x11, 0xD6,
        0xB3, 0xD5, 0x00, 0x03, 0x93, 0x45, 0xBA, 0xDB,
    ])

    // ── kIOATASMARTInterfaceID ──────────────────────────────────────
    static let ataInterface: CFUUID = makeUUID([
        0x5F, 0x6D, 0x78, 0x60, 0x71, 0xF5, 0x11, 0xD6,
        0xB6, 0x1E, 0x00, 0x03, 0x93, 0x45, 0xBA, 0xDB,
    ])

    // ── kIONVMeSMARTUserClientTypeID ────────────────────────────────
    static let nvmeUserClientType: CFUUID = makeUUID([
        0xAA, 0x0F, 0xA6, 0xF9, 0xC2, 0xD6, 0x45, 0x7F,
        0xB1, 0x0B, 0x59, 0xA1, 0x32, 0x53, 0x29, 0x2F,
    ])

    // ── kIONVMeSMARTInterfaceID ─────────────────────────────────────
    static let nvmeInterface: CFUUID = makeUUID([
        0xCC, 0xD1, 0xDB, 0x19, 0xFD, 0x9A, 0x4D, 0xAF,
        0xBF, 0x95, 0x12, 0x45, 0x4B, 0x23, 0x0A, 0xB6,
    ])

    private static func makeUUID(_ bytes: [UInt8]) -> CFUUID {
        precondition(bytes.count == 16)
        return CFUUIDCreateWithBytes(
            nil,
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        )
    }
}

// MARK: - IORegistry property keys

private enum IORegKeys {
    static let smartCapable = "SMART Capable"
    static let nvmeSmartCapable = "NVMe SMART Capable"
    static let deviceCharacteristics = "Device Characteristics"
    static let ataFeatureSMART: UInt32 = 0x01
}

// MARK: - Vtable offset constants

/// Byte offsets into the COM interface **struct** (which IS the vtable)
/// for IOKit plugin interface methods.
private enum VtableOffset {
    static let queryInterface = 8
    static let addRef         = 16
    static let release        = 24

    enum ATA {
        static let smartReadData            = 40
        static let smartReadDataThresholds  = 48
        static let smartReadLogAtAddress    = 56
        static let smartWriteLogAtAddress   = 64
        static let smartEnableDisableOps    = 72
        static let smartEnableDisableAuto   = 80
        static let smartExecuteOffLine      = 88
        static let smartReturnStatus        = 96
        static let getATAIdentifyData       = 104
    }

    enum NVMe {
        static let smartReadData   = 40
        static let getIdentifyData = 48
        static let getLogPage      = 72
    }
}

// MARK: - Vtable helper

/// In IOKit's COM model, the interface struct **is** the vtable.  Given
/// a pointer to the struct/vtable, load the function pointer at the
/// specified byte offset and cast it to the expected function type `T`.
///
/// - Parameters:
///   - vtable: Pointer to the interface struct (the vtable itself).
///   - offset: Byte offset within the struct.
/// - Returns: The function pointer cast to `T`.
private func loadFnFromVTable<T>(vtable: UnsafeMutableRawPointer, offset: Int) -> T {
    let fnAddr = vtable.advanced(by: offset).load(as: UnsafeMutableRawPointer.self)
    return unsafeBitCast(fnAddr, to: T.self)
}

// MARK: - Type alias

private typealias PlugInRef = UnsafeMutablePointer<
    UnsafeMutablePointer<IOCFPlugInInterface>?
>?

// MARK: - SMART Interface

/// Wraps the IOKit plugin-based SMART interface for **ATA** and **NVMe**
/// devices.  Uses the same approach as smartmontools.
///
/// ## COM interface model
///
/// In IOKit COM, every interface is represented as a **handle** (pointer
/// to a pointer to the vtable struct).  Calling `QueryInterface` returns
/// a new handle.  To invoke a method:
///
/// 1. Dereference the handle to get the vtable struct pointer.
/// 2. Read the function pointer at the method's byte offset from the struct.
/// 3. Call the function, passing the **handle** as the `this` argument.
///
/// This matches the smartmontools pattern:
/// ```c
/// IOATASMARTInterface **ifp;       // handle
/// IOATASMARTInterface  *vt = *ifp; // vtable
/// vt->SMARTReadData(ifp, data);    // call with handle as this
/// ```
public final class SMARTInterface {

    public enum DeviceType: String {
        case ata  = "ATA"
        case nvme = "NVMe"
    }

    // MARK: - Stored properties

    public let bsdName: String
    public let deviceType: DeviceType
    public private(set) var lastError: SMARTInterfaceError?

    /// IORegistry service object (retained).
    private var ioObject: io_object_t = 0

    /// Handle to the base CFPlugIn interface (`IOCFPlugInInterface **`).
    private var pluginHandle: PlugInRef = nil

    /// Pointer to the plugin's vtable struct (`IOCFPlugInInterface *`),
    /// used for method lookup only.
    private var pluginVTable: UnsafeMutableRawPointer?

    /// Handle to the SMART-specific interface
    /// (`IOATASMARTInterface **` or `IONVMeSMARTInterface **`).
    /// Passed as `this` in every COM method call.
    private var smartIfHandle: UnsafeMutableRawPointer?

    /// Pointer to the SMART interface vtable struct
    /// (`IOATASMARTInterface *` or `IONVMeSMARTInterface *`).
    /// Used for method lookup only.
    private var smartIfVTable: UnsafeMutableRawPointer?

    // MARK: - Init / Deinit

    public init?(bsdName: String, type: DeviceType) {
        self.bsdName = bsdName
        self.deviceType = type

        // 1. Find the IOMedia entry by BSD name.
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else {
            lastError = .deviceNotFound(bsdName: bsdName)
            return nil
        }
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else {
            lastError = .deviceNotFound(bsdName: bsdName)
            return nil
        }
        let media = IOIteratorNext(iter)
        IOObjectRelease(iter)
        guard media != 0 else {
            lastError = .deviceNotFound(bsdName: bsdName)
            return nil
        }

        // 2. Walk up to the SMART-capable parent.
        guard let smartNode = Self.findSMARTCapableParent(from: media, type: type) else {
            IOObjectRelease(media)
            lastError = .noSMARTCapableParent(bsdName: bsdName)
            return nil
        }
        IOObjectRelease(media)
        self.ioObject = smartNode

        // 3. Select the UUIDs.
        let (pluginTypeID, interfaceID): (CFUUID, CFUUID) = switch type {
        case .ata:
            (SMARTUUIDs.ataUserClientType, SMARTUUIDs.ataInterface)
        case .nvme:
            (SMARTUUIDs.nvmeUserClientType, SMARTUUIDs.nvmeInterface)
        }

        // 4. Create the base CFPlugIn interface.
        var score: Int32 = 0
        let createResult = IOCreatePlugInInterfaceForService(
            smartNode,
            pluginTypeID as CFUUID?,
            SMARTUUIDs.cfPlugInInterface as CFUUID?,
            &pluginHandle,
            &score
        )
        guard createResult == KERN_SUCCESS, let phOuter = pluginHandle else {
            IOObjectRelease(smartNode)
            self.ioObject = 0
            lastError = .pluginCreationFailed(kr: createResult)
            return nil
        }
        // pluginHandle is IOCFPlugInInterface ** (handle).
        // phOuter.pointee is IOCFPlugInInterface * (vtable).
        guard let phVTable = phOuter.pointee else {
            close()
            lastError = .pluginInnerNull
            return nil
        }
        self.pluginVTable = UnsafeMutableRawPointer(phVTable)

        // 5. Query the SMART-specific interface.
        //    In COM: (*handle)->QueryInterface(handle, iid, &newHandle)
        //    'this' = the PLUGIN HANDLE (phOuter), not the vtable.
        let queryInterface: (@convention(c) (
            UnsafeMutableRawPointer?,
            CFUUIDBytes,
            UnsafeMutablePointer<UnsafeMutableRawPointer?>?
        ) -> kern_return_t) = loadFnFromVTable(
            vtable: pluginVTable!, offset: VtableOffset.queryInterface)

        let rawPhOuter = UnsafeMutableRawPointer(phOuter)
        var smartIfRaw: UnsafeMutableRawPointer?
        let iid = CFUUIDGetUUIDBytes(interfaceID)
        let qiResult = withUnsafeMutablePointer(to: &smartIfRaw) { sp in
            queryInterface(rawPhOuter, iid, sp)
        }

        guard qiResult == KERN_SUCCESS, let smartIfUnwrapped = smartIfRaw else {
            close()
            lastError = .queryInterfaceFailed(kr: qiResult)
            return nil
        }
        // smartIfUnwrapped is the new HANDLE (IOATASMARTInterface **).
        self.smartIfHandle = smartIfUnwrapped
        // Dereference handle to get the vtable struct pointer.
        self.smartIfVTable = smartIfUnwrapped.load(as: UnsafeMutableRawPointer.self)
    }

    deinit {
        close()
    }

    // MARK: - Close

    private func close() {
        // Release SMART interface via its Release method.
        if let vtable = smartIfVTable, let handle = smartIfHandle {
            let releaseFn: (@convention(c) (UnsafeMutableRawPointer?) -> UInt32) =
                loadFnFromVTable(vtable: vtable, offset: VtableOffset.release)
            _ = releaseFn(handle)  // pass handle as 'this'
            smartIfVTable = nil
            smartIfHandle = nil
        }
        // Destroy CFPlugIn interface.
        if let ph = pluginHandle {
            IODestroyPlugInInterface(ph)
            pluginHandle = nil
            pluginVTable = nil
        }
        // Release IORegistry object.
        if ioObject != 0 {
            IOObjectRelease(ioObject)
            ioObject = 0
        }
    }

    // MARK: - ATA methods

    public func ataReadData() -> Data? {
        guard deviceType == .ata, let vt = smartIfVTable, let h = smartIfHandle else { return nil }
        var buffer = [UInt8](repeating: 0, count: 512)
        let fn: (@convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> kern_return_t) =
            loadFnFromVTable(vtable: vt, offset: VtableOffset.ATA.smartReadData)
        let kr = buffer.withUnsafeMutableBytes { buf in fn(h, buf.baseAddress) }
        guard kr == KERN_SUCCESS else { lastError = .smartReadFailed(kr: kr); return nil }
        return Data(buffer)
    }

    public func ataReadThresholds() -> Data? {
        guard deviceType == .ata, let vt = smartIfVTable, let h = smartIfHandle else { return nil }
        var buffer = [UInt8](repeating: 0, count: 512)
        let fn: (@convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> kern_return_t) =
            loadFnFromVTable(vtable: vt, offset: VtableOffset.ATA.smartReadDataThresholds)
        let kr = buffer.withUnsafeMutableBytes { buf in fn(h, buf.baseAddress) }
        guard kr == KERN_SUCCESS else { lastError = .smartReadFailed(kr: kr); return nil }
        return Data(buffer)
    }

    public func ataReadLog(at logAddress: UInt8, size: Int = 512) -> Data? {
        guard deviceType == .ata, let vt = smartIfVTable, let h = smartIfHandle else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        let fn: (@convention(c) (
            UnsafeMutableRawPointer?, UInt32, UnsafeMutableRawPointer?, UInt32
        ) -> kern_return_t) = loadFnFromVTable(vtable: vt, offset: VtableOffset.ATA.smartReadLogAtAddress)
        let kr = buffer.withUnsafeMutableBytes { buf in fn(h, UInt32(logAddress), buf.baseAddress, UInt32(size)) }
        guard kr == KERN_SUCCESS else { lastError = .smartReadFailed(kr: kr); return nil }
        return Data(buffer)
    }

    public func ataIdentify() -> Data? {
        guard deviceType == .ata, let vt = smartIfVTable, let h = smartIfHandle else { return nil }
        var buffer = [UInt8](repeating: 0, count: 512)
        var actualSize: UInt32 = 0
        let bufSize = UInt32(buffer.count)
        let fn: (@convention(c) (
            UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UInt32,
            UnsafeMutablePointer<UInt32>?
        ) -> kern_return_t) = loadFnFromVTable(vtable: vt, offset: VtableOffset.ATA.getATAIdentifyData)
        let kr = buffer.withUnsafeMutableBytes { buf in fn(h, buf.baseAddress, bufSize, &actualSize) }
        guard kr == KERN_SUCCESS else { lastError = .smartReadFailed(kr: kr); return nil }
        return Data(buffer)
    }

    public func ataReturnStatus() -> Bool? {
        guard deviceType == .ata, let vt = smartIfVTable, let h = smartIfHandle else { return nil }
        var isFailing = boolean_t(0)
        let fn: (@convention(c) (
            UnsafeMutableRawPointer?, UnsafeMutablePointer<boolean_t>?
        ) -> kern_return_t) = loadFnFromVTable(vtable: vt, offset: VtableOffset.ATA.smartReturnStatus)
        let kr = fn(h, &isFailing)
        guard kr == KERN_SUCCESS else { lastError = .smartReadFailed(kr: kr); return nil }
        return isFailing != 0
    }

    // MARK: - NVMe methods

    public func nvmeReadSmartLog() -> Data? {
        guard deviceType == .nvme, let vt = smartIfVTable, let h = smartIfHandle else { return nil }
        var buffer = [UInt8](repeating: 0, count: 512)
        let fn: (@convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> kern_return_t) =
            loadFnFromVTable(vtable: vt, offset: VtableOffset.NVMe.smartReadData)
        let kr = buffer.withUnsafeMutableBytes { buf in fn(h, buf.baseAddress) }
        guard kr == KERN_SUCCESS else { lastError = .smartReadFailed(kr: kr); return nil }
        return Data(buffer)
    }

    public func nvmeIdentify(nsid: UInt32 = 0) -> Data? {
        guard deviceType == .nvme, let vt = smartIfVTable, let h = smartIfHandle else { return nil }
        var buffer = [UInt8](repeating: 0, count: 4096)
        let fn: (@convention(c) (
            UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UInt32
        ) -> kern_return_t) = loadFnFromVTable(vtable: vt, offset: VtableOffset.NVMe.getIdentifyData)
        let kr = buffer.withUnsafeMutableBytes { buf in fn(h, buf.baseAddress, nsid) }
        guard kr == KERN_SUCCESS else { lastError = .smartReadFailed(kr: kr); return nil }
        return Data(buffer)
    }

    public func nvmeGetLogPage(page: UInt8, size: Int = 512) -> Data? {
        guard deviceType == .nvme, let vt = smartIfVTable, let h = smartIfHandle else { return nil }
        let numDWords = UInt32(size / 4 - 1)
        var buffer = [UInt8](repeating: 0, count: size)
        let fn: (@convention(c) (
            UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UInt32, UInt32
        ) -> kern_return_t) = loadFnFromVTable(vtable: vt, offset: VtableOffset.NVMe.getLogPage)
        let kr = buffer.withUnsafeMutableBytes { buf in fn(h, buf.baseAddress, UInt32(page), numDWords) }
        guard kr == KERN_SUCCESS else { lastError = .smartReadFailed(kr: kr); return nil }
        return Data(buffer)
    }

    // MARK: - Private helpers

    private static func findSMARTCapableParent(
        from entry: io_object_t, type: DeviceType
    ) -> io_object_t? {
        var current = entry
        IOObjectRetain(current)

        for _ in 0..<8 {
            if isSMARTCapable(current, type: type) { return current }
            var parent: io_object_t = 0
            let err = IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent)
            if err != KERN_SUCCESS || parent == 0 { break }
            IOObjectRelease(current)
            current = parent
        }
        IOObjectRelease(current)
        return nil
    }

    private static func isSMARTCapable(_ entry: io_object_t, type: DeviceType) -> Bool {
        let key = (type == .nvme) ? IORegKeys.nvmeSmartCapable : IORegKeys.smartCapable

        if let raw = IORegistryEntryCreateCFProperty(
            entry, key as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue(), (raw as? Bool) == true { return true }

        guard type == .ata else { return false }
        guard IOObjectConformsTo(entry, "IOATABlockStorageDevice") != 0 else { return false }

        if let raw = IORegistryEntryCreateCFProperty(
            entry, IORegKeys.deviceCharacteristics as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue(),
           let dict = raw as? [String: Any],
           let features = dict["ATA Features"] as? UInt32,
           (features & IORegKeys.ataFeatureSMART) != 0 { return true }

        return false
    }
}

// MARK: - Convenience

extension SMARTInterface {
    public func ataReadAll() -> (attributes: Data, thresholds: Data)? {
        guard let attrs = ataReadData(),
              let thresholds = ataReadThresholds() else { return nil }
        return (attrs, thresholds)
    }

    public func nvmeReadAll() -> (smartLog: Data, identify: Data)? {
        guard let smartLog = nvmeReadSmartLog(),
              let identify = nvmeIdentify() else { return nil }
        return (smartLog, identify)
    }
}

// MARK: - Diagnostic helper

extension SMARTInterface {

    /// Try to diagnose why SMART access is failing for the given device.
    /// Returns an array of diagnostic messages describing each step.
    public static func diagnose(bsdName: String) -> [String] {
        var messages: [String] = []

        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else {
            messages.append("IOBSDNameMatching failed for \(bsdName)")
            return messages
        }
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else {
            messages.append("IOServiceGetMatchingServices failed")
            return messages
        }
        let media = IOIteratorNext(iter)
        IOObjectRelease(iter)
        guard media != 0 else {
            messages.append("IOMedia not found for \(bsdName)")
            return messages
        }
        messages.append("Found IOMedia for \(bsdName)")
        defer { IOObjectRelease(media) }

        messages.append("Walking parent chain:")
        var current = media
        IOObjectRetain(current)
        defer { IOObjectRelease(current) }

        for depth in 0..<8 {
            var cname = [CChar](repeating: 0, count: 256)
            IOObjectGetClass(current, &cname)
            let cn = String(cString: cname)

            let nvmeCapable = (IORegistryEntryCreateCFProperty(
                current, "NVMe SMART Capable" as CFString,
                kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool) ?? false
            let ataCapable = (IORegistryEntryCreateCFProperty(
                current, "SMART Capable" as CFString,
                kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool) ?? false

            messages.append("  [\(depth)] \(cn) NVMeSMART=\(nvmeCapable) ATASMART=\(ataCapable)")

            if nvmeCapable || ataCapable {
                messages.append("       SMART-capable node at depth \(depth)")

                if nvmeCapable {
                    var ph: PlugInRef = nil
                    var score: Int32 = 0
                    let kr = IOCreatePlugInInterfaceForService(
                        current,
                        SMARTUUIDs.nvmeUserClientType as CFUUID?,
                        SMARTUUIDs.cfPlugInInterface as CFUUID?,
                        &ph, &score
                    )
                    let krName = kr == KERN_SUCCESS ? "OK" : "FAIL(0x\(String(kr,radix:16)))"
                    messages.append("       NVMe plugin create: \(krName)")

                    if kr == KERN_SUCCESS, let outer = ph, let vt = outer.pointee {
                        let rawVt = UnsafeMutableRawPointer(vt)
                        // QueryInterface via handle
                        let qiFn: (@convention(c) (
                            UnsafeMutableRawPointer?, CFUUIDBytes,
                            UnsafeMutablePointer<UnsafeMutableRawPointer?>?
                        ) -> kern_return_t) = loadFnFromVTable(vtable: rawVt, offset: 8)
                        var newHandle: UnsafeMutableRawPointer?
                        let qiKr = withUnsafeMutablePointer(to: &newHandle) { sp in
                            qiFn(rawVt, CFUUIDGetUUIDBytes(SMARTUUIDs.nvmeInterface), sp)
                        }
                        messages.append("       NVMe QueryInterface: \(qiKr == KERN_SUCCESS ? "OK" : "FAIL(0x\(String(qiKr,radix:16)))")")

                        if qiKr == KERN_SUCCESS, let h = newHandle {
                            let newVt = h.load(as: UnsafeMutableRawPointer.self)
                            var buf = [UInt8](repeating: 0, count: 512)
                            let readFn: (@convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> kern_return_t) =
                                loadFnFromVTable(vtable: newVt, offset: 40)
                            let readKr = buf.withUnsafeMutableBytes { b in readFn(h, b.baseAddress) }
                            let nonZero = buf.filter { $0 != 0 }.count
                            messages.append("       NVMe SMARTReadData: \(readKr == KERN_SUCCESS ? "OK (\(nonZero) non-zero bytes)" : "FAIL(0x\(String(readKr,radix:16)))")")

                            // Release
                            let rel: (@convention(c) (UnsafeMutableRawPointer?) -> UInt32) =
                                loadFnFromVTable(vtable: newVt, offset: 24)
                            _ = rel(h)
                        }
                        let rel: (@convention(c) (UnsafeMutableRawPointer?) -> UInt32) =
                            loadFnFromVTable(vtable: rawVt, offset: 24)
                        _ = rel(rawVt)
                        IODestroyPlugInInterface(outer)
                    }
                }

                if ataCapable {
                    var ph: PlugInRef = nil
                    var score: Int32 = 0
                    let kr = IOCreatePlugInInterfaceForService(
                        current,
                        SMARTUUIDs.ataUserClientType as CFUUID?,
                        SMARTUUIDs.cfPlugInInterface as CFUUID?,
                        &ph, &score
                    )
                    messages.append("       ATA plugin create: \(kr == KERN_SUCCESS ? "OK" : "FAIL(0x\(String(kr,radix:16)))")")
                    if kr == KERN_SUCCESS, let outer = ph {
                        IODestroyPlugInInterface(outer)
                    }
                }
                break
            }

            var parent: io_object_t = 0
            if IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent) != KERN_SUCCESS || parent == 0 { break }
            IOObjectRelease(current)
            current = parent
        }

        return messages
    }
}
