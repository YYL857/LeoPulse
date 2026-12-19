import AVFoundation
import AudioToolbox
import Foundation

/// 后台音频保活：
/// 循环播放一段完全静音的音频（与其它 App 音频混音，不外放、不打断音乐），
/// 让 App 在锁屏 / 切到后台后不被 iOS 挂起，从而保持中继 WebSocket 在线、
/// 实时活动与「等待回复」卡片可以持续更新。
/// 等待回复/审批期间，同一会话里再循环播放一段「提示音 + 间隔」的告警音，保证手机持续可感知。
final class AudioKeepAlive {
    static let shared = AudioKeepAlive()

    private var player: AVAudioPlayer?
    private var chimePlayer: AVAudioPlayer?
    private var alertPlayer: AVAudioPlayer?
    private(set) var isRunning = false
    private(set) var isAlerting = false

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

    // MARK: - 等待类提醒（循环告警音 + 震动，直到状态解除）

    /// 循环告警：启动一个自带静音间隔的提示音循环播放器（2.6 秒一轮，内嵌四音提示音），
    /// 由 AVAudioPlayer 自己循环，不依赖定时器/系统通知展示；只要保活会话活着就会一直响。
    /// 直到收到新的状态、打开 App 或断开连接时由 stopAlertLoop() 停止。
    @discardableResult
    func startAlertLoop() -> String {
        var ok = false
        if alertPlayer == nil {
            // 锁屏一段时间后系统可能已停用音频会话：先重新激活并确保保活循环仍在播，
            // 否则 play() 会返回 true 却没有实际输出
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
            if let keep = player, !keep.isPlaying { keep.play() }
            do {
                let p = try AVAudioPlayer(data: Self.alertPatternWAV())
                p.numberOfLoops = -1
                p.volume = 1.0
                p.prepareToPlay()
                ok = p.play()
                alertPlayer = p
                isAlerting = true
            } catch {
                ok = false
            }
            // 起始再加一层系统提示音与两下震动（能出声的通道尽量都试一遍）
            AudioServicesPlayAlertSound(SystemSoundID(1007))
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
        } else {
            ok = alertPlayer?.isPlaying ?? false
        }
        let vol = AVAudioSession.sharedInstance().outputVolume
        let playing = alertPlayer?.isPlaying ?? false
        return "chime=\(ok) playing=\(playing) vol=\(String(format: "%.2f", vol)) loop=on"
    }

    func stopAlertLoop() {
        alertPlayer?.stop()
        alertPlayer = nil
        isAlerting = false
    }

    /// 单次提示音 + 震动（保留给非循环场景使用）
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
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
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
            if isAlerting { alertPlayer?.play() }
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

    /// 四音提示音采样（A5→E6→A5→E6，约 0.55 秒，22.05kHz 单声道）。
    private static func chimeSamples(sampleRate: Double) -> [Int16] {
        let notes: [(freq: Double, dur: Double)] = [(880.0, 0.11), (1318.51, 0.11), (880.0, 0.11), (1318.51, 0.24)]
        var samples: [Int16] = []
        for note in notes {
            let n = Int(sampleRate * note.dur)
            for i in 0..<n {
                let t = Double(i) / sampleRate
                let attack = min(1.0, Double(i) / (sampleRate * 0.006))
                let release = max(0.0, 1.0 - Double(i) / Double(n))
                let env = attack * release
                let v = sin(2 * .pi * note.freq * t) * 0.94 * env
                samples.append(Int16(max(-1.0, min(1.0, v)) * 32767))
            }
        }
        return samples
    }

    /// 把 16bit 单声道采样封成 WAV Data。
    private static func wavData(samples: [Int16], sampleRate: Int) -> Data {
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

    /// 单段四音提示音（约 0.55 秒）。
    private static func chimeWAV() -> Data {
        let rate = 22050
        return wavData(samples: chimeSamples(sampleRate: Double(rate)), sampleRate: rate)
    }

    /// 循环告警音：铃声式高频颤音（A6/E7 每 0.085 秒交替，响 0.95 秒）+ 0.55 秒静音，1.45 秒一轮；
    /// 比四音提示更急促、更亮，在低音量下也更容易被注意到。由播放器自循环。
    private static func alertPatternWAV() -> Data {
        let rate = 22050
        let trillDur = 0.95
        let gap = 0.55
        let total = Int(Double(rate) * (trillDur + gap))
        let n = Int(Double(rate) * trillDur)
        var samples: [Int16] = []
        samples.reserveCapacity(total)
        for i in 0..<n {
            let t = Double(i) / Double(rate)
            let seg = Int(t / 0.085)
            let freq = seg % 2 == 0 ? 1760.0 : 2093.0
            let attack = min(1.0, Double(i) / (Double(rate) * 0.005))
            let fadeOut = min(1.0, Double(n - i) / (Double(rate) * 0.04))
            let env = attack * fadeOut * 0.7
            let v = (sin(2 * .pi * freq * t) + 0.35 * sin(4 * .pi * freq * t)) * env
            samples.append(Int16(max(-1.0, min(1.0, v)) * 32767))
        }
        if samples.count < total {
            samples.append(contentsOf: [Int16](repeating: 0, count: total - samples.count))
        }
        return wavData(samples: samples, sampleRate: rate)
    }
}
