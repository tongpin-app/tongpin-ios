import AVFoundation
import CoreTransferable
import SwiftUI
import UIKit

/// 图片压缩 / 视频元信息
enum MediaPrep {
    /// 长边压到 maxEdge 以内，返回 JPEG
    static func jpeg(_ image: UIImage, maxEdge: CGFloat = 1600, quality: CGFloat = 0.85) -> Data? {
        let w = image.size.width
        let h = image.size.height
        guard w > 0, h > 0 else { return nil }
        let scale = min(1, maxEdge / max(w, h))
        if scale >= 1, let d = image.jpegData(compressionQuality: quality), d.count < 500 * 1024 {
            return d
        }
        let size = CGSize(width: (w * scale).rounded(), height: (h * scale).rounded())
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return small.jpegData(compressionQuality: quality)
    }

    /// 视频宽高和秒数
    static func videoMeta(_ url: URL) -> (Int, Int, Int) {
        let asset = AVURLAsset(url: url)
        var w = 0, h = 0
        if let track = asset.tracks(withMediaType: .video).first {
            let s = track.naturalSize.applying(track.preferredTransform)
            w = Int(abs(s.width))
            h = Int(abs(s.height))
        }
        let dur = Int(CMTimeGetSeconds(asset.duration).rounded())
        return (w, h, max(0, dur))
    }
}

/// PhotosPicker 拿到的视频先落成临时文件，方便上传
struct PickedVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            let dst = FileManager.default.temporaryDirectory
                .appendingPathComponent("tp_video_\(Int(Date().timeIntervalSince1970)).mp4")
            try? FileManager.default.removeItem(at: dst)
            try FileManager.default.copyItem(at: received.file, to: dst)
            return PickedVideo(url: dst)
        }
    }
}

/// WebRTC 的远端 / 本地画面
struct RtcView: UIViewRepresentable {
    let remote: Bool

    func makeUIView(context: Context) -> UIView {
        if remote, let v = CallManager.shared.remotePreview() {
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            return v
        }
        if !remote, let v = CallManager.shared.localPreview() {
            return v
        }
        return UIView()
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
