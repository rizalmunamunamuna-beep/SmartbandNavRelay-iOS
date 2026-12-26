import Foundation

enum NavigationParser {
    static let sourceGoogleMaps = "com.google.Maps"
    static let sourceWaze = "com.waze.iphone"
    static let sourceMapKit = "apple.mapkit"
    static let sourceShortcuts = "apple.shortcuts"
    static let sourceSimulation = "simulation"

    private static let distanceRegex = makeRegex(
        #"\b(\d+(?:[.,]\d+)?)\s*(km|m|meter|kilometers?|kilometres?)\b"#
    )
    private static let etaRegex = makeRegex(
        #"(\d{1,2}[:.]\d{2}|\d+\s*(?:mnt|menit|min|jam|hr))"#
    )

    private static let uTurnRegex = makeRegex(
        #"\b(putar\s+balik|u-?turn|make\s+a\s+u-?turn)\b"#
    )
    private static let roundaboutRegex = makeRegex(
        #"\b(bundaran|roundabout|rotary|keluar\s+di\s+jalan\s+keluar|at\s+the\s+roundabout)\b"#
    )
    private static let sharpLeftRegex = makeRegex(
        #"\b(belok\s+tajam\s+(?:ke\s+)?kiri|sharp\s+left)\b"#
    )
    private static let sharpRightRegex = makeRegex(
        #"\b(belok\s+tajam\s+(?:ke\s+)?kanan|sharp\s+right)\b"#
    )
    private static let slightLeftRegex = makeRegex(
        #"\b(agak\s+(?:ke\s+)?kiri|serong\s+kiri|slight\s+left|keep\s+left|tetap\s+di\s+kiri|bear\s+left)\b"#
    )
    private static let slightRightRegex = makeRegex(
        #"\b(agak\s+(?:ke\s+)?kanan|serong\s+kanan|slight\s+right|keep\s+right|tetap\s+di\s+kanan|bear\s+right)\b"#
    )
    private static let turnLeftRegex = makeRegex(
        #"\b(?:belok\w*|berbelok)\s+(?:ke\s+)?kiri\b|\bturn\s+left\b|\bleft\s+onto\b"#
    )
    private static let turnRightRegex = makeRegex(
        #"\b(?:belok\w*|berbelok)\s+(?:ke\s+)?kanan\b|\bturn\s+right\b|\bright\s+onto\b"#
    )
    private static let straightRegex = makeRegex(
        #"\b(lurus\s+terus|tetap\s+lurus|lanjutkan\s+lurus|continue\s+straight|continue\s+on|head\s+(?:north|south|east|west)|straight)\b"#
    )
    private static let destinationRegex = makeRegex(
        #"\b(tujuan\s+anda|tiba\s+di\s+tujuan|sampai\s+di\s+tujuan|arrived\s+at|your\s+destination|arrive\s+at)\b"#
    )

    private static let nonNavKeywords: [String] = [
        "ulasan", "review", "foto", "photo", "rating", "nilai tempat",
        "unduh peta", "offline map", "bagikan lokasi", "share location"
    ]

    static func parse(
        sourceID: String,
        sourceName: String? = nil,
        title: String?,
        text: String?,
        subText: String? = nil,
        bigText: String? = nil
    ) -> NavInstruction? {
        let parts = [title, text, bigText, subText]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !parts.isEmpty else { return nil }
        let combined = parts.joined(separator: " · ")

        let lower = combined.lowercased()
        if nonNavKeywords.contains(where: { lower.contains($0) }) {
            return nil
        }

        let direction = detectDirection(in: combined)
        let distanceMatch = firstMatch(in: title ?? "", regex: distanceRegex)
            ?? firstMatch(in: combined, regex: distanceRegex)

        let distanceMeters: Int?
        let distanceText: String
        if let match = distanceMatch,
           let valueStr = substring(of: match.source, range: match.result.range(at: 1)),
           let unitStr = substring(of: match.source, range: match.result.range(at: 2)),
           let fullStr = substring(of: match.source, range: match.result.range) {
            distanceMeters = parseMeters(valueRaw: valueStr, unitRaw: unitStr)
            distanceText = fullStr.replacingOccurrences(of: ".", with: ",")
        } else {
            distanceMeters = nil
            distanceText = ""
        }

        if direction == .unknown && distanceMeters == nil {
            return nil
        }

        let etaText = [subText, text]
            .compactMap { $0 }
            .compactMap { candidate -> String? in
                guard let match = firstMatch(in: candidate, regex: etaRegex) else { return nil }
                return substring(of: match.source, range: match.result.range)
            }
            .first

        let cleanInstruction = [text, bigText, title]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty && $0 != distanceText }
            ?? direction.labelID

        let resolvedSourceName = sourceName ?? displayName(for: sourceID)

        return NavInstruction(
            sourceID: sourceID,
            sourceName: resolvedSourceName,
            direction: direction,
            distanceText: distanceText,
            distanceMeters: distanceMeters,
            instructionText: cleanInstruction,
            etaText: etaText
        )
    }

    static func fromRouteStep(
        instructionText: String,
        distanceMeters: Int,
        etaText: String?,
        sourceID: String = sourceMapKit,
        sourceName: String = "Navigasi MapKit"
    ) -> NavInstruction {
        let direction = detectDirection(in: instructionText)
        let cleanText = instructionText.trimmingCharacters(in: .whitespacesAndNewlines)
        return NavInstruction(
            sourceID: sourceID,
            sourceName: sourceName,
            direction: direction,
            distanceText: formatDistance(meters: distanceMeters),
            distanceMeters: max(0, distanceMeters),
            instructionText: cleanText.isEmpty ? direction.labelID : cleanText,
            etaText: etaText
        )
    }

    static func detectDirection(in text: String) -> TurnDirection {
        if matches(destinationRegex, in: text) { return .destination }
        if matches(uTurnRegex, in: text) { return .uTurn }
        if matches(roundaboutRegex, in: text) { return .roundabout }
        if matches(sharpLeftRegex, in: text) { return .sharpLeft }
        if matches(sharpRightRegex, in: text) { return .sharpRight }
        if matches(slightLeftRegex, in: text) { return .slightLeft }
        if matches(slightRightRegex, in: text) { return .slightRight }
        if matches(turnLeftRegex, in: text) { return .left }
        if matches(turnRightRegex, in: text) { return .right }
        if matches(straightRegex, in: text) { return .straight }
        return .unknown
    }

    static func formatDistance(meters: Int) -> String {
        let safeMeters = max(0, meters)
        if safeMeters >= 1000 {
            let km = Double(safeMeters) / 1000.0
            let formatted = km >= 10
                ? String(format: "%.0f", km)
                : String(format: "%.1f", km).replacingOccurrences(of: ".", with: ",")
            return "\(formatted) km"
        }
        // Round to nearest 10 m above 50 m to reduce notification churn on smartbands
        if safeMeters > 50 {
            let rounded = ((safeMeters + 5) / 10) * 10
            return "\(rounded) m"
        }
        return "\(safeMeters) m"
    }

    static func formatEta(seconds: TimeInterval) -> String {
        let totalMinutes = max(1, Int((seconds / 60.0).rounded()))
        if totalMinutes >= 60 {
            let hours = totalMinutes / 60
            let mins = totalMinutes % 60
            return mins == 0 ? "\(hours) jam" : "\(hours) jam \(mins) mnt"
        }
        return "\(totalMinutes) mnt"
    }

    private static func displayName(for sourceID: String) -> String {
        switch sourceID {
        case sourceGoogleMaps: return "Google Maps"
        case sourceWaze: return "Waze"
        case sourceMapKit: return "Navigasi MapKit"
        case sourceShortcuts: return "Apple Shortcuts"
        case sourceSimulation: return "Simulasi"
        default: return sourceID
        }
    }

    private static func parseMeters(valueRaw: String, unitRaw: String) -> Int? {
        let normalized = valueRaw.replacingOccurrences(of: ",", with: ".")
        guard let number = Double(normalized) else { return nil }
        return unitRaw.lowercased().hasPrefix("k")
            ? Int(number * 1000.0)
            : Int(number)
    }

    private static func makeRegex(_ pattern: String) -> NSRegularExpression {
        // Patterns are static compile-time constants validated during authoring.
        return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    private static func matches(_ regex: NSRegularExpression, in text: String) -> Bool {
        return firstMatch(in: text, regex: regex) != nil
    }

    private static func firstMatch(
        in text: String,
        regex: NSRegularExpression
    ) -> (source: String, result: NSTextCheckingResult)? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else {
            return nil
        }
        return (text, match)
    }

    private static func substring(of text: String, range: NSRange) -> String? {
        guard let swiftRange = Range(range, in: text) else { return nil }
        return String(text[swiftRange])
    }
}
