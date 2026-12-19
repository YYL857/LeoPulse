import SwiftUI

extension TaskStatus {
    /// 状态主色（浅色纸张界面上的圆点、文字、按钮用色）
    var tint: Color {
        switch self {
        case .idle: return Color(red: 128/255, green: 150/255, blue: 140/255)
        case .running: return Color(red: 46/255, green: 158/255, blue: 134/255)
        case .waitingReply: return Color(red: 194/255, green: 138/255, blue: 28/255)
        case .waitingApproval: return Color(red: 122/255, green: 91/255, blue: 214/255)
        case .done: return Color(red: 47/255, green: 143/255, blue: 78/255)
        case .failed: return Color(red: 199/255, green: 66/255, blue: 59/255)
        }
    }

    /// 任务卡右上角的英文小标签
    var stamp: String {
        switch self {
        case .idle: return "STANDBY"
        case .running: return "EXECUTING"
        case .waitingReply: return "NEEDS REPLY"
        case .waitingApproval: return "NEEDS APPROVAL"
        case .done: return "COMPLETED"
        case .failed: return "INTERRUPTED"
        }
    }

    /// 底部黑色大按钮的标题
    var holdTitle: String {
        switch self {
        case .idle: return "待命中"
        case .running: return "任务运行中"
        case .waitingReply: return "回复 Agent"
        case .waitingApproval: return "批准执行"
        case .failed: return "重试任务"
        case .done: return "已完成"
        }
    }

    /// 液态玻璃流体极光配色：主色 / 副色 / 浅高光
    var fluid: (Color, Color, Color) {
        switch self {
        case .idle:
            return (Color(red: 132/255, green: 196/255, blue: 182/255),
                    Color(red: 108/255, green: 156/255, blue: 172/255),
                    Color(red: 214/255, green: 234/255, blue: 228/255))
        case .running:
            return (Color(red: 64/255, green: 225/255, blue: 168/255),
                    Color(red: 54/255, green: 160/255, blue: 255/255),
                    Color(red: 214/255, green: 255/255, blue: 240/255))
        case .waitingReply:
            return (Color(red: 255/255, green: 188/255, blue: 72/255),
                    Color(red: 255/255, green: 106/255, blue: 58/255),
                    Color(red: 255/255, green: 236/255, blue: 200/255))
        case .waitingApproval:
            return (Color(red: 170/255, green: 132/255, blue: 255/255),
                    Color(red: 72/255, green: 110/255, blue: 255/255),
                    Color(red: 255/255, green: 206/255, blue: 244/255))
        case .failed:
            return (Color(red: 255/255, green: 96/255, blue: 88/255),
                    Color(red: 255/255, green: 138/255, blue: 54/255),
                    Color(red: 255/255, green: 204/255, blue: 196/255))
        case .done:
            return (Color(red: 98/255, green: 232/255, blue: 140/255),
                    Color(red: 40/255, green: 200/255, blue: 190/255),
                    Color(red: 224/255, green: 255/255, blue: 232/255))
        }
    }
}

/// 纸张编辑风主题色板
enum Theme {
    static let paper = Color(red: 245/255, green: 244/255, blue: 239/255)      // #F5F4EF 纸底
    static let paperCard = Color(red: 251/255, green: 250/255, blue: 246/255)  // #FBFAF6 卡片
    static let chipBg = Color(red: 241/255, green: 239/255, blue: 233/255)     // #F1EFE9 输入底
    static let ink = Color(red: 20/255, green: 20/255, blue: 16/255)           // #141410 墨色
    static let ink2 = Color(red: 20/255, green: 20/255, blue: 16/255).opacity(0.62)
    static let ink3 = Color(red: 20/255, green: 20/255, blue: 16/255).opacity(0.4)
    static let hairline = Color(red: 20/255, green: 20/255, blue: 16/255).opacity(0.1)
    static let lionRed = Color(red: 224/255, green: 35/255, blue: 14/255)      // #E0230E 赤狮红
}
