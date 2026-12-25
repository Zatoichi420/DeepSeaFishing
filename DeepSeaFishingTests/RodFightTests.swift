import XCTest
@testable import DeepSeaFishing

/// A stand-in controller player: reacts 0.6 seconds late, sometimes leans the
/// wrong way, misses one run in five completely, and only lets out line once the
/// line-tension warning has been beeping for 0.6 seconds.
private enum RodBot {
    enum Style { case reacts, neverLeans, holdsTheTrigger }

    static func fight(_ fish: Fish, modifiers: FightModifiers, style: Style) -> (landed: Bool, seconds: Double) {
        var rod = RodFight(fish: fish, modifiers: modifiers)
        let dt = 0.05, reaction = 0.6
        var time = 0.0, seen: RunDirection?, changedAt = -1.0, leansRight = true, easing = false
        var known: RunDirection?, missed = false, alarmFor = 0.0
        while time < 300 {
            if rod.run != seen { seen = rod.run; changedAt = time; leansRight = GameRandom.unit() < 0.85; missed = GameRandom.unit() < 0.2 }
            if seen == nil { known = nil } else if time - changedAt >= reaction, !missed { known = seen }
            var input = RodInput()
            if style == .holdsTheTrigger {
                input.reel = 1
            } else {
                alarmFor = rod.tension > 0.8 ? alarmFor + dt : 0
                if alarmFor > 0.6 { easing = true } else if rod.tension < 0.6 { easing = false }
                if easing { input.give = 1 } else if known == nil { input.reel = 0.9 }
                if style == .reacts, let known { input.lean = known.opposite.rawValue * (leansRight ? 1 : -1) }
            }
            _ = rod.advance(by: dt, input: input)
            time += dt
            switch rod.outcome {
            case .landed: return (true, time)
            case .snapped: return (false, time)
            case .ongoing: break
            }
        }
        return (false, time)
    }

    static func trial(_ species: FishSpecies, _ style: Style, legend: Legend? = nil, difficulty: Difficulty = .standard,
                      modifiers: ((Fish) -> FightModifiers)? = nil, runs: Int = 200) -> (rate: Double, seconds: Double) {
        GameRandom.generator = SeededGenerator(seed: 7)
        defer { GameRandom.generator = SystemRandomNumberGenerator() }
        var landed = 0, seconds = 0.0
        for _ in 0..<runs {
            let fish = legend?.fish ?? Fish.random(species: species)
            var m = modifiers?(fish) ?? .original
            difficulty.apply(to: &m)
            let result = fight(fish, modifiers: m, style: style)
            if result.landed { landed += 1 }
            seconds += result.seconds
        }
        return (Double(landed) / Double(runs), seconds / Double(runs))
    }
}

final class RodFightTests: XCTestCase {
    func testAPlayerWhoReactsLandsEverySpecies() {
        for species in FishSpecies.allCases {
            let career = Career.newCareer()
            let kit = species.recommendedKit
            let result = RodBot.trial(species, .reacts) { career.modifiers(for: $0, kit: kit) }
            print("ROD reacts \(species) \(result)")
            XCTAssertGreaterThan(result.rate, 0.7, "\(species)")
            XCTAssertLessThan(result.seconds, 75, "\(species) takes too long")
            XCTAssertGreaterThan(result.seconds, 12, "\(species) is over too fast for the music to build")
        }
    }

    func testLeaningHelpsButIsNotRequired() {
        for species in FishSpecies.allCases {
            let lean = RodBot.trial(species, .reacts), none = RodBot.trial(species, .neverLeans)
            print("ROD no lean \(species) \(none)")
            XCTAssertGreaterThan(none.rate, 0.6, "\(species)")
            XCTAssertLessThan(lean.seconds, none.seconds, "\(species)")
        }
    }

    func testHoldingTheTriggerThroughRunsBreaksTheLine() {
        for species in FishSpecies.allCases {
            let result = RodBot.trial(species, .holdsTheTrigger)
            print("ROD holds \(species) \(result)")
            XCTAssertLessThan(result.rate, 0.3, "\(species)")
        }
    }

    func testLegendsAreHardButBeatable() {
        for legend in Legend.allCases {
            let career = Career.newCareer()
            let result = RodBot.trial(legend.species, .reacts, legend: legend) { career.modifiers(for: $0, kit: legend.species.recommendedKit) }
            print("ROD legend \(legend) \(result)")
            XCTAssertGreaterThan(result.rate, 0.15, "\(legend)")
            XCTAssertLessThan(result.seconds, 200, "\(legend)")
        }
    }

    func testDifficultyOrdersTheFight() {
        let relaxed = RodBot.trial(.marlin, .reacts, difficulty: .relaxed), expert = RodBot.trial(.marlin, .reacts, difficulty: .expert)
        print("ROD relaxed \(relaxed) expert \(expert)")
        XCTAssertGreaterThanOrEqual(relaxed.rate, expert.rate)
        XCTAssertLessThan(relaxed.seconds, expert.seconds)
    }

    /// From the moment a run starts, a player reeling flat out has over a
    /// second to hear it and let go.
    func testThereIsTimeToReactToARun() {
        GameRandom.generator = SeededGenerator(seed: 3)
        defer { GameRandom.generator = SystemRandomNumberGenerator() }
        for _ in 0..<100 {
            var rod = RodFight(fish: Fish(species: .marlin, weight: 800), modifiers: .original)
            var sinceRun: Double?
            for _ in 0..<2000 where rod.outcome == .ongoing {
                let events = rod.advance(by: 0.05, input: RodInput(reel: 1))
                if events.contains(.runEnded) { sinceRun = nil }
                if rod.run != nil { sinceRun = (sinceRun ?? 0) + 0.05 }
            }
            if rod.outcome == .snapped, let sinceRun { XCTAssertGreaterThan(sinceRun, 1.0) }
        }
    }

    func testDistanceCountsDownToTheBoat() {
        XCTAssertEqual(FishSpecies.marlin.feetFromBoat(progress: 0), 400)
        XCTAssertEqual(FishSpecies.marlin.feetFromBoat(progress: 0.5), 200)
        XCTAssertEqual(FishSpecies.marlin.feetFromBoat(progress: 1), 10)
    }

    // MARK: - Music and seagulls

    func testFightMusicBuildsAsTheFishGetsCloser() {
        let start = FightMix(progress: 0, isRunning: false, isLegend: false)
        XCTAssertGreaterThan(start.hook, 0.5)
        XCTAssertEqual(start.drive, 0)
        XCTAssertEqual(start.reel, 0)
        var last: Float = 0
        for step in 0...20 {
            let mix = FightMix(progress: Double(step) / 20, isRunning: false, isLegend: false)
            let total = mix.hook + mix.drive + mix.reel
            XCTAssertGreaterThanOrEqual(total, last)
            last = total
        }
        let nearlyIn = FightMix(progress: 0.85, isRunning: false, isLegend: false)
        XCTAssertEqual([nearlyIn.drive, nearlyIn.reel, nearlyIn.legend], [1, 1, 0])
        XCTAssertEqual(FightMix(progress: 0, isRunning: false, isLegend: true).legend, 0.8)
    }

    func testSeagullsNeverOverlap() {
        for ground in FishingGround.allCases {
            var now = Date(), timer = GullTimer(now: now), lastCall: Date?
            for _ in 0..<40_000 {
                now.addTimeInterval(0.5)
                guard timer.isDue(now: now, ground: ground) else { continue }
                if let lastCall { XCTAssertGreaterThan(now.timeIntervalSince(lastCall), GullTimer.callLength + 30) }
                lastCall = now
            }
            XCTAssertNotNil(lastCall)
        }
    }
}
