import Foundation
import AVFoundation
import MediaPlayer
import Observation

@MainActor
@Observable
public final class AmbientAudioService {
    public static let shared = AmbientAudioService()

    public private(set) var isPlaying: Bool = false
    public private(set) var activePreset: AmbientSoundPreset = .off

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var volumeScalar: Float = 0.45
    private var remoteCommandsConfigured = false
    @ObservationIgnored private var fadeTask: Task<Void, Never>?

    public var onRemoteTogglePauseResume: (() -> Void)?

    private init() {}

    public func configureRemoteCommandsIfNeeded() {
        guard !remoteCommandsConfigured else { return }
        remoteCommandsConfigured = true

        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onRemoteTogglePauseResume?() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onRemoteTogglePauseResume?() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.onRemoteTogglePauseResume?() }
            return .success
        }
    }

    public func startOrUpdate(
        preset: AmbientSoundPreset,
        volume: Double,
        taskTitle: String,
        durationSeconds: Int,
        elapsedSeconds: Int
    ) {
        volumeScalar = Float(max(0.02, min(1.0, volume)))
        configureRemoteCommandsIfNeeded()

        guard preset != .off else {
            fadeOutAndStop()
            return
        }

        if let existingEngine = engine, activePreset == preset {
            if !isPlaying {
                existingEngine.mainMixerNode.outputVolume = 0.0
                try? existingEngine.start()
                isPlaying = true
                rampMixerVolume(from: 0.0, to: volumeScalar, durationSeconds: 0.8)
            } else {
                fadeTask?.cancel()
                existingEngine.mainMixerNode.outputVolume = volumeScalar
            }
            updateNowPlayingInfo(
                taskTitle: taskTitle,
                preset: preset,
                durationSeconds: durationSeconds,
                elapsedSeconds: elapsedSeconds,
                rate: 1.0
            )
            return
        }

        stopImmediate()
        activePreset = preset

        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // Continue gracefully if simulator reports audio category notice
        }
        #endif

        let newEngine = AVAudioEngine()
        let sampleRate: Double = 44_100
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            return
        }

        var brownLastL: Float = 0.0
        var brownLastR: Float = 0.0
        var pinkB0: Float = 0.0
        var pinkB1: Float = 0.0
        var pinkB2: Float = 0.0
        var phaseL: Double = 0.0
        var phaseR: Double = 0.0
        let selectedPreset = preset

        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let count = Int(frameCount)

            for frame in 0..<count {
                var sampleL: Float = 0.0
                var sampleR: Float = 0.0

                switch selectedPreset {
                case .off:
                    sampleL = 0
                    sampleR = 0

                case .brownNoise:
                    let whiteL = Float.random(in: -1.0...1.0)
                    let whiteR = Float.random(in: -1.0...1.0)
                    brownLastL = (brownLastL + (0.02 * whiteL)) / 1.02
                    brownLastR = (brownLastR + (0.02 * whiteR)) / 1.02
                    sampleL = brownLastL * 2.4
                    sampleR = brownLastR * 2.4

                case .pinkRain:
                    let white = Float.random(in: -1.0...1.0)
                    pinkB0 = 0.99765 * pinkB0 + white * 0.0990460
                    pinkB1 = 0.96300 * pinkB1 + white * 0.2965164
                    pinkB2 = 0.57000 * pinkB2 + white * 1.0526913
                    let pink = (pinkB0 + pinkB1 + pinkB2 + white * 0.1848) * 0.12
                    sampleL = pink
                    sampleR = pink * 0.96 + Float.random(in: -0.015...0.015)

                case .alphaWave:
                    phaseL += (2.0 * Double.pi * 400.0) / sampleRate
                    phaseR += (2.0 * Double.pi * 410.0) / sampleRate
                    if phaseL > 2.0 * Double.pi { phaseL -= 2.0 * Double.pi }
                    if phaseR > 2.0 * Double.pi { phaseR -= 2.0 * Double.pi }
                    sampleL = Float(sin(phaseL)) * 0.18
                    sampleR = Float(sin(phaseR)) * 0.18
                }

                let clampedL = max(-0.95, min(0.95, sampleL))
                let clampedR = max(-0.95, min(0.95, sampleR))

                if abl.count >= 2 {
                    abl[0].mData?.assumingMemoryBound(to: Float.self)[frame] = clampedL
                    abl[1].mData?.assumingMemoryBound(to: Float.self)[frame] = clampedR
                } else if abl.count == 1 {
                    abl[0].mData?.assumingMemoryBound(to: Float.self)[frame] = (clampedL + clampedR) * 0.5
                }
            }
            return noErr
        }

        newEngine.attach(node)
        newEngine.connect(node, to: newEngine.mainMixerNode, format: format)
        // Start at 0.0 volume and perform a smooth 0.8s linear fade-in
        newEngine.mainMixerNode.outputVolume = 0.0

        do {
            try newEngine.start()
            self.engine = newEngine
            self.sourceNode = node
            self.isPlaying = true
            rampMixerVolume(from: 0.0, to: volumeScalar, durationSeconds: 0.8)
            updateNowPlayingInfo(
                taskTitle: taskTitle,
                preset: preset,
                durationSeconds: durationSeconds,
                elapsedSeconds: elapsedSeconds,
                rate: 1.0
            )
        } catch {
            self.engine = nil
            self.sourceNode = nil
            self.isPlaying = false
        }
    }

    public func updateVolume(_ volume: Double) {
        fadeTask?.cancel()
        volumeScalar = Float(max(0.02, min(1.0, volume)))
        engine?.mainMixerNode.outputVolume = volumeScalar
    }

    public func pauseAudio(taskTitle: String, durationSeconds: Int, elapsedSeconds: Int) {
        guard isPlaying, let activeEngine = engine else { return }
        isPlaying = false
        updateNowPlayingInfo(
            taskTitle: taskTitle,
            preset: activePreset,
            durationSeconds: durationSeconds,
            elapsedSeconds: elapsedSeconds,
            rate: 0.0
        )

        let startVol = activeEngine.mainMixerNode.outputVolume
        fadeTask?.cancel()
        fadeTask = Task { @MainActor [weak self] in
            let steps = 10
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: 45_000_000)
                guard !Task.isCancelled, let self, self.engine === activeEngine, !self.isPlaying else { return }
                let ratio = Float(steps - step) / Float(steps)
                activeEngine.mainMixerNode.outputVolume = max(0.0, startVol * ratio)
            }
            if !Task.isCancelled, self?.isPlaying == false {
                activeEngine.pause()
            }
        }
    }

    /// Smoothly fades out over ~0.65s when transitioning into a break or ending focus so ears never hear an abrupt cut.
    public func fadeOutAndStop() {
        guard isPlaying, let activeEngine = engine else {
            stopImmediate()
            return
        }
        isPlaying = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil

        let startVol = activeEngine.mainMixerNode.outputVolume
        fadeTask?.cancel()
        fadeTask = Task { @MainActor [weak self] in
            let steps = 12
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: 50_000_000)
                guard !Task.isCancelled, let self, self.engine === activeEngine, !self.isPlaying else { return }
                let ratio = Float(steps - step) / Float(steps)
                activeEngine.mainMixerNode.outputVolume = max(0.0, startVol * ratio)
            }
            guard !Task.isCancelled, let self, !self.isPlaying else { return }
            self.stopImmediate()
        }
    }

    public func stop() {
        stopImmediate()
    }

    private func stopImmediate() {
        fadeTask?.cancel()
        fadeTask = nil
        engine?.stop()
        if let node = sourceNode {
            engine?.detach(node)
        }
        engine = nil
        sourceNode = nil
        isPlaying = false
        activePreset = .off
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func rampMixerVolume(from startVolume: Float, to targetVolume: Float, durationSeconds: Double) {
        fadeTask?.cancel()
        let steps = 16
        let stepNanos = UInt64((durationSeconds / Double(steps)) * 1_000_000_000)
        fadeTask = Task { @MainActor [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: stepNanos)
                guard !Task.isCancelled, let self, self.isPlaying, let eng = self.engine else { return }
                let progress = Float(step) / Float(steps)
                eng.mainMixerNode.outputVolume = startVolume + (targetVolume - startVolume) * progress
            }
        }
    }

    private func updateNowPlayingInfo(
        taskTitle: String,
        preset: AmbientSoundPreset,
        durationSeconds: Int,
        elapsedSeconds: Int,
        rate: Float
    ) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: taskTitle,
            MPMediaItemPropertyArtist: "Flow · \(preset.label)",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsedSeconds,
            MPNowPlayingInfoPropertyPlaybackRate: rate
        ]
        if durationSeconds > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = durationSeconds
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
