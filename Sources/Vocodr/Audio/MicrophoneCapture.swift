import AVFoundation
import FluidAudio
import OSLog
import Synchronization

enum MicrophoneError: Error, Equatable {
    case noMicrophone
    case notResponding
    case closed
    case failed(String)

    var message: String {
        switch self {
        case .noMicrophone: "No microphone is connected."
        case .notResponding: "The microphone is not responding."
        case .closed: ""
        case .failed(let reason): "The microphone did not start: \(reason)"
        }
    }
}

/// One run of one microphone, from `start` to `stop`. Each run has its own session and queue, because CoreAudio
/// can block for seconds: a stuck run never holds up the next. It is a capture session, not an audio engine: an
/// engine ties the microphone to the speaker, so a headset switching profile moves it to another microphone.
actor MicrophoneCapture: NSObject, MicrophoneCaptureSource, AVCaptureAudioDataOutputSampleBufferDelegate {
    private let queue = DispatchSerialQueue(label: "sh.kagan.vocodr.microphone")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let tap: MicrophoneTap
    private let device: String?
    private let isStopped = Atomic(false)
    private let session = AVCaptureSession()
    private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "microphone")

    /// `device` is the microphone's UID; nil is the system default.
    init(tap: MicrophoneTap, device: String?) {
        self.tap = tap
        self.device = device
    }

    func start() throws(MicrophoneError) {
        guard !isStopped.load(ordering: .relaxed) else { return }
        let started = ContinuousClock.now
        guard let microphone = device.map(AVCaptureDevice.init(uniqueID:)) ?? .default(for: .audio) else {
            throw .noMicrophone
        }
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: ASRConstants.sampleRate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: true,
        ]
        output.setSampleBufferDelegate(self, queue: DispatchQueue(label: "sh.kagan.vocodr.microphone.samples"))
        do {
            let input = try AVCaptureDeviceInput(device: microphone)
            guard session.canAddInput(input), session.canAddOutput(output) else { throw MicrophoneError.notResponding }
            session.addInput(input)
            session.addOutput(output)
        } catch let error as MicrophoneError {
            throw error
        } catch {
            throw .failed(error.localizedDescription)
        }
        session.startRunning()
        guard session.isRunning else { throw .notResponding }
        logger.info("started \(microphone.localizedName) in \(ContinuousClock.now - started, privacy: .public)")
    }

    nonisolated func stop() {
        isStopped.store(true, ordering: .relaxed)
        Task { await end() }
    }

    private func end() {
        session.stopRunning()
    }

    nonisolated func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        guard !isStopped.load(ordering: .relaxed),
            let format = sampleBuffer.formatDescription.map(AVAudioFormat.init(cmAudioFormatDescription:))
        else { return }
        try? sampleBuffer.withAudioBufferList { list, _ in
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: list.unsafePointer) else { return }
            tap.deliver(buffer)
        }
    }
}
