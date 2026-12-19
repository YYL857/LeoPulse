import Foundation
import ActivityKit

/// 任务状态，与 PC 端中继的 JSON `status` 字段保持一致。
enum TaskStatus: String, Codable, Hashable {
    case idle
    case running
    case waitingReply
    case waitingApproval
    case done
    case failed

    /// 中文标签
    var label: String {
        switch self {
        case .idle: return "待命"
        case .running: return "进行中"
        case .waitingReply: return "等待回复"
        case .waitingApproval: return "等待审批"
        case .done: return "已完成"
        case .failed: return "任务中断"
        }
    }

    /// SF Symbol 图标名
    var symbol: String {
        switch self {
        case .idle: return "circle.fill"
        case .running: return "waveform.path.ecg"
        case .waitingReply: return "bubble.left.and.bubble.right.fill"
        case .waitingApproval: return "hand.raised.fill"
        case .done: return "checkmark"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    /// 是否处于需要用户介入的状态
    var needsAttention: Bool {
        self == .waitingReply || self == .waitingApproval || self == .failed
    }

    /// 是否已终结
    var isTerminal: Bool {
        self == .done || self == .failed
    }
}

/// 灵动岛 / 锁屏实时活动的数据结构。
/// Attributes 为整个活动周期不变的字段，ContentState 为可更新字段。
struct TaskActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var status: TaskStatus
        var detail: String
        var startedAt: Date
        var waitingSince: Date?
        /// 电脑端主机名（由中继下发，例如 P15）
        var device: String?
        /// 极光流动相位 0..1：Live Activity 不能自己跑动画，由 App 定时推帧驱动背景流动
        var phase: Double?

        init(status: TaskStatus, detail: String, startedAt: Date = Date(), waitingSince: Date? = nil, device: String? = nil, phase: Double? = nil) {
            self.status = status
            self.detail = detail
            self.startedAt = startedAt
            self.waitingSince = waitingSince
            self.device = device
            self.phase = phase
        }
    }

    /// 任务标题（例如：整理本周周报）
    var taskTitle: String
}

/// 手机与 PC 中继之间的文本协议（WebSocket 文本帧，JSON）。
enum RelayProtocol {
    /// PC -> 手机：状态更新
    /// {"event":"state","title":"...","status":"waitingReply","detail":"..."}
    struct StateEvent: Codable {
        var event: String
        var title: String
        var status: TaskStatus
        var detail: String?
        /// 电脑端主机名
        var device: String?
        /// 助手本轮最终回复的一句话摘要（任务完成时由中继下发，供卡片展示）
        var reply: String?
    }

    /// 手机 -> PC：用户交互回传
    /// {"event":"command","action":"approve|reject|reply|stop","text":"..."}
    struct CommandEvent: Codable {
        var event: String
        var action: String
        var text: String?
    }
}
