import GameController
import XCTest
@testable import DeepSeaFishing

/// Plugs a simulated controller into the real game and plays in real time:
/// connect, cast, set the hook, react to runs, land the fish, cast again.
final class ControllerPlaythroughTests: XCTestCase {
    private func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    func testAWholeFightWithAController() throws {
        print("PLAYTHROUGH already connected:", GCController.controllers().map { "\($0.vendorName ?? "unnamed") / \($0.productCategory) / extended \($0.extendedGamepad != nil)" })
        let vm = GameViewModel()
        let savedDifficulty = vm.difficulty
        defer { vm.difficulty = savedDifficulty }
        vm.difficulty = .relaxed
        vm.startRun()

        let controller = GCController.withExtendedGamepad()
        let pad = try XCTUnwrap(controller.extendedGamepad)
        NotificationCenter.default.post(name: .GCControllerDidConnect, object: controller)
        defer { NotificationCenter.default.post(name: .GCControllerDidDisconnect, object: controller) }
        wait(0.1)
        XCTAssertNotNil(vm.controllerName)

        vm.beginTargeting()
        vm.selectSpecies(.tuna)
        vm.cast()
        XCTAssertEqual(vm.phase, .fighting)
        XCTAssertTrue(vm.isRodFight)
        wait(1.2)
        XCTAssertEqual(vm.progress, 0, "nothing should happen before the strike")
        wait(0.4)
        pad.rightTrigger.setValue(0.9)
        wait(0.15)
        XCTAssertGreaterThan(vm.progress, 0.09, "a squeeze right after the strike sets the hook")

        var sawRun = false
        let start = Date()
        while vm.phase == .fighting, Date().timeIntervalSince(start) < 60 {
            wait(0.1)
            if let run = vm.runDirection {
                sawRun = true
                pad.rightTrigger.setValue(0)
                pad.leftThumbstick.setValueForXAxis(Float(run.opposite.rawValue), yAxis: 0)
            } else {
                pad.leftThumbstick.setValueForXAxis(0, yAxis: 0)
                pad.rightTrigger.setValue(vm.tension < 0.8 ? 0.9 : 0)
            }
        }
        print("PLAYTHROUGH \(vm.phase) after \(Date().timeIntervalSince(start)) seconds")
        XCTAssertTrue(sawRun)
        XCTAssertEqual(vm.phase, .result(landed: true))
        XCTAssertFalse(vm.tension >= 1)

        // The reel button carries on, then casts for the same fish.
        pad.rightTrigger.setValue(0)
        wait(1.2)
        pad.rightTrigger.setValue(1); wait(0.1); pad.rightTrigger.setValue(0)
        XCTAssertEqual(vm.phase, .idle)
        wait(1.2)
        pad.rightTrigger.setValue(1); wait(0.1); pad.rightTrigger.setValue(0)
        XCTAssertEqual(vm.phase, .fighting)
        XCTAssertEqual(vm.currentFish?.species, .tuna)
    }

    /// Without a controller the original button and tilt fight is untouched.
    func testNoControllerKeepsTheButtonFight() throws {
        let vm = GameViewModel()
        // The simulator can have a controller of its own; unplug it from the game.
        for controller in GCController.controllers() {
            NotificationCenter.default.post(name: .GCControllerDidDisconnect, object: controller)
        }
        XCTAssertNil(vm.controllerName)
        vm.startRun()
        vm.beginTargeting()
        vm.selectSpecies(.tuna)
        vm.cast()
        XCTAssertFalse(vm.isRodFight)
        vm.reelIn()
        XCTAssertEqual(vm.phase, .fighting)
        XCTAssertGreaterThan(vm.progress, 0)
    }
}
