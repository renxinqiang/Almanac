import Foundation

struct HolidayDay: Codable, Equatable {
    let name: String
    let date: String // yyyy-MM-dd
    let isOffDay: Bool
}

struct HolidayYear: Codable {
    let year: Int
    let days: [HolidayDay]
}

/// 法定节假日与调休。数据来自 github.com/NateScarlet/holiday-cn（整理自国务院办公厅通知）。
/// 先读打包在 App 里的数据，再读本地缓存，最后联网更新。
@MainActor
final class Holidays: ObservableObject {
    static let shared = Holidays()

    @Published private(set) var days: [String: HolidayDay] = [:]

    private let cacheDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Almanac/holidays", isDirectory: true)

    private init() {
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("holidays")
        for dir in [bundled, cacheDir].compactMap({ $0 }) {
            let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.pathExtension == "json" {
                if let data = try? Data(contentsOf: file) { merge(data) }
            }
        }
    }

    func day(_ key: String) -> HolidayDay? { days[key] }

    func refresh(around year: Int) {
        Task {
            for y in (year - 1)...(year + 1) {
                guard let data = await Self.download(y), (try? JSONDecoder().decode(HolidayYear.self, from: data)) != nil else { continue }
                try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
                try? data.write(to: cacheDir.appendingPathComponent("\(y).json"))
                merge(data)
            }
        }
    }

    private func merge(_ data: Data) {
        guard let year = try? JSONDecoder().decode(HolidayYear.self, from: data) else { return }
        for day in year.days { days[day.date] = day }
    }

    private nonisolated static func download(_ year: Int) async -> Data? {
        let mirrors = [
            "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/\(year).json",
            "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/\(year).json",
        ]
        for mirror in mirrors {
            guard let url = URL(string: mirror) else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200 {
                return data
            }
        }
        return nil
    }
}
