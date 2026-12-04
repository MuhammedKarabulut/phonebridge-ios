import Foundation
import AVFoundation
import UIKit

/// Aynı ses hattı: 16 kHz mono 16-bit PCM, 20 ms (640 bayt) çerçeveler.
/// Gelen PCM çalınır, mikrofon PCM'i köprüye gönderilir.
final class CallAudio {

    static let shared = CallAudio()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var started = false
    private var micConverter: AVAudioConverter?

    var onUplink: ((Data) -> Void)?
    var onLog: ((String) -> Void)?

    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                       sampleRate: 16000, channels: 1, interleaved: false)!

    private var playGain: Float {
        let value = UserDefaults.standard.float(forKey: "playGain")
        return value <= 0 ? 2.0 : value
    }

    private var micGain: Float {
        let value = UserDefaults.standard.float(forKey: "micGain")
        return value <= 0 ? 1.6 : value
    }

    var isRunning: Bool { started }

    func start() -> Bool {
        if started { return true }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .voiceChat,
                                    options: [.allowBluetooth, .allowBluetoothA2DP])
            try session.setActive(true, options: [])

            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            engine.prepare()
            try engine.start()
            player.play()

            startMicrophone()
            started = true
            onLog?("Ses motoru açıldı")
            return true
        } catch {
            onLog?("Ses motoru hatası: \(error.localizedDescription)")
            stop()
            return false
        }
    }

    func stop() {
        guard started else { return }
        started = false
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        onUplink = nil
        onLog?("Ses motoru kapandı")
    }

    /// Vericiden gelen çerçeveyi çalar.
    func play(_ pcm: Data) {
        guard started, !pcm.isEmpty else { return }
        let frames = pcm.count / 2
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else {
            return
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        guard let channel = buffer.floatChannelData?[0] else { return }
        let gain = playGain
        pcm.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            for i in 0..<frames {
                var value = Float(samples[i]) / 32768.0 * gain
                value = max(-1.0, min(1.0, value))
                channel[i] = value
            }
        }
        player.scheduleBuffer(buffer, completionHandler: nil)
    }

    // -------------------------------------------------------------- mikrofon

    private func startMicrophone() {
        let input = engine.inputNode
        let inputFormat = input.inputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: inputFormat, to: format) else {
            onLog?("Mikrofon dönüştürücü kurulamadı")
            return
        }
        micConverter = converter

        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            guard let self, let converter = self.micConverter else { return }
            let ratio = self.format.sampleRate / inputFormat.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
            guard let out = AVAudioPCMBuffer(pcmFormat: self.format, frameCapacity: capacity) else { return }
            var error: NSError?
            var provided = false
            converter.convert(to: out, error: &error) { _, status in
                if provided {
                    status.pointee = .noDataNow
                    return nil
                }
                provided = true
                status.pointee = .haveData
                return buffer
            }
            if error != nil { return }
            self.sendMic(out)
        }
    }

    private func sendMic(_ buffer: AVAudioPCMBuffer) {
        guard started, let channel = buffer.floatChannelData?[0] else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        let gain = micGain
        var data = Data(capacity: count * 2)
        for i in 0..<count {
            var value = channel[i] * gain
            value = max(-1.0, min(1.0, value))
            var sample = Int16(value * 32767.0)
            withUnsafeBytes(of: &sample) { data.append(contentsOf: $0) }
        }
        onUplink?(data)
    }
}
