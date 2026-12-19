import AVFoundation
import AudioToolbox
import Foundation

/// 后台音频保活：
/// 循环播放一段完全静音的音频（与其它 App 音频混音，不外放、不打断音乐），
/// 让 App 在锁屏 / 切到后台后不被 iOS 挂起，从而保持中继 WebSocket 在线、
/// 实时活动与「等待回复」卡片可以持续更新。
final class AudioKeepAlive {
    static let shared = AudioKeepAlive()

    private var player: AVAudioPlayer?
    private var chimePlayer: AVAudioPlayer?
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
        stopAlertLoop()
        player?.stop()
        player = nil
        chimePlayer?.stop()
        chimePlayer = nil
        isRunning = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - 等待类提醒（连续提示音 + 震动，直到状态解除）

    private var alertTimer: Timer?

    /// 等待回复/审批期间的持续提醒：立刻响一次，之后每 4 秒再响一次，
    /// 直到收到新的状态、回到前台或断开连接。避免用户在电脑前忙着时错过首次提醒。
    @discardableResult
    func startAlertLoop() -> String {
        let info = playChime()
        if alertTimer == nil {
            let t = Timer(timeInterval: 4.0, repeats: true) { [weak self] _ in
                _ = self?.playChime()
            }
            RunLoop.main.add(t, forMode: .common)
            alertTimer = t
        }
        return info + " loop=on"
    }

    func stopAlertLoop() {
        alertTimer?.invalidate()
        alertTimer = nil
    }

    /// 本机提示音 + 震动：不依赖系统通知的展示/亮屏，只要保活会话还在就能立刻出声、震动。
    /// 返回一段诊断描述（播放是否成功、媒体音量、是否在播）。
    @discardableResult
    func playChime() -> String {
        var ok = false
        var playing = false
        do {
            let p = try AVAudioPlayer(data: Self.chimeWAV())
            p.volume = 1.0
            p.prepareToPlay()
            ok = p.play()
            chimePlayer = p
            playing = p.isPlaying
        } catch {
            ok = false
        }
        // 连续两下震动，比单下更容易被注意到
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
        let vol = AVAudioSession.sharedInstance().outputVolume
        return "chime=\(ok) playing=\(playing) vol=\(String(format: "%.2f", vol))"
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

    /// 生成一段更醒目的四音提示音（A5→E6→A5→E6，约 0.55 秒）的 22.05kHz 16bit 单声道 WAV。
    private static func chimeWAV() -> Data {
        let sampleRate = 22050
        let notes: [(freq: Double, dur: Double)] = [(880.0, 0.11), (1318.51, 0.11), (880.0, 0.11), (1318.51, 0.24)]
        var samples: [Int16] = []
        for note in notes {
            let n = Int(Double(sampleRate) * note.dur)
            for i in 0..<n {
                let t = Double(i) / Double(sampleRate)
                let attack = min(1.0, Double(i) / (Double(sampleRate) * 0.006))
                let release = max(0.0, 1.0 - Double(i) / Double(n))
                let env = attack * release
                let v = sin(2 * .pi * note.freq * t) * 0.94 * env
                samples.append(Int16(max(-1.0, min(1.0, v)) * 32767))
            }
        }
        let dataSize = samples.count * 2
        var d = Data()
        func append(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func le32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func le16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        append("RIFF"); le32(UInt32(36 + dataSize)); append("WAVE")
        append("fmt "); le32(16); le16(1); le16(1)
        le32(UInt32(sampleRate)); le32(UInt32(sampleRate * 2)); le16(2); le16(16)
        append("data"); le32(UInt32(dataSize))
        for s in samples {
            var x = s.littleEndian
            withUnsafeBytes(of: &x) { d.append(contentsOf: $0) }
        }
        return d
    }
}
