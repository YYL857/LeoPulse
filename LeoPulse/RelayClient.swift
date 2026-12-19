import Foundation
import Combine

/// 与 PC 端 WebSocket 中继的最简客户端。
/// 协议见 Shared/TaskActivityAttributes.swift 中的 RelayProtocol。
@MainActor
final class RelayClient: ObservableObject {

    @Published var isConnected = false
    @Published var statusText = "未连接"
    @Published var lastError: String?

    /// 收到 PC 推送的状态事件时回调
    var onState: ((RelayProtocol.StateEvent) -> Void)?

    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var lastAddress: String?
    private var autoReconnect = false
    private var retryScheduled = false
    private var pingTask: Task<Void, Never>?

    func connect(to address: String) {
        disconnect()
        lastError = nil
        guard let url = URL(string: address), let scheme = url.scheme,
              scheme == "ws" || scheme == "wss" else {
            statusText = "地址无效"
            lastError = "请输入 ws:// 开头的地址，例如 ws://192.168.1.10:8765"
            return
        }
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = false
        let s = URLSession(configuration: config)
        session = s
        let t = s.webSocketTask(with: url)
        task = t
        lastAddress = address
        autoReconnect = true
        statusText = "连接中…"
        t.resume()

        // 用 ping 判断是否真正连上
        t.sendPing { [weak self] error in
            Task { @MainActor in
                guard let self, self.task === t else { return }
                if let error {
                    self.isConnected = false
                    self.statusText = "连接失败"
                    self.lastError = error.localizedDescription
                    self.scheduleReconnect(for: t)
                } else {
                    self.isConnected = true
                    self.statusText = "已连接"
                    AudioKeepAlive.shared.start()
                }
            }
        }
        listen(on: t)
        startPing(for: t)
    }

    /// 每 45 秒发一次 ping：及时发现“假在线”（系统把连接静默掐断但未报错），触发重连。
    /// 间隔从 15 秒放宽到 45 秒：原来与中继的 20 秒 ping 叠加，平均每 8 秒就唤醒一次 Wi-Fi 射频，是后台常驻功耗的大头。
    private func startPing(for socket: URLSessionWebSocketTask) {
        pingTask?.cancel()
        pingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                guard let self, self.task === socket, self.isConnected else { return }
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    socket.sendPing { error in
                        if error != nil {
                            Task { @MainActor in
                                self.isConnected = false
                                self.statusText = "连接断开"
                                self.scheduleReconnect(for: socket)
                            }
                        }
                        cont.resume()
                    }
                }
            }
        }
    }

    func disconnect() {
        autoReconnect = false
        pingTask?.cancel()
        pingTask = nil
        AudioKeepAlive.shared.stop()
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
        isConnected = false
        statusText = "未连接"
    }

    /// 连接断开（例如 App 被系统挂起后恢复）时，自动重连，避免每次都要手动点连接
    private func scheduleReconnect(for failedTask: URLSessionWebSocketTask) {
        guard autoReconnect, !retryScheduled, let addr = lastAddress else { return }
        retryScheduled = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard let self else { return }
            self.retryScheduled = false
            guard self.autoReconnect, self.lastAddress == addr, !self.isConnected else { return }
            self.connect(to: addr)
        }
    }

    /// 向 PC 回传交互指令：approve / reject / reply / stop
    func send(action: String, text: String? = nil) {
        guard let task else { return }
        let payload = RelayProtocol.CommandEvent(event: "command", action: action, text: text)
        guard let data = try? JSONEncoder().encode(payload),
              let json = String(data: data, encoding: .utf8) else { return }
        task.send(.string(json)) { [weak self] error in
            guard let error else { return }
            Task { @MainActor in
                self?.lastError = "发送失败：\(error.localizedDescription)"
            }
        }
    }

    /// 向中继回报本机诊断信息（写入中继日志，便于电脑端排查卡片/实时活动问题）
    func sendDiag(_ text: String) {
        guard let task else { return }
        guard let data = try? JSONSerialization.data(withJSONObject: ["event": "diag", "text": text]),
              let json = String(data: data, encoding: .utf8) else { return }
        task.send(.string(json)) { _ in }
    }

    private func listen(on task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.task === task else { return }
                switch result {
                case .success(let message):
                    self.isConnected = true
                    self.statusText = "已连接"
                    AudioKeepAlive.shared.start()
                    switch message {
                    case .string(let text):
                        self.decode(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) { self.decode(text) }
                    @unknown default:
                        break
                    }
                    self.listen(on: task)
                case .failure(let error):
                    self.isConnected = false
                    self.statusText = "连接断开"
                    self.lastError = error.localizedDescription
                    self.scheduleReconnect(for: task)
                }
            }
        }
    }

    private func decode(_ text: String) {
        guard let data = text.data(using: .utf8),
              let event = try? JSONDecoder().decode(RelayProtocol.StateEvent.self, from: data),
              event.event == "state" else { return }
        onState?(event)
    }
}
