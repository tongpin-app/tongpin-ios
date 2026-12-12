import SwiftUI
import UIKit

// MARK: - 报备

struct LogScreen: View {
    @EnvironmentObject var model: AppModel

    private struct Group: Identifiable {
        let id: String
        let items: [EventItem]
    }

    private var groups: [Group] {
        let events = Array((model.state?.events ?? []).reversed())
        var order: [String] = []
        var map: [String: [EventItem]] = [:]
        for e in events {
            let day = dayLabel(e.ts)
            if map[day] == nil { order.append(day); map[day] = [] }
            map[day]?.append(e)
        }
        return order.map { Group(id: $0, items: map[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            List {
                if groups.isEmpty {
                    Text("还没有动态。设置地点后，进出会自动记录。")
                        .font(.system(size: 13))
                        .foregroundColor(.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .listRowBackground(Color.clear)
                        .padding(.top, 40)
                }
                ForEach(groups) { g in
                    Section(g.id) {
                        ForEach(g.items) { e in
                            HStack(alignment: .top, spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(color(for: e.type).opacity(0.14))
                                        .frame(width: 30, height: 30)
                                    Text(symbol(for: e.type))
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(color(for: e.type))
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.text)
                                        .font(.system(size: 14))
                                        .foregroundColor(.ink)
                                    Text("\((model.state?.me.id == e.userId) ? "我" : "对方") · \(e.ts.hhmm)")
                                        .font(.system(size: 11))
                                        .foregroundColor(.muted)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("报备")
            .refreshable { await model.refresh(force: true) }
        }
    }

    private func symbol(for type: String) -> String {
        switch type {
        case "arrive": return "到"
        case "leave": return "离"
        case "sos": return "急"
        case "pair": return "配"
        default: return "记"
        }
    }

    private func color(for type: String) -> Color {
        switch type {
        case "arrive": return Color(red: 0.153, green: 0.682, blue: 0.376)
        case "leave": return Color(red: 0.949, green: 0.6, blue: 0.29)
        case "sos": return .coral
        default: return .muted
        }
    }

    private func dayLabel(_ ts: Int64) -> String {
        let d = Date(timeIntervalSince1970: Double(ts) / 1000)
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        if Calendar.current.isDateInToday(d) { return "今天" }
        if Calendar.current.isDateInYesterday(d) { return "昨天" }
        f.dateFormat = "M 月 d 日"
        return f.string(from: d)
    }
}

// MARK: - 消息
// 聊天页在 ChatScreen.swift（表情 + 语音 + 播放），这里只留个指针，避免重复定义。

// MARK: - 我的

struct MeScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var code = ""
    @State private var placeName = ""
    @State private var server = ""
    @State private var confirmErase = false

    var body: some View {
        NavigationStack {
            List {
                if let st = model.state {
                    Section {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle().fill(Color.coral.opacity(0.12)).frame(width: 48, height: 48)
                                Text(String(st.me.name.prefix(1)))
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(.coral)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(st.me.name).font(.system(size: 16, weight: .semibold))
                                Text(st.partner.map { "已和 \($0.name) 配对" } ?? "还没有配对的人")
                                    .font(.system(size: 12))
                                    .foregroundColor(.muted)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Section("我们的小抽屉") {
                        NavigationLink {
                            PeriodPage()
                        } label: {
                            Label("生理期", systemImage: "moon.stars")
                        }
                        NavigationLink {
                            WalletPage()
                        } label: {
                            Label("一起存钱", systemImage: "yensign.circle")
                        }
                        Text("生理期默认只有你能看，要共享得自己打开；钱包只记账，钱不经过这里。iPhone 上暂时还没有原生看屏，看屏幕用网页版。")
                            .font(.system(size: 11))
                            .foregroundColor(.muted)
                    }

                    Section("配对") {
                        if let p = st.partner {
                            HStack {
                                Text("已和 \(p.name) 配对")
                                Spacer()
                            }
                            Button("解除配对") {
                                Task { await model.unpair() }
                            }
                            .foregroundColor(.coral)
                        } else {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("我的配对码").font(.system(size: 12)).foregroundColor(.muted)
                                    Text(st.me.pairCode)
                                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                                        .foregroundColor(.coral)
                                }
                                Spacer()
                                Button {
                                    UIPasteboard.general.string = st.me.pairCode
                                    model.say("配对码已复制")
                                } label: { Image(systemName: "doc.on.doc") }
                            }
                            HStack {
                                TextField("输入对方的配对码", text: $code)
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled()
                                Button("配对") {
                                    Task {
                                        await model.pair(code: code)
                                        code = ""
                                    }
                                }
                                .disabled(code.isEmpty)
                            }
                        }
                    }

                    Section("位置共享") {
                        Toggle("向对方共享我的位置", isOn: Binding(
                            get: { st.me.sharing },
                            set: { _ in Task { await model.toggleSharing() } }
                        ))
                        Text("关闭后对方立刻看不到我，也收不到我的报备")
                            .font(.system(size: 11))
                            .foregroundColor(.muted)
                    }

                    Section("地点提醒") {
                        ForEach(st.places) { p in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name).font(.system(size: 14, weight: .medium))
                                    Text("半径 \(p.radius) 米").font(.system(size: 11)).foregroundColor(.muted)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    Task { await model.deletePlace(p.id) }
                                } label: { Text("删除").font(.system(size: 12)) }
                            }
                        }
                        if st.places.isEmpty {
                            Text("还没有地点。到「家」的时候加一个，以后进出就会自动报备。")
                                .font(.system(size: 12))
                                .foregroundColor(.muted)
                        }
                        HStack {
                            TextField("地点名，如 家 / 公司", text: $placeName)
                            Button("添加") {
                                Task {
                                    await model.addPlace(name: placeName)
                                    placeName = ""
                                }
                            }
                            .disabled(placeName.isEmpty)
                        }
                    }

                    Section("服务器") {
                        TextField("https://你的域名", text: $server)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("保存并重连") {
                            model.saveServer(server)
                            model.say("已保存，重新登录后生效")
                            model.logout()
                        }
                        Text("App 连的后端地址，手机和电脑同一 Wi-Fi 时填电脑的局域网 IP。")
                            .font(.system(size: 11))
                            .foregroundColor(.muted)
                    }

                    Section("演示与数据") {
                        if st.partner == nil {
                            Button("生成一个演示搭档「小满」") {
                                Task { await model.demoPartner() }
                            }
                        }
                        Button("退出登录") { model.logout() }
                        Button("注销并删除我的全部数据", role: .destructive) {
                            confirmErase = true
                        }
                    }

                    Section("关于位置与隐私") {
                        Text("位置属于敏感个人信息，本应用只在双方各自同意后处理，且只用于彼此查看：\n· 每一方都能随时关闭共享、随时注销并删除数据；\n· 关闭后立即停止采集与展示；\n· 数据仅存在你自己的服务器上，不接任何第三方广告或分析 SDK。")
                            .font(.system(size: 12))
                            .foregroundColor(.muted)
                            .lineSpacing(3)

                        if let base = URL(string: model.server.trimmingCharacters(in: CharacterSet(charactersIn: "/"))), !model.server.isEmpty {
                            Link("隐私政策", destination: base.appendingPathComponent("privacy.html"))
                            Link("用户协议", destination: base.appendingPathComponent("terms.html"))
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("我的")
            .onAppear { server = model.server }
            .alert("注销账号？", isPresented: $confirmErase) {
                Button("取消", role: .cancel) {}
                Button("确认删除", role: .destructive) {
                    Task { await model.erase() }
                }
            } message: {
                Text("你的账号、位置、轨迹、消息都会被删除，且无法恢复。")
            }
        }
    }
}
