import Foundation
import UserNotifications

/// 本地通知：App 在后台（由静音音频保活）收到需要注意的状态时，
/// 由本机直接弹出锁屏/横幅通知（不依赖 APNs，免费签名也能用）。
///
/// 等待回复/审批期间不假设「提交一次系统就会准时展示」：会用 DispatchSourceTimer
/// 每 2 秒用同一标识重新提交一次同一条通知（新的一次展示尝试），直到状态解除。
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private var lastKey = ""
    private(set) var authGranted = false
    /// 把诊断文本回传中继（由 ContentView 注入），只用于排查通知为何不弹
    var onDiag: ((String) -> Void)?

    /// 等待期间重发通知用的定时器（GCD 定时器，后台也走）
    private var resendTimer: DispatchSourceTimer?
    private var waitingID = ""
    private var resendCount = 0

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

    /// 构造通知内容；非需提醒类状态返回 nil
    private func makeContent(for status: TaskStatus, title: String, detail: String) -> UNMutableNotificationContent? {
        let content = UNMutableNotificationContent()
        switch status {
        case .waitingReply:
            content.title = "💬 WorkBuddy 需要你回复"
            content.sound = UNNotificationSound(named: UNNotificationSoundName("waiting_alert.wav"))
        case .waitingApproval:
            content.title = "✋ 等你审批"
            content.sound = UNNotificationSound(named: UNNotificationSoundName("waiting_alert.wav"))
        case .failed:
            content.title = "⚠️ 任务中断"
            content.sound = .default
        case .done:
            content.title = "✅ 任务完成"
            content.sound = nil
        default:
            return nil
        }
        content.body = detail.isEmpty ? title : "\(title)\n\(detail)"
        return content
    }

    private func submit(content: UNMutableNotificationContent, identifier: String, status: TaskStatus, logDelivery: Bool) {
        // 走系统调度路径（1 秒定时触发），避免后台常驻音频时“立即提交”展示时机异常
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        let rid = status.rawValue
        UNUserNotificationCenter.current().add(request) { [weak self] error in
            if logDelivery {
                self?.diag("add-done \(rid) err=\(error?.localizedDescription ?? "-")")
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
                    UNUserNotificationCenter.current().getDeliveredNotifications { items in
                        let mine = items.filter { $0.request.identifier == identifier }.count
                        self?.diag("delivered \(rid) total=\(items.count) mine=\(mine)")
                    }
                }
            }
        }
    }

    /// 状态变化时调用：返回是否成功提交（去重后的首次通知）
    @discardableResult
    func notify(for status: TaskStatus, title: String, detail: String) -> Bool {
        guard authGranted else { return false }
        let key = "\(status.rawValue)|\(title)|\(detail)"
        guard key != lastKey else { return false }
        guard let content = makeContent(for: status, title: title, detail: detail) else { return false }
        lastKey = key
        submit(content: content, identifier: UUID().uuidString, status: status, logDelivery: true)
        return true
    }

    // MARK: - 等待期间周期性重发（同一标识，反复“尝试展示”）

    /// 等待回复/审批期间：立刻提交一次，并且每 2 秒用同一个标识重新提交同一条通知，
    /// 直到 stopWaitingResend() 被调用（收到新状态 / 回到前台 / 断连）。
    /// 这样即使某一次提交后系统没有立刻展示，后续也会不断出现新的展示机会。
    func startWaitingResend(for status: TaskStatus, title: String, detail: String) {
        stopWaitingResend()
        guard authGranted, let content = makeContent(for: status, title: title, detail: detail) else { return }
        let id = "leopulse-waiting-\(status.rawValue)"
        waitingID = id
        resendCount = 0
        submit(content: content, identifier: id, status: status, logDelivery: false)

        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .userInitiated))
        timer.schedule(deadline: .now() + 2.0, repeating: 2.0)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.resendCount += 1
            self.submit(content: content, identifier: id, status: status, logDelivery: false)
        }
        timer.resume()
        resendTimer = timer
        diag("resend-start \(status.rawValue) id=\(id)")
    }

    func stopWaitingResend() {
        if resendTimer != nil || resendCount > 0 {
            diag("resend-stop count=\(resendCount)")
        }
        resendTimer?.cancel()
        resendTimer = nil
        resendCount = 0
        waitingID = ""
    }
}
