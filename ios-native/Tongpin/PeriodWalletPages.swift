import SwiftUI

// MARK: - 生理期
//
// 数据默认只有本人可见；「让 TA 看到周期」打开后，对方只能看到状态，看不到明细。

struct PeriodPage: View {
    @EnvironmentObject var model: AppModel

    @State private var start = PeriodPage.today
    @State private var end = ""
    @State private var flow = "medium"
    @State private var note = ""
    @State private var cycle = 28
    @State private var plen = 5
    @State private var share = false
    @State private var synced = false

    static var today: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private var pv: PeriodView? { model.state?.period }
    private var stats: PeriodStats? { pv?.stats }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(bigNumber)
                            .font(.system(size: 40, weight: .heavy, design: .rounded))
                        Text(stats?.phase == "period" ? "天" : "天后")
                            .font(.system(size: 13))
                            .foregroundColor(.muted)
                        Spacer()
                        Text(stats?.phaseText ?? "还没记录")
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.coral.opacity(0.12)))
                            .foregroundColor(.coral)
                    }
                    Text(detailLine)
                        .font(.system(size: 12))
                        .foregroundColor(.muted)
                }
                .padding(.vertical, 4)
            }

            Section("记一笔") {
                HStack {
                    Text("开始").font(.system(size: 13)).foregroundColor(.muted)
                    TextField("2026-12-13", text: $start)
                        .font(.system(size: 15, design: .monospaced))
                }
                HStack {
                    Text("结束").font(.system(size: 13)).foregroundColor(.muted)
                    TextField("可以留空", text: $end)
                        .font(.system(size: 15, design: .monospaced))
                }
                Picker("量", selection: $flow) {
                    Text("量少").tag("light")
                    Text("中等").tag("medium")
                    Text("量多").tag("heavy")
                }
                .pickerStyle(.segmented)
                TextField("备注（最多 60 字）", text: $note)
                Button("记下这次") {
                    Task {
                        await model.addPeriod(start: start, end: end, flow: flow, note: note)
                        end = ""
                        note = ""
                    }
                }
                .disabled(start.count != 10)
                Button("今天刚来") {
                    start = PeriodPage.today
                    end = ""
                    Task { await model.addPeriod(start: start, end: "", flow: flow, note: note) }
                }
            }

            Section("设置") {
                Stepper("周期 \(cycle) 天", value: $cycle, in: 18...45)
                Stepper("经期 \(plen) 天", value: $plen, in: 2...10)
                Toggle("让 TA 看到我的周期", isOn: $share)
                Text("打开后对方只能看到「经期中 / 还有几天」这种状态，看不到你的每一条记录和备注。")
                    .font(.system(size: 11))
                    .foregroundColor(.muted)
                Button("保存设置") {
                    Task { await model.savePeriodCfg(cycle: cycle, period: plen, share: share) }
                }
            }

            Section("TA 的情况") {
                if let p = pv?.partner {
                    if p.shared, let s = p.stats {
                        Text("\(p.name)：\(s.phaseText)\(s.dayOfPeriod.map { "，第 \($0) 天" } ?? "")")
                            .font(.system(size: 13))
                        if let d = s.daysToNext {
                            Text("预计还有 \(d) 天").font(.system(size: 12)).foregroundColor(.muted)
                        }
                    } else {
                        Text("\(p.name) 还没打开共享").font(.system(size: 12)).foregroundColor(.muted)
                    }
                } else {
                    Text("配对之后这里会显示对方的状态").font(.system(size: 12)).foregroundColor(.muted)
                }
            }

            Section("历史") {
                let records = pv?.records ?? []
                if records.isEmpty {
                    Text("还没有记录。第一次来的时候点上面「今天刚来」就行。")
                        .font(.system(size: 12))
                        .foregroundColor(.muted)
                }
                ForEach(records) { r in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.end == nil ? "\(r.start) 起" : "\(r.start) ~ \(r.end ?? "")")
                                .font(.system(size: 13, weight: .medium))
                            if let n = r.note, !n.isEmpty {
                                Text(n).font(.system(size: 11)).foregroundColor(.muted)
                            }
                        }
                        Spacer()
                        Text(flowText(r.flow)).font(.system(size: 11)).foregroundColor(.muted)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            Task { await model.deletePeriod(id: r.id) }
                        } label: { Text("删除") }
                    }
                }
            }

            Section {
                Text("这里只是记录和估算，不是医疗服务，不能用来避孕或判断是否怀孕。数据存在你自己的服务器上。")
                    .font(.system(size: 11))
                    .foregroundColor(.muted)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("生理期")
        .onAppear {
            guard !synced, let p = pv else { return }
            synced = true
            cycle = p.cfg.cycle
            plen = p.cfg.period
            share = p.cfg.share
        }
    }

    private var bigNumber: String {
        guard let s = stats, s.hasData else { return "—" }
        if s.phase == "period" { return String(s.dayOfPeriod ?? 1) }
        return String(s.daysToNext ?? 0)
    }

    private var detailLine: String {
        guard let s = stats, s.hasData else { return "记一次经期开始，就能算出下次大概哪天" }
        var parts: [String] = []
        if let n = s.nextStart { parts.append("下次预计 \(n)") }
        if let f = s.fertileFrom, let t = s.fertileTo { parts.append("易孕 \(f)~\(t)") }
        if let c = s.avgCycle { parts.append("平均 \(c) 天") }
        return parts.joined(separator: " · ")
    }

    private func flowText(_ f: String?) -> String {
        switch f ?? "medium" {
        case "light": return "量少"
        case "heavy": return "量多"
        default: return "中等"
        }
    }
}

// MARK: - 一起存钱
//
// 只是一本账：不动真钱，不接支付。金额一律按「分」存，显示时转成元。

struct WalletPage: View {
    @EnvironmentObject var model: AppModel

    @State private var amount = ""
    @State private var note = ""
    @State private var goalName = ""
    @State private var goalTarget = ""
    @State private var synced = false

    private var wv: WalletView? { model.state?.wallet }
    private var meId: String { model.state?.me.id ?? "" }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(money(wv?.total ?? 0))
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundColor(.coral)
                        Text("元").font(.system(size: 13)).foregroundColor(.muted)
                        Spacer()
                        Text("我存了 \(money(wv?.mine ?? 0))").font(.system(size: 12)).foregroundColor(.muted)
                    }
                    if let g = wv?.goal, g.target > 0 {
                        ProgressView(value: min(1.0, (wv?.total ?? 0) / g.target))
                            .tint(.coral)
                        Text("\(g.name) · 目标 \(money(g.target)) 元")
                            .font(.system(size: 12))
                            .foregroundColor(.muted)
                    } else {
                        Text("还没设目标，下面可以设一个").font(.system(size: 12)).foregroundColor(.muted)
                    }
                    if let by = wv?.byUser, !by.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(by) { b in
                                Text("\(b.name) \(money(b.amount))")
                                    .font(.system(size: 11))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(Color.paper))
                                    .foregroundColor(.ink)
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
            }

            Section("记账") {
                HStack {
                    Text("¥").font(.system(size: 15, weight: .semibold)).foregroundColor(.muted)
                    TextField("金额", text: $amount).keyboardType(.decimalPad)
                }
                TextField("备注，比如 少喝一杯奶茶", text: $note)
                HStack(spacing: 8) {
                    ForEach(["52", "100", "520", "1314"], id: \.self) { v in
                        Button(v) { amount = v }
                            .font(.system(size: 12))
                            .buttonStyle(.bordered)
                    }
                }
                HStack(spacing: 10) {
                    Button("存进去") {
                        Task {
                            await model.addTx(amount: Double(amount) ?? 0, note: note)
                            amount = ""
                            note = ""
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.coral)
                    .disabled((Double(amount) ?? 0) <= 0)

                    Button("取出来") {
                        Task {
                            await model.addTx(amount: -(Double(amount) ?? 0), note: note.isEmpty ? "取出来" : note)
                            amount = ""
                            note = ""
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled((Double(amount) ?? 0) <= 0)
                }
            }

            Section("目标") {
                TextField("目标名字，比如 去大理", text: $goalName)
                TextField("目标金额", text: $goalTarget).keyboardType(.decimalPad)
                Button("保存目标") {
                    Task { await model.saveGoal(name: goalName, target: Double(goalTarget) ?? 0) }
                }
            }

            Section("流水") {
                let tx = Array((wv?.tx ?? []).reversed())
                if tx.isEmpty {
                    Text("还没有记过。存第一笔吧，哪怕 52 块。")
                        .font(.system(size: 12))
                        .foregroundColor(.muted)
                }
                ForEach(Array(tx)) { t in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(t.name) \(t.amount >= 0 ? "存" : "取")")
                                .font(.system(size: 13, weight: .medium))
                            HStack(spacing: 6) {
                                Text(t.hhmm).font(.system(size: 11)).foregroundColor(.muted)
                                if let n = t.note, !n.isEmpty {
                                    Text(n).font(.system(size: 11)).foregroundColor(.muted)
                                }
                            }
                        }
                        Spacer()
                        Text("\(t.amount >= 0 ? "+" : "-")\(money(abs(t.amount)))")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundColor(t.amount >= 0 ? .coral : .muted)
                    }
                    .swipeActions {
                        if t.uid == meId {
                            Button(role: .destructive) {
                                Task { await model.deleteTx(id: t.id) }
                            } label: { Text("删除") }
                        }
                    }
                }
            }

            Section {
                Text("这不是支付工具，钱不经过这里，只是一起记个账。每个人只能删自己记的那笔。")
                    .font(.system(size: 11))
                    .foregroundColor(.muted)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("一起存钱")
        .onAppear {
            guard !synced, let w = wv else { return }
            synced = true
            goalName = w.goal?.name ?? ""
            goalTarget = (w.goal?.target).map { String(format: "%g", $0 / 100) } ?? ""
        }
    }
}
