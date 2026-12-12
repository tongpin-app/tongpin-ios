import AVFoundation
import Foundation
import UIKit
import WebRTC

/// iOS 原生的音视频通话引擎（WebRTC 点对点，服务器只转信令）
/// 依赖：XcodeGen 里已挂 stasel/WebRTC 这个 Swift Package
final class CallManager: NSObject {
    static let shared = CallManager()

    private var factory: RTCPeerConnectionFactory?
    private var pc: RTCPeerConnection?
    private var audioTrack: RTCAudioTrack?
    private var videoTrack: RTCVideoTrack?
    private var capturer: RTCCameraVideoCapturer?
    private var localView: RTCMTLVideoView?
    private(set) var remoteView: RTCMTLVideoView?
    private(set) var isVideo = false

    /// 回调都在主线程
    var onLocalSdp: ((String) -> Void)?
    var onIce: (([String: Any]) -> Void)?
    var onRemoteSdp: ((String) -> Void)?
    var onState: ((String) -> Void)?
    var onRemoteVideo: ((RTCVideoTrack?) -> Void)?

    private override init() {
        super.init()
        RTCInitializeSSL()
        factory = RTCPeerConnectionFactory(
            encoderFactory: RTCDefaultVideoEncoderFactory(),
            decoderFactory: RTCDefaultVideoDecoderFactory()
        )
    }

    // MARK: - 建连

    private func makePC(video: Bool) {
        release()
        isVideo = video
        guard let factory = factory else { return }
        let cfg = RTCConfiguration()
        cfg.sdpSemantics = .unifiedPlan
        cfg.iceServers = [RTCIceServer(urlStrings: ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"])]
        cfg.bundlePolicy = .maxBundle
        cfg.rtcpMuxPolicy = .require
        let cons = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        pc = factory.peerConnection(with: cfg, constraints: cons, delegate: self)
        guard let pc = pc else { return }

        // 音频
        let aSrc = factory.audioSource(with: cons)
        let aTrack = factory.audioTrack(with: aSrc, trackId: "tp-audio0")
        pc.add(aTrack, streamIds: ["tp-stream"])
        audioTrack = aTrack
        RTCSetMinDebugLogLevel(RTCLoggingSeverity.error)

        // 视频
        if video {
            let vSrc = factory.videoSource()
            let cap = RTCCameraVideoCapturer(delegate: vSrc)
            let vTrack = factory.videoTrack(with: vSrc, trackId: "tp-video0")
            pc.add(vTrack, streamIds: ["tp-stream"])
            videoTrack = vTrack
            capturer = cap
            let lv = RTCMTLVideoView(frame: .zero)
            lv.videoContentMode = .scaleAspectFill
            lv.transform = CGAffineTransform(scaleX: -1, y: 1) // 前置自拍镜像
            localView = lv
            vTrack.add(lv)
            startCapture(cap)
        }
        let rv = RTCMTLVideoView(frame: .zero)
        rv.videoContentMode = .scaleAspectFill
        remoteView = rv

        let sess = AVAudioSession.sharedInstance()
        try? sess.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
        try? sess.setActive(true)
    }

    private func startCapture(_ cap: RTCCameraVideoCapturer) {
        let devices = RTCCameraVideoCapturer.captureDevices()
        guard let dev = devices.first(where: { $0.position == .front }) ?? devices.first else { return }
        let formats = RTCCameraVideoCapturer.supportedFormats(for: dev)
        // 挑一个接近 720p 的格式
        let pick = formats.min { a, b in
            let da = abs(CMVideoFormatDescriptionGetDimensions(a.formatDescription).width - 1280)
            let db = abs(CMVideoFormatDescriptionGetDimensions(b.formatDescription).width - 1280)
            return da < db
        } ?? formats.first
        guard let fmt = pick else { return }
        let fps = min(30, Int(fmt.videoSupportedFrameRateRanges.first?.maxFrameRate ?? 30))
        cap.startCapture(with: dev, format: fmt, fps: fps) { _ in }
    }

    func localPreview() -> UIView? { localView }
    func remotePreview() -> UIView? { remoteView }

    // MARK: - 主叫 / 被叫

    func startCaller(video: Bool) {
        makePC(video: video)
        guard let pc = pc else { return }
        let cons = RTCMediaConstraints(
            mandatoryConstraints: [
                "OfferToReceiveAudio": "true",
                "OfferToReceiveVideo": video ? "true" : "false"
            ],
            optionalConstraints: nil
        )
        pc.offer(for: cons) { [weak self] sdp, err in
            guard let self = self, let sdp = sdp, err == nil else { return }
            pc.setLocalDescription(sdp) { _ in
                DispatchQueue.main.async { self.onLocalSdp?(sdp.sdp) }
            }
        }
    }

    func startCallee(video: Bool, offerSdp: String, ice: [[String: Any]] = []) {
        makePC(video: video)
        guard let pc = pc else { return }
        let remote = RTCSessionDescription(type: .offer, sdp: offerSdp)
        pc.setRemoteDescription(remote) { [weak self] err in
            guard let self = self, err == nil else { return }
            for c in ice { self.addIce(c) }
            let cons = RTCMediaConstraints(
                mandatoryConstraints: [
                    "OfferToReceiveAudio": "true",
                    "OfferToReceiveVideo": video ? "true" : "false"
                ],
                optionalConstraints: nil
            )
            pc.answer(for: cons) { sdp, err in
                guard let sdp = sdp, err == nil else { return }
                pc.setLocalDescription(sdp) { _ in
                    DispatchQueue.main.async { self.onLocalSdp?(sdp.sdp) }
                }
            }
        }
    }

    func addRemoteAnswer(_ sdp: String) {
        guard let pc = pc else { return }
        pc.setRemoteDescription(RTCSessionDescription(type: .answer, sdp: sdp)) { _ in }
    }

    func addIce(_ c: [String: Any]) {
        guard let pc = pc,
              let cand = c["candidate"] as? String else { return }
        let line = (c["sdpMLineIndex"] as? NSNumber)?.int32Value ?? 0
        let mid = (c["sdpMid"] as? String) ?? "0"
        pc.add(RTCIceCandidate(sdp: cand, sdpMLineIndex: line, sdpMid: mid))
    }

    func setMute(_ on: Bool) { audioTrack?.isEnabled = !on }

    func setCamOn(_ on: Bool) {
        videoTrack?.isEnabled = on
        guard let cap = capturer, let dev = RTCCameraVideoCapturer.captureDevices().first(where: { $0.position == .front }) ?? RTCCameraVideoCapturer.captureDevices().first else { return }
        if on {
            if let fmt = RTCCameraVideoCapturer.supportedFormats(for: dev).min(by: {
                abs(CMVideoFormatDescriptionGetDimensions($0.formatDescription).width - 1280)
                    < abs(CMVideoFormatDescriptionGetDimensions($1.formatDescription).width - 1280)
            }) {
                cap.startCapture(with: dev, format: fmt, fps: 30) { _ in }
            }
        } else {
            cap.stopCapture { _ in }
        }
    }

    func release() {
        capturer?.stopCapture { _ in }
        capturer = nil
        if let lv = localView { videoTrack?.remove(lv) }
        if let rv = remoteView { videoTrack?.remove(rv) }
        videoTrack = nil
        audioTrack = nil
        pc?.close()
        pc = nil
        localView = nil
        remoteView?.removeFromSuperview()
        remoteView = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isVideo = false
    }
}

// MARK: - PeerConnection 回调

extension CallManager: RTCPeerConnectionDelegate {
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {
        guard let track = stream.videoTracks.first else { return }
        if let rv = remoteView { track.add(rv) }
        DispatchQueue.main.async { self.onRemoteVideo?(track) }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {
        DispatchQueue.main.async { self.onRemoteVideo?(nil) }
    }

    func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {
        let text: String
        switch newState {
        case .connected, .completed: text = "已接通"
        case .disconnected: text = "信号不太好…"
        case .failed: text = "连接失败，换个网络再试"
        case .closed: text = "已挂断"
        default: text = "正在连接…"
        }
        DispatchQueue.main.async { self.onState?(text) }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        let body: [String: Any] = [
            "candidate": candidate.sdp,
            "sdpMid": candidate.sdpMid ?? "0",
            "sdpMLineIndex": Int(candidate.sdpMLineIndex)
        ]
        DispatchQueue.main.async { self.onIce?(body) }
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {}

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {}
}
