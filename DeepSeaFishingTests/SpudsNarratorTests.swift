import XCTest
@testable import DeepSeaFishing

final class SpudsNarratorTests: XCTestCase {
    private func spoken(_ n: Int) -> String {
        SpudsNarrator.numberClips(n).map { String($0.dropFirst(2)) }.joined(separator: " ")
    }

    func testNumbersAreSpokenInWords() {
        XCTAssertEqual(spoken(7), "seven")
        XCTAssertEqual(spoken(12), "twelve")
        XCTAssertEqual(spoken(40), "forty")
        XCTAssertEqual(spoken(42), "forty two")
        XCTAssertEqual(spoken(100), "one hundred")
        XCTAssertEqual(spoken(410), "four hundred ten")
        XCTAssertEqual(spoken(387), "three hundred eighty seven")
        XCTAssertEqual(spoken(1_000), "one thousand")
        XCTAssertEqual(spoken(1_099), "one thousand ninety nine")
        XCTAssertEqual(spoken(1_100), "eleven hundred")
        XCTAssertEqual(spoken(1_420), "fourteen hundred twenty")
        XCTAssertEqual(spoken(2_500), "two thousand five hundred")
        XCTAssertEqual(spoken(3_405), "three thousand four hundred five")
    }

    func testEdgesAreSafe() {
        XCTAssertTrue(SpudsNarrator.numberClips(0).isEmpty)
        XCTAssertTrue(SpudsNarrator.numberClips(-5).isEmpty)
        XCTAssertEqual(spoken(50_000), spoken(9_999))
    }

    func testEveryNumberUsesOnlyRecordedClips() {
        let known = Set(SpudsNarrator.allClipNames)
        for n in 1...9_999 {
            for clip in SpudsNarrator.numberClips(n) {
                XCTAssertTrue(known.contains(clip), "\(n) needs unknown clip \(clip)")
            }
        }
    }

    func testEveryRecordedClipIsInTheBundle() {
        for name in SpudsNarrator.allClipNames {
            XCTAssertNotNil(Bundle.main.url(forResource: "spuds_\(name)", withExtension: "m4a"), "spuds_\(name).m4a missing")
        }
    }

    func testKeptFishLineGivesSpeciesWeightAndPay() {
        let fish = Fish(species: .mahiMahi, weight: 42)
        let clips = SpudsNarrator.landedClips(fish: fish, value: 75, newRecord: false, opener: 0)
        XCTAssertEqual(clips, ["open_keeper", "sp_mahiMahi", "n_forty", "n_two", "ph_pounds",
                               "ph_fetch", "n_seventy", "n_five", "ph_dock"])
    }

    func testBillfishLineSaysReleaseFee() {
        let fish = Fish(species: .marlin, weight: 600)
        let clips = SpudsNarrator.landedClips(fish: fish, value: 163, newRecord: true, opener: 1)
        XCTAssertTrue(clips.contains("ph_release"))
        XCTAssertFalse(clips.contains("ph_dock"))
        XCTAssertEqual(clips.last, "record")
    }

    func testQuickRunHasNoMoney() {
        let fish = Fish(species: .tuna, weight: 300)
        let clips = SpudsNarrator.landedClips(fish: fish, value: nil, newRecord: false, opener: 2)
        XCTAssertFalse(clips.contains("ph_fetch"))
        XCTAssertEqual(clips.last, "ph_pounds")
    }

    func testLegendsGetTheirOwnLines() {
        let ironjaw = Legend.ironjaw.fish
        let clips = SpudsNarrator.landedClips(fish: ironjaw, value: 2_500, newRecord: false, opener: 0)
        XCTAssertEqual(clips.first, "lg_ironjaw")
        XCTAssertTrue(clips.contains("ph_hook"))
        XCTAssertTrue(clips.contains("ph_bounty"))
        XCTAssertEqual(SpudsNarrator.snappedClips(fish: ironjaw), ["ph_legendsnap"])
        XCTAssertEqual(SpudsNarrator.snappedClips(fish: Fish(species: .tuna, weight: 100)), ["ph_snap"])
    }

    func testNarrationPlaysOnlyWhenAudioIsRunning() {
        let audio = AudioManager()
        XCTAssertFalse(audio.playNarration(["n_one"]), "not started yet")
        audio.start()
        XCTAssertTrue(audio.playNarration(["open_keeper", "sp_tuna", "n_forty", "n_two", "ph_pounds"]))
        XCTAssertFalse(audio.playNarration(["not_a_clip"]), "a missing clip must fall back to the screen reader")
        audio.stopNarration()
    }
}
