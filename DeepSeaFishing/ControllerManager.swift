import Foundation
import GameController

/// Xbox and PlayStation (and any other extended gamepad) support. What each
/// button does comes from a `ControlScheme` the player can change.
///
/// On Apple TV, A and B keep their normal menu roles (press the focused button,
/// go back), so they are never given to the game there.
final class ControllerManager {
    var onReel: (() -> Void)?
    var onEase: (() -> Void)?
    var onStatus: (() -> Void)?
    /// A reel button pressed: continues past a result screen, or casts again.
    var onConfirm: (() -> Void)?
    /// Called with the controller's name when one connects, or nil when the last one leaves.
    var onConnectionChange: ((String?) -> Void)?

    var scheme = ControlScheme.standard
    /// Haptics on the active controller, or nil if it has none.
    private(set) var rumble: HapticsManager?
    var isConnected: Bool { active != nil }

    /// During a controller fight the triggers and stick are read continuously
    /// through `rodInput`, so held buttons don't repeat as taps.
    var rodMode = false {
        didSet {
            updateRepeat()
            if !rodMode { setTriggerTension(nil) }
        }
    }
    /// Rumble in just the left or right grip, for which way the fish is running.
    private var leftGrip: HapticsManager?
    private var rightGrip: HapticsManager?
    private var lastTriggerStep = -1

    private var active: GCController?
    private var reelHeld = Set<ControllerInput>()
    private var easeHeld = Set<ControllerInput>()
    private var repeatTimer: Timer?
    private var remoteEaseHeld = false
    private var captureHandler: ((ControllerInput) -> Void)?
    /// Held inputs repeat at this interval - close to a brisk tapping pace.
    private let repeatInterval: TimeInterval = 0.3

    func start() {
        let center = NotificationCenter.default
        center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            guard let controller = note.object as? GCController else { return }
            self?.attach(controller)
        }
        center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] note in
            guard let controller = note.object as? GCController else { return }
            self?.detach(controller)
        }
        for existing in GCController.controllers() { attach(existing) }
    }

    /// The button's name as this controller labels it (Cross on a PlayStation
    /// pad, A on an Xbox pad), falling back to the Xbox name.
    func displayName(for input: ControllerInput) -> String {
        if let name = element(for: input, on: active?.extendedGamepad)?.localizedName, !name.isEmpty {
            return name
        }
        return input.defaultName
    }

    /// The next press of any bindable button is handed to `handler` instead of
    /// being played, so the player can remap by pressing the button they want.
    func captureNextPress(_ handler: @escaping (ControllerInput) -> Void) { captureHandler = handler }
    func cancelCapture() { captureHandler = nil }

    // MARK: - Rod input

    /// Triggers count by how far they are squeezed; plain buttons are a firm,
    /// steady pull. Either stick, or the D-pad, leans the rod.
    var rodInput: RodInput {
        guard let pad = active?.extendedGamepad, captureHandler == nil else { return RodInput() }
        func strength(_ inputs: [ControllerInput]) -> Double {
            inputs.map { input -> Double in
                guard let button = element(for: input, on: pad) else { return 0 }
                switch input {
                case .leftTrigger, .rightTrigger: return button.value < 0.06 ? 0 : Double(button.value)
                default: return button.isPressed ? 0.8 : 0
                }
            }.max() ?? 0
        }
        let sticks = [pad.leftThumbstick.xAxis.value, pad.rightThumbstick.xAxis.value, pad.dpad.xAxis.value]
        let lean = Double(sticks.max { abs($0) < abs($1) } ?? 0)
        return RodInput(reel: strength(scheme.reel), give: strength(scheme.ease), lean: abs(lean) < 0.15 ? 0 : lean)
    }

    /// PS5 only: the reel trigger stiffens as the line tightens, and shudders
    /// when it is about to break. `nil` lets the trigger go loose again.
    func setTriggerTension(_ tension: Double?) {
        guard let pad = active?.extendedGamepad as? GCDualSenseGamepad else { return }
        let step = tension.map { Int((min(1, max(0, $0)) * 12).rounded()) } ?? 0
        guard step != lastTriggerStep else { return }
        lastTriggerStep = step
        for (input, trigger) in [(ControllerInput.rightTrigger, pad.rightTrigger), (.leftTrigger, pad.leftTrigger)] {
            guard step > 0, scheme.action(for: input) == .reel else { trigger.setModeOff(); continue }
            if step >= 10 {
                trigger.setModeVibrationWithStartPosition(0.05, amplitude: 0.8, frequency: 0.12)
            } else {
                trigger.setModeFeedbackWithStartPosition(0.05, resistiveStrength: Float(step) / 12)
            }
        }
    }

    /// Rumbles one side of the controller, if it can do that.
    func rumbleSide(_ direction: RunDirection, for species: FishSpecies) {
        (direction == .left ? leftGrip : rightGrip)?.playRun(for: species)
    }

    // MARK: - Connection

    private func attach(_ controller: GCController) {
        #if os(tvOS)
        // The Siri Remote: its click already presses the focused button (Reel In
        // in a fight), so Play/Pause is free to ease the line from anywhere.
        if controller.extendedGamepad == nil, let remote = controller.microGamepad {
            remote.buttonX.pressedChangedHandler = { [weak self] _, _, pressed in
                guard let self else { return }
                self.remoteEaseHeld = pressed
                if pressed { self.onEase?() }
                self.updateRepeat()
            }
            return
        }
        #endif
        guard controller !== active, let pad = controller.extendedGamepad else { return }
        // The controller turned on most recently is the one in the player's hands.
        if let previous = active { release(previous) }
        active = controller

        for input in ControllerInput.bindable {
            element(for: input, on: pad)?.pressedChangedHandler = { [weak self] _, _, pressed in
                self?.handle(input, pressed: pressed)
            }
        }

        if let engine = controller.haptics?.createEngine(withLocality: .default) {
            rumble = HapticsManager(engine: engine)
        }
        if let haptics = controller.haptics, haptics.supportedLocalities.isSuperset(of: [.leftHandle, .rightHandle]) {
            leftGrip = haptics.createEngine(withLocality: .leftHandle).map { HapticsManager(engine: $0) }
            rightGrip = haptics.createEngine(withLocality: .rightHandle).map { HapticsManager(engine: $0) }
        }
        lastTriggerStep = -1
        onConnectionChange?(controller.vendorName ?? "Game controller")
    }

    private func detach(_ controller: GCController) {
        guard controller === active else { return }
        active = nil
        rumble?.stopTension()
        rumble = nil
        leftGrip = nil
        rightGrip = nil
        captureHandler = nil
        reelHeld.removeAll()
        easeHeld.removeAll()
        updateRepeat()
        // A second pad may already be connected.
        if let other = GCController.controllers().first(where: { $0 !== controller && $0.extendedGamepad != nil }) {
            attach(other)
        } else {
            onConnectionChange?(nil)
        }
    }

    /// Stops listening to a controller and forgets anything held on it.
    private func release(_ controller: GCController) {
        setTriggerTension(nil)
        for input in ControllerInput.bindable {
            element(for: input, on: controller.extendedGamepad)?.pressedChangedHandler = nil
        }
        reelHeld.removeAll()
        easeHeld.removeAll()
        updateRepeat()
        rumble = nil
        leftGrip = nil
        rightGrip = nil
        active = nil
    }

    private func element(for input: ControllerInput, on pad: GCExtendedGamepad?) -> GCControllerButtonInput? {
        guard let pad else { return nil }
        switch input {
        case .a: return pad.buttonA
        case .b: return pad.buttonB
        case .x: return pad.buttonX
        case .y: return pad.buttonY
        case .leftBumper: return pad.leftShoulder
        case .rightBumper: return pad.rightShoulder
        case .leftTrigger: return pad.leftTrigger
        case .rightTrigger: return pad.rightTrigger
        }
    }

    // MARK: - Input

    private func handle(_ input: ControllerInput, pressed: Bool) {
        if pressed, let capture = captureHandler {
            captureHandler = nil
            capture(input)
            return
        }
        guard pressed else {
            reelHeld.remove(input)
            easeHeld.remove(input)
            updateRepeat()
            return
        }
        switch scheme.action(for: input) {
        case .reel:
            reelHeld.insert(input)
            if !rodMode { onReel?() }
            onConfirm?()
        case .ease:
            easeHeld.insert(input)
            if !rodMode { onEase?() }
        case .status:
            onStatus?()
        case nil:
            break
        }
        updateRepeat()
    }

    private func updateRepeat() {
        let holding = (!rodMode && (!reelHeld.isEmpty || !easeHeld.isEmpty)) || remoteEaseHeld
        if holding, repeatTimer == nil {
            repeatTimer = Timer.scheduledTimer(withTimeInterval: repeatInterval, repeats: true) { [weak self] _ in
                guard let self else { return }
                if !self.rodMode, !self.reelHeld.isEmpty { self.onReel?() }
                if (!self.rodMode && !self.easeHeld.isEmpty) || self.remoteEaseHeld { self.onEase?() }
            }
        } else if !holding {
            repeatTimer?.invalidate()
            repeatTimer = nil
        }
    }
}
