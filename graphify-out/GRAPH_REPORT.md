# Graph Report - .  (2026-05-29)

## Corpus Check
- Corpus is ~5,672 words - fits in a single context window. You may not need a graph.

## Summary
- 32 nodes · 36 edges · 7 communities (5 shown, 2 thin omitted)
- Extraction: 78% EXTRACTED · 19% INFERRED · 3% AMBIGUOUS · INFERRED: 7 edges (avg confidence: 0.81)
- Token cost: 41,385 input · 4,000 output

## Community Hubs (Navigation)
- [[_COMMUNITY_Notification & Session Management|Notification & Session Management]]
- [[_COMMUNITY_Disk Object & Claim Management|Disk Object & Claim Management]]
- [[_COMMUNITY_Approval & Return Codes|Approval & Return Codes]]
- [[_COMMUNITY_IOKit Registry & Service|IOKit Registry & Service]]
- [[_COMMUNITY_Framework Headers & DriverKit|Framework Headers & DriverKit]]
- [[_COMMUNITY_Disk Arbitration Framework|Disk Arbitration Framework]]
- [[_COMMUNITY_IOKit Iterator|IOKit Iterator]]

## God Nodes (most connected - your core abstractions)
1. `DADisk` - 6 edges
2. `DASession` - 5 edges
3. `IONotificationPort` - 5 edges
4. `DADiskCopyIOMedia` - 4 edges
5. `IOService` - 4 edges
6. `Approval Interception Mechanism` - 3 edges
7. `DADiskCreateFromIOMedia` - 3 edges
8. `IOConnect` - 3 edges
9. `io_service_t` - 3 edges
10. `IOKit Matching (Matching Dictionary)` - 3 edges

## Surprising Connections (you probably didn't know these)
- `DAApprovalSession` --semantically_similar_to--> `IONotificationPort`  [INFERRED] [semantically similar]
  DiskArbitration-API-Summary.md → IOKit-API-Summary.md
- `Session-Callback Pattern` --semantically_similar_to--> `IONotificationPort`  [INFERRED] [semantically similar]
  DiskArbitration-API-Summary.md → IOKit-API-Summary.md
- `Approval Interception Mechanism` --semantically_similar_to--> `Device-Interface Mechanism (userspace-to-kernel bridge)`  [AMBIGUOUS] [semantically similar]
  DiskArbitration-API-Summary.md → IOKit-API-Summary.md
- `DADiskCopyIOMedia` --semantically_similar_to--> `IORegistryEntryCreateCFProperties`  [INFERRED] [semantically similar]
  DiskArbitration-API-Summary.md → IOKit-API-Summary.md
- `DASession` --semantically_similar_to--> `IONotificationPort`  [INFERRED] [semantically similar]
  DiskArbitration-API-Summary.md → IOKit-API-Summary.md

## Hyperedges (group relationships)
- **Disk Arbitration Core Types** — qdisk_diskarbitration_api_summary_dasession, qdisk_diskarbitration_api_summary_dadisk, qdisk_diskarbitration_api_summary_dadissenter, qdisk_diskarbitration_api_summary_daapprovalsession [EXTRACTED 1.00]
- **DiskArbitration-IOKit Media Bridge** — qdisk_diskarbitration_api_summary_dadiskcreatefromiomedia, qdisk_diskarbitration_api_summary_dadiskcopyiomedia, qdisk_iokit_api_summary_io_service_t [EXTRACTED 1.00]

## Communities (7 total, 2 thin omitted)

### Community 0 - "Notification & Session Management"
Cohesion: 0.36
Nodes (8): DASession, DiskArbitration.h Header, diskarbitrationd Daemon, Match Dictionary Filtering, Session-Callback Pattern, IONotificationPort, IOServiceAddMatchingNotification, IOKit Matching (Matching Dictionary)

### Community 1 - "Disk Object & Claim Management"
Cohesion: 0.38
Nodes (7): Disk Claim (Exclusive Access) Mechanism, DADisk, DADiskCopyIOMedia, DADiskCopyWholeDisk, DADiskCreateFromIOMedia, Disk Description Property Keys (38 constants), io_service_t

### Community 2 - "Approval & Return Codes"
Cohesion: 0.33
Nodes (6): Approval Interception Mechanism, DAApprovalSession, DADissenter, DAReturn, Device-Interface Mechanism (userspace-to-kernel bridge), IOReturn

### Community 3 - "IOKit Registry & Service"
Cohesion: 0.40
Nodes (6): io_connect_t, IOConnect, IORegistry (Directed Graph), IORegistryEntryCreateCFProperties, IOService, IOServiceOpen

### Community 4 - "Framework Headers & DriverKit"
Cohesion: 0.67
Nodes (3): DADisk.h Header, DriverKit, IOKit Framework

## Ambiguous Edges - Review These
- `Approval Interception Mechanism` → `Device-Interface Mechanism (userspace-to-kernel bridge)`  [AMBIGUOUS]
  DiskArbitration-API-Summary.md · relation: semantically_similar_to

## Knowledge Gaps
- **8 isolated node(s):** `Disk Arbitration Framework`, `diskarbitrationd Daemon`, `DADiskCopyWholeDisk`, `DiskArbitration.h Header`, `Disk Description Property Keys (38 constants)` (+3 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **2 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **What is the exact relationship between `Approval Interception Mechanism` and `Device-Interface Mechanism (userspace-to-kernel bridge)`?**
  _Edge tagged AMBIGUOUS (relation: semantically_similar_to) - confidence is low._
- **Why does `IOConnect` connect `IOKit Registry & Service` to `Approval & Return Codes`?**
  _High betweenness centrality (0.466) - this node is a cross-community bridge._
- **Why does `IOService` connect `IOKit Registry & Service` to `Disk Object & Claim Management`?**
  _High betweenness centrality (0.458) - this node is a cross-community bridge._
- **Are the 3 inferred relationships involving `IONotificationPort` (e.g. with `DAApprovalSession` and `DASession`) actually correct?**
  _`IONotificationPort` has 3 INFERRED edges - model-reasoned connections that need verification._
- **Are the 2 inferred relationships involving `DADiskCopyIOMedia` (e.g. with `IORegistryEntryCreateCFProperties` and `DADiskCreateFromIOMedia`) actually correct?**
  _`DADiskCopyIOMedia` has 2 INFERRED edges - model-reasoned connections that need verification._
- **What connects `Disk Arbitration Framework`, `diskarbitrationd Daemon`, `Disk Claim (Exclusive Access) Mechanism` to the rest of the system?**
  _9 weakly-connected nodes found - possible documentation gaps or missing edges._