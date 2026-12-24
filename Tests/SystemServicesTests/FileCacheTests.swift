import Foundation
import Testing

@testable import SystemServices

/// The files the weather and stock tiles start from after a relaunch or offline.
@MainActor
@Suite("Weather and stock file caches")
struct FileCacheTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("opendock-tests-\(UUID().uuidString)/Cache", isDirectory: true)
    private let date = Date(timeIntervalSince1970: 1_790_000_000)

    private var report: WeatherReport {
        WeatherReport(
            place: WeatherPlace(name: "Oslo", region: "Norway", latitude: 59.91, longitude: 10.75),
            timeZoneIdentifier: "Europe/Oslo", fetchedAt: date,
            current: CurrentWeather(time: date, temperatureCelsius: -3.5, humidity: 80, condition: .snow, isDay: true),
            hourly: [
                HourlyForecast(
                    time: date, temperatureCelsius: -3, condition: .fog, isDay: false, precipitationProbability: 10)
            ],
            daily: [DailyForecast(date: date, condition: .clear, highCelsius: 1, lowCelsius: -6)])
    }

    private func series(_ symbol: String) -> StockSeries {
        StockSeries(
            quote: StockQuote(
                symbol: symbol, name: symbol, currency: "USD", price: 101.5, previousClose: 100, marketTime: date,
                regularSession: DateInterval(start: date, duration: 3600), fetchedAt: date),
            chart: StockChart(
                symbol: symbol, range: .oneDay, points: [StockChartPoint(time: date, close: 101.5)], previousClose: 100,
                fetchedAt: date))
    }

    @Test func aReportSurvivesARelaunch() {
        let cache = FileWeatherReportCache(directory: directory)
        #expect(cache.report(forKey: "59.91,10.75") == nil)
        cache.store(report, forKey: "59.91,10.75")
        #expect(FileWeatherReportCache(directory: directory).report(forKey: "59.91,10.75") == report)
        #expect(cache.report(forKey: "40.71,-74.01") == nil, "another place has its own file")
    }

    @Test func aSeriesSurvivesARelaunch() {
        let cache = FileStockCache(directory: directory)
        cache.store(series("AAPL"), forKey: "AAPL-1d")
        cache.store(series("MSFT"), forKey: "MSFT-1d")
        let relaunched = FileStockCache(directory: directory)
        #expect(relaunched.series(forKey: "AAPL-1d") == series("AAPL"))
        #expect(relaunched.series(forKey: "MSFT-1d") == series("MSFT"))
        #expect(relaunched.series(forKey: "AAPL-5d") == nil)
    }

    @Test(arguments: ["../../escape", "^GSPC-1d", "a/b", "EURUSD=X"])
    func keysNeverLeaveTheFolder(key: String) throws {
        let cache = FileStockCache(directory: directory)
        cache.store(series("X"), forKey: key)
        #expect(cache.series(forKey: key) == series("X"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 1)
    }

    @Test func aDamagedFileCountsAsNothingCached() throws {
        let weather = FileWeatherReportCache(directory: directory)
        weather.store(report, forKey: "oslo")
        try Data("{\"place\":".utf8).write(to: directory.appendingPathComponent("oslo.json"))
        #expect(weather.report(forKey: "oslo") == nil)
        #expect(FileStockCache(directory: directory).series(forKey: "oslo") == nil)
        weather.store(report, forKey: "oslo")
        #expect(weather.report(forKey: "oslo") == report, "the next fetch replaces it")
    }

    @Test func aFolderThatCannotBeMadeIsNotFatal() throws {
        // A file where the folder should be.
        try FileManager.default.createDirectory(
            at: directory.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: directory)
        let weather = FileWeatherReportCache(directory: directory)
        weather.store(report, forKey: "oslo")
        #expect(weather.report(forKey: "oslo") == nil)
        let stocks = FileStockCache(directory: directory)
        stocks.store(series("AAPL"), forKey: "AAPL")
        #expect(stocks.series(forKey: "AAPL") == nil)
    }
}
