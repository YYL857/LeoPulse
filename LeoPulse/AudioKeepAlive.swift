import AVFoundation
import Foundation

/// 后台音频保活：
/// 循环播放一段完全静音的音频（与其它 App 音频混音，不外放、不打断音乐），
/// 让 App 在锁屏 / 切到后台后不被 iOS 挂起，从而保持中继 WebSocket 在线、
/// 实时活动与「等待回复」卡片可以持续更新。
final class AudioKeepAlive {
    static let shared = AudioKeepAlive()

    private var player: AVAudioPlayer?
    private(set) var isRunning = false

    private init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
    }

    func start() {
        // 实验：暂停后台静音保活音频，验证“活跃的音频会话是否把锁定屏通知的展示压住”
        return
        guard !isRunning else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            // playback + mixWithOthers：静音循环，不打断用户正在听的音乐 / 播客
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let p = try AVAudioPlayer(data: Self.silentWAV(seconds: 1.0))
            p.numberOfLoops = -1
            p.volume = 0.02 // 数据本身是全 0 振幅，调小音量只为避免被系统判定为无输出
            p.prepareToPlay()
            p.play()
            player = p
            isRunning = true
        } catch {
            isRunning = false
        }
    }

    func stop() {
        player?.stop()
        player = nil
        isRunning = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    @objc private func handleInterruption(_ note: Notification) {
        guard isRunning,
              let info = note.userInfo,
              let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .ended {
            try? AVAudioSession.sharedInstance().setActive(true)
            player?.play()
        }
    }

    /// 生成 1 秒 8kHz 16bit 单声道静音 WAV（全 0 采样）。
    private static func silentWAV(seconds: Double) -> Data {
        let sampleRate = 8000
        let frames = Int(Double(sampleRate) * seconds)
        let dataSize = frames * 2
        var d = Data()
        func append(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func le32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func le16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        append("RIFF"); le32(UInt32(36 + dataSize)); append("WAVE")
        append("fmt "); le32(16); le16(1); le16(1)
        le32(UInt32(sampleRate)); le32(UInt32(sampleRate * 2)); le16(2); le16(16)
        append("data"); le32(UInt32(dataSize))
        d.append(Data(count: dataSize))
        return d
    }
}
