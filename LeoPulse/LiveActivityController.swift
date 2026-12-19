import ActivityKit
import Foundation
import Combine

/// 负责本机实时活动（灵动岛 / 锁屏）的创建、更新与结束。
/// 极光背景的流动由这里定时推帧驱动：Live Activity 视图不会自己播放 SwiftUI 动画，
/// 只能由 App 每隔一小段时间用新的 `phase` 更新一次活动内容，让极光动起来。
@MainActor
final class LiveActivityController: ObservableObject {

    @Published private(set) var isActive = false
    @Published private(set) var activityID: String?
    @Published var lastError: String?

    private var activity: Activity<TaskActivityAttributes>?
    /// 最近一次业务状态（不含 phase），推帧时在其上补当前相位
    private var latestState: TaskActivityAttributes.ContentState?
    private var flowTimer: Timer?
    private var flowStart = Date()

    /// 极光绕卡片一圈的时长（秒）：放慢到 5.2 秒/圈，稳重一些
    private let flowPeriod: TimeInterval = 5.2
    /// 推帧间隔（秒）：约 12 帧/圈
    private let flowTick: TimeInterval = 0.25

    /// 设置里的开关（设置 → 极光背景流动）；为排查通知问题，默认关闭（改为 true 才推帧）
    private var flowEnabled: Bool {
        UserDefaults.standard.object(forKey: "auroraFlow") as? Bool ?? false
    }

    init() {
        // 冷启动时尝试接管尚未结束的旧活动
        if let existing = Activity<TaskActivityAttributes>.activities.first {
            activity = existing
            isActive = true
            activityID = existing.id
        }
    }

    var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// 开始一条实时活动；若已有活动则先结束旧的。
    func start(title: String, state: TaskActivityAttributes.ContentState) {
        guard areActivitiesEnabled else {
            lastError = "系统未开启实时活动（设置 → LeoPulse → 实时活动）"
            return
        }
        if let old = activity {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
            activity = nil
        }
        do {
            let attributes = TaskActivityAttributes(taskTitle: title)
            flowStart = Date()
            let content = ActivityContent(state: withPhase(state), staleDate: nil)
            let created = try Activity.request(attributes: attributes, content: content, pushType: nil)
            activity = created
            activityID = created.id
            isActive = true
            lastError = nil
            latestState = state
            startFlow()
        } catch {
            lastError = "启动失败：\(error.localizedDescription)"
            isActive = false
        }
    }

    /// 更新当前活动的内容（业务状态变化时调用）。
    func update(state: TaskActivityAttributes.ContentState) async {
        latestState = state
        guard let activity else { return }
        await activity.update(ActivityContent(state: withPhase(state), staleDate: nil))
    }

    /// 结束当前活动；finalState 为空时立即移除卡片。
    func end(finalState: TaskActivityAttributes.ContentState? = nil) async {
        guard let activity else { return }
        stopFlow()
        latestState = nil
        if let finalState {
            await activity.end(
                ActivityContent(state: withPhase(finalState), staleDate: nil),
                dismissalPolicy: .after(Date().addingTimeInterval(8))
            )
        } else {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        self.activity = nil
        isActive = false
        activityID = nil
    }

    // MARK: - 极光流动推帧

    private func currentPhase() -> Double {
        guard flowEnabled else { return 0 }
        return (Date().timeIntervalSince(flowStart) / flowPeriod).truncatingRemainder(dividingBy: 1)
    }

    private func withPhase(_ s: TaskActivityAttributes.ContentState) -> TaskActivityAttributes.ContentState {
        var c = s
        c.phase = currentPhase()
        return c
    }

    private var flowPaused = false

    /// 等待回复/审批期间暂停极光推帧（实验：避免每 0.25 秒的实时活动更新影响锁屏通知展示）
    func setFlowPaused(_ paused: Bool) {
        guard paused != flowPaused else { return }
        flowPaused = paused
        if paused {
            stopFlow()
        } else if activity != nil {
            startFlow()
        }
    }

    private func startFlow() {
        guard !flowPaused else { return }
        stopFlow()
        flowStart = Date()
        let timer = Timer(timeInterval: flowTick, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.tickFlow() }
        }
        RunLoop.main.add(timer, forMode: .common)
        flowTimer = timer
    }

    private func stopFlow() {
        flowTimer?.invalidate()
        flowTimer = nil
    }

    private func tickFlow() async {
        guard !flowPaused, flowEnabled, let activity, let latest = latestState else { return }
        await activity.update(ActivityContent(state: withPhase(latest), staleDate: nil))
    }
}
