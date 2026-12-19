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
            // 卡片铺满整个实时活动区域：底色与卡片最深处一致，避免圆角处露出缝隙；
            // 不再额外留透明边距（系统在透明区域垫的材质会显示成上下两条灰带）
            .activityBackgroundTint(Color(red: 5/255, green: 8/255, blue: 10/255))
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
                            LionMarkView(color: Color.white)
                                .frame(width: 23, height: 17)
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

/// 锁屏 / 通知中心实时活动卡：烟熏黑玻璃 + 流动极光 + 折射描边
struct LockScreenLiveView: View {
    let title: String
    let state: TaskActivityAttributes.ContentState

    private var deviceLabel: String {
        if let d = state.device, !d.isEmpty { return d }
        return "我的电脑"
    }

    private var isIdle: Bool { state.status == .idle }

    var body: some View {
        let palette = state.status.fluid
        HStack(alignment: .center, spacing: 12) {
            // 状态徽标：改成 App 的像素赤狮 logo（此前是状态 SF Symbol）
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.white.opacity(0.16))
                    .frame(width: 40, height: 40)
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Color.white.opacity(0.30), lineWidth: 0.9)
                    .frame(width: 40, height: 40)
                LionMarkView(color: Color.white)
                    .frame(width: 28, height: 20)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .center, spacing: 6) {
                    Text("LEOPULSE")
                        .font(.system(size: 9.5, weight: .heavy))
                        .tracking(1.3)
                        .foregroundStyle(.white.opacity(0.62))
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.white.opacity(0.95))
                            .frame(width: 5, height: 5)
                        Text(state.status.label)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.95))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.white.opacity(0.18), in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.7))
                    if !isIdle {
                        Group {
                            if state.status.isTerminal {
                                Text(state.status == .done ? "完成" : "中断")
                            } else {
                                Text(state.startedAt, style: .timer)
                                    .monospacedDigit()
                            }
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                    }
                }
                Text(title)
                    .font(.system(size: 17.5, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(state.detail.isEmpty ? " " : state.detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.70))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    HStack(spacing: 3) {
                        Image(systemName: "laptopcomputer")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(deviceLabel)
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.56))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            LiquidGlassBackground(palette: palette, phase: state.phase ?? 0)
                // 文字下方压一层暗色渐变，避免极光亮处过曝导致白字看不清
                .overlay(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.42),
                            Color.black.opacity(0.16)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.40),
                            Color.white.opacity(0.06),
                            palette.0.opacity(0.55),
                            Color.white.opacity(0.26)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.22), .clear],
                        startPoint: .top,
                        endPoint: .center
                    ),
                    lineWidth: 1
                )
                .padding(1)
        )
    }
}

/// 烟熏玻璃底 + 三团流动极光。
/// Live Activity 视图不会自己播放 SwiftUI 动画，所以流动由 App 定时更新 `phase` 推帧驱动（见 LiveActivityController）。
/// 三团极光沿各自轨道绕卡片快速公转：主极光 3 秒一圈、副极光反向并加倍角速度、高光错半拍；
/// 位移半径 0.30~0.40 个卡片宽度（约 ±110~140pt），并叠加呼吸缩放，幅度明显大于旧版静止构图。
struct LiquidGlassBackground: View {
    let palette: (Color, Color, Color)
    let phase: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let t = phase * 2 * Double.pi
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 13/255, green: 19/255, blue: 21/255),
                        Color(red: 5/255, green: 8/255, blue: 10/255)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                AuroraBlob(
                    color: palette.0.opacity(0.78),
                    size: w * 0.78,
                    x: CGFloat(cos(t)) * w * 0.34,
                    y: CGFloat(sin(t)) * w * 0.26 + h * 0.04,
                    scale: 1.0 + 0.18 * CGFloat(sin(2 * t + 0.6)),
                    blur: 27
                )
                AuroraBlob(
                    color: palette.1.opacity(0.55),
                    size: w * 0.62,
                    x: CGFloat(cos(-2 * t + 1.1)) * w * 0.38,
                    y: CGFloat(sin(-2 * t + 1.1)) * w * 0.21 - h * 0.08,
                    scale: 1.0 + 0.15 * CGFloat(cos(2 * t)),
                    blur: 25
                )
                AuroraBlob(
                    color: palette.2.opacity(0.28),
                    size: w * 0.42,
                    x: CGFloat(cos(t + 2.2)) * w * 0.30,
                    y: CGFloat(sin(t + 2.2)) * w * 0.24 + h * 0.10,
                    scale: 1.0 + 0.18 * CGFloat(sin(t + 1.0)),
                    blur: 21
                )
            }
        }
    }
}

/// 单团极光：位置、缩放都是 phase 的连续函数，App 每推一帧就移动到下一位置。
private struct AuroraBlob: View {
    let color: Color
    let size: CGFloat
    let x: CGFloat
    let y: CGFloat
    let scale: CGFloat
    let blur: CGFloat

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .scaleEffect(scale)
            .blur(radius: blur)
            .offset(x: x, y: y)
    }
}
