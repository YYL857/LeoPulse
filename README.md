# RemoteShell

WorkBuddy 任务状态的 iOS 壳子：把任务进度挂到 **灵动岛 / 锁屏实时活动**，并支持在手机端回传交互（回复、批准、拒绝、停止）。

> 当前阶段：壳子 MVP（本机演示已完整可用，PC 端 WebSocket 中继协议已约定，中继服务下一步实现）。

## 目录结构

```
RemoteShell/
├── project.yml                     # XcodeGen 工程描述（App + Widget 两个 target）
├── Shared/
│   ├── TaskActivityAttributes.swift   # 实时活动数据结构 + 中继协议定义
│   └── TaskStatus+Color.swift         # 状态配色
├── RemoteShell/                    # App target
│   ├── RemoteShellApp.swift
│   ├── ContentView.swift           # 主界面（状态卡 / 交互卡 / 中继连接 / 本机演示）
│   ├── LiveActivityController.swift # 实时活动创建、更新、结束
│   └── RelayClient.swift           # WebSocket 客户端
├── RemoteShellWidget/              # Widget Extension（灵动岛 / 锁屏）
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

## 构建出 IPA（零成本，无需 Mac）

1. 在 GitHub 新建仓库（例如 `RemoteShell`，建议 **Public**，Actions 免费无额度限制）。
2. 把本目录推上去，进入仓库 **Actions → Build unsigned IPA → Run workflow**。
3. 等约 3–5 分钟，在本次运行页面底部下载产物 `RemoteShell-unsigned-ipa`（内含 `RemoteShell.ipa`）。

## 安装到 iPhone（免费 7 天签名）

1. Windows 安装 [Apple Devices](https://apps.microsoft.com/)（Microsoft Store 搜索）与 [Sideloadly](https://sideloadly.io)。
2. 数据线连 iPhone，手机点「信任」。
3. Sideloadly 选择 `RemoteShell.ipa`，填 Apple ID，点 Start；输入双重验证码。
4. iPhone：设置 → 通用 → VPN 与设备管理 → 信任开发者证书；设置 → 隐私与安全性 → 开启「开发者模式」并重启。
5. 打开 App，点「挂上灵动岛」，再点「等回复 / 等审批 / 中断」测试灵动岛与锁屏效果。

> 说明：免费签名有效期 7 天，到期后重新用 Sideloadly 签名覆盖安装即可，数据保留。免费签名不带 APNs 推送能力，实时活动的远程更新需后续改用局域网前台拉取或付费账号；本机演示不受影响。

## 下一步

- [ ] PC 端中继服务（读取 WorkBuddy 任务状态 → 局域网 WebSocket 广播）
- [ ] App 后台保活策略与局域网重连
- [ ] 任务列表页、历史记录
