import Foundation

/// Word-level timings from Voxie's sync map (`/librarian/map/<fp>`, field `word_timings`).
/// Times are seconds from the start of the whole book (see libra-sync/docs/SYNC_FORMAT.md).
struct WordTimings {
    /// Start time of each word, in reading order, ascending.
    let starts: [Double]

    /// Index of the word being spoken at `time`, or nil before the first word.
    func wordIndex(at time: Double) -> Int? {
        guard let first = starts.first, time >= first else { return nil }
        var low = 0
        var high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if starts[mid] <= time {
                low = mid
            } else {
                high = mid - 1
            }
        }
        return low
    }
}
