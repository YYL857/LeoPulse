import Foundation
import UserNotifications

/// 本地通知：App 在后台（由静音音频保活）收到需要注意的状态时，
/// 由本机直接弹出锁屏/横幅通知（不依赖 APNs，免费签名也能用）。
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private var lastKey = ""
    private(set) var authGranted = false

    private override init() {
        super.init()
    }

    func installDelegate() {
        UNUserNotificationCenter.current().delegate = self
    }

    /// 允许 App 在前台时也显示通知横幅（默认前台会被系统静默吞掉）
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func requestAuthorization() {
        installDelegate()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            Task { @MainActor in self?.authGranted = granted }
        }
    }

    /// 返回是否成功提交（提交后系统立即展示；失败常见原因：未授权通知）
    @discardableResult
    func notify(for status: TaskStatus, title: String, detail: String) -> Bool {
        guard authGranted else { return false }
        let key = "\(status.rawValue)|\(title)|\(detail)"
        guard key != lastKey else { return false }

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
            return false
        }
        lastKey = key
        content.body = detail.isEmpty ? title : "\(title)\n\(detail)"
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
        return true
    }
}
