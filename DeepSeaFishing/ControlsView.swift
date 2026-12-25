import SwiftUI

/// Every way to play in one place, what each controller button does, and a way
/// to change the buttons. Reached from the main menu.
struct ControlsView: View {
    var viewModel: GameViewModel

    @AccessibilityFocusState private var isTitleFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Controls and Settings")
                    .font(.largeTitle)
                    .bold()
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isTitleFocused)

                touchSection
                phoneControllerSection
                controllerSection
                difficultySection
                musicSection
                narratorSection

                Button("Back to Main Menu") { viewModel.goHome() }
                    .buttonStyle(.borderedProminent)
                    .frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { isTitleFocused = true }
    }

    private var difficultySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Difficulty")
                .font(.title2)
                .bold()
                .accessibilityAddTraits(.isHeader)
            ForEach(Difficulty.allCases, id: \.self) { level in
                choice(level.title, isOn: viewModel.difficulty == level) { viewModel.difficulty = level }
                    .accessibilityHint(level.explanation)
            }
            Text(viewModel.difficulty.explanation)
                .font(.callout)
        }
    }

    private var musicSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Music")
                .font(.title2)
                .bold()
                .accessibilityAddTraits(.isHeader)
            ForEach(MusicLevel.allCases, id: \.self) { level in
                choice(level.title, isOn: viewModel.musicLevel == level) { viewModel.musicLevel = level }
                    .accessibilityLabel("Music \(level.title)")
            }
            Text("The music gets quieter by itself whenever something is spoken.")
                .font(.callout)
        }
    }

    /// One option in a set; the chosen one reads as selected.
    private func choice(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if isOn { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
        }
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var narratorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Narrator")
                .font(.title2)
                .bold()
                .accessibilityAddTraits(.isHeader)
            Toggle("Spuds Oxley narrates your catches", isOn: Bindable(viewModel).spudsNarrates)
                .frame(minHeight: 44)
            Text("When on, Spuds tells you the fish, its weight and what it pays after each catch, in his own voice. When off, your screen reader reads it instead.")
                .font(.callout)
        }
    }

    private var touchSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(touchHeading)
                .font(.title2)
                .bold()
                .accessibilityAddTraits(.isHeader)
            ForEach(touchLines, id: \.self) { line in
                Text(line)
            }
        }
    }

    private var touchHeading: String {
        #if os(tvOS)
        return "Siri Remote"
        #else
        return "Touch, VoiceOver and tilt"
        #endif
    }

    private var touchLines: [String] {
        #if os(tvOS)
        return [
            "Swipe to move between buttons and click to press one.",
            "In a fight, the Reel In button is selected for you. Click the pad to reel in, and press Play/Pause to ease the line, wherever the selection is.",
        ]
        #else
        var lines = [
            "In a fight, the Reel In and Ease Line buttons do the work. Tap them as fast as you like.",
            "With VoiceOver, swipe to a button and double-tap it. A two-finger double-tap anywhere repeats the fight status.",
        ]
        if viewModel.isMotionAvailable {
            lines.append("Tilt the phone back to reel in and forward to ease the line. Recalibrate Tilt on the fight screen re-zeroes it.")
        }
        return lines
        #endif
    }

    @ViewBuilder
    private var phoneControllerSection: some View {
        #if os(tvOS)
        VStack(alignment: .leading, spacing: 12) {
            Text("Use an iPhone as the Controller")
                .font(.title2)
                .bold()
                .accessibilityAddTraits(.isHeader)
            switch viewModel.remoteHost.state {
            case .off:
                Text("Your iPhone can be the controller, with the fight's haptics in your hand. Both devices need to be on the same Wi-Fi, and the Deep Sea Fishing app has to be open on the iPhone.")
                Button("Start Pairing") { viewModel.startWaitingForPhone() }
                    .buttonStyle(.borderedProminent)
            case .waiting:
                Text("Pairing code: \(viewModel.remoteHost.pairingCode.map(String.init).joined(separator: " "))")
                    .font(.title)
                    .bold()
                    .accessibilityLabel("Pairing code: \(viewModel.remoteHost.pairingCode.map(String.init).joined(separator: ", "))")
                Text("On the iPhone, open Controls and Settings, choose Use This iPhone as an Apple TV Controller, enter the code, and pick this Apple TV.")
                Button("Stop Pairing") { viewModel.stopWaitingForPhone() }
                    .buttonStyle(.bordered)
            case .connected(let name):
                Text("\(name) is connected as the controller.")
                Button("Disconnect iPhone") { viewModel.stopWaitingForPhone() }
                    .buttonStyle(.bordered)
            }
        }
        #else
        VStack(alignment: .leading, spacing: 12) {
            Text("Use This iPhone as an Apple TV Controller")
                .font(.title2)
                .bold()
                .accessibilityAddTraits(.isHeader)
            Text("Play the Apple TV version with this phone: big Reel In and Ease Line buttons, tilt, and the fight's haptics in your hand. Both devices need to be on the same Wi-Fi.")
            Button("Set Up Apple TV Controller") { viewModel.showRemotePad() }
                .buttonStyle(.borderedProminent)
                .frame(minHeight: 44)
        }
        #endif
    }

    private var controllerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Xbox and PlayStation controllers")
                .font(.title2)
                .bold()
                .accessibilityAddTraits(.isHeader)

            if let name = viewModel.controllerName {
                Text("Connected: \(name).")
            } else {
                Text("No controller connected. Connect one and these buttons work right away. You can only change them while one is connected, because you change a button by pressing the one you want.")
            }

            Text("How the controller fight works: when you feel the strike, squeeze the reel trigger to set the hook. Reel while the fish rests - squeeze harder to reel faster. When it runs left or right, let go of the reel and lean either stick the opposite way to tire it. If you hear fast beeps, the line is about to break: ease off. On a PS5 controller the reel trigger gets stiffer as the line tightens.")

            #if os(tvOS)
            Text("On Apple TV, A presses the focused button and B goes back, so they can't be given to the game.")
                .foregroundStyle(.secondary)
            #else
            Text("Any reel button also continues past a result, and then casts again for the same fish.")
                .foregroundStyle(.secondary)
            #endif

            ForEach(ControlAction.allCases, id: \.self) { action in
                actionRow(action)
            }

            Button("Reset Buttons to Standard") { viewModel.resetControls() }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
        }
    }

    private func actionRow(_ action: ControlAction) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(action.title): \(viewModel.buttonNames(for: action))")
                .font(.headline)
            Text(action.explanation)
                .font(.footnote)
                .foregroundStyle(.secondary)

            if viewModel.remapping == action {
                Text("Press the new button on your controller now.")
                    .foregroundStyle(.orange)
                Button("Cancel") { viewModel.cancelRemap() }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
            } else {
                HStack(spacing: 12) {
                    Button("Change \(action.title) Button") { viewModel.beginRemap(action, adding: false) }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                        .disabled(!viewModel.canRemap)
                        .accessibilityHint("Then press the controller button you want. It replaces the current ones.")
                    Button("Add Another") { viewModel.beginRemap(action, adding: true) }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                        .disabled(!viewModel.canRemap)
                        .accessibilityLabel("Add another \(action.title) button")
                        .accessibilityHint("Then press the controller button you want. The current ones stay.")
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}
