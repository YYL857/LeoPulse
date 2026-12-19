import ActivityKit
import Foundation
import Combine

/// 负责本机实时活动（灵动岛 / 锁屏）的创建、更新与结束。
@MainActor
final class LiveActivityController: ObservableObject {

    @Published private(set) var isActive = false
    @Published private(set) var activityID: String?
    @Published var lastError: String?

    private var activity: Activity<TaskActivityAttributes>?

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
            let content = ActivityContent(state: state, staleDate: nil)
            let created = try Activity.request(attributes: attributes, content: content, pushType: nil)
            activity = created
            activityID = created.id
            isActive = true
            lastError = nil
        } catch {
            lastError = "启动失败：\(error.localizedDescription)"
            isActive = false
        }
    }

    /// 更新当前活动的内容。
    func update(state: TaskActivityAttributes.ContentState) async {
        guard let activity else { return }
        await activity.update(ActivityContent(state: state, staleDate: nil))
    }

    /// 结束当前活动；finalState 为空时立即移除卡片。
    func end(finalState: TaskActivityAttributes.ContentState? = nil) async {
        guard let activity else { return }
        if let finalState {
            await activity.end(
                ActivityContent(state: finalState, staleDate: nil),
                dismissalPolicy: .after(Date().addingTimeInterval(8))
            )
        } else {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        self.activity = nil
        isActive = false
        activityID = nil
    }
}
