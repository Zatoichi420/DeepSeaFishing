import AVFoundation

enum MusicLevel: String, CaseIterable {
    case off, quiet, medium, loud

    var title: String { rawValue.capitalized }
    var gain: Float {
        switch self {
        case .off: return 0
        case .quiet: return 0.5
        case .medium: return 1
        case .loud: return 1.3
        }
    }

    private static let key = "DeepSeaFishing.musicLevel"
    static var saved: MusicLevel {
        get { UserDefaults.standard.string(forKey: key).flatMap(MusicLevel.init) ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
}

/// How loud each layer of the fight music is. It starts with drums and bass when
/// the fish is hooked, adds strings as the line comes in, and brings in the full
/// brass tune when the fish is nearly at the boat.
struct FightMix: Equatable {
    var hook: Float = 0
    var drive: Float = 0
    var reel: Float = 0
    var legend: Float = 0

    init(progress: Double, isRunning: Bool, isLegend: Bool) {
        func ramp(_ from: Double, _ to: Double) -> Float { Float(min(1, max(0, (progress - from) / (to - from)))) }
        hook = 0.8 + 0.2 * ramp(0.3, 0.8)
        drive = max(ramp(0.15, 0.45), isRunning ? 0.6 : 0)
        reel = ramp(0.55, 0.8)
        legend = isLegend ? 0.8 : 0
    }
}

/// All the game's music. Long recorded tracks play in the harbor and at sea and
/// pick up where they left off; the fight music is four layers running in
/// lockstep, mixed live by how close the fish is.
final class SeaMusic {
    enum Mood { case none, harbor, sea, fight }
    enum Sting: String { case won = "music_won", lost = "music_lost" }

    static let harborTracks = ["music_harbor_1", "music_harbor_2"]
    static let seaTracks = ["music_sea_1", "music_sea_2"]
    static let fightLayers = ["music_fight_hook", "music_fight_drive", "music_fight_reel", "music_fight_legend"]

    /// A playlist that fades and pauses, rather than restarting every time a screen changes.
    private final class Bed {
        let node = AVAudioPlayerNode()
        let tracks: [String]
        var index = 0
        var gain: Float = 0
        var target: Float = 0
        var isScheduled = false
        var generation = 0
        init(_ tracks: [String]) { self.tracks = tracks }
    }

    var level = MusicLevel.saved { didSet { MusicLevel.saved = level } }

    private let engine: AVAudioEngine
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    private let harbor = Bed(harborTracks), sea = Bed(seaTracks)
    private var layerNodes: [AVAudioPlayerNode] = []
    private var layerBuffers: [AVAudioPCMBuffer] = []
    private var layerGains = [Float](repeating: 0, count: 4)
    private var mix: FightMix?
    private let stingNode = AVAudioPlayerNode()
    private var duck: Float = 1
    private var duckUntil = Date.distantPast
    private var quietUntil = Date.distantPast
    private(set) var mood = Mood.none
    private var isRunning = false

    init(engine: AVAudioEngine) {
        self.engine = engine
        layerNodes = Self.fightLayers.map { _ in AVAudioPlayerNode() }
        for node in [harbor.node, sea.node, stingNode] + layerNodes {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
    }

    /// Call after the engine starts, including after an interruption.
    func engineStarted() {
        isRunning = true
        for bed in [harbor, sea] {
            bed.generation += 1
            bed.node.stop()
            bed.isScheduled = false
        }
        let wasFighting = mix != nil
        for node in layerNodes { node.stop() }
        if wasFighting { startLayers() }
    }

    func engineStopped() { isRunning = false }

    func setMood(_ new: Mood) {
        mood = new
        harbor.target = new == .harbor ? 0.24 : 0
        sea.target = new == .sea ? 0.18 : 0
    }

    /// Lowers the music so speech stays clear.
    func duck(for seconds: TimeInterval) {
        duckUntil = max(duckUntil, Date().addingTimeInterval(seconds))
    }

    // MARK: - Fight

    func startFight(isLegend: Bool) {
        mix = FightMix(progress: 0, isRunning: false, isLegend: isLegend)
        startLayers()
    }

    func updateFight(progress: Double, isRunning: Bool, isLegend: Bool) {
        guard mix != nil else { return }
        mix = FightMix(progress: progress, isRunning: isRunning, isLegend: isLegend)
    }

    /// Fades the fight out under a short ending. The sea music waits for it.
    func endFight(_ sting: Sting?) {
        mix = nil
        quietUntil = Date().addingTimeInterval(sting == nil ? 1 : 9)
        guard let sting, isRunning, level != .off, let buffer = Self.load(sting.rawValue, format: format) else { return }
        stingNode.stop()
        stingNode.scheduleBuffer(buffer, at: nil)
        stingNode.play()
    }

    private func startLayers() {
        guard isRunning else { return }
        if layerBuffers.isEmpty {
            let loaded = Self.fightLayers.compactMap { Self.load($0, format: format) }
            guard loaded.count == layerNodes.count else { return }
            layerBuffers = loaded
        }
        // Every layer starts on the same clock tick, so they stay locked together.
        let start = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.12))
        layerGains = [0.8, 0, 0, 0]
        for (node, buffer) in zip(layerNodes, layerBuffers) {
            node.stop()
            node.volume = 0
            node.scheduleBuffer(buffer, at: nil, options: .loops)
            node.play(at: start)
        }
    }

    // MARK: - Mixing, 20 times a second

    func tick() {
        guard isRunning else { return }
        let now = Date()
        duck += ((now < duckUntil ? 0.35 : 1) - duck) * 0.2
        let master = level.gain * duck

        for bed in [harbor, sea] {
            let target = (mix != nil || now < quietUntil || level == .off) ? 0 : bed.target
            bed.gain += (target - bed.gain) * 0.05
            if target == 0, bed.gain < 0.004 {
                bed.gain = 0
                if bed.node.isPlaying { bed.node.pause() }
            } else if target > 0, !bed.node.isPlaying {
                if !bed.isScheduled { schedule(bed) }
                if bed.isScheduled { bed.node.play() }
            }
            bed.node.volume = bed.gain * master
        }

        let wanted: [Float] = mix.map { m -> [Float] in [m.hook, m.drive, m.reel, m.legend] } ?? [0, 0, 0, 0]
        for i in layerNodes.indices {
            layerGains[i] += (wanted[i] - layerGains[i]) * (mix == nil ? 0.2 : 0.06)
            layerNodes[i].volume = layerGains[i] * 0.65 * master
        }
        if mix == nil, layerNodes[0].isPlaying, layerGains.allSatisfy({ $0 < 0.01 }) {
            for node in layerNodes { node.stop() }
        }
        stingNode.volume = 0.6 * level.gain * max(duck, 0.6)
    }

    private func schedule(_ bed: Bed) {
        for _ in bed.tracks {
            let name = bed.tracks[bed.index]
            guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
                  let file = try? AVAudioFile(forReading: url), file.processingFormat == format
            else { bed.index = (bed.index + 1) % bed.tracks.count; continue }
            bed.generation += 1
            let generation = bed.generation
            bed.isScheduled = true
            bed.node.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { [weak self, weak bed] _ in
                DispatchQueue.main.async {
                    guard let self, let bed, bed.generation == generation else { return }
                    bed.index = (bed.index + 1) % bed.tracks.count
                    self.schedule(bed)
                }
            }
            return
        }
        bed.isScheduled = false
    }

    private static func load(_ name: String, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
              let file = try? AVAudioFile(forReading: url), file.processingFormat == format,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil
        else { return nil }
        return buffer
    }
}

/// Decides when the next seagull calls. One bird at a time, with a long quiet
/// gap after each call finishes, whatever screen the player is on.
struct GullTimer {
    static let callLength = 5.0
    private(set) var next: Date

    init(now: Date = Date()) { next = now.addingTimeInterval(12) }

    static func gap(for ground: FishingGround) -> ClosedRange<Double> {
        switch ground {
        case .coastalShelf: return 35...75
        case .canyonEdge: return 50...100
        case .gulfStream: return 80...150
        case .deepTrench: return 120...200
        }
    }

    mutating func isDue(now: Date, ground: FishingGround) -> Bool {
        guard now >= next else { return false }
        next = now.addingTimeInterval(Self.callLength + Double.random(in: Self.gap(for: ground)))
        return true
    }
}
