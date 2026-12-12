import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// 录音 + 播放的小工具，iOS 端发语音用它
final class VoiceIO: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published var recording = false
    @Published var playingId: String?
    @Published var denied = false

    private var recorder: AVAudioRecorder?
    private var player: AVPlayer?
    private var fileURL: URL?
    private var startedAt = Date()
    private var pendingStart = false

    /// 按住开始；没授权会弹系统授权，拿到权限后自动开始
    func start() {
        if recording || pendingStart { return }
        let session = AVAudioSession.sharedInstance()
        switch session.recordPermission {
        case .granted:
            begin()
        case .denied:
            denied = true
            recording = false
        default:
            pendingStart = true
            session.requestRecordPermission { [weak self] ok in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if ok, self.pendingStart { self.begin() }
                    else { self.denied = true }
                    self.pendingStart = false
                }
            }
        }
    }

    private func begin() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try AVAudioSession.sharedInstance().setActive(true)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("tp_voice_\(Int(Date().timeIntervalSince1970)).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.delegate = self
            r.record(forDuration: 20)
            recorder = r
            fileURL = url
            startedAt = Date()
            recording = true
        } catch {
            recording = false
        }
    }

    /// 松手停止，返回（base64、秒数）；太短返回 nil
    func stop() -> (String, Int)? {
        guard let r = recorder else { return nil }
        recorder = nil
        recording = false
        let sec = max(1, Int(Date().timeIntervalSince(startedAt).rounded()))
        r.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        guard let url = fileURL else { return nil }
        fileURL = nil
        defer { try? FileManager.default.removeItem(at: url) }
        guard let data = try? Data(contentsOf: url), data.count > 800 else { return nil }
        return (data.base64EncodedString(), min(sec, 600))
    }

    func play(id: String, url: String, base: String) {
        if playingId == id {
            player?.pause()
            playingId = nil
            return
        }
        let full = url.hasPrefix("http") ? url : base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + url
        guard let u = URL(string: full) else { return }
        player?.pause()
        let p = AVPlayer(url: u)
        p.play()
        player = p
        playingId = id
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: p.currentItem,
            queue: .main
        ) { [weak self] _ in
            self?.playingId = nil
        }
    }
}

private let chatEmojis = [
    "😀", "😄", "😊", "🥰", "😍", "😘", "🤗", "😙", "😜", "🤪", "😎", "🥳", "🤔", "🙃", "😴", "😭",
    "😢", "🥺", "😤", "😡", "🤯", "😱", "🤍", "💔", "❤️", "🧡", "💛", "💚", "💙", "💜", "🐶", "🐱",
    "🐰", "🦊", "🐻", "🌸", "🌙", "☀️", "🍚", "🍜", "🧋", "🍰", "🎁", "✨", "👍", "👏", "🙏", "💪",
    "🫶", "🫂", "🌹"
]

private func voiceLabel(_ m: MessageItem) -> String {
    guard let d = m.dur, d > 0 else { return "语音" }
    return "\(d / 60):" + String(format: "%02d", d % 60)
}

struct ChatScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var text = ""
    @State private var showEmoji = false
    @StateObject private var voice = VoiceIO()
    @State private var picked: [PhotosPickerItem] = []
    @State private var viewing: String?
    @State private var uploading = false

    private func full(_ path: String?) -> URL? {
        guard let p = path else { return nil }
        if p.hasPrefix("http") { return URL(string: p) }
        return URL(string: model.server.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + p)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if model.state?.partner == nil {
                    Spacer()
                    Text("还没有配对的人\n去「我的」输入对方的配对码")
                        .multilineTextAlignment(.center)
                        .font(.system(size: 13))
                        .foregroundColor(Color(red: 0.69, green: 0.655, blue: 0.588))
                    Spacer()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(model.state?.messages ?? []) { m in
                                    bubble(m)
                                        .id(m.id)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                        .onChange(of: (model.state?.messages.count ?? 0)) { _ in
                            if let last = model.state?.messages.last {
                                withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                            }
                        }
                    }
                }

                if showEmoji {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 2) {
                            ForEach(chatEmojis, id: \.self) { e in
                                Button {
                                    text = String((text + e).prefix(500))
                                } label: {
                                    Text(e).font(.system(size: 22)).padding(4)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                    .padding(.horizontal, 16)
                }

                composer
            }
            .background(Color.paper.ignoresSafeArea())
            .navigationTitle("悄悄话")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        model.startCall("audio")
                    } label: {
                        Text("📞").font(.system(size: 18))
                    }
                    Button {
                        model.startCall("video")
                    } label: {
                        Text("📹").font(.system(size: 18))
                    }
                }
            }
            .overlay(alignment: .top) {
                if model.callIncoming != nil && model.callKind == nil {
                    IncomingCallBar(model: model)
                }
            }
            .overlay {
                if model.callKind != nil {
                    CallOverlay(model: model)
                }
            }
            .fullScreenCover(item: Binding(
                get: { viewing.map { IdentifiedURL(url: $0) } },
                set: { if $0 == nil { viewing = nil } }
            )) { item in
                ZStack {
                    Color.black.ignoresSafeArea()
                    AsyncImage(url: URL(string: item.url)) { img in
                        img.image?.resizable().scaledToFit()
                    }
                    Button {
                        viewing = nil
                    } label: {
                        Text("关闭")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 18)
                            .frame(height: 38)
                            .background(Capsule().fill(Color.white.opacity(0.2)))
                            .foregroundColor(.white)
                    }
                    .padding(.bottom, 30)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
        }
    }

    // MARK: - 气泡

    @ViewBuilder
    private func bubble(_ m: MessageItem) -> some View {
        let mine = m.from == model.state?.me.id
        HStack {
            if mine { Spacer(minLength: 40) }
            VStack(alignment: mine ? .trailing : .leading, spacing: 3) {
                switch m.kind ?? "text" {
                case "voice":
                    Button {
                        if let u = m.url { voice.play(id: m.id, url: u, base: model.server) }
                    } label: {
                        HStack(spacing: 6) {
                            Text(voice.playingId == m.id ? "⏸" : "▶").font(.system(size: 13))
                            Text("▁▃▅▇▅▃▁").font(.system(size: 12)).opacity(0.75)
                            Text(voiceLabel(m)).font(.system(size: 11)).opacity(0.85)
                        }
                        .foregroundColor(mine ? .white : .ink)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(mine ? Color.coral : Color.white))
                    }

                case "image":
                    Button {
                        if let u = full(m.url) { viewing = u.absoluteString }
                    } label: {
                        AsyncImage(url: full(m.url)) { phase in
                            switch phase {
                            case .success(let img):
                                img.resizable().scaledToFill()
                            default:
                                ZStack {
                                    Color.lineC.opacity(0.35)
                                    Text("加载中…").font(.system(size: 11)).foregroundColor(.muted)
                                }
                            }
                        }
                        .frame(width: 220, height: 220)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                case "video":
                    if let u = full(m.url) {
                        MessageVideo(url: u)
                    }

                default:
                    Text(m.text)
                        .font(.system(size: 15))
                        .foregroundColor(mine ? .white : .ink)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(mine ? Color.coral : Color.white))
                }
                if !m.text.isEmpty && (m.kind == "image" || m.kind == "video") {
                    Text(m.text).font(.system(size: 14)).foregroundColor(.ink)
                }
                Text(m.ts.hhmm).font(.system(size: 10)).foregroundColor(.muted)
            }
            if !mine { Spacer(minLength: 40) }
        }
    }

    // MARK: - 输入栏

    private var composer: some View {
        HStack(spacing: 8) {
            Button {
                showEmoji.toggle()
            } label: {
                Text("🙂").font(.system(size: 20)).frame(width: 40, height: 46)
            }

            PhotosPicker(
                selection: $picked,
                maxSelectionCount: 9,
                matching: .any(of: [.images, .videos]),
                photoLibrary: .shared()
            ) {
                Text(uploading ? "⏳" : "＋")
                    .font(.system(size: 22))
                    .frame(width: 40, height: 46)
                    .foregroundColor(.ink)
            }
            .onChange(of: picked) { items in
                guard !items.isEmpty else { return }
                uploadPicked(items)
            }

            TextField(voice.recording ? "松手发送…" : "说句话…", text: $text)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.lineC, lineWidth: 1))

            // 按住说话
            Text(voice.recording ? "●" : "🎤")
                .font(.system(size: 19))
                .foregroundColor(voice.recording ? .coral : .ink)
                .frame(width: 40, height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(voice.recording ? Color.coral.opacity(0.14) : Color.white)
                )
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.lineC, lineWidth: 1))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            if !voice.recording { voice.start() }
                        }
                        .onEnded { _ in
                            guard let r = voice.stop() else {
                                model.say("太短了，按住多说一会儿")
                                return
                            }
                            Task { await model.sendVoice(r.0, dur: r.1) }
                        }
                )

            Button {
                let t = text
                text = ""
                showEmoji = false
                Task { await model.sendMessage(t) }
            } label: {
                Text("发送")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 46)
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.coral))
            .foregroundColor(.white)
            .disabled(model.state?.partner == nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func uploadPicked(_ items: [PhotosPickerItem]) {
        Task { @MainActor in
            uploading = true
            for item in items {
                if item.supportedContentTypes.contains(where: { $0.conforms(to: .image) }) {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        await model.sendImage(img)
                    }
                } else if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                    if let v = try? await item.loadTransferable(type: PickedVideo.self) {
                        await model.sendVideo(url: v.url)
                    }
                }
            }
            uploading = false
            picked = []
        }
    }
}

struct IdentifiedURL: Identifiable {
    let url: String
    var id: String { url }
}
