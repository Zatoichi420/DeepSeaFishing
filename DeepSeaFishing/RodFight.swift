import Foundation

/// What the player is doing with the rod this instant, from a game controller.
struct RodInput: Equatable {
    /// How hard they are reeling, 0 to 1: how far the trigger is squeezed.
    var reel = 0.0
    /// How much line they are letting out, 0 to 1.
    var give = 0.0
    /// Rod leaned left (-1) to right (1).
    var lean = 0.0
}

enum RunDirection: Double, Equatable {
    case left = -1
    case right = 1

    var name: String { self == .left ? "left" : "right" }
    var opposite: RunDirection { self == .left ? .right : .left }
}

/// The controller fight: a continuous tug of war instead of button taps.
///
/// The fish rests, then runs left or right. Reel hard while it rests, back off
/// when it runs, and lean the rod the other way to tire it. Steady full reeling
/// is safe on a resting fish; it only breaks the line if held through a run.
/// Like `FightEngine`, this is pure rules: no timers, sound or speech.
struct RodFight {
    enum Event: Equatable {
        case runStarted(RunDirection)
        case runEnded
        /// The first time the fish sees the boat. It makes one last run.
        case atTheBoat
    }

    let fish: Fish
    let modifiers: FightModifiers
    private(set) var tension = 0.15
    private(set) var progress = 0.0
    private(set) var run: RunDirection?
    /// 1 when hooked, falling as the fish tires.
    private(set) var stamina = 1.0

    private var untilRun = 0.0
    private var runLeft = 0.0
    private var runAge = 0.0
    private var runPull = 0.0
    private var sawBoat = false

    init(fish: Fish, modifiers: FightModifiers) {
        self.fish = fish
        self.modifiers = modifiers
        untilRun = nextRest()
    }

    /// Squeezing the reel right as the fish strikes sets the hook: a head start.
    mutating func setHook() { progress = min(1, progress + 0.1) }

    mutating func advance(by dt: Double, input: RodInput) -> [Event] {
        var events: [Event] = []
        let reel = min(1, max(0, input.reel)), give = min(1, max(0, input.give))

        if run != nil {
            runAge += dt
            runLeft -= dt
            if runLeft <= 0 {
                run = nil
                untilRun = nextRest()
                events.append(.runEnded)
            }
        } else {
            untilRun -= dt
            if !sawBoat, progress >= 0.8 {
                sawBoat = true
                events.append(.atTheBoat)
                events.append(.runStarted(startRun()))
            } else if untilRun <= 0 {
                events.append(.runStarted(startRun()))
            }
        }

        // How well the rod is leaned against the run: 1 is perfect, -1 is the wrong way.
        let counter = run.map { -min(1, max(-1, input.lean)) * $0.rawValue } ?? 0
        var pull = 0.12
        if run != nil {
            // The run builds over half a second, so there is time to react.
            pull += (runPull - 0.12) * min(1, runAge / 0.5)
            pull *= counter >= 0 ? 1 - 0.35 * counter : 1 - 0.15 * counter
            stamina = max(0, stamina - dt * (0.03 + 0.10 * max(0, counter)))
        }

        let load = 0.58 * pow(reel, 1.2) * modifiers.tensionPerReel
        let target = max(0, pull + load - 0.55 * give * modifiers.easeRelief)
        let speed = target > tension ? 0.68 : 1.8
        tension = min(1, max(0, tension + (target - tension) * min(1, speed * dt)
                             + (target >= 1 && tension > 0.97 ? 0.1 * dt : 0)))

        var gain = 0.075 * modifiers.gain * pow(reel, 0.8) * (run == nil ? 1 : 0.15)
        // Drift was tuned per half-second tick; fights here last longer, so it bites less.
        gain -= 0.05 * give + modifiers.drift * 0.5
        if run != nil { gain -= 0.025 * (1 - max(0, counter)) }
        progress = min(1, max(0, progress + gain * dt))
        return events
    }

    var outcome: FightEngine.Outcome {
        if tension >= 0.995 { return .snapped }
        if progress >= 1 { return .landed }
        return .ongoing
    }

    // MARK: - The fish's choices

    private var eagerness: Double { fish.species.aggression / 0.33 * modifiers.aggression }

    /// Seconds until the next run. A tired fish rests longer.
    private func nextRest() -> Double {
        GameRandom.value(in: 3.0...5.5) / max(0.4, eagerness) * (1 + 0.6 * (1 - stamina))
    }

    private mutating func startRun() -> RunDirection {
        let direction: RunDirection = GameRandom.unit() < 0.5 ? .left : .right
        run = direction
        runAge = 0
        runLeft = GameRandom.value(in: 1.8...3.2) * (0.5 + 0.5 * stamina)
        runPull = 0.50 + 1.45 * GameRandom.value(in: fish.species.runStrength) * modifiers.runStrength
        return direction
    }
}

extension FishSpecies {
    /// Line out when the hook goes in, in feet.
    var lineOutAtStrike: Double {
        switch self {
        case .mahiMahi: return 150
        case .wahoo, .yellowfin, .tuna, .sailfish: return 250
        case .mako: return 300
        case .marlin: return 400
        case .swordfish: return 500
        }
    }

    /// Distance to the boat, rounded to the nearest ten feet for speech.
    func feetFromBoat(progress: Double) -> Int {
        max(10, Int(((1 - progress) * lineOutAtStrike / 10).rounded()) * 10)
    }
}

/// How hard fights are, chosen by the player. Standard is the game as it was.
enum Difficulty: String, CaseIterable {
    case relaxed, standard, expert

    var title: String { rawValue.capitalized }

    var explanation: String {
        switch self {
        case .relaxed: return "Fish run less often and pull more gently, and the line forgives more."
        case .standard: return "The normal fight."
        case .expert: return "Fish run more often and pull harder. For experienced captains."
        }
    }

    func apply(to m: inout FightModifiers) {
        switch self {
        case .relaxed:
            m.gain *= 1.15
            m.tensionPerReel *= 0.82
            m.runStrength *= 0.7
            m.aggression *= 0.75
        case .standard:
            break
        case .expert:
            m.gain *= 0.92
            m.tensionPerReel *= 1.08
            m.runStrength *= 1.25
            m.aggression *= 1.2
        }
    }

    private static let key = "DeepSeaFishing.difficulty"
    static var saved: Difficulty {
        get { UserDefaults.standard.string(forKey: key).flatMap(Difficulty.init) ?? .standard }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
}
