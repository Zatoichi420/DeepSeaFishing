import Foundation

/// Works out which of Spuds Oxley's recorded clips to play, in order, when a
/// fish is landed or lost. The numbers are built from word clips ("four",
/// "hundred", "twenty", "two") so any weight or price can be spoken.
enum SpudsNarrator {
    static let enabledKey = "spudsNarrationEnabled"

    /// On by default; the Controls screen can turn him off.
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static let openers = ["open_keeper", "open_illbe", "open_hoowee"]

    private static let ones = [
        "", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
        "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
    ]
    private static let tens = [
        "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety",
    ]

    /// The clips that say `value` aloud. 1,100 to 1,999 are spoken the way a
    /// fisherman would ("fourteen hundred twenty"); everything else in the
    /// usual way. Values below 1 say nothing; values past 9,999 say 9,999.
    static func numberClips(_ value: Int) -> [String] {
        let n = min(max(value, 0), 9_999)
        guard n > 0 else { return [] }
        if (1_100...1_999).contains(n) {
            return ["n_\(ones[n / 100])", "n_hundred"] + belowHundred(n % 100)
        }
        var clips: [String] = []
        if n >= 1_000 {
            clips += ["n_\(ones[n / 1_000])", "n_thousand"]
        }
        let rest = n % 1_000
        if rest >= 100 {
            clips += ["n_\(ones[rest / 100])", "n_hundred"]
        }
        return clips + belowHundred(rest % 100)
    }

    private static func belowHundred(_ n: Int) -> [String] {
        if n == 0 { return [] }
        if n < 20 { return ["n_\(ones[n])"] }
        var clips = ["n_\(tens[n / 10])"]
        if n % 10 != 0 { clips.append("n_\(ones[n % 10])") }
        return clips
    }

    /// `value` is the dock payout or release fee in career mode, and nil in
    /// Quick Run, where fish earn nothing.
    static func landedClips(fish: Fish, value: Int?, newRecord: Bool, opener: Int) -> [String] {
        var clips: [String] = []
        let pounds = numberClips(Int(fish.weight.rounded())) + ["ph_pounds"]

        if let legend = legend(for: fish) {
            clips += ["lg_\(legend.rawValue)"] + pounds
            if legend == .ironjaw { clips.append("ph_hook") }
            if let value { clips += ["ph_bounty"] + numberClips(value) + ["ph_dollars"] }
        } else {
            clips.append(openers[abs(opener) % openers.count])
            clips.append("sp_\(fish.species.rawValue)")
            clips += pounds
            if let value {
                if fish.species.isCatchAndRelease {
                    clips += ["ph_release"] + numberClips(value) + ["ph_dollars"]
                } else {
                    clips += ["ph_fetch"] + numberClips(value) + ["ph_dock"]
                }
            }
        }
        if newRecord { clips.append("record") }
        return clips
    }

    static func snappedClips(fish: Fish) -> [String] {
        [legend(for: fish) == nil ? "ph_snap" : "ph_legendsnap"]
    }

    private static func legend(for fish: Fish) -> Legend? {
        guard let name = fish.legendName else { return nil }
        return Legend.allCases.first { $0.name == name }
    }

    /// Every clip name that can be asked for, so a test can check the bundle.
    static var allClipNames: [String] {
        let numbers = ones.dropFirst().map { "n_\($0)" }
            + tens.dropFirst(2).map { "n_\($0)" } + ["n_hundred", "n_thousand"]
        let species = FishSpecies.allCases.map { "sp_\($0.rawValue)" }
        let legends = Legend.allCases.map { "lg_\($0.rawValue)" }
        let phrases = ["ph_pounds", "ph_fetch", "ph_dock", "ph_release", "ph_dollars", "ph_bounty",
                       "ph_hook", "ph_snap", "ph_legendsnap", "record"]
        return numbers + openers + species + legends + phrases
    }
}
