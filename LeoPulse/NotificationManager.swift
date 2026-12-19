import Foundation
import UserNotifications

/// 本地通知：App 在后台（由静音音频保活）收到需要注意的状态时，
/// 由本机直接弹出锁屏/横幅通知（不依赖 APNs，免费签名也能用）。
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private var lastKey = ""
    private(set) var authGranted = false
    /// 把诊断文本回传中继（由 ContentView 注入），只用于排查通知为何不弹
    var onDiag: ((String) -> Void)?

    private override init() {
        super.init()
    }

    func installDelegate() {
        UNUserNotificationCenter.current().delegate = self
    }

    private func diag(_ text: String) {
        let cb = onDiag
        DispatchQueue.main.async { cb?(text) }
    }

    /// 允许 App 在前台时也显示通知横幅（默认前台会被系统静默吞掉）
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        diag("willPresent \(notification.request.content.title)")
        completionHandler([.banner, .sound])
    }

    /// 用户点开通知时回报，确认通知确实弹出过
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        diag("tap \(response.notification.request.content.title)")
        completionHandler()
    }

    func requestAuthorization() {
        installDelegate()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            Task { @MainActor in
                self?.authGranted = granted
                self?.refreshAuth()
            }
        }
    }

    /// 读系统通知设置并回报中继：区分「没授权 / 只进通知中心不弹横幅 / 完全正常」
    func refreshAuth() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] st in
            let granted = st.authorizationStatus == .authorized
                || st.authorizationStatus == .provisional
                || st.authorizationStatus == .ephemeral
            let summary = "authRaw=\(st.authorizationStatus.rawValue) alert=\(st.alertSetting.rawValue) sound=\(st.soundSetting.rawValue) nc=\(st.notificationCenterSetting.rawValue) lock=\(st.lockScreenSetting.rawValue) style=\(st.alertStyle.rawValue) ts=\(st.timeSensitiveSetting.rawValue) preview=\(st.showPreviewsSetting.rawValue)"
            self?.diag("settings granted=\(granted) \(summary)")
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
        // 等待类通知标记为时效性（有该权限时会穿透专注/静默策略，没有权限时系统按普通通知处理）
        if status == .waitingReply || status == .waitingApproval {
            content.interruptionLevel = .timeSensitive
        }
        let identifier = UUID().uuidString
        // 不用 trigger:nil（立即提交），改为 1 秒后由系统通知调度器投递：
        // 走系统调度路径，避免后台常驻音频时“立即提交”类通知展示时机异常
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        let rid = status.rawValue
        UNUserNotificationCenter.current().add(request) { [weak self] error in
            // 系统受理结果：err 非空说明提交被拒
            self?.diag("add-done \(rid) err=\(error?.localizedDescription ?? "-")")
            // 1 秒后投递，2.6 秒后再查是否进了已送达队列
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
                UNUserNotificationCenter.current().getDeliveredNotifications { items in
                    let mine = items.filter { $0.request.identifier == identifier }.count
                    self?.diag("delivered \(rid) total=\(items.count) mine=\(mine)")
                }
            }
        }
        return true
    }
}
