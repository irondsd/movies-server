import Foundation
import IOKit.pwr_mgt

// A player may probe the beginning of many files, then buffer a movie in bursts.
// Accumulate short range requests by client and expire the hold after the last write.
struct Playback {
    static let recent: TimeInterval = 30
    static let threshold = 512 * 1024
    struct Sample {
        var name: String
        var bytes: Int
        var last: TimeInterval
        var playing: Bool { bytes >= Playback.threshold }
    }
    private var samples: [String: Sample] = [:]
    private var lastTransfer: TimeInterval?

    func remaining(now: TimeInterval, minutes: Int) -> TimeInterval {
        guard let lastTransfer else { return 0 }
        return max(0, lastTransfer + TimeInterval(minutes * 60) - now)
    }

    mutating func sent(peer: String, name: String, bytes: Int, now: TimeInterval) {
        var total = bytes
        if let prior = samples[peer], prior.name == name, now - prior.last < Self.recent {
            total += prior.bytes
        }
        let sample = Sample(name: name, bytes: total, last: now)
        samples[peer] = sample
        if sample.playing { lastTransfer = now }
    }

    mutating func recentClients(now: TimeInterval) -> [Sample] {
        samples = samples.filter { now - $0.value.last < Self.recent }
        return samples.values.filter(\.playing).sorted { $0.last > $1.last }
    }
}

final class SleepHold {
    private var id: IOPMAssertionID?
    var active: Bool { id != nil }

    func set(_ wanted: Bool) {
        if wanted, id == nil {
            var newID: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn), "Movies Server streaming video" as CFString, &newID)
            if result == kIOReturnSuccess { id = newID }
        } else if !wanted, let id {
            IOPMAssertionRelease(id)
            self.id = nil
        }
    }

    deinit { set(false) }
}
