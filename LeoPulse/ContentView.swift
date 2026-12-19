import SwiftUI
import UIKit
import Combine

// MARK: - 主界面（暖白纸张编辑风 + 赤狮徽）

struct ContentView: View {
    @StateObject private var activity = LiveActivityController()
    @StateObject private var relay = RelayClient()

    @State private var taskTitle = "WorkBuddy"
    @State private var detail = "正在连接电脑中继…"
    @State private var replySummary = ""
    @State private var status: TaskStatus = .idle
    @State private var startedAt = Date()
    @State private var waitingSince: Date?
    @State private var replyText = ""
    @AppStorage("relayAddress") private var relayAddress = ""
    @AppStorage("deviceName") private var deviceName = "我的电脑"
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var replyFocused: Bool
    @State private var isForeground = true
    @State private var showSettings = false
    @State private var toast: String?

    private var contentState: TaskActivityAttributes.ContentState {
        TaskActivityAttributes.ContentState(
            status: status,
            detail: detail,
            startedAt: startedAt,
            waitingSince: waitingSince,
            device: deviceName
        )
    }

    var body: some View {
        ZStack {
            PaperBackground()
            GeometryReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        topBar
                        bindingRow.padding(.top, 14)
                        if status == .idle {
                            idleHero(available: proxy.size.height)
                        } else {
                            taskCard.padding(.top, 18)
                            Spacer(minLength: 28)
                            holdZone
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 22)
                }
                .scrollIndicators(.hidden)
            }
        }
        .preferredColorScheme(.light)
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Theme.ink.opacity(0.92), in: Capsule())
                    .padding(.bottom, 96)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            NotificationManager.shared.onDiag = { text in
                Task { @MainActor in relay.sendDiag("NOTIF " + text) }
            }
            NotificationManager.shared.requestAuthorization()
            isForeground = scenePhase == .active
            wireRelay()
            if !relayAddress.isEmpty && !relay.isConnected {
                relay.connect(to: relayAddress)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            isForeground = phase == .active
            // 回到前台时补建实时活动：iOS 不允许后台“新建”实时活动，只允许更新已有活动
            if phase == .active {
                ensureLiveActivity()
                NotificationManager.shared.refreshAuth()
            }
        }
        .onChange(of: status) { _, newStatus in
            if newStatus == .waitingReply, isForeground {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { replyFocused = true }
            }
        }
        // 记录锁屏/解锁时刻，便于对齐“通知提交—收到—查看”的时间线
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
            relay.sendDiag("unlocked")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            relay.sendDiag("locked")
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(relay: relay, address: $relayAddress)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack(alignment: .center) {
            HStack(spacing: 7) {
                LionMarkView()
                    .frame(width: 31, height: 22)
                Text("LeoPulse")
                    .font(.custom("Georgia-BoldItalic", size: 26))
                    .foregroundStyle(Theme.ink)
            }
            Spacer()
            HStack(spacing: 16) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(Theme.ink.opacity(0.88))
                }
                .accessibilityLabel("设置与中继")
            }
        }
        .padding(.top, 6)
    }

    // MARK: 绑定电脑胶囊（右对齐）

    private var bindingRow: some View {
        HStack {
            Spacer(minLength: 0)
            Button {
                showSettings = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(relay.isConnected ? deviceName : "绑定电脑")
                        .font(.system(size: 14.5, weight: .bold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Theme.ink3)
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(Color.white, in: Capsule())
                .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("绑定电脑与中继设置")
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
            toast = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.easeOut(duration: 0.25)) {
                if toast == text { toast = nil }
            }
        }
    }

    // MARK: 待命首页（点阵狮群 + 大标题 + 黑色胶囊按钮）

    private func idleHero(available: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LionParticleHero()
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .padding(.top, 6)
            Spacer(minLength: 26)
            Text(relay.isConnected ? "等待你的指令" : "连接你的电脑")
                .font(.system(size: 33, weight: .heavy))
                .tracking(-0.4)
                .foregroundStyle(Theme.ink)
            Text(relay.isConnected
                 ? "电脑端有任务时，状态会实时出现在这里和灵动岛。"
                 : "在电脑上运行 LeoPulse 中继后，回到这里会自动连上。")
                .font(.system(size: 15))
                .lineSpacing(3)
                .foregroundStyle(Theme.ink2)
                .padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
            if !relay.isConnected {
                Button {
                    showSettings = true
                } label: {
                    Text("连接设置")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 32)
                        .frame(height: 54)
                        .background(Theme.ink, in: Capsule())
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 24)
                .accessibilityLabel("打开连接设置")
            }
        }
        .frame(maxWidth: .infinity, minHeight: max(available - 120, 420), alignment: .topLeading)
    }

    // MARK: 任务卡（压印纸张卡片）

    private var taskCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("WORKBUDDY · 当前任务")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(Theme.ink3)
                Spacer()
                if status == .running || status == .waitingReply || status == .waitingApproval {
                    Text(startedAt, style: .timer)
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink2)
                }
            }

            HStack(spacing: 7) {
                PulseDot(color: status.tint)
                Text(status.label)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(status.stamp)
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.3)
                    .foregroundStyle(Theme.ink2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Theme.ink.opacity(0.05), in: Capsule())
            }

            Text(taskTitle)
                .font(.system(size: 23, weight: .heavy))
                .tracking(-0.3)
                .foregroundStyle(Theme.ink)
                .padding(.top, 2)

            Text(detail)
                .font(.system(size: 13.5))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)

            // 助手本轮回复摘要：只在「已完成」与「待命（保留上次）」时展示
            if !replySummary.isEmpty && (status == .done || status == .idle) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(status == .idle ? "上次回复摘要" : "本次回复摘要")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.ink3)
                    Text(replySummary)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.chipBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.hairline, lineWidth: 1)
                )
                .transition(.opacity)
            }

            if let waitingSince, status.needsAttention {
                HStack(spacing: 6) {
                    Circle().fill(status.tint).frame(width: 5, height: 5)
                    Text("已等待 ").font(.system(size: 11.5, weight: .semibold))
                    Text(waitingSince, style: .relative).font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(status.tint)
            }

            if status == .running {
                IndeterminateBar().padding(.top, 2)
            }

            actionArea.padding(.top, 6)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.paperCard)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Theme.hairline, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.12), radius: 18, x: 0, y: 12)
        )
        .overlay(alignment: .topTrailing) {
            HalftoneCorner()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .allowsHitTesting(false)
        }
        .overlay {
            if status.needsAttention {
                AttentionRing(color: status.tint)
                    .allowsHitTesting(false)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.78), value: status)
    }

    // MARK: 卡内操作区

    @ViewBuilder
    private var actionArea: some View {
        switch status {
        case .waitingReply:
            HStack(spacing: 9) {
                TextField("输入你的回答…", text: $replyText)
                    .font(.system(size: 13.5))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(Theme.chipBg, in: Capsule())
                    .overlay(Capsule().stroke(Theme.ink.opacity(0.08), lineWidth: 1))
                    .focused($replyFocused)
                    .submitLabel(.send)
                    .onSubmit(sendReply)
                Button(action: sendReply) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Theme.ink, in: Circle())
                        .opacity(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.35 : 1)
                }
                .disabled(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("发送回复")
            }
        case .waitingApproval:
            HStack(spacing: 9) {
                GhostButton(title: "拒绝") {
                    relay.send(action: "reject")
                    detail = "已拒绝该操作"
                    updateState(.running)
                }
                InkButton(title: "批准执行") {
                    relay.send(action: "approve")
                    detail = "已批准，继续执行…"
                    updateState(.running)
                }
            }
        case .failed:
            HStack(spacing: 9) {
                GhostButton(title: "停止任务") {
                    relay.send(action: "stop")
                    detail = "已停止任务"
                    updateState(.done, keepDetail: true)
                }
                InkButton(title: "重试") {
                    relay.send(action: "reply", text: "重试")
                    detail = "收到重试指令，正在恢复…"
                    updateState(.running, keepDetail: true)
                }
            }
        case .done:
            HStack(spacing: 9) {
                Circle().fill(status.tint).frame(width: 8, height: 8)
                Text("任务已完成，稍后自动回到待命")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
                Spacer()
            }
        case .running, .idle:
            EmptyView()
        }
    }

    // MARK: 底部黑色大胶囊

    private var showsHold: Bool {
        status == .running || status == .waitingReply || status == .waitingApproval || status == .failed
    }

    @ViewBuilder
    private var holdZone: some View {
        if showsHold {
            VStack(spacing: 9) {
                Button(action: primaryAction) {
                    HStack(spacing: 16) {
                        WaveformView()
                        Text(status.holdTitle)
                            .font(.system(size: 17, weight: .semibold))
                            .tracking(0.5)
                            .foregroundStyle(.white)
                        WaveformView()
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 64)
                    .background(Theme.ink, in: Capsule())
                    .shadow(color: Color.black.opacity(0.28), radius: 14, x: 0, y: 10)
                }
                .buttonStyle(PressableStyle())
                .allowsHitTesting(status != .running)
                .opacity(status == .running ? 0.92 : 1)

                Text("保活已开启 · 锁屏与后台也会同步状态并弹出提醒")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.ink3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: 逻辑

    private func sendReply() {
        let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        replyText = ""
        replyFocused = false
        relay.send(action: "reply", text: text)
        detail = "已回复：" + text
        updateState(.running, keepDetail: true)
    }

    private func primaryAction() {
        switch status {
        case .running, .idle, .done:
            break
        case .waitingReply:
            replyFocused = true
        case .waitingApproval:
            relay.send(action: "approve")
            detail = "已批准，继续执行…"
            updateState(.running, keepDetail: true)
        case .failed:
            relay.send(action: "reply", text: "重试")
            detail = "收到重试指令，正在恢复…"
            updateState(.running, keepDetail: true)
        }
    }

    private func updateState(_ new: TaskStatus, keepDetail: Bool = false) {
        if !keepDetail { detail = new.detailText }
        status = new
        if new.needsAttention {
            waitingSince = Date()
        } else if new == .running || new == .idle || new == .done {
            waitingSince = nil
        }
        let snapshot = TaskActivityAttributes.ContentState(
            status: new,
            detail: detail,
            startedAt: startedAt,
            waitingSince: waitingSince,
            device: deviceName
        )
        if activity.isActive {
            Task { await activity.update(state: snapshot) }
        } else {
            activity.start(title: taskTitle, state: snapshot)
        }
    }

    private func ensureLiveActivity() {
        guard relay.isConnected, !activity.isActive, activity.areActivitiesEnabled else { return }
        activity.start(title: taskTitle, state: contentState)
        relay.sendDiag("fg-ensure active=\(activity.isActive) err=\(activity.lastError ?? "-")")
    }

    private func wireRelay() {
        relay.onState = { event in
            let prev = status
            taskTitle = event.title
            if let d = event.detail { detail = d }
            if let dev = event.device, !dev.isEmpty { deviceName = dev }
            replySummary = event.reply ?? ""
            if event.status.needsAttention {
                waitingSince = Date()
            } else if event.status == .running || event.status == .idle || event.status == .done {
                waitingSince = nil
            }
            // 实验：等待类状态期间暂停极光推帧，避免高频实时活动更新干扰锁屏通知展示
            let waitingNow = event.status == .waitingReply || event.status == .waitingApproval
            activity.setFlowPaused(waitingNow)
            // 后台等待：通知落地后补几次实时活动刷新来点亮锁屏
            if waitingNow && !isForeground {
                activity.scheduleWakeUps()
            } else {
                activity.cancelWakeUps()
            }
            let next = TaskActivityAttributes.ContentState(
                status: event.status,
                detail: detail,
                startedAt: startedAt,
                waitingSince: waitingSince,
                device: deviceName
            )
            let wasActive = activity.isActive
            if activity.isActive {
                status = event.status
                Task { await activity.update(state: next) }
            } else {
                startedAt = Date()
                status = event.status
                activity.start(title: event.title, state: next)
            }
            relay.sendDiag("rx \(event.status.rawValue) active=\(wasActive)->\(activity.isActive) err=\(activity.lastError ?? "-")")

            guard event.status != prev else { return }
            if isForeground {
                // 前台触感反馈
                if event.status == .waitingReply || event.status == .waitingApproval {
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                } else if event.status == .done {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
            if waitingNow && !isForeground {
                // 实验：等待时先撤掉锁屏实时活动卡片，再提交等待通知——
                // 验证“实时活动（等待态）占着锁屏时，通知被系统排队/压住，直到下一次实时活动更新（电脑端作答后状态切运行中）才露面”
                Task { @MainActor in
                    await activity.end(nil, dismissalPolicy: .immediate)
                    let p = NotificationManager.shared.notify(for: event.status, title: event.title, detail: detail)
                    relay.sendDiag("endLA posted=\(p) active=\(activity.isActive) app=\(UIApplication.shared.applicationState.rawValue)")
                }
                return
            }
            // 状态变化时只提交一次本地通知（不做任何重发/连续提醒）
            let posted = NotificationManager.shared.notify(for: event.status, title: event.title, detail: detail)
            let where_ = isForeground ? "fg" : "bg"
            relay.sendDiag("\(where_) \(event.status.rawValue) notify=\(posted) auth=\(NotificationManager.shared.authGranted) app=\(UIApplication.shared.applicationState.rawValue)")
        }
    }
}

extension TaskStatus {
    /// 各状态的默认明细文案
    var detailText: String {
        switch self {
        case .idle: return "等待新指令…"
        case .running: return "正在读取桌面文件…"
        case .waitingReply: return "关于导出格式，需要你确认"
        case .waitingApproval: return "即将执行删除操作，是否允许？"
        case .done: return "周报已生成，共 3 页"
        case .failed: return "调用工具超时，任务中断"
        }
    }
}

// MARK: - 组件

/// 点阵狮 · 粒子律动主视觉（待命首页正中间的一只像素狮）
/// 5 套律动随机轮换播放：每套各跑 2 圈，每轮把顺序重新打乱，避免总是同一套。
/// 0 呼吸潮汐（中心向外晕散再聚拢） 1 星尘飘散（每个颗粒随机明灭漂移）
/// 2 沙化波涌（自上而下逐行散开再复原） 3 斜风扫过（沿对角线扫过）
/// 4 呼吸聚散（向中心收拢再舒展）
struct LionParticleHero: View {
    private struct Particle {
        let dx: Double
        let dy: Double
        let ux: Double
        let uy: Double
        let w: Double
        let x01: Double
        let y01: Double
        let phi: Double
        let spd: Double
        let ang: Double
        let j1: Double
    }

    private static let periods: [Double] = [3.8, 2.9, 4.4, 4.0, 3.4]
    private static let cyclesPerSegment: Double = 2
    private static let roundLength: Double = periods.reduce(0, +) * cyclesPerSegment

    private static func rnd(_ i: Int, _ s: Int) -> Double {
        let n = sin(Double(i) * 127.1 + Double(s) * 311.7) * 43758.5453
        return n - floor(n)
    }

    private static let particles: [Particle] = {
        var out: [Particle] = []
        let cols = Double(LionMark.cols)
        let rows = Double(LionMark.rows.count)
        for (y, row) in LionMark.rows.enumerated() {
            for (x, cell) in row.enumerated() where cell == "#" {
                let dx = (Double(x) + 0.5) / cols - 0.5
                let dy = (Double(y) + 0.5) / rows - 0.5
                let dist = hypot(dx, dy)
                let len = max(dist, 1e-6)
                out.append(Particle(
                    dx: dx, dy: dy,
                    ux: dx / len, uy: dy / len,
                    w: min(1, dist / 0.70710678),
                    x01: dx + 0.5, y01: dy + 0.5,
                    phi: rnd(x * 131 + y * 7, 1),
                    spd: 0.8 + 0.5 * rnd(x * 53 + y * 11, 2),
                    ang: rnd(x * 17 + y * 89, 3) * 2 * .pi,
                    j1: rnd(x * 41 + y * 3, 4) - 0.5
                ))
            }
        }
        return out
    }()

    private static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let v = min(1, max(0, (x - a) / (b - a)))
        return v * v * (3 - 2 * v)
    }

    /// 0 = 完整呈现 → 1 = 完全散掉（先散开、再缓缓聚回）
    private static func envelope(_ c: Double) -> Double {
        max(smooth(0.56, 0.94, c), 1 - smooth(0.0, 0.16, c))
    }

    private static func frac(_ v: Double) -> Double { v - floor(v) }

    /// 返回：位移（以点距 cw 为单位）、缩放、透明度
    private static func pose(_ pattern: Int, _ p: Particle, _ t: Double) -> (ox: Double, oy: Double, scale: Double, alpha: Double) {
        switch pattern {
        case 0:
            let s = envelope(frac(t / 3.8 + p.w * 0.24))
            return (p.ux * 4.0 * s, p.uy * 4.0 * s, 1 - 0.58 * s, 0.86 * (1 - s))
        case 1:
            let v = 0.5 - 0.5 * cos(2 * .pi * frac(t / 2.9 * p.spd + p.phi))
            let s = 1 - v
            return (cos(p.ang) * 1.9 * s, sin(p.ang) * 1.9 * s - 0.75 * s, 0.5 + 0.5 * v, 0.88 * (0.08 + 0.92 * v))
        case 2:
            let s = envelope(frac(t / 4.4 + p.y01 * 0.45 + p.j1 * 0.05))
            return (p.ux * 3.5 * s + p.j1 * 1.5 * s, 5.5 * s, 1 - 0.60 * s, 0.86 * (1 - s))
        case 3:
            let s = envelope(frac(t / 4.0 + (p.x01 + p.y01) * 0.25))
            return (3.7 * s + p.ux * 1.4 * s, 4.6 * s + p.j1 * 1.2 * s, 1 - 0.60 * s, 0.86 * (1 - s))
        default:
            let s = envelope(frac(t / 3.4))
            return (-p.ux * 2.4 * s, -p.uy * 2.4 * s, 1 - 0.45 * s, 0.84 * (1 - 0.6 * s))
        }
    }

    /// 当前时刻该播哪套律动、已播了多久
    private static func schedule(at t: Double) -> (pattern: Int, local: Double) {
        let r = floor(t / roundLength)
        var rem = t - r * roundLength
        let order = (0..<periods.count).sorted { rnd($0, Int(r)) < rnd($1, Int(r)) }
        var pattern = order[0]
        var local = rem
        for idx in order {
            let dur = periods[idx] * cyclesPerSegment
            if rem < dur {
                pattern = idx
                local = rem
                break
            }
            rem -= dur
            local = rem
        }
        return (pattern, local)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let (pattern, local) = Self.schedule(at: t)
                let w = size.width
                let h = size.height
                let lionW = min(212.0, w - 16)
                let cw = lionW / 39.0
                let lionH = cw * 28.0
                let r0 = cw * 0.37
                let cx = w / 2
                let cy = h / 2
                let ink = Color(red: 20 / 255, green: 20 / 255, blue: 16 / 255)
                for p in Self.particles {
                    let pose = Self.pose(pattern, p, local)
                    let radius = r0 * pose.scale
                    if pose.alpha < 0.012 || radius < 0.06 { continue }
                    let px = cx + p.dx * lionW + pose.ox * cw
                    let py = cy + p.dy * lionH + pose.oy * cw
                    let rect = CGRect(x: px - radius, y: py - radius, width: radius * 2, height: radius * 2)
                    ctx.fill(Path(ellipseIn: rect), with: .color(ink.opacity(pose.alpha)))
                }
            }
        }
    }
}

/// 纸张背景：暖白底 + 细点阵 + 顶部微光
struct PaperBackground: View {
    var body: some View {
        ZStack {
            Theme.paper
            Canvas { context, size in
                let spacing: CGFloat = 9
                var y: CGFloat = 4
                while y < size.height {
                    var x: CGFloat = 4
                    while x < size.width {
                        let rect = CGRect(x: x, y: y, width: 1.2, height: 1.2)
                        context.fill(Path(ellipseIn: rect), with: .color(Theme.ink.opacity(0.055)))
                        x += spacing
                    }
                    y += spacing
                }
            }
            LinearGradient(colors: [Color.white.opacity(0.4), .clear], startPoint: .top, endPoint: .center)
        }
        .ignoresSafeArea()
    }
}

/// 会扩散的状态圆点
struct PulseDot: View {
    let color: Color
    @State private var animate = false

    var body: some View {
        ZStack {
            Circle().fill(color).frame(width: 8, height: 8)
            Circle()
                .stroke(color, lineWidth: 1.5)
                .frame(width: 8, height: 8)
                .scaleEffect(animate ? 2.1 : 0.6)
                .opacity(animate ? 0 : 0.8)
        }
        .frame(width: 16, height: 16)
        .onAppear {
            withAnimation(.easeOut(duration: 1.9).repeatForever(autoreverses: false)) {
                animate = true
            }
        }
    }
}

/// 运行中的不确定进度条
struct IndeterminateBar: View {
    @State private var move = false
    var body: some View {
        GeometryReader { geo in
            Capsule()
                .fill(Theme.ink.opacity(0.07))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Theme.ink)
                        .frame(width: geo.size.width * 0.36)
                        .offset(x: move ? geo.size.width * 0.98 : -geo.size.width * 0.4)
                }
                .clipShape(Capsule())
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: false)) {
                        move = true
                    }
                }
        }
        .frame(height: 3)
    }
}

/// 等待状态时卡片外沿的呼吸光环
struct AttentionRing: View {
    let color: Color
    @State private var dim = false
    var body: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(color, lineWidth: 1.5)
            .opacity(dim ? 0.5 : 0.12)
            .onAppear {
                withAnimation(.easeInOut(duration: 2.3).repeatForever(autoreverses: true)) {
                    dim = true
                }
            }
    }
}

/// 卡片右上角的半调网点装饰
struct HalftoneCorner: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 7
            for y in stride(from: 0, to: size.height, by: step) {
                for x in stride(from: 0, to: size.width, by: step) {
                    let dx = size.width - x
                    let dy = y
                    let dist = sqrt(dx * dx + dy * dy)
                    let radius = max(0, 1 - dist / (size.width * 0.95))
                    if radius > 0.05 {
                        let r = CGRect(x: x, y: y, width: 1.4, height: 1.4)
                        context.fill(Path(ellipseIn: r), with: .color(Theme.ink.opacity(Double(radius) * 0.38)))
                    }
                }
            }
        }
    }
}

/// 底部按钮里的声波柱
struct WaveformView: View {
    @State private var animating = false
    private let heights: [CGFloat] = [8, 16, 22, 14, 7]
    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(Array(heights.enumerated()), id: \.offset) { index, h in
                Capsule()
                    .fill(Color.white)
                    .frame(width: 3, height: h)
                    .scaleEffect(y: animating ? (index % 2 == 0 ? 1.0 : 0.62) : (index % 2 == 0 ? 0.62 : 1.0), anchor: .center)
                    .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true).delay(Double(index) * 0.12), value: animating)
            }
        }
        .frame(height: 22)
        .onAppear { animating = true }
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct InkButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Theme.ink, in: Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

struct GhostButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .overlay(Capsule().stroke(Theme.ink.opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - 设置 / 中继 Sheet

struct SettingsSheet: View {
    @ObservedObject var relay: RelayClient
    @Binding var address: String
    @AppStorage("auroraFlow") private var auroraFlow = false

    var body: some View {
        NavigationStack {
            Form {
                Section("电脑中继") {
                    TextField("ws://192.168.x.x:8765", text: $address)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    HStack {
                        Circle()
                            .fill(relay.isConnected ? Color.green : Color.gray.opacity(0.4))
                            .frame(width: 8, height: 8)
                        Text(relay.statusText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(relay.isConnected ? "断开" : "连接") {
                            if relay.isConnected {
                                relay.disconnect()
                            } else {
                                relay.connect(to: address.trimmingCharacters(in: .whitespacesAndNewlines))
                            }
                        }
                    }
                    if let err = relay.lastError {
                        Text(err).font(.caption).foregroundStyle(.red)
                    }
                }
                Section {
                    Toggle("极光背景流动", isOn: $auroraFlow)
                } header: {
                    Text("外观")
                } footer: {
                    Text("开启后 App 每隔 0.25 秒刷新一次锁屏卡片来驱动极光流动，会略增耗电；关闭后卡片为静态背景。")
                }
                Section {
                    Text("地址填好一次即可：之后打开 App 自动连接、断线自动重连，切到后台/锁屏也保持连接。任务状态会自动出现在灵动岛与锁屏；需要你回复或审批时会在手机弹出通知，可直接在通知/卡片里操作。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("LeoPulse")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

#Preview {
    ContentView()
}
