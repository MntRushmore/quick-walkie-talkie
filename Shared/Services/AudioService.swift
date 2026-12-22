import AVFoundation
import Foundation
import SwiftUI

@MainActor
final class AudioService: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    @Published var isRecording = false
    @Published var isPlaying = false
    @Published var recordingElapsed: TimeInterval = 0
    @Published var levels: [CGFloat] = Array(repeating: 0.12, count: 12)

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var meterTimer: Timer?
    private var recordingURL: URL?
    private var startedAt: Date?

    func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func startRecording() throws {
        try configureSession()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("qwt-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 22_050,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        recorder.isMeteringEnabled = true
        recorder.record(forDuration: 20)
        self.recorder = recorder
        recordingURL = url
        startedAt = Date()
        recordingElapsed = 0
        isRecording = true
        startMetering()
    }

    func stopRecording() -> (data: Data, durationMs: Int)? {
        meterTimer?.invalidate()
        meterTimer = nil
        recorder?.stop()
        isRecording = false
        recordingElapsed = 0
        levels = Array(repeating: 0.12, count: 12)
        guard let url = recordingURL, let data = try? Data(contentsOf: url) else { return nil }
        let duration = Int((Date().timeIntervalSince(startedAt ?? Date())) * 1000)
        return (data, max(duration, 200))
    }

    func play(_ data: Data) throws {
        try configureSession()
        player?.stop()
        let player = try AVAudioPlayer(data: data)
        player.delegate = self
        player.prepareToPlay()
        player.volume = AppSettings.soundEnabled ? 1 : 0
        player.play()
        self.player = player
        isPlaying = true
    }

    func playFile(_ url: URL) throws {
        try play(Data(contentsOf: url))
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
        }
    }

    private func configureSession() throws {
        let session = AVAudioSession.sharedInstance()
        #if os(iOS)
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
        try session.overrideOutputAudioPort(.speaker)
        #else
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [])
        try session.setActive(true)
        #endif
    }

    private func startMetering() {
        meterTimer?.invalidate()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.sampleMeters()
            }
        }
    }

    private func sampleMeters() {
        guard let recorder, recorder.isRecording else { return }
        recorder.updateMeters()
        if let startedAt {
            recordingElapsed = Date().timeIntervalSince(startedAt)
        }
        let power = recorder.averagePower(forChannel: 0)
        let normalized = max(0.08, min(1, CGFloat((power + 50) / 50)))
        var next = levels
        next.removeFirst()
        next.append(normalized)
        levels = next
    }
}
