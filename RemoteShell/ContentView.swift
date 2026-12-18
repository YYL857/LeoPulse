import SwiftUI

struct ContentView: View {
    @StateObject private var activity = LiveActivityController()
    @StateObject private var relay = RelayClient()

    // 当前任务状态
    @State private var taskTitle = "整理本周工作周报"
    @State private var detail = "正在读取桌面文件…"
    @State private var status: TaskStatus = .running
    @State private var startedAt = Date()
    @State private var waitingSince: Date?

    // 连接地址与回复输入
    @State private var relayAddress = "ws://192.168.1.10:8765"
    @State private var replyText = ""

    private var contentState: TaskActivityAttributes.ContentState {
        TaskActivityAttributes.ContentState(
            status: status,
            detail: detail,
            startedAt: startedAt,
            waitingSince: waitingSince
        )
    }

    var body: some View {
        ZStack {
            background
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    statusCard
                    interactionCard
                    relayCard
                    testCard
                    footer
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
        }
        .onAppear(perform: wireRelay)
    }

    // MARK: - 背景

    private var background: some View {
        LinearGradient(
            colors: [
                Color(red: 0.03, green: 0.05, blue: 0.07),
                Color(red: 0.02, green: 0.13, blue: 0.16)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) {
            Circle()
                .fill(status.tint.opacity(0.22))
                .frame(width: 280, height: 280)
                .blur(radius: 90)
                .offset(x: 90, y: -70)
        }
    }

    // MARK: - 顶部

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("RemoteShell")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("WorkBuddy 任务状态 · 手机端壳子")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(.top, 8)
    }

    // MARK: - 状态卡片

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label {
                    Text(status.label)
                        .font(.system(size: 15, weight: .semibold))
                } icon: {
                    Image(systemName: status.symbol)
                }
                .foregroundStyle(status.tint)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(status.tint.opacity(0.14), in: Capsule())

                Spacer()

                if activity.isActive {
                    Text("灵动岛已挂载")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.45))
                }
            }

            Text(taskTitle)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)

            if !detail.isEmpty {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.62))
            }

            HStack(spacing: 6) {
                Image(systemName: "clock")
                Text(startedAt, style: .timer)
                    .monospacedDigit()
                Spacer()
                if let waitingSince, status.needsAttention {
                    Text("等待 \(waitingSince, style: .relative)")
                        .font(.caption)
                        .foregroundStyle(status.tint.opacity(0.9))
                }
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.5))

            if let err = activity.lastError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.45))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    // MARK: - 交互卡片

    @ViewBuilder
    private var interactionCard: some View {
        if status == .waitingReply {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("Agent 在等你回复")
                HStack(spacing: 10) {
                    TextField("输入回复内容…", text: $replyText)
                        .textFieldStyle(.plain)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                    Button("发送") {
                        let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        relay.send(action: "reply", text: text)
                        replyText = ""
                        detail = "已回复：\(text)"
                        updateState(.running)
                    }
                    .buttonStyle(PillButtonStyle(tint: TaskStatus.waitingReply.tint))
                }
            }
            .glassCard()
        } else if status == .waitingApproval {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("Agent 请求权限审批")
                HStack(spacing: 10) {
                    Button("拒绝") {
                        relay.send(action: "reject")
                        detail = "已拒绝该操作"
                        updateState(.running)
                    }
                    .buttonStyle(PillButtonStyle(tint: Color(red: 1.0, green: 0.42, blue: 0.42)))
                    Button("批准执行") {
                        relay.send(action: "approve")
                        detail = "已批准，继续执行…"
                        updateState(.running)
                    }
                    .buttonStyle(PillButtonStyle(tint: TaskStatus.waitingApproval.tint))
                }
            }
            .glassCard()
        } else if status == .failed {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("任务中断，需要处理")
                HStack(spacing: 10) {
                    Button("停止任务") {
                        relay.send(action: "stop")
                        updateState(.done)
                    }
                    .buttonStyle(PillButtonStyle(tint: Color(red: 1.0, green: 0.42, blue: 0.42)))
                    Button("重试") {
                        relay.send(action: "reply", text: "重试")
                        detail = "收到重试指令，正在恢复…"
                        updateState(.running)
                    }
                    .buttonStyle(PillButtonStyle(tint: TaskStatus.running.tint))
                }
            }
            .glassCard()
        } else if status == .done {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(TaskStatus.done.tint)
                Text("任务已完成")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                Button("移除活动") {
                    Task { await activity.end() }
                }
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
            }
            .padding(14)
            .glassCard()
        }
    }

    // MARK: - 中继连接

    private var relayCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("PC 中继")
                Spacer()
                HStack(spacing: 6) {
                    Circle()
                        .fill(relay.isConnected ? TaskStatus.done.tint : Color.white.opacity(0.3))
                        .frame(width: 7, height: 7)
                    Text(relay.statusText)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                }
            }

            HStack(spacing: 10) {
                TextField("ws://192.168.x.x:8765", text: $relayAddress)
                    .textFieldStyle(.plain)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.white)

                Button(relay.isConnected ? "断开" : "连接") {
                    if relay.isConnected {
                        relay.disconnect()
                    } else {
                        relay.connect(to: relayAddress.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                }
                .buttonStyle(PillButtonStyle(tint: relay.isConnected ? .white.opacity(0.55) : TaskStatus.running.tint))
            }

            if let err = relay.lastError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.45))
            }
        }
        .glassCard()
    }

    // MARK: - 本机测试

    private var testCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("本机演示（不连电脑也能测）")

            TextField("任务标题", text: $taskTitle)
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.white)

            if !activity.isActive {
                Button {
                    startedAt = Date()
                    waitingSince = nil
                    activity.start(title: taskTitle, state: contentState)
                } label: {
                    Label("挂上灵动岛", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(tint: TaskStatus.running.tint, prominent: true))
            }

            HStack(spacing: 8) {
                demoButton("运行中", status: .running, detail: "正在分析数据并生成结果…")
                demoButton("等回复", status: .waitingReply, detail: "关于导出格式，需要你确认")
                demoButton("等审批", status: .waitingApproval, detail: "即将执行 rm 命令，是否允许？")
                demoButton("中断", status: .failed, detail: "调用工具超时，任务中断")
                demoButton("完成", status: .done, detail: "周报已生成，共 3 页")
            }
        }
        .glassCard()
    }

    private func demoButton(_ title: String, status target: TaskStatus, detail text: String) -> some View {
        Button(title) {
            detail = text
            if !activity.isActive {
                startedAt = Date()
                waitingSince = target.needsAttention ? Date() : nil
                status = target
                activity.start(title: taskTitle, state: contentState)
            } else {
                updateState(target)
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(target.tint)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(target.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    private var footer: some View {
        Text("免费签名版仅支持前台/本地更新实时活动，远程推送需要付费开发者账号。")
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.32))
            .padding(.top, 4)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.5))
    }

    // MARK: - 逻辑

    private func updateState(_ new: TaskStatus) {
        status = new
        if new.needsAttention {
            waitingSince = Date()
        } else if new == .running {
            waitingSince = nil
        }
        let snapshot = TaskActivityAttributes.ContentState(
            status: new,
            detail: detail,
            startedAt: startedAt,
            waitingSince: waitingSince
        )
        Task { await activity.update(state: snapshot) }
    }

    private func wireRelay() {
        relay.onState = { event in
            taskTitle = event.title
            if let d = event.detail { detail = d }
            if event.status.needsAttention {
                waitingSince = Date()
            } else if event.status == .running {
                waitingSince = nil
            }
            let next = TaskActivityAttributes.ContentState(
                status: event.status,
                detail: detail,
                startedAt: startedAt,
                waitingSince: waitingSince
            )
            if activity.isActive {
                status = event.status
                Task { await activity.update(state: next) }
            } else {
                startedAt = Date()
                status = event.status
                activity.start(title: event.title, state: next)
            }
        }
    }
}

// MARK: - 样式

private struct GlassCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.white.opacity(0.055))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(.white.opacity(0.09), lineWidth: 1)
                    )
            )
    }
}

private extension View {
    func glassCard() -> some View { modifier(GlassCardModifier()) }
}

private struct PillButtonStyle: ButtonStyle {
    let tint: Color
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(prominent ? Color.black.opacity(0.85) : tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(prominent ? tint : tint.opacity(0.14))
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

#Preview {
    ContentView()
}
