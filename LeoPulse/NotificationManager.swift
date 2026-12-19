import Foundation
import UserNotifications

/// 本地通知：App 在后台（由静音音频保活）收到需要注意的状态时，
/// 由本机直接弹出锁屏/横幅通知（不依赖 APNs，免费签名也能用）。
final class NotificationManager {
    static let shared = NotificationManager()

    private var lastKey = ""

    private init() {}

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func notify(for status: TaskStatus, title: String, detail: String) {
        let key = "\(status.rawValue)|\(title)|\(detail)"
        guard key != lastKey else { return }

        let content = UNMutableNotificationContent()
        switch status {
        case .waitingReply:
            content.title = "💬 WorkBuddy 需要你回复"
            content.sound = .default
        case .waitingApproval:
            content.title = "✋ 等你审批"
            content.sound = .default
        case .failed:
            content.title = "⚠️ 任务中断"
            content.sound = .default
        case .done:
            content.title = "✅ 任务完成"
            content.sound = nil
        default:
            return
        }
        lastKey = key
        content.body = detail.isEmpty ? title : "\(title)\n\(detail)"
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
