import IOKit.ps
import Testing

@testable import SystemServices

@Suite("Power sources")
struct PowerSourceMonitorTests {
    private func battery(percent: Int, charging: Bool, minutesToFull: Int) -> PowerSource {
        PowerSourceMonitor.makeSource(
            index: 0,
            description: [
                kIOPSTypeKey: kIOPSInternalBatteryType,
                kIOPSCurrentCapacityKey: percent,
                kIOPSMaxCapacityKey: 100,
                kIOPSIsChargingKey: charging,
                kIOPSTimeToFullChargeKey: minutesToFull,
            ])
    }

    @Test func toppingOffAtFullCountsAsCharged() {
        #expect(battery(percent: 100, charging: true, minutesToFull: 0).isCharged)
        #expect(!battery(percent: 100, charging: true, minutesToFull: 5).isCharged)
        #expect(!battery(percent: 100, charging: false, minutesToFull: 0).isCharged)
    }

    @Test func zeroMinutesToFullIsAnUnknownEstimate() {
        let source = battery(percent: 60, charging: true, minutesToFull: 0)
        #expect(!source.isCharged)
        #expect(source.minutesToFull == nil)
        #expect(battery(percent: 60, charging: true, minutesToFull: 75).minutesToFull == 75)
        #expect(battery(percent: 60, charging: true, minutesToFull: -1).minutesToFull == nil)
    }
}
