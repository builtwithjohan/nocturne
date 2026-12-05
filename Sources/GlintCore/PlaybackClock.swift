import Foundation

/// Turns occasional player samples (~1/sec, and jumpy) into a smooth, always-
/// advancing playback position by interpolating with a monotonic clock between
/// samples. Highlights are driven from this, never directly from polls.
public final class PlaybackClock {

    /// If a fresh sample disagrees with our interpolation by more than this,
    /// we snap to it (a seek, or drift).
    public var resyncThreshold: Double = 0.5

    private var anchorPosition: Double = 0      // player position at the last anchor
    private var anchorMonotonic: Double = 0     // monotonic time at the last anchor
    private(set) public var isPlaying: Bool = false
    private var hasAnchor = false

    public init() {}

    /// Current monotonic time in seconds. Immune to wall-clock changes.
    public static func monotonicNow() -> Double {
        ProcessInfo.processInfo.systemUptime
    }

    /// Feed a sample from the player.
    public func update(position: Double, isPlaying playing: Bool, now: Double = PlaybackClock.monotonicNow()) {
        defer { self.isPlaying = playing }

        guard hasAnchor else {
            anchor(position: position, now: now)
            return
        }

        if playing != isPlaying {
            // Transition play<->pause: re-anchor at the reported position.
            anchor(position: position, now: now)
            return
        }

        if !playing {
            // While paused, keep the reported position as the anchor.
            anchor(position: position, now: now)
            return
        }

        // Playing: compare interpolation to the sample; snap only on a real jump.
        let predicted = anchorPosition + (now - anchorMonotonic)
        if abs(predicted - position) > resyncThreshold {
            anchor(position: position, now: now)
        }
        // else: trust our smooth interpolation, ignore sample jitter.
    }

    /// The interpolated playback position right now.
    public func currentTime(now: Double = PlaybackClock.monotonicNow()) -> Double {
        guard hasAnchor else { return 0 }
        guard isPlaying else { return anchorPosition }
        return anchorPosition + (now - anchorMonotonic)
    }

    public func reset() {
        hasAnchor = false
        anchorPosition = 0
        anchorMonotonic = 0
        isPlaying = false
    }

    private func anchor(position: Double, now: Double) {
        anchorPosition = position
        anchorMonotonic = now
        hasAnchor = true
    }
}
