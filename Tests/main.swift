import AppKit
import IOKit.ps

func description(_ current: Int, _ maximum: Int = 100) -> [String: Any] {
    [kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSIsPresentKey: true,
     kIOPSCurrentCapacityKey: current, kIOPSMaxCapacityKey: maximum,
     kIOPSIsChargingKey: true, kIOPSPowerSourceStateKey: kIOPSACPowerValue]
}
assert(Battery(description: [:]) == nil)
assert(Battery(description: description(1, 0)) == nil)
assert(Battery(description: description(-1)) == nil)
assert(Battery(description: description(150))?.percent == 100)
assert(Battery(description: description(1, 3))?.percent == 33)
assert(Battery(description: description(0))?.percent == 0)
assert(Battery(description: description(75))?.summary == "75% — Charging")
var external = description(85)
external[kIOPSTypeKey] = "UPS"
assert(Battery(description: external) == nil)
var paused = description(80)
paused[kIOPSIsChargingKey] = false
assert(Battery(description: paused)?.summary == "80% — Not Charging")

let values: [Int?] = [0, 9, 42, 85, 100, nil]
let preview = NSImage(size: NSSize(width: 360, height: 140))
preview.lockFocus()
NSColor.darkGray.setFill()
NSRect(x: 0, y: 0, width: 360, height: 140).fill()
for (index, value) in values.enumerated() {
    for mode in 0...1 {
        let charging = mode == 1
        let icon = batteryIcon(percent: value, charging: charging)
        assert(icon.isTemplate == (batteryTint(percent: value, charging: charging, lowPower: false) == nil) && icon.size.width <= 50)
        guard let tiff = icon.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { fatalError("Icon failed to render") }
        assert(bitmap.pixelsWide > 0)
        icon.draw(at: NSPoint(x: 10 + index * 58, y: 100 - mode * 40), from: .zero, operation: .sourceOver, fraction: 1)
    }
}
preview.unlockFocus()
if CommandLine.arguments.count > 1, let tiff = preview.tiffRepresentation,
   let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:]) {
    try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
print("Battery parsing and rendering checks passed. Live battery: \(Battery.read()?.summary ?? "unavailable")")

var full = paused
full[kIOPSCurrentCapacityKey] = 100
assert(Battery(description: full)?.status == "Not Charging")
full[kIOPSIsChargedKey] = true
assert(Battery(description: full)?.status == "Fully Charged")
full[kIOPSIsChargingKey] = true
full[kIOPSIsFinishingChargeKey] = true
assert(Battery(description: full)?.status == "Finishing Charge")
var unplugged = description(15)
unplugged[kIOPSIsChargingKey] = false
unplugged[kIOPSPowerSourceStateKey] = kIOPSBatteryPowerValue
assert(Battery(description: unplugged)?.status == "Low Battery")
assert(Battery(description: unplugged)!.detailLines(smart: nil) == ["Power Source: Battery", "Low Battery"])
unplugged[kIOPSCurrentCapacityKey] = 72
assert(Battery(description: unplugged)!.detailLines(smart: nil) == ["Power Source: Battery"])
unplugged[kIOPSTimeToEmptyKey] = -1 // macOS is still estimating.
assert(Battery(description: unplugged)!.detailLines(smart: nil) == ["Power Source: Battery"])
unplugged[kIOPSTimeToEmptyKey] = 659
assert(Battery(description: unplugged)!.detailLines(smart: nil).last!.hasSuffix("Remaining"))
var timedCharge = description(50)
timedCharge[kIOPSTimeToFullChargeKey] = 83
timedCharge[kIOPSTimeToEmptyKey] = 659
assert(Battery(description: timedCharge)!.detailLines(smart: nil).last!.hasSuffix("Until Full"))
let healthReport = #"{"SPPowerDataType":[{"_name":"spbattery_information","sppower_battery_health_info":{"sppower_battery_cycle_count":210,"sppower_battery_health_maximum_capacity":"93%"}},{"_name":"sppower_information"}]}"#
assert(capacityLine(report: Data(healthReport.utf8)) == "Maximum Capacity: 93% · 210 Cycles")
assert(capacityLine(report: Data("{}".utf8)) == nil && capacityLine(report: Data()) == nil)
assert(batteryTint(percent: 50, charging: false, lowPower: false) == nil)
assert(batteryTint(percent: 21, charging: false, lowPower: false) == nil)
assert(batteryTint(percent: 20, charging: false, lowPower: false) == .systemRed)
assert(batteryTint(percent: 20, charging: true, lowPower: false) == .systemGreen)
assert(batteryTint(percent: 10, charging: true, lowPower: true) == .systemYellow)
assert(batteryTint(percent: nil, charging: false, lowPower: true) == nil)
let hold = SmartCharge.State(optimizedChargingEngaged: true, chargeLimitEnabled: false, chargeLimit: 100, overrideAllowed: true)
let limit = SmartCharge.State(optimizedChargingEngaged: false, chargeLimitEnabled: true, chargeLimit: 80, overrideAllowed: true)
assert(Battery(description: paused)!.detailLines(smart: hold).contains("Charging On Hold"))
assert(Battery(description: paused)!.detailLines(smart: limit).contains("Charged to 80% Limit"))
assert(!Battery(description: unplugged)!.canChargeToFull(hold))
assert(Battery(description: paused)!.canChargeToFull(hold))
assert(!Battery(description: paused)!.canChargeToFull(nil))

final class FakeChargeClient: NSObject, SmartChargeClientProtocol {
    var engaged = true
    var allowed = true
    var enabled: UInt = 0
    var limit: UInt8 = 80
    var fails = false
    var reject = false
    var calls: [String] = []
    var rejectAfterMutation = false
    var failRestore = false
    var failSet = false
    override init() { super.init() }
    required init(clientName: String) { super.init() }
    func isOBCEngaged(_ engaged: UnsafeMutablePointer<ObjCBool>, chargeLimit: UnsafeMutablePointer<UInt>, chargingOverrideAllowed: UnsafeMutablePointer<ObjCBool>, withError: NSErrorPointer) -> Bool {
        engaged.pointee = ObjCBool(self.engaged)
        chargeLimit.pointee = UInt(limit)
        chargingOverrideAllowed.pointee = ObjCBool(allowed)
        return !fails
    }
    func isMCLCurrentlyEnabled(_ error: NSErrorPointer) -> UInt { enabled }
    func getMCLLimit(_ error: NSErrorPointer) -> UInt8 { limit }
    func temporarilyEnableCharging(_ error: NSErrorPointer) -> Bool { calls.append("optimized"); return !reject }
    func temporarilyDisableMCL(_ error: NSErrorPointer) -> Bool {
        calls.append("limit")
        if rejectAfterMutation { enabled = 1; limit = 80; return false }
        if !reject { enabled = 3; limit = 100 }
        return !reject
    }
    func enableMCL(_ error: NSErrorPointer) -> Bool {
        calls.append("restore")
        if !failRestore { enabled = 1; limit = 80 }
        return !failRestore
    }
    func setMCLLimit(_ limit: UInt8, error: NSErrorPointer) -> Bool {
        calls.append("set:\(limit)")
        if !failSet { self.limit = limit; enabled = limit == 100 ? 0 : 1 }
        return !failSet
    }
}
// Fixed name: macOS keeps an empty preferences file per suite even after the domain is removed.
let suiteName = "io.github.jcb79107.watts-inside.tests"
let defaults = UserDefaults(suiteName: suiteName)!
defaults.removePersistentDomain(forName: suiteName)
defer { defaults.removePersistentDomain(forName: suiteName) }
let fake = FakeChargeClient()
let service = SmartCharge(client: fake, defaults: defaults)
try service.chargeToFullNow()
assert(fake.calls == ["optimized"] && service.savedLimit == nil)
fake.enabled = 1
fake.limit = 95
try service.chargeToFullNow()
assert(service.savedLimit == 95 && service.state()?.overrideActive == true)
let restarted = SmartCharge(client: fake, defaults: defaults)
assert(restarted.savedLimit == 95)
try restarted.restoreLimit()
assert(fake.calls == ["optimized", "limit", "restore", "set:95"])
assert(fake.limit == 95 && restarted.savedLimit == nil)
fake.allowed = false
assert((try? service.chargeToFullNow()) == nil)
assert(fake.calls.count == 4)
fake.allowed = true
fake.reject = true
assert((try? service.chargeToFullNow()) == nil)
assert(service.savedLimit == nil)
fake.reject = false
try service.chargeToFullNow()
fake.failRestore = true
assert((try? service.restoreLimit()) == nil)
assert(service.savedLimit == 95)
fake.failRestore = false
fake.failSet = true
assert((try? service.restoreLimit()) == nil)
assert(service.savedLimit == 95 && service.restorationPending)
fake.failSet = false
try service.restoreLimit()
assert(service.savedLimit == nil && fake.limit == 95)
try service.chargeToFullNow()
var notYetFull = full
notYetFull[kIOPSCurrentCapacityKey] = 95
notYetFull[kIOPSIsChargingKey] = false
try service.restoreIfFinished(battery: Battery(description: notYetFull))
assert(service.savedLimit == 95)
var chargingFull = full
chargingFull[kIOPSIsChargingKey] = true
try service.restoreIfFinished(battery: Battery(description: chargingFull))
assert(service.savedLimit == 95)
chargingFull[kIOPSIsChargingKey] = false
try service.restoreIfFinished(battery: Battery(description: chargingFull))
assert(service.savedLimit == nil && fake.limit == 95)
try service.chargeToFullNow()
try service.restoreIfFinished(battery: Battery(description: unplugged))
assert(service.savedLimit == nil && fake.limit == 95)
// The system can end the override itself before our next event.
try service.chargeToFullNow()
fake.enabled = 1
fake.limit = 80
try service.restoreIfFinished(battery: Battery(description: unplugged))
assert(fake.limit == 95 && service.savedLimit == nil)
// A limit chosen in System Settings during the override wins over the saved one.
for newLimit: UInt8 in [90, 100] {
    try service.chargeToFullNow()
    fake.enabled = newLimit == 100 ? 0 : 1
    fake.limit = newLimit
    let callsBefore = fake.calls.count
    try service.restoreIfFinished(battery: Battery(description: unplugged))
    assert(service.savedLimit == nil && fake.limit == newLimit && fake.calls.count == callsBefore)
    fake.enabled = 1
    fake.limit = 95
}
// A failed mutation must not discard recovery after a partial policy change.
fake.rejectAfterMutation = true
assert((try? service.chargeToFullNow()) == nil)
assert(service.savedLimit == 95)
fake.rejectAfterMutation = false
try service.restoreLimit()
try service.chargeToFullNow()
fake.fails = true
assert((try? service.restoreIfFinished(battery: Battery(description: unplugged))) == nil)
assert(service.savedLimit == 95)
fake.fails = false
fake.failSet = true
assert((try? service.restoreLimit()) == nil)
fake.failSet = false
// A known failed restoration can retry even when battery telemetry is absent.
try service.restoreIfFinished(battery: nil)
assert(fake.limit == 95 && service.savedLimit == nil)
var limitedFull = paused
limitedFull[kIOPSIsChargedKey] = true
assert(Battery(description: limitedFull)?.status == "Not Charging")
fake.fails = true
assert(service.state() == nil)
fake.fails = false
fake.enabled = 2
assert(service.state() == nil)
fake.enabled = 1
fake.limit = 0
assert(service.state() == nil)
assert(SmartCharge(client: nil, defaults: defaults).state() == nil)
print("Override, exact-limit restoration, restart recovery, failure/retry and completion checks passed.")
print("Live smart-charge availability: \(SmartCharge.shared.isAvailable); state: \(String(describing: SmartCharge.shared.state()))")

assert(Battery(description: description(99))!.detailLines(smart: nil, slowCharger: true).contains("Slow Charger"))
assert(!Battery(description: unplugged)!.detailLines(smart: nil, slowCharger: true).contains("Slow Charger"))
assert(!Battery(description: description(99))!.detailLines(smart: nil).contains("Slow Charger"))
for percent in 0...100 {
    for charging in [false, true] {
        assert(batteryIcon(percent: percent, charging: charging).size.width + 10 <= 48)
    }
}
print("Slow-charger presentation and compact width checks passed.")

// Where the solid fill ends, as a share of the body width, sampled below the digits and bolt.
@MainActor func fillLevel(_ percent: Int?, charging: Bool) -> Double {
    let icon = batteryIcon(percent: percent, charging: charging)
    let scale = 8
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(icon.size.width) * scale, pixelsHigh: 18 * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    icon.draw(in: NSRect(x: 0, y: 0, width: bitmap.pixelsWide, height: bitmap.pixelsHigh))
    NSGraphicsContext.restoreGraphicsState()
    let row = Int((18 - 4.4) * Double(scale))
    guard let edge = (0..<bitmap.pixelsWide).last(where: { bitmap.colorAt(x: $0, y: row)!.alphaComponent > 0.9 }) else { return 0 }
    return (Double(edge + 1) / Double(scale) - 2) / (icon.size.width - 5)
}
for charging in [false, true] {
    for percent in [0, 10, 25, 42, 50, 75, 90, 100] {
        assert(abs(fillLevel(percent, charging: charging) - Double(percent) / 100) < 0.06, "\(percent)% drew \(fillLevel(percent, charging: charging))")
    }
    assert(fillLevel(nil, charging: charging) == 0)
}
print("Battery fill level checks passed.")

let notificationName = "io.github.jcb79107.watts-inside.tests.\(UUID().uuidString)"
var testToken: Int32 = 0
assert(notify_register_check(notificationName, &testToken) == NOTIFY_STATUS_OK)
for state: UInt64 in [0, 1, 2, UInt64.max, 0] {
    assert(notify_set_state(testToken, state) == NOTIFY_STATUS_OK)
    assert(readSlowCharger(notificationName: notificationName) == (state == 1))
}
assert(notify_cancel(testToken) == NOTIFY_STATUS_OK)
print("System notification state checks passed; live Slow Charger: \(readSlowCharger())")

// Incomplete telemetry must not masquerade as a disconnect and restore policy.
var unknownPower = description(99)
unknownPower.removeValue(forKey: kIOPSPowerSourceStateKey)
assert(Battery(description: unknownPower) == nil)
unknownPower[kIOPSPowerSourceStateKey] = "Unknown Power"
assert(Battery(description: unknownPower) == nil)
fake.enabled = 1
fake.limit = 95
try service.chargeToFullNow()
let callsBeforeUnknownPower = fake.calls.count
try service.restoreIfFinished(battery: Battery(description: unknownPower))
assert(service.savedLimit == 95 && fake.calls.count == callsBeforeUnknownPower)
try service.restoreLimit()
assert(service.savedLimit == nil && fake.limit == 95)
print("Unknown power-source recovery checks passed.")
