import AVFoundation
import MediaPlayer
import UIKit

/// The in-app alarm sound while the photo mission is on screen.
/// It ignores the silent switch and keeps pushing the volume back to full.
/// (iOS does not let any app block the volume buttons; this undoes them instead.)
@MainActor
final class Ringer: ObservableObject {
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private let volumeView = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 1, height: 1))

    func start() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
        if player == nil {
            player = try? AVAudioPlayer(data: Tone.wav())
            player?.numberOfLoops = -1
        }
        player?.volume = 1
        player?.play()
        attachVolumeView()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.forceVolume() }
        }
        forceVolume()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player?.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func attachVolumeView() {
        guard volumeView.superview == nil,
              let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first
        else { return }
        volumeView.alpha = 0.01
        window.addSubview(volumeView)
    }

    private func forceVolume() {
        guard let slider = volumeView.subviews.compactMap({ $0 as? UISlider }).first else { return }
        if AVAudioSession.sharedInstance().outputVolume < 0.99 {
            slider.value = 1.0
        }
    }
}

/// A two-tone beeping alarm, made in code (no sound file needed).
enum Tone {
    static func wav() -> Data {
        let rate = 44_100
        let seconds = 2.0
        let count = Int(Double(rate) * seconds)
        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            let slot = Int(t / 0.25)
            guard slot % 2 == 0 else { continue }
            let freq = slot % 4 == 0 ? 880.0 : 1320.0
            samples[i] = Int16(sin(2 * Double.pi * freq * t) * 30_000)
        }
        var data = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); u32(UInt32(36 + count * 2)); data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        data.append(contentsOf: Array("data".utf8)); u32(UInt32(count * 2))
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}
