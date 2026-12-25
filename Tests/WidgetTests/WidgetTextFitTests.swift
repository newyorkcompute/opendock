import DockWidgetKit
import Foundation
import Testing

@MainActor
@Suite("Widget text on a side edge")
struct WidgetTextFitTests {
    private let utc = TimeZone(identifier: "UTC")!
    /// 22:22:05 UTC on December 25, 2026.
    private let evening = Date(timeIntervalSince1970: 1_798_237_325)

    @Test func picksTheFirstTextThatFits() {
        #expect(WidgetTextFit.firstFitting(["38°"], iconSize: 48) == "38°")
        #expect(WidgetTextFit.firstFitting(["10:22 AM", "10:22"], iconSize: 48) == "10:22")
        #expect(WidgetTextFit.firstFitting(["10:22 AM", "10:22"], iconSize: 96) == "10:22 AM")
        #expect(WidgetTextFit.firstFitting(["345.67", "346"], iconSize: 48) == "345.67")
        #expect(WidgetTextFit.firstFitting(["49,764.20", "49,764"], iconSize: 48) == "49,764")
        #expect(WidgetTextFit.firstFitting(["$1,234,567.89"], iconSize: 48) == nil)
    }

    @Test func splitsTheTimeFromAMAndPM() {
        let time = WidgetTimeOfDay(evening, locale: Locale(identifier: "en_US"), timeZone: utc)
        #expect(time.withoutPeriod == "10:22")
        #expect(time.period == "PM")
        #expect(time.text.hasPrefix("10:22") && time.text.hasSuffix("PM"))
        let seconds = WidgetTimeOfDay(evening, seconds: true, locale: Locale(identifier: "en_US"), timeZone: utc)
        #expect(seconds.withoutPeriod == "10:22:05")
    }

    @Test func aTwentyFourHourClockHasNoPeriod() {
        let time = WidgetTimeOfDay(evening, locale: Locale(identifier: "de_DE"), timeZone: utc)
        #expect(time.text == "22:22")
        #expect(time.withoutPeriod == "22:22")
        #expect(time.period == nil)
    }
}
