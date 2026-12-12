import AVKit
import SwiftUI

private func callClock(_ sec: Int) -> String {
    String(format: "%02d:%02d", sec / 60, sec % 60)
}

/// 全屏通话界面：视频铺满 + 本地小窗；语音只显示头像和计时
struct CallOverlay: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ZStack {
            if model.callKind == "video" {
                RtcView(remote: true)
                    .ignoresSafeArea()
                    .background(Color.ink)
            } else {
                LinearGradient(
                    colors: [Color(red: 0.16, green: 0.17, blue: 0.21), Color.ink],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }

            VStack {
                VStack(spacing: 6) {
                    Text(model.partnerName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                    Text(model.callSeconds > 0 ? callClock(model.callSeconds) : model.callStatus)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.75))
                }
                .padding(.top, 60)

                Spacer()

                if model.callKind == "video" {
                    HStack {
                        Spacer()
                        RtcView(remote: false)
                            .frame(width: 104, height: 140)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.white.opacity(0.25), lineWidth: 1)
                            )
                            .opacity(model.callCamOn ? 1 : 0.25)
                            .padding(.trailing, 16)
                    }
                }

                HStack(spacing: 26) {
                    callBtn(model.callMuted ? "🔇" : "🔈", on: model.callMuted) {
                        model.toggleCallMute()
                    }
                    if model.callKind == "video" {
                        callBtn(model.callCamOn ? "📷" : "🚫", on: !model.callCamOn) {
                            model.toggleCallCam()
                        }
                    }
                    callBtn("📵", danger: true) {
                        model.endCall(notify: true)
                    }
                }
                .padding(.bottom, 46)
            }
        }
    }

    @ViewBuilder
    private func callBtn(_ text: String, on: Bool = false, danger: Bool = false, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(text)
                .font(.system(size: 22))
                .frame(width: 58, height: 58)
                .background(
                    Circle().fill(danger ? Color(red: 0.86, green: 0.26, blue: 0.24) : Color.white.opacity(on ? 0.34 : 0.18))
                )
        }
        .buttonStyle(.plain)
    }
}

/// 来电横幅
struct IncomingCallBar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            Text(model.callIncoming == "video" ? "📹" : "📞")
                .font(.system(size: 22))
            VStack(alignment: .leading, spacing: 2) {
                Text(model.partnerName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Text(model.callIncoming == "video" ? "邀请你视频通话" : "给你打语音")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.8))
            }
            Spacer()
            Button {
                model.rejectCall()
            } label: {
                Text("拒绝")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(Capsule().fill(Color.white.opacity(0.16)))
                    .foregroundColor(.white)
            }
            .buttonStyle(.plain)

            Button {
                model.acceptCall()
            } label: {
                Text("接听")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(Color(red: 0.24, green: 0.68, blue: 0.42)))
                    .foregroundColor(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.ink.opacity(0.94))
                .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
        )
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }
}

/// 聊天里的视频消息
struct MessageVideo: View {
    let url: URL

    var body: some View {
        VideoPlayer(player: AVPlayer(url: url))
            .frame(width: 220, height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
