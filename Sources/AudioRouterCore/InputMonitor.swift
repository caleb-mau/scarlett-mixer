import AudioToolbox
import CoreAudio
import Foundation

///
public final class InputMonitor {
    private struct Levels {
        var left: Float32 = 0
        var right: Float32 = 0
        var ioProcCalls: Int64 = 0
    }

    public let deviceUID: String
    private var deviceID = AudioObjectID.unknown
    private var ioProcID: AudioDeviceIOProcID?
    private let levels: UnsafeMutablePointer<Levels>
    private let ioQueue: DispatchQueue

    public init(deviceUID: String) {
        self.deviceUID = deviceUID
        levels = UnsafeMutablePointer<Levels>.allocate(capacity: 1)
        levels.initialize(to: Levels())
        ioQueue = DispatchQueue(label: "com.soundrouter.monitor", qos: .userInitiated)
    }

    deinit {
        stop()
        levels.deinitialize(count: 1)
        levels.deallocate()
    }

    public var isRunning: Bool { ioProcID != nil }

    public var currentLevels: (left: Float, right: Float) {
        (Float(levels.pointee.left), Float(levels.pointee.right))
    }

    public var ioProcCalls: Int { Int(levels.pointee.ioProcCalls) }

    public func start() throws {
        guard !isRunning else { return }
        guard let id = AudioDevices.objectID(forUID: deviceUID) else {
            throw CoreAudioError(status: kAudioHardwareBadDeviceError, operation: "Device not found \(deviceUID)")
        }
        deviceID = id

        let streams: [AudioObjectID] = try deviceID.readArray(
            kAudioDevicePropertyStreams,
            scope: kAudioObjectPropertyScopeInput,
            label: "Read input stream"
        )
        guard let first = streams.first else {
            throw CoreAudioError(
                status: kAudioHardwareUnsupportedOperationError,
                operation: "\(deviceUID)has no input stream"
            )
        }
        let format: AudioStreamBasicDescription = try first.read(
            kAudioStreamPropertyVirtualFormat, label: "Read input format"
        )
        guard format.isFloat32, format.mBytesPerFrame > 0 else {
            throw CoreAudioError(
                status: kAudioHardwareUnsupportedOperationError,
                operation: "Only 32-bit float input is supported (actual \(format.debugSummary))"
            )
        }

        let levels = self.levels
        let block: AudioDeviceIOBlock = { _, inputData, _, _, _ in
            levels.pointee.ioProcCalls += 1
            let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inputData))
            guard list.count > 0 else { return }

            let channels = max(1, Int(format.mChannelsPerFrame))
            let nonInterleaved = format.isNonInterleaved
            let frames = Int(list[0].mDataByteSize) / Int(format.mBytesPerFrame)
            guard frames > 0 else { return }

            var peakLeft: Float32 = 0
            var peakRight: Float32 = 0

            for channel in 0..<min(2, channels) {
                let buffer = nonInterleaved ? list[min(channel, list.count - 1)] : list[0]
                guard let raw = buffer.mData else { continue }
                let samples = raw.assumingMemoryBound(to: Float32.self)
                let stride = nonInterleaved ? 1 : channels
                let start = nonInterleaved ? 0 : channel

                var peak: Float32 = 0
                for frame in 0..<frames {
                    let magnitude = abs(samples[start + frame * stride])
                    if magnitude > peak { peak = magnitude }
                }
                if channel == 0 { peakLeft = peak }
                if channel == 1 { peakRight = peak }
            }

            levels.pointee.left = peakLeft
            levels.pointee.right = channels == 1 ? peakLeft : peakRight
        }

        var procID: AudioDeviceIOProcID?
        try checked("Create monitor IOProc") {
            AudioDeviceCreateIOProcIDWithBlock(&procID, deviceID, ioQueue, block)
        }
        ioProcID = procID
        try checked("Start monitor") { AudioDeviceStart(deviceID, procID) }
    }

    public func stop() {
        if let ioProcID {
            AudioDeviceStop(deviceID, ioProcID)
            AudioDeviceDestroyIOProcID(deviceID, ioProcID)
            self.ioProcID = nil
        }
        deviceID = .unknown
    }
}
