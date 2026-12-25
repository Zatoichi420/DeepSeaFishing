import AVFoundation
import XCTest
@testable import DeepSeaFishing

final class AudioAssetTests: XCTestCase {
    private let loops = ["fish_waves_a", "fish_waves_b", "fish_engine", "fish_rigging", "fish_drag"]
    private let oneShots = [
        "fish_cast", "fish_clicker", "fish_creak", "fish_gaff", "fish_gull_1", "fish_gull_2",
        "fish_jump", "fish_slap", "fish_snap", "fish_tailwalk", "fish_thrash",
    ]

    func testEveryBundledLoopIsPresent() {
        for name in loops {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "wav"), "\(name).wav missing from the app bundle")
        }
    }

    func testEveryBundledOneShotIsPresent() {
        for name in oneShots {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "m4a"), "\(name).m4a missing from the app bundle")
        }
    }

    func testTheLongMusicTracksArePresent() {
        for name in SeaMusic.harborTracks + SeaMusic.seaTracks {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "m4a"), "\(name).m4a missing from the app bundle")
        }
    }

    /// The layers loop together, so they must be exactly the same length.
    func testFightLayersArePresentAndLockTogether() throws {
        var lengths = Set<Int64>()
        for name in SeaMusic.fightLayers {
            let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "m4a"), "\(name).m4a missing")
            let file = try AVAudioFile(forReading: url)
            XCTAssertEqual(file.processingFormat.channelCount, 2)
            XCTAssertEqual(file.processingFormat.sampleRate, 44100)
            lengths.insert(file.length)
        }
        XCTAssertEqual(lengths, [1_344_000])
        for sting in [SeaMusic.Sting.won, .lost] {
            XCTAssertNotNil(Bundle.main.url(forResource: sting.rawValue, withExtension: "m4a"))
        }
    }

    func testAFightPlaysItsMusicFromStartToFinish() {
        let audio = AudioManager()
        audio.start()
        audio.setScene(.fighting, ground: .gulfStream)
        audio.music.startFight(isLegend: true)
        for step in 0...30 {
            audio.music.updateFight(progress: Double(step) / 30, isRunning: step % 5 == 0, isLegend: true)
            audio.setFishRunning(step % 5 == 0)
            audio.updateTension(0.95)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        audio.playRun(for: .marlin, direction: .left)
        audio.stopFight()
        audio.playLanded()
        audio.setScene(.atSea, ground: .gulfStream)
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        XCTAssertEqual(audio.music.mood, .sea)
    }

    func testSceneAndEventCallsAreSafeBeforeAndAfterStart() {
        let audio = AudioManager()
        // Before start() nothing may crash.
        audio.setScene(.fighting, ground: .deepTrench)
        audio.playCast()
        audio.updateTension(0.9)
        audio.start()
        for ground in FishingGround.allCases {
            audio.setScene(.harbor, ground: ground)
            audio.setScene(.atSea, ground: ground)
            audio.setScene(.fighting, ground: ground)
            audio.updateTension(0.95)
            audio.playRun(for: .marlin)
            audio.playRun(for: .swordfish)
            audio.playRun(for: .tuna)
        }
        audio.playLanded()
        audio.playSnap()
        audio.stopFight()
    }
}
