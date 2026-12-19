import ActivityKit
import WidgetKit
import SwiftUI

@main
struct LeoPulseWidgetBundle: WidgetBundle {
    var body: some Widget {
        TaskActivityWidget()
    }
}

struct TaskActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TaskActivityAttributes.self) { context in
            LockScreenLiveView(
                title: context.attributes.taskTitle,
                state: context.state
            )
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let status = context.state.status
            let palette = status.fluid
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.12))
                                .frame(width: 34, height: 34)
                            Image(systemName: status.symbol)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text("LeoPulse")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.55))
                            Text(status.label)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Group {
                        if status == .idle {
                            EmptyView()
                        } else if status.isTerminal {
                            Text(status == .done ? "完成" : "中断")
                                .font(.system(size: 13, weight: .semibold))
                        } else {
                            Text(context.state.startedAt, style: .timer)
                                .monospacedDigit()
                        }
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.0)
                    .frame(maxWidth: 56, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.taskTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        Text(context.state.detail.isEmpty ? " " : context.state.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if let waitingSince = context.state.waitingSince, context.state.status.needsAttention {
                            HStack(spacing: 2) {
                                Text("等待")
                                    .font(.caption2)
                                    .foregroundStyle(palette.0)
                                Text(waitingSince, style: .relative)
                                    .font(.caption2)
                                    .foregroundStyle(palette.0)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: status.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.0)
            } compactTrailing: {
                Group {
                    if status == .idle {
                        EmptyView()
                    } else if status.isTerminal {
                        // 左侧紧凑态已经有状态图标（完成=勾 / 中断=叹号），右侧改用文字，避免出现两个勾
                        Text(status == .done ? "完成" : "中断")
                            .font(.system(size: 12, weight: .semibold))
                    } else {
                        Text(context.state.startedAt, style: .timer)
                            .monospacedDigit()
                            .font(.system(size: 13, weight: .medium))
                    }
                }
                .foregroundStyle(palette.0)
                .frame(maxWidth: 46, alignment: .trailing)
            } minimal: {
                ZStack {
                    Circle()
                        .fill(palette.0.opacity(0.25))
                        .frame(width: 26, height: 26)
                    Image(systemName: status.symbol)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(palette.0)
                }
            }
            .keylineTint(palette.0)
            .widgetURL(URL(string: "leopulse://task"))
        }
    }
}

/// 锁屏 / 通知中心实时活动卡：烟熏黑玻璃 + 状态色极光 + 折射描边
struct LockScreenLiveView: View {
    let title: String
    let state: TaskActivityAttributes.ContentState

    private var deviceLabel: String {
        if let d = state.device, !d.isEmpty { return d }
        return "我的电脑"
    }

    var body: some View {
        let palette = state.status.fluid
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 9, weight: .bold))
                    Text("LeoPulse")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.65))
                Spacer()
                Group {
                    if state.status == .idle {
                        EmptyView()
                    } else if state.status.isTerminal {
                        Text(state.status == .done ? "完成" : "中断")
                    } else {
                        Text(state.startedAt, style: .timer)
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
            }

            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 16.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(state.status.label)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.14), in: Capsule())
            }
            .padding(.top, 7)

            HStack {
                Text(state.detail.isEmpty ? " " : state.detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                Spacer(minLength: 6)
                HStack(spacing: 4) {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 10))
                    Text(deviceLabel)
                        .font(.system(size: 11))
                }
                .foregroundStyle(.white.opacity(0.55))
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .background(LiquidGlassBackground(palette: palette))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.42),
                            Color.white.opacity(0.06),
                            palette.0.opacity(0.35),
                            Color.white.opacity(0.26)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.2), .clear],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: 1
                )
                .padding(1)
        )
    }
}

/// 烟熏玻璃底 + 三团状态色极光（实时活动内为静态快照，系统不支持连续流体动画）
struct LiquidGlassBackground: View {
    let palette: (Color, Color, Color)

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(red: 9/255, green: 13/255, blue: 14/255)
                Circle()
                    .fill(palette.0.opacity(0.85))
                    .frame(width: geo.size.width * 0.72, height: geo.size.width * 0.72)
                    .blur(radius: 26)
                    .offset(x: geo.size.width * 0.18, y: geo.size.height * 0.08)
                Circle()
                    .fill(palette.1.opacity(0.55))
                    .frame(width: geo.size.width * 0.6, height: geo.size.width * 0.6)
                    .blur(radius: 28)
                    .offset(x: geo.size.width * 0.34, y: -geo.size.height * 0.28)
                Circle()
                    .fill(palette.2.opacity(0.32))
                    .frame(width: geo.size.width * 0.45, height: geo.size.width * 0.45)
                    .blur(radius: 24)
                    .offset(x: -geo.size.width * 0.15, y: geo.size.height * 0.3)
            }
        }
        .background(Color(red: 9/255, green: 13/255, blue: 14/255))
    }
}
