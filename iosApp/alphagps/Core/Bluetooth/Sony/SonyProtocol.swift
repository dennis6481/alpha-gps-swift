import Foundation

enum SonyBluetoothConstants {
    static let locationServiceUUID = "8000DD00-DD00-FFFF-FFFF-FFFFFFFFFFFF"
    static let controlServiceUUID = "8000CC00-CC00-FFFF-FFFF-FFFFFFFFFFFF"
    static let remoteServiceUUID = "8000FF00-FF00-FFFF-FFFF-FFFFFFFFFFFF"

    static let locationWriteUUID = "0000DD11-0000-1000-8000-00805F9B34FB"
    static let configReadUUID = "0000DD21-0000-1000-8000-00805F9B34FB"
    static let gpsUnlockUUID = "0000DD30-0000-1000-8000-00805F9B34FB"
    static let gpsLockUUID = "0000DD31-0000-1000-8000-00805F9B34FB"
    static let locationEnabledUUID = "0000DD01-0000-1000-8000-00805F9B34FB"
    static let timeSyncUUID = "0000CC13-0000-1000-8000-00805F9B34FB"
    static let remoteCommandUUID = "0000FF01-0000-1000-8000-00805F9B34FB"
    static let remoteStatusUUID = "0000FF02-0000-1000-8000-00805F9B34FB"

    static let gpsEnableCommand = Data([0x01])
    static let fullShutterDownCommand = Data([0x01, 0x09])
    static let fullShutterUpCommand = Data([0x01, 0x08])
    static let halfShutterDownCommand = Data([0x01, 0x07])
    static let halfShutterUpCommand = Data([0x01, 0x06])
    static let probeCommand = Data([0x01, 0x06])

    static let statusReady = Data([0x02, 0xA0, 0x00])
    static let statusShutterActive = Data([0x02, 0xA0, 0x20])
    static let statusFocusAcquired = Data([0x02, 0x3F, 0x20])

    static let locationUpdateInterval: TimeInterval = 5
    static let maxImmediateFixAge: TimeInterval = 30
    static let accuracyThresholdMeters = 200.0
}

struct LocationDataConfig: Equatable {
    var shouldSendTimeZoneAndDst: Bool

    var dataSize: Int { shouldSendTimeZoneAndDst ? 95 : 91 }

    var fixedBytes: [UInt8] {
        [
            0x00,
            shouldSendTimeZoneAndDst ? 0x5D : 0x59,
            0x08,
            0x02,
            0xFC,
            shouldSendTimeZoneAndDst ? 0x03 : 0x00,
            0x00,
            0x00,
            0x10,
            0x10,
            0x10
        ]
    }
}

struct TimeZoneInfo: Equatable {
    let standardOffsetMinutes: Int
    let dstOffsetMinutes: Int

    init(date: Date = Date(), timeZone: TimeZone = .current) {
        let year = Calendar(identifier: .gregorian).component(.year, from: date)
        let january = Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: 1, day: 1)) ?? date
        let standardSeconds = timeZone.secondsFromGMT(for: january)
        let currentSeconds = timeZone.secondsFromGMT(for: date)
        standardOffsetMinutes = standardSeconds / 60
        dstOffsetMinutes = max(0, (currentSeconds - standardSeconds) / 60)
    }
}

enum LocationPacketBuilder {
    static func buildLocationDataPacket(
        config: LocationDataConfig,
        latitude: Double,
        longitude: Double,
        date: Date = Date(),
        timeZoneInfo: TimeZoneInfo = TimeZoneInfo()
    ) -> Data {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)

        var bytes = [UInt8](repeating: 0, count: config.dataSize)
        var index = 0
        func append(_ values: [UInt8]) {
            for value in values {
                guard index < bytes.count else { return }
                bytes[index] = value
                index += 1
            }
        }

        append(config.fixedBytes)
        append(int32BigEndian(Int32(latitude * 10_000_000)))
        append(int32BigEndian(Int32(longitude * 10_000_000)))
        append(uint16BigEndian(UInt16(components.year ?? 0)))
        append([
            UInt8(components.month ?? 0),
            UInt8(components.day ?? 0),
            UInt8(components.hour ?? 0),
            UInt8(components.minute ?? 0),
            UInt8(components.second ?? 0)
        ])
        index += 65

        if config.shouldSendTimeZoneAndDst {
            append(int16BigEndian(Int16(timeZoneInfo.standardOffsetMinutes)))
            append(int16BigEndian(Int16(timeZoneInfo.dstOffsetMinutes)))
        }

        return Data(bytes)
    }

    static func buildTimeSyncPacket(date: Date = Date(), timeZoneInfo: TimeZoneInfo = TimeZoneInfo()) -> Data {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let standardOffset = timeZoneInfo.standardOffsetMinutes
        let hoursComponent = abs(standardOffset / 60)
        let minutesComponent = abs(standardOffset % 60)
        let signedHour = standardOffset < 0 ? -hoursComponent : hoursComponent
        let yearBytes = uint16BigEndian(UInt16(components.year ?? 0))

        return Data([
            12,
            0,
            0,
            yearBytes[0],
            yearBytes[1],
            UInt8(components.month ?? 0),
            UInt8(components.day ?? 0),
            UInt8(components.hour ?? 0),
            UInt8(components.minute ?? 0),
            UInt8(components.second ?? 0),
            timeZoneInfo.dstOffsetMinutes > 0 ? 1 : 0,
            UInt8(bitPattern: Int8(signedHour)),
            UInt8(minutesComponent)
        ])
    }

    private static func int32BigEndian(_ value: Int32) -> [UInt8] {
        let unsigned = UInt32(bitPattern: value)
        return [
            UInt8((unsigned >> 24) & 0xFF),
            UInt8((unsigned >> 16) & 0xFF),
            UInt8((unsigned >> 8) & 0xFF),
            UInt8(unsigned & 0xFF)
        ]
    }

    private static func uint16BigEndian(_ value: UInt16) -> [UInt8] {
        [UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)]
    }

    private static func int16BigEndian(_ value: Int16) -> [UInt8] {
        uint16BigEndian(UInt16(bitPattern: value))
    }
}

enum RemoteControlParser {
    static func isRemoteFeatureActive(_ value: Data) -> Bool {
        !value.isEmpty && value != Data([0x02, 0xC3, 0x00])
    }

    static func shouldSendShutterUp(_ value: Data) -> Bool {
        value == SonyBluetoothConstants.statusReady
    }

    static func isCameraReady(_ value: Data) -> Bool {
        value.starts(with: SonyBluetoothConstants.statusReady)
    }

    static func isShutterActive(_ value: Data) -> Bool {
        value.starts(with: SonyBluetoothConstants.statusShutterActive)
    }

    static func isFocusAcquired(_ value: Data) -> Bool {
        value.starts(with: SonyBluetoothConstants.statusFocusAcquired)
    }

    static func hasTimeZoneDstFlag(_ value: Data) -> Bool {
        value.count >= 5 && (value[4] & 0x02) != 0
    }
}
