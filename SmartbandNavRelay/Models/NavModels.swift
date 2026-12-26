import Foundation

enum TurnDirection: String, CaseIterable, Codable, Identifiable {
    case left
    case right
    case slightLeft
    case slightRight
    case sharpLeft
    case sharpRight
    case straight
    case uTurn
    case roundabout
    case destination
    case unknown

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .left: return "⬅️"
        case .right: return "➡️"
        case .slightLeft: return "↖️"
        case .slightRight: return "↗️"
        case .sharpLeft: return "↙️"
        case .sharpRight: return "↘️"
        case .straight: return "⬆️"
        case .uTurn: return "🔄"
        case .roundabout: return "🔁"
        case .destination: return "🏁"
        case .unknown: return "🧭"
        }
    }

    var sfSymbol: String {
        switch self {
        case .left: return "arrow.turn.up.left"
        case .right: return "arrow.turn.up.right"
        case .slightLeft: return "arrow.up.left"
        case .slightRight: return "arrow.up.right"
        case .sharpLeft: return "arrow.down.left"
        case .sharpRight: return "arrow.down.right"
        case .straight: return "arrow.up"
        case .uTurn: return "arrow.uturn.down"
        case .roundabout: return "arrow.triangle.2.circlepath"
        case .destination: return "flag.checkered"
        case .unknown: return "location.north.line"
        }
    }

    var labelID: String {
        switch self {
        case .left: return "Belok kiri"
        case .right: return "Belok kanan"
        case .slightLeft: return "Agak kiri"
        case .slightRight: return "Agak kanan"
        case .sharpLeft: return "Belok tajam kiri"
        case .sharpRight: return "Belok tajam kanan"
        case .straight: return "Lurus"
        case .uTurn: return "Putar balik"
        case .roundabout: return "Bundaran"
        case .destination: return "Tujuan"
        case .unknown: return "Ikuti navigasi"
        }
    }
}

struct NavInstruction: Equatable, Identifiable {
    let id: UUID
    let sourceID: String
    let sourceName: String
    let direction: TurnDirection
    let distanceText: String
    let distanceMeters: Int?
    let instructionText: String
    let etaText: String?
    let timestamp: Date

    init(
        id: UUID = UUID(),
        sourceID: String,
        sourceName: String,
        direction: TurnDirection,
        distanceText: String,
        distanceMeters: Int?,
        instructionText: String,
        etaText: String? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.sourceID = sourceID
        self.sourceName = sourceName
        self.direction = direction
        self.distanceText = distanceText
        self.distanceMeters = distanceMeters
        self.instructionText = instructionText
        self.etaText = etaText
        self.timestamp = timestamp
    }

    var turnKey: String {
        let prefix = String(instructionText.prefix(40)).lowercased()
        return "\(direction.rawValue)|\(prefix)"
    }
}

struct RelaySettings: Equatable, Codable {
    var enabled: Bool = true
    var vibrateOnApproachingTurn: Bool = true
    var vibrateThresholdMeters: Int = 100
    var showEta: Bool = true
    var useEmojiArrow: Bool = true
    var useShortBandText: Bool = false
    var speakTurnVoice: Bool = false
    var keepScreenAwakeWhileNavigating: Bool = true
    var allowShortcutsRelay: Bool = true
    var useTimeSensitiveNotifications: Bool = false
}

struct RelayUiState: Equatable {
    var isNavigating: Bool = false
    var isSimulatingRoute: Bool = false
    var lastInstruction: NavInstruction? = nil
    var lastEventMessage: String = "Siap menerima navigasi atau relay"
    var activeDestinationName: String? = nil
    var remainingDistanceText: String? = nil
    var remainingEtaText: String? = nil
    var totalRelayedCount: Int = 0
}
