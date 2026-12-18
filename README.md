# LeoPulse

WorkBuddy 任务状态的 iOS 壳子：把任务进度挂到 **灵动岛 / 锁屏实时活动**，并支持在手机端回传交互（回复、批准、拒绝、停止）。

> 当前阶段：壳子 MVP（本机演示已完整可用，PC 端 WebSocket 中继协议已约定，中继服务下一步实现）。

## 目录结构

```
LeoPulse/
├── project.yml                     # XcodeGen 工程描述（App + Widget 两个 target）
├── Shared/
│   ├── TaskActivityAttributes.swift   # 实时活动数据结构 + 中继协议定义
│   └── TaskStatus+Color.swift         # 状态配色
├── LeoPulse/                    # App target
│   ├── LeoPulseApp.swift
│   ├── ContentView.swift           # 主界面（状态卡 / 交互卡 / 中继连接 / 本机演示）
│   ├── LiveActivityController.swift # 实时活动创建、更新、结束
│   └── RelayClient.swift           # WebSocket 客户端
├── LeoPulseWidget/              # Widget Extension（灵动岛 / 锁屏）
│   └── TaskActivityWidget.swift
└── .github/workflows/ios-build.yml  # 云端 macOS 构建，产出未签名 IPA
```

## 技术选型

- **Swift 5.9 + SwiftUI**，最低 iOS 17.0
- **ActivityKit + WidgetKit**：灵动岛（展开 / 紧凑 / 最小）与锁屏卡片
- **XcodeGen**：用 `project.yml` 描述工程，避免手写 `.xcodeproj`
- 手机与电脑通信：局域网 WebSocket（`ws://<电脑IP>:8765`），JSON 文本帧

## 中继协议（已约定）

PC → 手机：

```json
{"event":"state","title":"整理本周工作周报","status":"waitingReply","detail":"关于导出格式，需要你确认"}
```

`status` 取值：`running` | `waitingReply` | `waitingApproval` | `done` | `failed`

手机 → PC：

```json
{"event":"command","action":"reply","text":"用 Markdown 导出"}
```

`action` 取值：`reply` | `approve` | `reject` | `stop`

