import SwiftUI

extension TaskStatus {
    /// 状态主色：与灵动岛、App 内保持一致
    var tint: Color {
        switch self {
        case .running: return Color(red: 0.28, green: 0.93, blue: 0.78)
        case .waitingReply: return Color(red: 1.0, green: 0.78, blue: 0.30)
        case .waitingApproval: return Color(red: 0.72, green: 0.58, blue: 1.0)
        case .done: return Color(red: 0.42, green: 0.92, blue: 0.52)
        case .failed: return Color(red: 1.0, green: 0.42, blue: 0.42)
        }
    }
}
