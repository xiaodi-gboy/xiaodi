import Foundation
import CoreGraphics

struct Frame: Codable {
    var time = Date()
    var cards: [String]
    var counts: [Int]
    var status = ""
}
struct Crop: Codable, Equatable {
    var x: Double, y: Double, w: Double, h: Double
    var rect: CGRect {
        let width = min(w, 1 - x)
        let height = min(h, 1 - y)
        return CGRect(x: x, y: 1 - y - height, width: width, height: height)
    }
}
enum Feed {
    static let defaults = [
        Crop(x: 0.107,y: 0.539,w: 0.785,h: 0.151),
        Crop(x: 0.26,y: 0.415,w: 0.48,h: 0.119),
        Crop(x: 0.505,y: 0.219,w: 0.34,h: 0.122),
        Crop(x: 0.155,y: 0.219,w: 0.34,h: 0.122),
        Crop(x: 0.86,y: 0.22,w: 0.028,h: 0.082),
        Crop(x: 0.111,y: 0.22,w: 0.028,h: 0.082)
    ]
    static let root = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: "group.local.runcoach.shared")
    static func save<T: Encodable>(_ value: T, _ key: String) throws {
        guard let url = root?.appendingPathComponent(key) else { throw CocoaError(.fileWriteNoPermission) }
        try JSONEncoder().encode(value).write(to: url, options: [.atomic, .completeFileProtection])
    }
    static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let url = root?.appendingPathComponent(key), let bytes = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: bytes)
    }
}
extension String {
    var ranks: String {
        uppercased().replacingOccurrences(of: "10", with: "T")
            .filter { !$0.isWhitespace }
    }
    var display: String {
        if self == "-" || isEmpty { return "过" }
        return map { $0 == "T" ? "10" : String($0) }.joined(separator: " ")
    }
}
