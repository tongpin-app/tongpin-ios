import Foundation

/// 极简网络层：URLSession + async/await，SSE 用 bytes.lines 读流
final class ApiClient {
    private let baseProvider: () -> String
    private let tokenProvider: () -> String?

    init(base: @escaping () -> String, token: @escaping () -> String?) {
        self.baseProvider = base
        self.tokenProvider = token
    }

    private var baseURL: String {
        var b = baseProvider().trimmingCharacters(in: .whitespacesAndNewlines)
        while b.hasSuffix("/") { b.removeLast() }
        return b
    }

    private func makeRequest(_ path: String, method: String = "GET", body: [String: Any]? = nil) -> URLRequest? {
        guard let url = URL(string: baseURL + path) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let t = tokenProvider() { req.setValue(t, forHTTPHeaderField: "x-token") }
        if let body = body {
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        return req
    }

    private func send(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Envelope {
        guard let req = makeRequest(path, method: method, body: body) else {
            throw ApiError.badURL
        }
        let (data, _) = try await URLSession.shared.data(for: req)
        do {
            return try JSONDecoder().decode(Envelope.self, from: data)
        } catch {
            throw ApiError.decode
        }
    }

    func register(name: String, password: String) async throws -> Envelope {
        try await send("/api/register", method: "POST", body: ["name": name, "password": password])
    }

    /// 只回 { ok, error, period|wallet } 的接口用这个拿原始 JSON
    func postData(_ path: String, body: [String: Any] = [:]) async throws -> Data {
        guard let req = makeRequest(path, method: "POST", body: body) else { throw ApiError.badURL }
        let (data, _) = try await URLSession.shared.data(for: req)
        return data
    }

    func login(name: String, password: String) async throws -> Envelope {
        try await send("/api/login", method: "POST", body: ["name": name, "password": password])
    }

    func state() async throws -> Envelope {
        try await send("/api/state")
    }

    func location(lat: Double, lng: Double, acc: Double, battery: Int?, charging: Bool) async throws {
        var body: [String: Any] = ["lat": lat, "lng": lng, "acc": acc, "charging": charging]
        if let b = battery { body["battery"] = b }
        _ = try await send("/api/location", method: "POST", body: body)
    }

    func setSharing(_ on: Bool) async throws -> Envelope {
        try await send("/api/sharing", method: "POST", body: ["on": on])
    }

    func pair(code: String) async throws -> Envelope {
        try await send("/api/pair", method: "POST", body: ["code": code])
    }

    func unpair() async throws -> Envelope {
        try await send("/api/unpair", method: "POST")
    }

    func place(name: String, lat: Double, lng: Double, radius: Int) async throws -> Envelope {
        try await send("/api/place", method: "POST", body: ["name": name, "lat": lat, "lng": lng, "radius": radius])
    }

    func deletePlace(id: String) async throws -> Envelope {
        try await send("/api/place/delete", method: "POST", body: ["id": id])
    }

    func message(_ text: String) async throws -> Envelope {
        try await send("/api/message", method: "POST", body: ["text": text])
    }

    /// 语音：audio 是不带前缀的 base64
    func voice(_ base64: String, mime: String = "audio/mp4", dur: Int) async throws -> Envelope {
        try await send("/api/message", method: "POST", body: [
            "kind": "voice",
            "audio": "data:\(mime);base64,\(base64)",
            "dur": dur
        ])
    }

    func sos() async throws -> Envelope {
        try await send("/api/sos", method: "POST")
    }

    /// 上传图片 / 视频：原始二进制，服务端按 Content-Type 判断类型
    func upload(_ data: Data, mime: String) async throws -> (url: String, size: Int) {
        guard var req = makeRequest("/api/upload", method: "POST") else { throw ApiError.badURL }
        req.setValue(mime, forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 180
        req.httpBody = data
        let (d, _) = try await URLSession.shared.data(for: req)
        guard let obj = try JSONSerialization.jsonObject(with: d) as? [String: Any],
              (obj["ok"] as? Bool) == true,
              let url = obj["url"] as? String else { throw ApiError.decode }
        return (url, (obj["size"] as? Int) ?? data.count)
    }

    /// 发一条图片 / 视频消息（url 来自 upload）
    func media(kind: String, url: String, w: Int, h: Int, dur: Int?, text: String) async throws -> Envelope {
        var body: [String: Any] = ["kind": kind, "url": url, "w": w, "h": h]
        if let dur = dur, dur > 0 { body["dur"] = dur }
        if !text.isEmpty { body["text"] = text }
        return try await send("/api/message", method: "POST", body: body)
    }

    /// RTC 信令：屏幕共享和通话都走这里，服务器只转发
    func rtc(kind: String, data: [String: Any]) async throws -> Envelope {
        try await send("/api/rtc", method: "POST", body: ["kind": kind, "data": data])
    }

    func demoPartner() async throws -> Envelope {
        try await send("/api/demo-partner", method: "POST")
    }

    func logout() async throws {
        _ = try? await send("/api/logout", method: "POST")
    }

    func erase() async throws -> Envelope {
        try await send("/api/erase", method: "POST")
    }

    /// SSE：收到任何事件就回调，断线由调用方重连
    func stream(
        onRefresh: @escaping () -> Void,
        onSos: @escaping () -> Void,
        onRtc: @escaping (String) -> Void = { _ in }
    ) async {
        guard var comps = URLComponents(string: baseURL + "/api/stream") else { return }
        comps.queryItems = [URLQueryItem(name: "token", value: tokenProvider() ?? "")]
        guard let url = comps.url else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 3600
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")

        do {
            let (bytes, _) = try await URLSession.shared.bytes(for: req)
            var event = "message"
            var data = ""
            for try await line in bytes.lines {
                if line.isEmpty {
                    if !data.isEmpty {
                        if event == "sos" { onSos() }
                        else if event == "rtc" { onRtc(data) }
                        else { onRefresh() }
                    }
                    event = "message"
                    data = ""
                } else if line.hasPrefix("event:") {
                    event = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                } else if line.hasPrefix("data:") {
                    data += String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                }
            }
        } catch {
            // 断线，交给上层重连
        }
    }
}

enum ApiError: Error {
    case badURL
    case decode
}
