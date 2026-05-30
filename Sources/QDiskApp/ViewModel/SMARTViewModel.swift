import SwiftUI
import Combine
@preconcurrency import SMARTCore

// MARK: - Tree Node

/// A node in the disk tree.  Each node holds a `DiskInfo` and
/// optional child partitions (e.g. `disk0` → `disk0s1`, `disk0s2`).
public struct DiskTreeNode: Identifiable, Hashable {
    public let id: String
    public let disk: DiskInfo
    public var children: [DiskTreeNode]?

    public init(disk: DiskInfo, children: [DiskTreeNode]? = nil) {
        self.id = disk.bsdName
        self.disk = disk
        self.children = children
    }

    /// True when this node is a whole-disk with partition children.
    public var isParent: Bool { children?.isEmpty == false }

    /// True when this node is a partition / slice.
    public var isPartition: Bool { disk.bsdName.contains("s") && !isParent }

    /// Build a tree from a flat array of `DiskInfo`, recursively
    /// grouping partitions under their parent disk.
    public static func buildTree(from disks: [DiskInfo]) -> [DiskTreeNode] {
        // Index by BSD name
        var byName: [String: DiskInfo] = [:]
        for disk in disks { byName[disk.bsdName] = disk }

        // Map parent → children names
        var childNames: Set<String> = []
        var parentToChildren: [String: [String]] = [:]
        for disk in disks {
            guard let parent = Self.parentBSDName(disk.bsdName) else { continue }
            parentToChildren[parent, default: []].append(disk.bsdName)
            childNames.insert(disk.bsdName)
        }

        // Roots = not a child of anyone
        let rootDisks = disks.filter { !childNames.contains($0.bsdName) }
            .sorted { d1, d2 in
                let n1 = Self.extractDiskNumber(d1.bsdName)
                let n2 = Self.extractDiskNumber(d2.bsdName)
                if n1 != n2 { return n1 < n2 }
                return d1.bsdName < d2.bsdName
            }

        // Recursively build
        func buildNode(_ name: String) -> DiskTreeNode? {
            let disk = byName[name] ?? DiskInfo(bsdName: name)
            let names = parentToChildren[name, default: []].sorted { a, b in
                let n1 = Self.extractSliceNumber(a)
                let n2 = Self.extractSliceNumber(b)
                if n1 != n2 { return n1 < n2 }
                return a < b
            }
            let kids = names.compactMap { buildNode($0) }
            return DiskTreeNode(disk: disk, children: kids.isEmpty ? nil : kids)
        }

        return rootDisks.compactMap { buildNode($0.bsdName) }
    }

    /// Extract the top-level disk number from a BSD name.
    private static func extractDiskNumber(_ name: String) -> Int {
        let stripped = name.hasPrefix("disk") ? String(name.dropFirst(4)) : name
        let digits = stripped.prefix { $0.isNumber }
        return Int(digits) ?? 0
    }

    // MARK: - Helpers

    /// Given a BSD name like `disk0s1` or `disk3s1s1`, return the
    /// parent name (`disk0`, `disk3s1`).  For whole-disk names
    /// (e.g. `disk0`) that have no parent, returns `nil`.
    fileprivate static func parentBSDName(_ name: String) -> String? {
        let pattern = try! NSRegularExpression(pattern: "s\\d+$")
        let range = pattern.rangeOfFirstMatch(in: name, range: NSRange(name.startIndex..., in: name))
        guard range.location != NSNotFound else { return nil }
        return String(name[..<name.index(name.startIndex, offsetBy: range.location)])
    }

    /// Extract the numeric slice number from a partition name.
    private static func extractSliceNumber(_ name: String) -> Int {
        let pattern = try! NSRegularExpression(pattern: "s(\\d+)$")
        let range = NSRange(name.startIndex..., in: name)
        if let match = pattern.firstMatch(in: name, range: range),
           match.numberOfRanges > 1,
           let subRange = Range(match.range(at: 1), in: name) {
            return Int(name[subRange]) ?? 0
        }
        return 0
    }
}

// MARK: - ViewModel

@MainActor
public final class SMARTViewModel: ObservableObject {

    // MARK: - Published state

    @Published public var disks: [DiskInfo] = []
    @Published public var selectedDisk: DiskInfo? = nil
    @Published public var isLoading = false
    @Published public var loadingDisk: String? = nil
    @Published public var errorMessage: String? = nil

    // MARK: - Tree

    /// Hierarchical view of all discovered disks.
    public var diskTree: [DiskTreeNode] {
        DiskTreeNode.buildTree(from: disks)
    }

    // MARK: - Private

    private let service = SMARTService()

    // MARK: - Init

    public init() {}

    // MARK: - Public methods

    /// Discover all block storage devices and update `disks` on the main
    /// actor. The IOKit discovery work runs off the main thread.
    public func refresh() {
        isLoading = true
        errorMessage = nil

        let svc = service

        DispatchQueue.global(qos: .userInitiated).async {
            let result = svc.discoverDevices()
            DispatchQueue.main.async { [weak self] in
                self?.disks = result
                self?.isLoading = false
            }
        }
    }

    /// Select a disk and, when the disk is SMART-capable but its
    /// attributes have not yet been loaded, fetch them asynchronously.
    public func selectDisk(_ disk: DiskInfo) {
        selectedDisk = disk

        guard disk.smartCapable, disk.attributes.isEmpty else {
            return
        }

        loadingDisk = disk.bsdName
        errorMessage = nil

        let svc = service
        let bsdName = disk.bsdName

        DispatchQueue.global(qos: .userInitiated).async {
            let attrs = svc.readSMARTAttributes(for: bsdName)

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }

                self.loadingDisk = nil

                let updated = DiskInfo(
                    bsdName: disk.bsdName,
                    model: disk.model,
                    serial: disk.serial,
                    capacity: disk.capacity,
                    deviceProtocol: disk.deviceProtocol,
                    isInternal: disk.isInternal,
                    smartCapable: disk.smartCapable,
                    smartStatus: disk.smartStatus,
                    attributes: attrs
                )

                if let idx = self.disks.firstIndex(where: { $0.bsdName == disk.bsdName }) {
                    self.disks[idx] = updated
                }

                self.selectedDisk = updated
            }
        }
    }
}
