import Foundation
import SwiftUI
import UIKit

@MainActor
final class AppModel: ObservableObject {
    @Published var token: String? = UserDefaults.standard.string(forKey: "tp_token")
    @Published var server: String = UserDefaults.standard.string(forKey: "tp_server") ?? ""
    @Published var state: AppState?
    @Published var busy = false
    @Published var toast: String?
    @Published var unread = false

    private lazy var api = ApiClient(
        base: { [weak self] in self?.server ?? "" },
        token: { [weak self] in self?.token }
    )
    private var streamTask: Task<Void, Never>?
    private var lastRefresh = Date.distantPast

    var isLoggedIn: Bool { token != nil }

    init() {
        if token != nil {
            Task {
                await refresh(force: true)
                startStream()
            }
        }
    }

    func say(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if toast == text { toast = nil }
        }
    }

    // MARK: - 账号

    func auth(name: String, password: String, register: Bool) async {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty, password.count >= 4 else {
            say("昵称填上，密码至少 4 位")
            return
        }
        busy = true
        defer { busy = false }
        do {
            let env = register
                ? try await api.register(name: name, password: password)
                : try await api.login(name: name, password: password)
            guard env.ok, let t = env.token else {
                say(env.error ?? "没成功")
                return
            }
            token = t
            UserDefaults.standard.set(t, forKey: "tp_token")
            if let s = env.state { state = s }
            startStream()
            say(register ? "欢迎，把配对码给对方" : "回来了")
        } catch {
            say("连不上服务器，检查一下地址")
        }
    }

    func logout() {
        Task {
            await api.logout()
            token = nil
            state = nil
            UserDefaults.standard.removeObject(forKey: "tp_token")
            stopStream()
            LocationManager.shared.stop()
        }
    }

    func erase() async {
        do {
            let env = try await api.erase()
            if env.ok {
                token = nil
                state = nil
                UserDefaults.standard.removeObject(forKey: "tp_token")
                stopStream()
                LocationManager.shared.stop()
                say("账号和全部数据已删除")
            } else {
                say(env.error ?? "删除失败")
            }
        } catch {
            say("删除失败，稍后再试")
        }
    }

    func saveServer(_ url: String) {
        var v = url.trimmingCharacters(in: .whitespacesAndNewlines)
        while v.hasSuffix("/") { v.removeLast() }
        server = v
        UserDefaults.standard.set(v, forKey: "tp_server")
    }

    // MARK: - 状态

    func refresh(force: Bool = false) async {
        guard token != nil else { return }
        if !force, Date().timeIntervalSince(lastRefresh) < 0.4 { return }
        lastRefresh = Date()
        do {
            let env = try await api.state()
            if !env.ok {
                if env.error == "未登录" { token = nil }
                return
            }
            if let s = env.state { state = s }
        } catch {
            // 网络抖动，忽略
        }
    }

    func startStream() {
        guard token != nil else { return }
        stopStream()
        streamTask = Task { [weak self] in
            while let self = self, self.token != nil {
                await self.api.stream(
                    onRefresh: { Task { await self.refresh() } },
                    onSos: {
                        Task { @MainActor in
                            self.say("⚠ 对方发出了紧急求助")
                            UINotificationFeedbackGenerator().notificationOccurred(.warning)
                        }
                    },
                    onRtc: { raw in
                        Task { @MainActor in self.handleRtc(raw) }
                    }
                )
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    func stopStream() {
        streamTask?.cancel()
        streamTask = nil
    }

    // MARK: - 位置

    func postLocation(lat: Double, lng: Double, acc: Double, battery: Int?, charging: Bool) {
        Task {
            try? await api.location(lat: lat, lng: lng, acc: acc, battery: battery, charging: charging)
        }
    }

    func startLocation() {
        LocationManager.shared.start(model: self)
    }

    // MARK: - 功能

    func toggleSharing() async {
        guard let sharing = state?.me.sharing else { return }
        do {
            let env = try await api.setSharing(!sharing)
            if env.ok, let s = env.state { state = s }
            say(sharing ? "已暂停共享" : "已恢复共享")
        } catch {
            say("操作失败")
        }
    }

    func pair(code: String) async {
        let c = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard !c.isEmpty else { say("输入对方的配对码"); return }
        do {
            let env = try await api.pair(code: c)
            if env.ok, let s = env.state {
                state = s
                say("配上了")
            } else {
                say(env.error ?? "配对失败")
            }
        } catch {
            say("配对失败")
        }
    }

    func unpair() async {
        if let env = try? await api.unpair(), env.ok, let s = env.state {
            state = s
            say("已解除配对")
        }
    }

    func sendMessage(_ text: String) async {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        if let env = try? await api.message(t), env.ok == false {
            say(env.error ?? "没发出去")
        }
        await refresh(force: true)
    }

    func sendVoice(_ base64: String, dur: Int) async {
        guard !base64.isEmpty else { say("录音是空的"); return }
        if let env = try? await api.voice(base64, dur: dur), env.ok == false {
            say(env.error ?? "语音没发出去")
        }
        await refresh(force: true)
    }

    // MARK: - 照片 / 视频（1.6.0）

    func sendImage(_ image: UIImage, caption: String = "") async {
        guard let jpeg = MediaPrep.jpeg(image, maxEdge: 1600, quality: 0.85) else {
            say("这张图处理不了"); return
        }
        busy = true
        defer { busy = false }
        do {
            let (url, _) = try await api.upload(jpeg, mime: "image/jpeg")
            if let env = try? await api.media(kind: "image", url: url, w: Int(image.size.width), h: Int(image.size.height), dur: nil, text: caption), env.ok == false {
                say(env.error ?? "图片没发出去")
            }
        } catch {
            say("图片没发出去，检查一下网络")
        }
        await refresh(force: true)
    }

    func sendVideo(url: URL) async {
        guard let data = try? Data(contentsOf: url) else { say("读不到这个视频"); return }
        guard data.count <= 60 * 1024 * 1024 else { say("视频太大了，选 60MB 以内的"); return }
        busy = true
        defer { busy = false }
        do {
            let (remote, _) = try await api.upload(data, mime: "video/mp4")
            let meta = MediaPrep.videoMeta(url)
            if let env = try? await api.media(kind: "video", url: remote, w: meta.0, h: meta.1, dur: meta.2, text: ""), env.ok == false {
                say(env.error ?? "视频没发出去")
            }
        } catch {
            say("视频没发出去，检查一下网络")
        }
        await refresh(force: true)
    }

    // MARK: - 语音通话 / 视频通话（1.6.0）

    /// nil 表示没在通话；"audio" / "video"
    @Published var callKind: String?
    @Published var callRole: String?      // caller / callee
    @Published var callStatus = ""
    @Published var callIncoming: String?  // 来电中的类型
    @Published var callSeconds = 0
    @Published var callMuted = false
    @Published var callCamOn = true

    private var callTimer: Task<Void, Never>?
    private var callRingTimer: Task<Void, Never>?
    private var pendingOffer: String?

    var partnerName: String { state?.partner?.name ?? "对方" }

    private func callIsVideo(_ kind: String?) -> Bool { kind == "video" }

    func startCall(_ kind: String) {
        guard state?.partner != nil else { say("还没有配对的人"); return }
        guard callKind == nil else { return }
        callKind = kind
        callRole = "caller"
        callStatus = "正在呼叫…"
        callSeconds = 0
        callMuted = false
        callCamOn = callIsVideo(kind)
        bindCall()
        CallManager.shared.startCaller(video: callIsVideo(kind))
        Task { _ = try? await api.rtc(kind: "ring", data: ["call": kind]) }
        // 45 秒没人接就自动收起
        callRingTimer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 45_000_000_000)
            guard let self = self, self.callKind != nil, self.callSeconds == 0 else { return }
            await MainActor.run {
                self.say("对方没接")
                self.endCall(notify: true)
            }
        }
    }

    func acceptCall() {
        guard let kind = callIncoming, let sdp = pendingOffer else {
            callIncoming = nil
            return
        }
        callIncoming = nil
        callKind = kind
        callRole = "callee"
        callStatus = "正在接通…"
        callSeconds = 0
        callMuted = false
        callCamOn = callIsVideo(kind)
        bindCall()
        CallManager.shared.startCallee(video: callIsVideo(kind), offerSdp: sdp)
        Task { _ = try? await api.rtc(kind: "accept", data: ["call": kind]) }
    }

    func rejectCall() {
        let kind = callIncoming
        callIncoming = nil
        pendingOffer = nil
        if let k = kind {
            Task { _ = try? await api.rtc(kind: "reject", data: ["call": k]) }
        }
    }

    func endCall(notify: Bool) {
        let kind = callKind
        callTimer?.cancel(); callTimer = nil
        callRingTimer?.cancel(); callRingTimer = nil
        CallManager.shared.release()
        callKind = nil
        callRole = nil
        callStatus = ""
        callSeconds = 0
        pendingOffer = nil
        if notify, let k = kind {
            Task { _ = try? await api.rtc(kind: "bye", data: ["call": k]) }
        }
    }

    func toggleCallMute() {
        callMuted.toggle()
        CallManager.shared.setMute(callMuted)
    }

    func toggleCallCam() {
        callCamOn.toggle()
        CallManager.shared.setCamOn(callCamOn)
    }

    private func bindCall() {
        CallManager.shared.onLocalSdp = { [weak self] sdp in
            guard let self = self else { return }
            Task { @MainActor in
                guard let kind = self.callKind else { return }
                _ = try? await self.api.rtc(
                    kind: self.callRole == "caller" ? "offer" : "answer",
                    data: ["call": kind, "sdp": sdp]
                )
            }
        }
        CallManager.shared.onIce = { [weak self] c in
            guard let self = self else { return }
            Task { @MainActor in
                guard let kind = self.callKind else { return }
                var d = c
                d["call"] = kind
                _ = try? await self.api.rtc(kind: "ice", data: d)
            }
        }
        CallManager.shared.onState = { [weak self] text in
            guard let self = self else { return }
            Task { @MainActor in
                self.callStatus = text
                if text == "已接通" && self.callSeconds == 0 {
                    self.startCallClock()
                }
            }
        }
    }

    private func startCallClock() {
        callTimer?.cancel()
        callTimer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self = self, self.callKind != nil else { return }
                self.callSeconds += 1
            }
        }
    }

    /// 处理服务器推来的 rtc 事件
    func handleRtc(_ raw: String) {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let kind = (obj["kind"] as? String) ?? ""
        let d = (obj["data"] as? [String: Any]) ?? [:]
        let call = (d["call"] as? String) ?? ""

        switch kind {
        case "ring":
            guard call == "audio" || call == "video" else { return }
            guard callKind == nil else {
                Task { _ = try? await api.rtc(kind: "reject", data: ["call": call]) }
                return
            }
            callIncoming = call
            pendingOffer = nil

        case "accept":
            callStatus = "对方接了，正在接通…"
            callRingTimer?.cancel()

        case "reject":
            if callKind != nil {
                say("对方拒接了")
                endCall(notify: false)
            }

        case "offer":
            guard let sdp = d["sdp"] as? String else { return }
            if callIncoming != nil {
                pendingOffer = sdp
            } else if callKind != nil, callRole == "callee" {
                // 先收到 offer 再点接听的情况
                pendingOffer = sdp
                acceptCall()
            }

        case "answer":
            if let sdp = d["sdp"] as? String { CallManager.shared.addRemoteAnswer(sdp) }

        case "ice":
            var c: [String: Any] = [:]
            if let cand = d["candidate"] {
                if let s = cand as? String { c["candidate"] = s }
                else if let o = cand as? [String: Any] { c = o }
            }
            if c["candidate"] != nil { CallManager.shared.addIce(c) }

        case "bye":
            if callKind != nil {
                say("对方挂断了")
                endCall(notify: false)
            } else {
                callIncoming = nil
                pendingOffer = nil
            }

        default:
            break
        }
    }

    func sos() async {        if let env = try? await api.sos() {
            say(env.ok ? "已发出，对方会收到提醒" : (env.error ?? "发送失败"))
        }
    }

    func addPlace(name: String) async {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { say("给地点起个名字"); return }
        guard let loc = state?.myLocation else { say("还没有定位"); return }
        if let env = try? await api.place(name: n, lat: loc.lat, lng: loc.lng, radius: 200), env.ok, let s = env.state {
            state = s
            say("加好了，进出会告诉对方")
        } else {
            say("添加失败")
        }
    }

    func deletePlace(_ id: String) async {
        if let env = try? await api.deletePlace(id: id), env.ok, let s = env.state { state = s }
    }

    func demoPartner() async {
        if let env = try? await api.demoPartner(), env.ok, let s = env.state {
            state = s
            say("演示搭档已生成")
        }
    }

    // MARK: - 生理期

    private struct PeriodEnvelope: Decodable {
        let ok: Bool
        let error: String?
        let period: PeriodView?
    }

    private struct WalletEnvelope: Decodable {
        let ok: Bool
        let error: String?
        let wallet: WalletView?
    }

    private func periodPost(_ path: String, _ body: [String: Any], okText: String?) async {
        do {
            let data = try await api.postData(path, body: body)
            let env = try JSONDecoder().decode(PeriodEnvelope.self, from: data)
            if let p = env.period { state?.period = p }
            if !env.ok { say(env.error ?? "没成功") }
            else if let t = okText { say(t) }
        } catch {
            say("没成功，检查一下网络")
        }
    }

    private func walletPost(_ path: String, _ body: [String: Any], okText: String?) async {
        do {
            let data = try await api.postData(path, body: body)
            let env = try JSONDecoder().decode(WalletEnvelope.self, from: data)
            if let w = env.wallet { state?.wallet = w }
            if !env.ok { say(env.error ?? "没成功") }
            else if let t = okText { say(t) }
        } catch {
            say("没成功，检查一下网络")
        }
    }

    func addPeriod(start: String, end: String, flow: String, note: String) async {
        guard start.count == 10 else { say("日期写成 2026-12-13 这样"); return }
        var body: [String: Any] = ["start": start, "flow": flow, "note": note]
        if !end.isEmpty { body["end"] = end }
        await periodPost("/api/period", body, okText: "记好了")
    }

    func deletePeriod(id: String) async {
        await periodPost("/api/period/delete", ["id": id], okText: "已删除")
    }

    func savePeriodCfg(cycle: Int, period: Int, share: Bool) async {
        await periodPost("/api/period/cfg", ["cycle": cycle, "period": period, "share": share], okText: "设置已保存")
    }

    // MARK: - 一起存钱

    func saveGoal(name: String, target: Double) async {
        var body: [String: Any] = ["target": target]
        if !name.isEmpty { body["name"] = name }
        await walletPost("/api/wallet/goal", body, okText: "目标已保存")
    }

    func addTx(amount: Double, note: String) async {
        guard amount != 0 else { say("填个金额吧"); return }
        await walletPost("/api/wallet/tx", ["amount": amount, "note": note], okText: "已记账")
    }

    func deleteTx(id: String) async {
        await walletPost("/api/wallet/tx/delete", ["id": id], okText: "已删除")
    }
}
