print("START")

import SMARTCore
print("IMPORT OK")

// Unit test of direction logic
func check(_ name: String, _ attr: SMARTAttribute, _ expected: AttrStatus) {
    let ok = attr.status == expected ? "✅" : "❌ FAIL"
    print("\(ok) \(name): status=\(attr.status) expected=\(expected) cur=\(attr.current) thresh=\(attr.threshold) dir=\(attr.direction)")
}

print("=== Direction Logic Tests ===")
check("Temp 44°C,thresh 70 (lowerIsBetter)",
      SMARTAttribute(id: 201, name: "T", current: 44, worst: 44, threshold: 70, rawValue: 44, direction: .lowerIsBetter),
      .good)

check("Temp 70°C,thresh 70 (lowerIsBetter, at threshold)",
      SMARTAttribute(id: 201, name: "T", current: 70, worst: 70, threshold: 70, rawValue: 70, direction: .lowerIsBetter),
      .critical)

check("Temp 75°C,thresh 70 (lowerIsBetter, above threshold)",
      SMARTAttribute(id: 201, name: "T", current: 75, worst: 75, threshold: 70, rawValue: 75, direction: .lowerIsBetter),
      .critical)

check("Spare 100%,thresh 10 (higherIsBetter)",
      SMARTAttribute(id: 202, name: "S", current: 100, worst: 100, threshold: 10, rawValue: 100, direction: .higherIsBetter),
      .good)

check("Spare 5%,thresh 10 (higherIsBetter, below threshold)",
      SMARTAttribute(id: 202, name: "S", current: 5, worst: 5, threshold: 10, rawValue: 5, direction: .higherIsBetter),
      .critical)

check("Unsafe count=0,thresh 1 (clean)",
      SMARTAttribute(id: 212, name: "U", current: 0, worst: 0, threshold: 1, rawValue: 0, direction: .lowerIsBetter),
      .good)

check("Unsafe count=5,thresh 1 (lowerIsBetter, exceeds threshold)",
      SMARTAttribute(id: 212, name: "U", current: 5, worst: 5, threshold: 1, rawValue: 5, direction: .lowerIsBetter),
      .critical)

check("Unsafe count=0,thresh 1 (lowerIsBetter, clean)",
      SMARTAttribute(id: 212, name: "U", current: 0, worst: 0, threshold: 1, rawValue: 0, direction: .lowerIsBetter),
      .good)

print("")

// Test real disk
let svc = SMARTService()
print("=== disk0 ===")
let attrs = svc.readSMARTAttributes(for: "disk0")
for attr in attrs {
    let icon = switch attr.status {
    case .good: "✅"; case .warning: "⚠️"; case .critical: "❌"; case .unknown: "—"
    }
    print("  \(icon) [\(attr.id)] \(attr.name): cur=\(attr.current) worst=\(attr.worst) thresh=\(attr.threshold) raw=\(attr.rawValue)")
}
print("Done!")
