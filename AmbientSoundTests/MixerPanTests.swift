import AVFoundation
import XCTest
@testable import AmbientSound

/// The spatial effect rests on one AVFoundation behaviour that Apple documents
/// only for mono inputs: what a mixer does with `pan` when the input is
/// *stereo*, which every sound in this app is. It turns out to be a balance —
/// the far channel is attenuated and the near one left at unity — which is
/// exactly what the effect wants, since it tilts a recording's own stereo image
/// instead of collapsing it to a point.
///
/// If a future iOS started ignoring pan for stereo, the feature would go
/// silently dead rather than break, so it is worth a test.
final class MixerPanTests: XCTestCase {
    private let frames: AVAudioFrameCount = 4096

    func testPanTiltsAStereoSourceTowardOneEar() throws {
        let centred = try render(pan: 0)
        let right = try render(pan: 0.8)

        XCTAssertEqual(centred.left, centred.right, accuracy: 0.001)
        XCTAssertLessThan(right.left, centred.left * 0.5)
        XCTAssertEqual(right.right, centred.right, accuracy: 0.001)
    }

    func testFullPanEmptiesTheOppositeChannel() throws {
        let hardLeft = try render(pan: -1)

        XCTAssertEqual(hardLeft.right, 0, accuracy: 0.001)
        XCTAssertGreaterThan(hardLeft.left, 0.4)
    }

    /// Why AudioEngine sends every track through its own `masterMixer` instead
    /// of straight to the engine's main mixer: wired directly, a pan written
    /// before the engine starts is dropped, because the destination bus is not
    /// created until then. Through an explicit mixer the bus exists at connect
    /// time and the value sticks either way.
    func testPanSurvivesBeingSetBeforeTheEngineStarts() throws {
        let viaMixer = try render(pan: 0.8, beforeStart: true)
        let direct = try render(pan: 0.8, beforeStart: true, viaMixer: false)

        XCTAssertLessThan(viaMixer.left, viaMixer.right * 0.5)
        XCTAssertEqual(direct.left, direct.right, accuracy: 0.001)
    }

    private func render(pan: Float,
                        beforeStart: Bool = false,
                        viaMixer: Bool = true) throws -> (left: Float, right: Float) {
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let source = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList in
            for buffer in UnsafeMutableAudioBufferListPointer(audioBufferList) {
                let samples = buffer.mData!.assumingMemoryBound(to: Float.self)
                for frame in 0..<Int(frameCount) {
                    samples[frame] = 0.5
                }
            }
            return noErr
        }
        engine.attach(source)
        if viaMixer {
            let mixer = AVAudioMixerNode()
            engine.attach(mixer)
            engine.connect(source, to: mixer, format: format)
            engine.connect(mixer, to: engine.mainMixerNode, format: format)
        } else {
            engine.connect(source, to: engine.mainMixerNode, format: format)
        }

        if beforeStart {
            source.pan = pan
        }
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: frames)
        try engine.start()
        if !beforeStart {
            source.pan = pan
        }

        let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat,
                                      frameCapacity: frames)!
        var left: Float = 0
        var right: Float = 0
        var counted = 0
        for _ in 0..<4 {
            XCTAssertEqual(try engine.renderOffline(frames, to: buffer), .success)
            for frame in 0..<Int(buffer.frameLength) {
                left += abs(buffer.floatChannelData![0][frame])
                right += abs(buffer.floatChannelData![1][frame])
            }
            counted += Int(buffer.frameLength)
        }
        engine.stop()
        return (left / Float(counted), right / Float(counted))
    }
}
