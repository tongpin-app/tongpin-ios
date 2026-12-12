import Foundation
import SwiftUI

// MARK: - 与后端 JSON 一一对应的模型

struct Me: Codable {
    let id: String
    let name: String
    let color: String
    let sharing: Bool
    let pairCode: String
    let partnerId: String?
}

struct GeoLocation: Codable {
    let lat: Double
    let lng: Double
    let battery: Int?
    let charging: Bool?
    let ts: Int64?
}

struct Partner: Codable {
    let id: String
    let name: String
    let color: String
    let online: Bool
    let sharing: Bool
    let location: GeoLocation?
}

struct Place: Codable, Identifiable {
    let id: String
    let name: String
    let lat: Double
    let lng: Double
    let radius: Int
}

struct TrackPoint: Codable {
    let lat: Double
    let lng: Double
    let ts: Int64
}

struct EventItem: Codable, Identifiable {
    let id: String
    let type: String
    let text: String
    let ts: Int64
    let userId: String
}

struct MessageItem: Codable, Identifiable {
    let id: String
    let text: String
    let ts: Int64
    let from: String
    let kind: String?
    let url: String?
    let dur: Int?
}

/// 今天的走动（由位置轨迹推算）
struct ActivityInfo: Codable {
    let steps: Int
    let meters: Int
    let walkSec: Int
    let walking: Bool
}

struct ActivityPair: Codable {
    let me: ActivityInfo?
    let partner: ActivityInfo?
}

struct AppState: Codable {
    let me: Me
    let partner: Partner?
    let myLocation: GeoLocation?
    let myTrack: [TrackPoint]
    let partnerTrack: [TrackPoint]
    let places: [Place]
    let events: [EventItem]
    let messages: [MessageItem]
    var period: PeriodView?
    var wallet: WalletView?
    var activity: ActivityPair?
}

// MARK: - 生理期

struct PeriodCfg: Codable {
    var cycle: Int
    var period: Int
    var share: Bool
}

struct PeriodRecord: Codable, Identifiable {
    let id: String
    let userId: String?
    let start: String
    let end: String?
    let flow: String?
    let note: String?
    let ts: Int64?
}

struct PeriodStats: Codable {
    let today: String?
    let hasData: Bool
    let cycleSet: Int?
    let periodSet: Int?
    let avgCycle: Int?
    let avgPeriod: Int?
    let history: Int?
    let nextStart: String?
    let daysToNext: Int?
    let dayOfPeriod: Int?
    let lastStart: String?
    let lastEnd: String?
    let ovulation: String?
    let fertileFrom: String?
    let fertileTo: String?
    let phase: String?

    var phaseText: String {
        switch phase ?? "none" {
        case "period": return "经期中"
        case "fertile": return "易孕期"
        case "luteal": return "黄体期"
        case "follicular": return "卵泡期"
        default: return "还没记录"
        }
    }
}

struct PeriodPartner: Codable {
    let name: String
    let shared: Bool
    let stats: PeriodStats?
}

struct PeriodView: Codable {
    let cfg: PeriodCfg
    let records: [PeriodRecord]
    let stats: PeriodStats
    let partner: PeriodPartner?
}

// MARK: - 一起存钱（金额单位：分）

struct WalletGoal: Codable {
    var name: String
    var target: Double
    var createdAt: Int64?
}

struct WalletTx: Codable, Identifiable {
    let id: String
    let uid: String
    let name: String
    let amount: Double
    let note: String?
    let ts: Int64
}

struct WalletByUser: Codable, Identifiable {
    let uid: String
    let name: String
    let amount: Double
    var id: String { uid }
}

struct WalletView: Codable {
    let goal: WalletGoal?
    let tx: [WalletTx]
    let total: Double
    let byUser: [WalletByUser]
    let mine: Double
    let currency: String?
}

/// 分 → 「12.50」
func money(_ cents: Double) -> String {
    String(format: "%.2f", cents / 100)
}

struct Envelope: Codable {
    let ok: Bool
    let error: String?
    let token: String?
    let state: AppState?
    let message: MessageItem?
}

// MARK: - 工具

enum Geo {
    static func meters(_ aLat: Double, _ aLng: Double, _ bLat: Double, _ bLng: Double) -> Double {
        let r = 6371000.0
        let dLat = (bLat - aLat) * .pi / 180
        let dLng = (bLng - aLng) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2)
            + cos(aLat * .pi / 180) * cos(bLat * .pi / 180) * sin(dLng / 2) * sin(dLng / 2)
        return 2 * r * asin(min(1, sqrt(h)))
    }

    static func distanceText(_ m: Double) -> String {
        if m < 1000 { return "\(Int(m)) 米" }
        return String(format: "%.2f 公里", m / 1000)
    }
}

extension Int64 {
    var relative: String {
        let d = Int64(Date().timeIntervalSince1970 * 1000) - self
        if d < 60_000 { return "刚刚" }
        if d < 3_600_000 { return "\(d / 60_000) 分钟前" }
        if d < 86_400_000 { return "\(d / 3_600_000) 小时前" }
        return "\(d / 86_400_000) 天前"
    }

    var hhmm: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: Double(self) / 1000))
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r = Double((v >> 16) & 0xFF) / 255
        let g = Double((v >> 8) & 0xFF) / 255
        let b = Double(v & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }

    static let coral = Color(red: 0.949, green: 0.420, blue: 0.357)
    static let paper = Color(red: 0.984, green: 0.973, blue: 0.957)
    static let ink = Color(red: 0.106, green: 0.122, blue: 0.153)
    static let muted = Color(red: 0.541, green: 0.553, blue: 0.588)
    static let lineC = Color(red: 0.914, green: 0.886, blue: 0.847)
}
