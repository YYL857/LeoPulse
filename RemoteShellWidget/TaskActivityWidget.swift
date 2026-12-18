import ActivityKit
import WidgetKit
import SwiftUI

@main
struct RemoteShellWidgetBundle: WidgetBundle {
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
            .activityBackgroundTint(Color(red: 0.04, green: 0.07, blue: 0.09))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .fill(context.state.status.tint.opacity(0.22))
                                .frame(width: 34, height: 34)
                            Image(systemName: context.state.status.symbol)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(context.state.status.tint)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text("RemoteShell")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.5))
                            Text(context.state.status.label)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Group {
                        if context.state.status.isTerminal {
                            Text(context.state.status == .done ? "完成" : "中断")
                                .font(.system(size: 13, weight: .semibold))
                        } else {
                            Text(context.state.startedAt, style: .timer)
                                .monospacedDigit()
                        }
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(context.state.status.tint)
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
                            Text("等待 \(waitingSince, style: .relative)")
                                .font(.caption2)
                                .foregroundStyle(context.state.status.tint)
                        }
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: context.state.status.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(context.state.status.tint)
            } compactTrailing: {
                Group {
                    if context.state.status.isTerminal {
                        Image(systemName: context.state.status == .done ? "checkmark" : "xmark")
                            .font(.system(size: 12, weight: .bold))
                    } else {
                        Text(context.state.startedAt, style: .timer)
                            .monospacedDigit()
                            .font(.system(size: 13, weight: .medium))
                    }
                }
                .foregroundStyle(context.state.status.tint)
                .frame(maxWidth: 46, alignment: .trailing)
            } minimal: {
                ZStack {
                    Circle()
                        .fill(context.state.status.tint.opacity(0.25))
                        .frame(width: 26, height: 26)
                    Image(systemName: context.state.status.symbol)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(context.state.status.tint)
                }
            }
            .keylineTint(context.state.status.tint)
            .widgetURL(URL(string: "remoteshell://task"))
        }
    }
}

/// 锁屏 / 通知中心的实时活动卡片
struct LockScreenLiveView: View {
    let title: String
    let state: TaskActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(state.status.tint.opacity(0.24))
                    .frame(width: 40, height: 40)
                Image(systemName: state.status.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(state.status.tint)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("RemoteShell")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.5))
                    Text(state.status.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(state.status.tint)
                }
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(state.detail.isEmpty ? " " : state.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Group {
                if state.status.isTerminal {
                    Text(state.status == .done ? "完成" : "中断")
                        .font(.system(size: 13, weight: .semibold))
                } else {
                    Text(state.startedAt, style: .timer)
                        .monospacedDigit()
                        .font(.system(size: 15, weight: .medium))
                }
            }
            .foregroundStyle(state.status.tint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            LinearGradient(
                colors: [
                    state.status.tint.opacity(0.16),
                    Color.white.opacity(0.03)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }
}
