import AVFoundation
import UIKit

/// Beeps and taps that speed up as the phone nears the target.
@MainActor
final class AimFeedback {
    private var last = Date.distantPast
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    private lazy var near = AimFeedback.player(880)
    private lazy var hit = AimFeedback.player(1320)

    func prepare() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        haptic.prepare()
    }

    func tick(_ degreesOff: Double) {
        let gap = degreesOff < 2 ? 0.15 : min(1.2, 0.2 + degreesOff / 60), now = Date()
        guard now.timeIntervalSince(last) > gap else { return }
        last = now
        let p = degreesOff < 2 ? hit : near
        p?.currentTime = 0
        p?.play()
        haptic.impactOccurred(intensity: degreesOff < 2 ? 1 : 0.6)
    }

    /// A 70 ms tone, built in memory as a WAV file.
    private static func player(_ hz: Double) -> AVAudioPlayer? {
        let rate = 22050, count = rate * 7 / 100
        var d = Data()
        func put32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func put16(_ v: Int) { withUnsafeBytes(of: Int16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); put32(36 + count * 2)
        d.append(contentsOf: Array("WAVEfmt ".utf8)); put32(16); put16(1); put16(1); put32(rate); put32(rate * 2); put16(2); put16(16)
        d.append(contentsOf: Array("data".utf8)); put32(count * 2)
        for i in 0..<count {
            let fade = min(1, Double(min(i, count - i)) / 200)
            put16(Int(sin(2 * .pi * hz * Double(i) / Double(rate)) * 12000 * fade))
        }
        let p = try? AVAudioPlayer(data: d)
        p?.prepareToPlay()
        return p
    }
}
