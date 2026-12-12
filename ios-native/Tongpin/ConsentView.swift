import SwiftUI

/// 首次启动的单独同意页。位置属敏感个人信息：单独告知、单独勾选，不默认勾选。
struct ConsentView: View {
    @AppStorage("consent_v1") private var consentAt: Double = 0
    @State private var checked = false

    private let items: [(String, String)] = [
        ("会收集什么", "精确位置（共享时每 10 秒一次）、电量、昵称与密码、你们之间的消息与报备、最近 26 小时的轨迹。"),
        ("用来做什么", "只用来让对方看到你在哪、相距多远、是否到家，以及收发消息和求助。"),
        ("不会做什么", "不卖给第三方、不做广告画像、不接统计 SDK、不读通讯录相册，也不支持任何单方面追踪。"),
        ("存在哪里", "存在你自己（或你们）部署的服务器上，不在我们手里。注销账号即全部删除。"),
        ("后台定位", "锁屏后继续共享需要「始终允许」，可随时在系统设置里收回。")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text("同").foregroundColor(.coral)
                    Text("频").foregroundColor(.ink)
                }
                .font(.system(size: 26, weight: .heavy))
                .padding(.top, 26)

                Text("开始之前，先看这一页")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(.ink)
                    .padding(.top, 18)

                Text("同频会处理你的精确位置，属于敏感个人信息。只在你们两个人各自同意的前提下共享，你随时可以关掉。")
                    .font(.system(size: 13))
                    .foregroundColor(.muted)
                    .lineSpacing(5)
                    .padding(.top, 8)

                ForEach(items.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(items[i].0)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.coral)
                        Text(items[i].1)
                            .font(.system(size: 12.5))
                            .foregroundColor(Color(red: 0.36, green: 0.34, blue: 0.30))
                            .lineSpacing(4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 13).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.line, lineWidth: 1))
                    .padding(.top, 9)
                }

                Text("完整条款见服务器上的 /privacy.html 与 /terms.html。")
                    .font(.system(size: 11.5))
                    .foregroundColor(.muted)
                    .padding(.top, 10)

                Button {
                    checked.toggle()
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: checked ? "checkmark.square.fill" : "square")
                            .foregroundColor(checked ? .coral : .muted)
                            .font(.system(size: 18))
                        Text("我已阅读并同意《隐私政策》和《用户协议》，同意在上述范围内处理我的位置信息")
                            .font(.system(size: 12.5))
                            .foregroundColor(Color(red: 0.33, green: 0.31, blue: 0.29))
                            .multilineTextAlignment(.leading)
                            .lineSpacing(3)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.957, green: 0.937, blue: 0.898)))
                }
                .buttonStyle(.plain)
                .padding(.top, 16)

                Button {
                    consentAt = Date().timeIntervalSince1970
                } label: {
                    Text("同意并继续")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(RoundedRectangle(cornerRadius: 13).fill(checked ? Color.coral : Color.coral.opacity(0.4)))
                }
                .disabled(!checked)
                .padding(.top, 14)

                Text("位置共享必须建立在双方明确同意的基础上，所以没有「跳过」这一项。")
                    .font(.system(size: 11.5))
                    .foregroundColor(.muted)
                    .padding(.top, 10)
                    .padding(.bottom, 30)
            }
            .padding(.horizontal, 22)
        }
        .background(Color.paper.ignoresSafeArea())
    }
}
