import AppKit
import Combine
import Darwin
import Foundation
import Network
import SQLite3
import SwiftUI

// MARK: - Models

enum AgentSessionSource: String, CaseIterable {
    case claudeCode
    case antigravity

    var label: String {
        switch self {
        case .claudeCode: return "Claude"
        case .antigravity: return "Gemini"
        }
    }

    var fullName: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .antigravity: return "Antigravity"
        }
    }

    var iconName: String {
        switch self {
        case .claudeCode: return "terminal.fill"
        case .antigravity: return "sparkles"
        }
    }

    var color: Color {
        switch self {
        case .claudeCode: return Color(red: 0.92, green: 0.56, blue: 0.36)
        case .antigravity: return Color(red: 0.25, green: 0.88, blue: 0.94)
        }
    }
}

enum AgentSourceFilter: String, CaseIterable, Identifiable {
    case all = "Todos"
    case claude = "Claude"
    case antigravity = "Gemini"

    var id: String { rawValue }

    func matches(_ source: AgentSessionSource) -> Bool {
        switch self {
        case .all: return true
        case .claude: return source == .claudeCode
        case .antigravity: return source == .antigravity
        }
    }
}

enum AgentSessionCategory: String, CaseIterable, Identifiable {
    case needsAssistance
    case working
    case finished

    var id: String { rawValue }

    var title: String {
        switch self {
        case .needsAssistance: return "PRECISAM DE ASSISTÊNCIA"
        case .working: return "TRABALHANDO"
        case .finished: return "FINALIZADAS"
        }
    }
}

enum ClaudeSessionState: String, CaseIterable {
    case needsYou
    case waitingTerminal
    case yourTurn
    case error
    case working
    case idle
    case ended

    var priority: Int {
        switch self {
        case .needsYou: return 0
        case .waitingTerminal: return 1
        case .yourTurn, .error: return 2
        case .working: return 3
        case .idle: return 4
        case .ended: return 5
        }
    }

    var label: String {
        switch self {
        case .needsYou: return "Precisa de você"
        case .waitingTerminal: return "No terminal"
        case .yourTurn: return "Sua vez"
        case .error: return "Erro"
        case .working: return "Trabalhando"
        case .idle: return "Inativa"
        case .ended: return "Encerrada"
        }
    }

    var color: Color {
        switch self {
        case .needsYou: return Color(red: 1.0, green: 0.42, blue: 0.42)
        case .waitingTerminal: return Color(red: 1.0, green: 0.72, blue: 0.24)
        case .yourTurn: return Color(red: 0.25, green: 0.88, blue: 0.80)
        case .error: return Color(red: 1.0, green: 0.32, blue: 0.30)
        case .working: return Color(red: 0.30, green: 0.90, blue: 0.56)
        case .idle: return Color.white.opacity(0.62)
        case .ended: return Color.white.opacity(0.35)
        }
    }

    var iconName: String {
        switch self {
        case .needsYou: return "hand.raised.fill"
        case .waitingTerminal: return "terminal.fill"
        case .yourTurn: return "checkmark.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        case .working: return "sparkle"
        case .idle: return "circle.fill"
        case .ended: return "power"
        }
    }
}

enum ClaudePendingKind: String {
    case permission
    case question
    case plan

    var displayLabel: String {
        switch self {
        case .permission: return "Permissão"
        case .question: return "Pergunta"
        case .plan: return "Plano"
        }
    }
}

struct ClaudePendingRequest: Identifiable {
    let id: UUID
    let sessionId: String
    var source: AgentSessionSource = .claudeCode
    let kind: ClaudePendingKind
    let event: String
    let toolName: String
    let toolInput: [String: Any]
    let suggestions: [[String: Any]]
    let createdAt: Date
    fileprivate let responder: ClaudeHookResponder
}

struct ClaudeSession: Identifiable {
    let id: String
    var source: AgentSessionSource = .claudeCode
    var cwd: String
    var projectName: String
    var title: String?
    var model: String?
    var hasStatuslineModel: Bool = false
    var effort: String?
    var permissionMode: String?
    var state: ClaudeSessionState
    var activity: String
    var lastPrompt: String?
    var lastAssistantMessage: String?
    var contextTokens: Int?
    var contextWindow: Int?
    var contextPct: Double?
    var sessionTokens: Int?
    var sessionBillableTokens: Int?
    var costUSD: Double?
    var pid: Int32?
    var termProgram: String?
    var transcriptPath: String?
    var startedAt: Date
    var lastEventAt: Date
    var subagentsRunning: Int = 0
    var hasPermissionPromptInTerminal: Bool = false
    var discoveredFromProcess: Bool = false

    var displayTitle: String {
        if let t = title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            return t
        }
        if let p = lastPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            let singleLine = p.replacingOccurrences(of: "\n", with: " ")
            if singleLine.count > 60 {
                return String(singleLine.prefix(60)) + "…"
            }
            return singleLine
        }
        return projectName
    }
}

struct ClaudeRateLimits: Equatable {
    var fiveHourPct: Double?
    var fiveHourReset: Date?
    var sevenDayPct: Double?
    var sevenDayReset: Date?
    var spendLimitPct: Double?
    var spendLimitReset: Date?
    var spendUsedUSD: Double?
    var spendLimitUSD: Double?
    var updatedAt: Date
}

struct ClaudeModelUsage: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let tokens: Int
}

enum AgentUsagePeriod: String, CaseIterable, Identifiable {
    case today
    case sevenDays
    case thirtyDays
    case allTime

    var id: String { rawValue }

    var label: String {
        switch self {
        case .today: return "Hoje"
        case .sevenDays: return "7 dias"
        case .thirtyDays: return "30 dias"
        case .allTime: return "All time"
        }
    }

    var shortLabel: String {
        switch self {
        case .today: return "Hoje"
        case .sevenDays: return "7d"
        case .thirtyDays: return "30d"
        case .allTime: return "All time"
        }
    }

    var pillTitle: String {
        shortLabel
    }
}

struct AgentTokenBreakdown: Equatable {
    let inputTokens: Int
    let outputTokens: Int
    let cacheCreationTokens: Int
    let cacheReadTokens: Int
    let messages: Int
    let sessions: Int
    let costUSD: Double

    var billableTokens: Int {
        inputTokens + outputTokens + cacheCreationTokens
    }

    var totalTokens: Int {
        inputTokens + outputTokens + cacheCreationTokens + cacheReadTokens
    }

    static let zero = AgentTokenBreakdown(
        inputTokens: 0,
        outputTokens: 0,
        cacheCreationTokens: 0,
        cacheReadTokens: 0,
        messages: 0,
        sessions: 0,
        costUSD: 0
    )

    static func + (lhs: AgentTokenBreakdown, rhs: AgentTokenBreakdown) -> AgentTokenBreakdown {
        AgentTokenBreakdown(
            inputTokens: lhs.inputTokens + rhs.inputTokens,
            outputTokens: lhs.outputTokens + rhs.outputTokens,
            cacheCreationTokens: lhs.cacheCreationTokens + rhs.cacheCreationTokens,
            cacheReadTokens: lhs.cacheReadTokens + rhs.cacheReadTokens,
            messages: lhs.messages + rhs.messages,
            sessions: lhs.sessions + rhs.sessions,
            costUSD: lhs.costUSD + rhs.costUSD
        )
    }
}

struct DailyTokenUsage: Identifiable, Equatable {
    let id: String
    let date: Date
    let claudeTokens: Int
    let antigravityTokens: Int
    let claudeMessages: Int
    let antigravityMessages: Int

    var totalTokens: Int {
        claudeTokens + antigravityTokens
    }

    func tokens(for filter: AgentSourceFilter) -> Int {
        switch filter {
        case .all: return totalTokens
        case .claude: return claudeTokens
        case .antigravity: return antigravityTokens
        }
    }

    func messages(for filter: AgentSourceFilter) -> Int {
        switch filter {
        case .all: return claudeMessages + antigravityMessages
        case .claude: return claudeMessages
        case .antigravity: return antigravityMessages
        }
    }
}

struct AgentEnvironmentalImpact: Equatable {
    let energyWh: Double
    let waterLiters: Double
    let co2Grams: Double
    let totalTokens: Int

    static func estimate(from breakdown: AgentTokenBreakdown) -> AgentEnvironmentalImpact {
        let outputWh = Double(breakdown.outputTokens) * 0.00045
        let freshInputWh = Double(breakdown.inputTokens + breakdown.cacheCreationTokens) * 0.00010
        let cacheReadWh = Double(breakdown.cacheReadTokens) * 0.000015
        let energyWh = outputWh + freshInputWh + cacheReadWh
        let waterLiters = (energyWh / 1000.0) * 2.0
        let co2Grams = (energyWh / 1000.0) * 380.0
        return AgentEnvironmentalImpact(
            energyWh: energyWh,
            waterLiters: waterLiters,
            co2Grams: co2Grams,
            totalTokens: breakdown.totalTokens
        )
    }

    var waterValueText: String {
        if waterLiters < 0.001 {
            return "0 mL"
        } else if waterLiters < 1.0 {
            return "\(Int((waterLiters * 1000.0).rounded())) mL"
        } else if waterLiters < 10.0 {
            return "\(ClaudeFormatting.formatDecimalPT(waterLiters, decimals: 2)) L"
        } else if waterLiters < 100.0 {
            return "\(ClaudeFormatting.formatDecimalPT(waterLiters, decimals: 1)) L"
        } else {
            return "\(ClaudeFormatting.formatCompactCount(Int(waterLiters.rounded()))) L"
        }
    }

    var waterEquivalenceText: String {
        if waterLiters <= 0 {
            return "Sem consumo no período"
        } else if waterLiters < 0.25 {
            let sips = max(1, Int((waterLiters / 0.05).rounded()))
            return "≈ \(sips) \(sips == 1 ? "gole" : "goles") d'água"
        } else if waterLiters < 2.0 {
            return "≈ \(ClaudeFormatting.formatDecimalPT(waterLiters / 0.25, decimals: 1)) copos de 250 mL"
        } else if waterLiters < 30.0 {
            let bottles = max(1, Int((waterLiters / 0.5).rounded()))
            return "≈ \(bottles) \(bottles == 1 ? "garrafa" : "garrafas") de 500 mL"
        } else {
            let baths = waterLiters / 45.0
            if baths >= 10.0 {
                return "≈ \(ClaudeFormatting.formatCompactCount(Int(baths.rounded()))) banhos de 5 min"
            }
            return "≈ \(ClaudeFormatting.formatDecimalPT(baths, decimals: 1)) banhos de 5 min"
        }
    }

    var co2ValueText: String {
        if co2Grams < 1.0 {
            return "0 g"
        } else if co2Grams < 1000.0 {
            return "\(Int(co2Grams.rounded())) g"
        } else if co2Grams < 10_000.0 {
            return "\(ClaudeFormatting.formatDecimalPT(co2Grams / 1000.0, decimals: 2)) kg"
        } else if co2Grams < 100_000.0 {
            return "\(ClaudeFormatting.formatDecimalPT(co2Grams / 1000.0, decimals: 1)) kg"
        } else if co2Grams < 1_000_000.0 {
            return "\(ClaudeFormatting.formatCompactCount(Int((co2Grams / 1000.0).rounded()))) kg"
        } else {
            return "\(ClaudeFormatting.formatDecimalPT(co2Grams / 1_000_000.0, decimals: 2)) t"
        }
    }

    var co2EquivalenceText: String {
        if co2Grams <= 0 {
            return "Sem emissão no período"
        } else if co2Grams < 200.0 {
            let meters = max(5, Int((co2Grams / 0.2).rounded()))
            return "≈ \(meters) m de carro"
        } else {
            let km = co2Grams / 200.0
            if km >= 100.0 {
                return "≈ \(ClaudeFormatting.formatCompactCount(Int(km.rounded()))) km de carro"
            }
            return "≈ \(ClaudeFormatting.formatDecimalPT(km, decimals: 1)) km de carro"
        }
    }

    var energyValueText: String {
        if energyWh < 1.0 {
            return "0 Wh"
        } else if energyWh < 1000.0 {
            return "\(Int(energyWh.rounded())) Wh"
        } else {
            let kWh = energyWh / 1000.0
            if kWh >= 10_000.0 {
                return "\(ClaudeFormatting.formatDecimalPT(kWh / 1000.0, decimals: 1)) MWh"
            } else if kWh >= 100.0 {
                return "\(ClaudeFormatting.formatCompactCount(Int(kWh.rounded()))) kWh"
            }
            return "\(ClaudeFormatting.formatDecimalPT(kWh, decimals: 2)) kWh"
        }
    }

    var energyEquivalenceText: String {
        if energyWh <= 0 {
            return "Sem consumo no período"
        } else if energyWh < 15.0 {
            let pct = max(1, Int((energyWh / 15.0 * 100.0).rounded()))
            return "≈ \(pct)% de 1 carga de iPhone"
        } else {
            let kWh = energyWh / 1000.0
            if kWh >= 200.0 {
                return "≈ \(ClaudeFormatting.formatDecimalPT(kWh / 180.0, decimals: 1)) meses de luz em 1 casa"
            }
            let charges = max(1, Int((energyWh / 15.0).rounded()))
            return "≈ \(ClaudeFormatting.formatCompactCount(charges)) \(charges == 1 ? "carga" : "cargas") de iPhone"
        }
    }

    private var estimatedPages: Double {
        Double(totalTokens) / 400.0
    }

    var readingValueText: String {
        guard totalTokens > 0 else { return "0 págs" }
        let pages = estimatedPages
        let books = pages / 250.0
        if books >= 1.0 {
            let numStr = books >= 10.0
                ? ClaudeFormatting.formatCompactCount(Int(books.rounded()))
                : ClaudeFormatting.formatDecimalPT(books, decimals: 1)
            return "\(numStr) \(books < 1.5 ? "livro" : "livros")"
        }
        return "\(max(1, Int(pages.rounded()))) págs"
    }

    var readingEquivalenceText: String {
        guard totalTokens > 0 else { return "Nenhum token no período" }
        let pages = estimatedPages
        let books = pages / 250.0
        if books >= 1.0 {
            return "≈ \(ClaudeFormatting.formatCompactCount(Int(pages.rounded()))) páginas"
        }
        return "≈ \(ClaudeFormatting.formatTokens(totalTokens)) tokens lidos"
    }
}

struct SessionTokenTotals: Equatable {
    let total: Int
    let billable: Int
}

struct ClaudeLocalPlanUsage: Equatable {
    let claude5h: AgentTokenBreakdown
    let claudeToday: AgentTokenBreakdown
    let claude7d: AgentTokenBreakdown
    let claude30d: AgentTokenBreakdown
    let claudeAllTime: AgentTokenBreakdown

    let agy5h: AgentTokenBreakdown
    let agyToday: AgentTokenBreakdown
    let agy7d: AgentTokenBreakdown
    let agy30d: AgentTokenBreakdown
    let agyAllTime: AgentTokenBreakdown

    let dailyHistory: [DailyTokenUsage]
    let monthlyHistory: [DailyTokenUsage]
    let topModelsClaude: [ClaudeModelUsage]
    let topModelsAgy: [ClaudeModelUsage]
    let topModelsAllTimeClaude: [ClaudeModelUsage]
    let topModelsAllTimeAgy: [ClaudeModelUsage]
    let claudeActiveDays: Int
    let agyActiveDays: Int
    let allActiveDays: Int
    let claudeFirstDate: Date?
    let agyFirstDate: Date?
    let sessionTotals: [String: SessionTokenTotals]
    let updatedAt: Date

    func breakdown(for period: AgentUsagePeriod, filter: AgentSourceFilter) -> AgentTokenBreakdown {
        let claude: AgentTokenBreakdown
        let agy: AgentTokenBreakdown
        switch period {
        case .today:
            claude = claudeToday
            agy = agyToday
        case .sevenDays:
            claude = claude7d
            agy = agy7d
        case .thirtyDays:
            claude = claude30d
            agy = agy30d
        case .allTime:
            claude = claudeAllTime
            agy = agyAllTime
        }
        switch filter {
        case .all: return claude + agy
        case .claude: return claude
        case .antigravity: return agy
        }
    }

    func fiveHourBreakdown(filter: AgentSourceFilter) -> AgentTokenBreakdown {
        switch filter {
        case .all: return claude5h + agy5h
        case .claude: return claude5h
        case .antigravity: return agy5h
        }
    }

    func topModels(for filter: AgentSourceFilter, period: AgentUsagePeriod = .sevenDays) -> [ClaudeModelUsage] {
        let claudeModels = period == .allTime ? topModelsAllTimeClaude : topModelsClaude
        let agyModels = period == .allTime ? topModelsAllTimeAgy : topModelsAgy
        switch filter {
        case .claude:
            return Array(claudeModels.prefix(4))
        case .antigravity:
            return Array(agyModels.prefix(4))
        case .all:
            var merged: [String: Int] = [:]
            for item in claudeModels { merged[item.name, default: 0] += item.tokens }
            for item in agyModels { merged[item.name, default: 0] += item.tokens }
            return merged
                .sorted { $0.value > $1.value }
                .prefix(4)
                .map { ClaudeModelUsage(name: $0.key, tokens: $0.value) }
        }
    }

    func activeDays(for filter: AgentSourceFilter) -> Int {
        switch filter {
        case .all: return allActiveDays
        case .claude: return claudeActiveDays
        case .antigravity: return agyActiveDays
        }
    }

    func firstActivityDate(for filter: AgentSourceFilter) -> Date? {
        switch filter {
        case .claude: return claudeFirstDate
        case .antigravity: return agyFirstDate
        case .all:
            if let c = claudeFirstDate, let a = agyFirstDate {
                return min(c, a)
            }
            return claudeFirstDate ?? agyFirstDate
        }
    }

    func currentStreak(for filter: AgentSourceFilter) -> Int {
        guard !dailyHistory.isEmpty else { return 0 }
        let reversed = Array(dailyHistory.reversed())
        var idx = 0
        if reversed[0].tokens(for: filter) == 0 {
            idx = 1
        }
        var streak = 0
        while idx < reversed.count && reversed[idx].tokens(for: filter) > 0 {
            streak += 1
            idx += 1
        }
        return streak
    }
}

struct ClaudeRecentSession: Identifiable, Equatable {
    let id: String
    var source: AgentSessionSource = .claudeCode
    let cwd: String
    let projectName: String
    let title: String?
    let lastPrompt: String?
    let model: String?
    let transcriptPath: String
    let lastActivityAt: Date
    let costUSD: Double?

    var displayTitle: String {
        if let t = title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            return t
        }
        if let p = lastPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty {
            let singleLine = p.replacingOccurrences(of: "\n", with: " ")
            if singleLine.count > 60 {
                return String(singleLine.prefix(60)) + "…"
            }
            return singleLine
        }
        return projectName
    }
}

enum ClaudeServerStatus: Equatable {
    case starting
    case listening(port: UInt16)
    case portBusyBySpyWater(port: UInt16)
    case failed(String)

    var isListening: Bool {
        if case .listening = self { return true }
        return false
    }
}

enum ClaudeMonitorSubtab: String, CaseIterable, Identifiable {
    case live
    case recent
    case usage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .live: return "Ao vivo"
        case .recent: return "Recentes"
        case .usage: return "Uso"
        }
    }
}

// MARK: - Formatting & Dictionary Helpers (fileprivate to stay scoped cleanly)

private extension Dictionary where Key == String, Value == Any {
    func str(_ key: String) -> String? {
        self[key] as? String
    }

    func nonEmptyStr(_ key: String) -> String? {
        guard let s = self[key] as? String else { return nil }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : s
    }

    func dict(_ key: String) -> [String: Any]? {
        self[key] as? [String: Any]
    }

    func arr(_ key: String) -> [[String: Any]]? {
        self[key] as? [[String: Any]]
    }

    func anyArr(_ key: String) -> [Any]? {
        self[key] as? [Any]
    }

    func int(_ key: String) -> Int? {
        guard let num = self[key] as? NSNumber else { return nil }
        if CFGetTypeID(num) == CFBooleanGetTypeID() { return nil }
        return num.intValue
    }

    func double(_ key: String) -> Double? {
        guard let num = self[key] as? NSNumber else { return nil }
        if CFGetTypeID(num) == CFBooleanGetTypeID() { return nil }
        return num.doubleValue
    }

    func bool(_ key: String) -> Bool? {
        self[key] as? Bool
    }
}

private func claudeJSONData(_ obj: Any) -> Data {
    (try? JSONSerialization.data(withJSONObject: obj, options: [])) ?? Data()
}

enum ClaudeFormatting {
    static func formatModelName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let effortTags: Set<String> = ["low", "medium", "high", "xhigh", "max"]

        if lower.hasPrefix("claude-") {
            var parts = lower.dropFirst("claude-".count).split(separator: "-").map(String.init)
            guard !parts.isEmpty else { return trimmed }

            if let last = parts.last, last.count == 8, last.allSatisfy(\.isNumber) {
                parts.removeLast()
            }
            var suffix = ""
            if let last = parts.last, effortTags.contains(last) {
                suffix = " (\(last.prefix(1).uppercased() + last.dropFirst()))" + suffix
                parts.removeLast()
            }
            if let last = parts.last, last == "1m" {
                suffix = " (1M)" + suffix
                parts.removeLast()
            }
            guard let family = parts.first else { return trimmed }
            let familyTitle = family.prefix(1).uppercased() + family.dropFirst()
            let rest = parts.dropFirst()
            if rest.isEmpty {
                return familyTitle + suffix
            }
            let version = rest.joined(separator: ".")
            return "\(familyTitle) \(version)\(suffix)"
        }

        if lower.hasPrefix("gemini-") {
            var parts = lower.split(separator: "-").map(String.init)
            var suffix = ""
            if let last = parts.last, effortTags.contains(last) {
                suffix = " (\(last.prefix(1).uppercased() + last.dropFirst()))"
                parts.removeLast()
            }
            let words = parts.map { part -> String in
                if part.allSatisfy({ $0.isNumber || $0 == "." }) {
                    return part
                }
                return part.prefix(1).uppercased() + part.dropFirst()
            }
            return words.joined(separator: " ") + suffix
        }

        return trimmed
    }

    static func formatTokens(_ n: Int) -> String {
        if n >= 1_000_000_000 {
            let v = Double(n) / 1_000_000_000.0
            if v >= 100 {
                return "\(Int(v.rounded()))B"
            }
            return v.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(v))B" : String(format: "%.1fB", v)
        } else if n >= 1_000_000 {
            let v = Double(n) / 1_000_000.0
            if v >= 100 {
                return "\(Int(v.rounded()))M"
            }
            return v.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(v))M" : String(format: "%.1fM", v)
        } else if n >= 10_000 {
            return "\(n / 1_000)k"
        } else if n >= 1_000 {
            let v = Double(n) / 1_000.0
            return v.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(v))k" : String(format: "%.1fk", v)
        }
        return "\(n)"
    }

    static func formatDecimalPT(_ value: Double, decimals: Int) -> String {
        let formatted = String(format: "%.\(decimals)f", value)
        return formatted.replacingOccurrences(of: ".", with: ",")
    }

    static func formatCompactCount(_ n: Int) -> String {
        if n >= 10_000 {
            return formatTokens(n)
        }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    static func formatCost(_ usd: Double) -> String {
        if usd < 0.01 && usd > 0 {
            return "<$0.01"
        }
        return String(format: "$%.2f", usd)
    }

    static func formatRelativeTime(_ date: Date, now: Date = Date()) -> String {
        let sec = max(0, Int(now.timeIntervalSince(date)))
        if sec < 60 { return "há \(sec)s" }
        let min = sec / 60
        if min < 60 { return "há \(min)m" }
        let hrs = min / 60
        if hrs < 24 { return "há \(hrs)h" }
        let days = hrs / 24
        return "há \(days)d"
    }

    static func formatTimeUntil(_ date: Date, now: Date = Date()) -> String {
        let sec = max(0, Int(date.timeIntervalSince(now)))
        if sec < 60 { return "\(sec)s" }
        let min = sec / 60
        if min < 60 { return "\(min)m" }
        let hrs = min / 60
        let remMin = min % 60
        if hrs < 24 {
            return remMin > 0 ? "\(hrs)h\(remMin)m" : "\(hrs)h"
        }
        let days = hrs / 24
        let remHrs = hrs % 24
        return remHrs > 0 ? "\(days)d\(remHrs)h" : "\(days)d"
    }
}

// MARK: - HTTP Hook Responder & Server (Network.framework)

private final class ClaudeHookResponder: @unchecked Sendable {
    private let lock = NSLock()
    private var responded = false
    private var disconnected = false
    private let connection: NWConnection
    private var onClientGone: (() -> Void)?

    init(connection: NWConnection) {
        self.connection = connection
    }

    var hasResponded: Bool {
        lock.lock()
        defer { lock.unlock() }
        return responded
    }

    func setOnClientGone(_ handler: @escaping () -> Void) {
        var shouldFireNow = false
        lock.lock()
        if disconnected && !responded {
            shouldFireNow = true
        } else if !responded {
            self.onClientGone = handler
        }
        lock.unlock()

        if shouldFireNow {
            DispatchQueue.main.async { handler() }
        }
    }

    func respond(statusCode: Int = 200, statusText: String = "OK", body: Data? = nil) {
        lock.lock()
        if responded {
            lock.unlock()
            return
        }
        responded = true
        onClientGone = nil
        lock.unlock()

        let payload = body ?? Data()
        let header = "HTTP/1.1 \(statusCode) \(statusText)\r\nContent-Type: application/json\r\nContent-Length: \(payload.count)\r\nConnection: close\r\n\r\n"
        var full = Data(header.utf8)
        full.append(payload)

        connection.send(content: full, completion: .contentProcessed { _ in
            self.connection.cancel()
        })
    }

    func markClientGone() {
        lock.lock()
        if responded || disconnected {
            lock.unlock()
            return
        }
        disconnected = true
        let handler = onClientGone
        onClientGone = nil
        lock.unlock()

        connection.cancel()
        if let handler {
            DispatchQueue.main.async { handler() }
        }
    }
}

private final class ClaudeHookServer: @unchecked Sendable {
    let port: UInt16
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.leonardocruz.ilhadinamica.claude-hook-server")

    var onEvent: (([String: Any], [String: String]) -> Void)?
    var onBlockingHook: (([String: Any], [String: String], ClaudeHookResponder) -> Void)?
    var onAgyEvent: ((String, [String: Any], [String: String]) -> Void)?
    var onAgyPreToolUse: (([String: Any], [String: String], ClaudeHookResponder) -> Void)?
    var onStatusline: (([String: Any]) -> Void)?
    var onReady: ((UInt16) -> Void)?
    var onListenFailure: ((UInt16, String) -> Void)?
    var onGetPending: ((@escaping ([[String: Any]]) -> Void) -> Void)?
    var onGetSessions: ((@escaping ([[String: Any]]) -> Void) -> Void)?

    init(port: UInt16 = UInt16(ProcessInfo.processInfo.environment["SPYWATER_PORT"] ?? "") ?? 47821) {
        self.port = port
    }

    func start() {
        stop()
        do {
            let params = NWParameters.tcp
            guard let nwPort = NWEndpoint.Port(rawValue: port) else {
                let p = port
                DispatchQueue.main.async { self.onListenFailure?(p, "Porta inválida: \(p)") }
                return
            }
            params.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host("127.0.0.1"), port: nwPort)
            params.allowLocalEndpointReuse = true

            let listener = try NWListener(using: params)
            self.listener = listener
            let p = port

            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    DispatchQueue.main.async { self.onReady?(p) }
                case .waiting(let err):
                    DispatchQueue.main.async {
                        self.onListenFailure?(p, err.localizedDescription)
                    }
                case .failed(let err):
                    DispatchQueue.main.async {
                        self.onListenFailure?(p, err.localizedDescription)
                    }
                case .cancelled:
                    break
                default:
                    break
                }
            }

            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }

            listener.start(queue: queue)
        } catch {
            let p = port
            let desc = error.localizedDescription
            DispatchQueue.main.async {
                self.onListenFailure?(p, desc)
            }
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func accept(_ connection: NWConnection) {
        let handler = ClaudeHookConnectionHandler(connection: connection, queue: queue, server: self)
        handler.start()
    }

    fileprivate func route(
        method: String,
        path: String,
        headers: [String: String],
        body: Data,
        connection: NWConnection
    ) {
        let responder = ClaudeHookResponder(connection: connection)

        if headers["origin"] != nil {
            responder.respond(statusCode: 403, statusText: "Forbidden", body: claudeJSONData(["error": "origin_forbidden"]))
            return
        }

        if method == "GET" && path == "/health" {
            responder.respond(body: claudeJSONData(["ok": true, "app": "IlhaDinamica"]))
            return
        }

        if method == "POST" && path == "/hook" {
            guard let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
                responder.respond(statusCode: 400, statusText: "Bad Request", body: claudeJSONData(["error": "invalid_json"]))
                return
            }
            if headers["x-spy-mode"] == "wait" {
                watchDisconnect(connection: connection, responder: responder)
                DispatchQueue.main.async {
                    self.onBlockingHook?(json, headers, responder)
                }
            } else {
                responder.respond(body: nil)
                DispatchQueue.main.async {
                    self.onEvent?(json, headers)
                }
            }
            return
        }

        if method == "POST" && path == "/hook/agy" {
            guard let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
                responder.respond(statusCode: 400, statusText: "Bad Request", body: claudeJSONData(["error": "invalid_json"]))
                return
            }
            let event = headers["x-spy-event"] ?? ""
            if event == "PreToolUse" {
                watchDisconnect(connection: connection, responder: responder)
                DispatchQueue.main.async {
                    self.onAgyPreToolUse?(json, headers, responder)
                }
            } else {
                let ack = (event == "Stop") ? claudeJSONData(["decision": "allow"]) : claudeJSONData([:])
                responder.respond(body: ack)
                DispatchQueue.main.async {
                    self.onAgyEvent?(event, json, headers)
                }
            }
            return
        }

        if method == "POST" && path == "/statusline" {
            if let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] {
                DispatchQueue.main.async {
                    self.onStatusline?(json)
                }
            }
            responder.respond(body: nil)
            return
        }

        if method == "GET" && path == "/pending" {
            DispatchQueue.main.async {
                guard let getPending = self.onGetPending else {
                    responder.respond(body: claudeJSONData([]))
                    return
                }
                getPending { items in
                    responder.respond(body: claudeJSONData(items))
                }
            }
            return
        }

        if method == "GET" && path == "/sessions" {
            DispatchQueue.main.async {
                guard let getSessions = self.onGetSessions else {
                    responder.respond(body: claudeJSONData([]))
                    return
                }
                getSessions { items in
                    responder.respond(body: claudeJSONData(items))
                }
            }
            return
        }

        responder.respond(statusCode: 404, statusText: "Not Found", body: claudeJSONData(["error": "not_found"]))
    }

    private func watchDisconnect(connection: NWConnection, responder: ClaudeHookResponder) {
        connection.stateUpdateHandler = { state in
            switch state {
            case .failed, .cancelled:
                responder.markClientGone()
            default:
                break
            }
        }
        func waitEOF() {
            guard !responder.hasResponded else { return }
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { _, _, isComplete, error in
                if isComplete || error != nil {
                    responder.markClientGone()
                } else if !responder.hasResponded {
                    waitEOF()
                }
            }
        }
        waitEOF()
    }
}

private final class ClaudeHookConnectionHandler {
    private let connection: NWConnection
    private let queue: DispatchQueue
    private weak var server: ClaudeHookServer?
    private var buffer = Data()
    private var handled = false

    init(connection: NWConnection, queue: DispatchQueue, server: ClaudeHookServer) {
        self.connection = connection
        self.queue = queue
        self.server = server
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                self?.connection.cancel()
            }
        }
        connection.start(queue: queue)
        receiveMore()
    }

    private func receiveMore() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
            if let data, !data.isEmpty {
                self.buffer.append(data)
            }
            if self.tryProcess() {
                return
            }
            if isComplete || error != nil {
                if !self.handled {
                    self.connection.cancel()
                }
                return
            }
            self.receiveMore()
        }
    }

    private func tryProcess() -> Bool {
        guard !handled else { return true }
        let separator = Data("\r\n\r\n".utf8)
        guard let headerRange = buffer.range(of: separator) else {
            return false
        }
        let headerData = buffer.subdata(in: 0..<headerRange.lowerBound)
        guard let headerString = String(data: headerData, encoding: .utf8) else {
            handled = true
            connection.cancel()
            return true
        }

        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            handled = true
            connection.cancel()
            return true
        }
        let parts = requestLine.split(separator: " ", maxSplits: 2)
        guard parts.count >= 2 else {
            handled = true
            connection.cancel()
            return true
        }
        let method = String(parts[0]).uppercased()
        let rawPath = String(parts[1])
        let path = rawPath.split(separator: "?", maxSplits: 1).first.map(String.init) ?? rawPath

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let val = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[key] = val
        }

        let contentLength = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = headerRange.upperBound
        guard buffer.count >= bodyStart + contentLength else {
            return false
        }

        handled = true
        let body = buffer.subdata(in: bodyStart..<(bodyStart + contentLength))
        server?.route(method: method, path: path, headers: headers, body: body, connection: connection)
        return true
    }
}

// MARK: - Transcript Reader & Local Usage Tracker

private enum ClaudeTranscriptTailState: Equatable {
    case working
    case interrupted(Date?)
    case completed(Date?)
}

private struct ClaudeTranscriptSnapshot {
    var title: String?
    var lastPrompt: String?
    var lastAssistantMessage: String?
    var model: String?
    var contextTokens: Int?
    var contextWindow: Int?
    var costUSD: Double?
    var cwd: String?
    var tailState: ClaudeTranscriptTailState?
}

private enum ClaudeTranscriptReader {
    private static func parseISOTimestamp(_ str: String?) -> Date? {
        guard let str, !str.isEmpty else { return nil }
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: str) { return d }
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        return f2.date(from: str)
    }

    private static func isUserInterruptMessage(_ msg: [String: Any]) -> Bool {
        if let str = msg.str("content"), str.contains("[Request interrupted by user") {
            return true
        }
        guard let blocks = msg.arr("content") else { return false }
        for block in blocks {
            let blockType = block.str("type")
            if blockType == "text",
               let txt = block.str("text"),
               txt.contains("[Request interrupted by user") {
                return true
            }
            if blockType == "tool_result", block.bool("is_error") == true {
                if let errStr = block.str("content"),
                   errStr.contains("Request interrupted by user") || errStr.contains("The user doesn't want to proceed") {
                    return true
                }
                if let nested = block.arr("content") {
                    for sub in nested where sub.str("type") == "text" {
                        if let txt = sub.str("text"),
                           txt.contains("Request interrupted by user") || txt.contains("The user doesn't want to proceed") {
                            return true
                        }
                    }
                }
            }
        }
        return false
    }

    private static func isNonPromptUserContent(_ content: String) -> Bool {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("[Request interrupted by user")
            || trimmed.hasPrefix("<local-command-caveat>")
            || trimmed.hasPrefix("<bash-input>")
            || trimmed.hasPrefix("<bash-stdout>")
            || trimmed.hasPrefix("<bash-stderr>")
    }

    static func readTail(path: String, maxBytes: UInt64 = 512 * 1024) -> ClaudeTranscriptSnapshot? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }

        let fileSize: UInt64
        do {
            fileSize = try fh.seekToEnd()
        } catch {
            return nil
        }

        let offset: UInt64 = fileSize > maxBytes ? fileSize - maxBytes : 0
        do {
            try fh.seek(toOffset: offset)
        } catch {
            return nil
        }

        guard let data = try? fh.readToEnd(), !data.isEmpty else {
            return nil
        }

        let text = String(decoding: data, as: UTF8.self)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        if offset > 0, !lines.isEmpty {
            lines.removeFirst()
        }

        var snapshot = ClaudeTranscriptSnapshot()

        for rawLine in lines.reversed() {
            guard let lineData = rawLine.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: lineData)) as? [String: Any]
            else { continue }

            let type = obj.str("type")

            if snapshot.tailState == nil {
                if type == "user" {
                    if let msg = obj.dict("message") {
                        if isUserInterruptMessage(msg) {
                            snapshot.tailState = .interrupted(parseISOTimestamp(obj.nonEmptyStr("timestamp")))
                        } else if let str = msg.nonEmptyStr("content"),
                                  str.hasPrefix("<local-command-caveat>") || str.hasPrefix("<bash-stdout>") || str.hasPrefix("<bash-stderr>") {
                            // Ignore local shell wrapper metadata when determining live tail state
                        } else {
                            snapshot.tailState = .working
                        }
                    }
                } else if type == "assistant" {
                    if obj.dict("message")?.nonEmptyStr("stop_reason") == "end_turn" {
                        snapshot.tailState = .completed(parseISOTimestamp(obj.nonEmptyStr("timestamp")))
                    } else {
                        snapshot.tailState = .working
                    }
                } else if type == "system" {
                    let sub = obj.nonEmptyStr("subtype")
                    if sub == "turn_duration" || sub == "stop_hook_summary" {
                        snapshot.tailState = .completed(parseISOTimestamp(obj.nonEmptyStr("timestamp")))
                    }
                } else if type == "api-request" {
                    snapshot.tailState = .working
                }
            }

            if snapshot.cwd == nil, let cwd = obj.nonEmptyStr("cwd") {
                snapshot.cwd = cwd
            }

            if type == "ai-title", snapshot.title == nil {
                snapshot.title = obj.nonEmptyStr("aiTitle")
            } else if type == "last-prompt", snapshot.lastPrompt == nil {
                snapshot.lastPrompt = obj.nonEmptyStr("lastPrompt")
            } else if type == "cost-state", snapshot.costUSD == nil {
                snapshot.costUSD = obj.double("totalCostUSD")
            } else if type == "assistant" {
                if let msg = obj.dict("message") {
                    if snapshot.model == nil {
                        snapshot.model = msg.nonEmptyStr("model")
                    }
                    if snapshot.contextTokens == nil, let usage = msg.dict("usage") {
                        let inp = usage.int("input_tokens") ?? 0
                        let create = usage.int("cache_creation_input_tokens") ?? 0
                        let read = usage.int("cache_read_input_tokens") ?? 0
                        snapshot.contextTokens = inp + create + read
                    }
                    if snapshot.lastAssistantMessage == nil,
                       let contentArr = msg.arr("content") {
                        for block in contentArr {
                            if block.str("type") == "text",
                               let txt = block.nonEmptyStr("text") {
                                snapshot.lastAssistantMessage = txt
                                break
                            }
                        }
                    }
                }
            } else if type == "user", snapshot.lastPrompt == nil {
                if let msg = obj.dict("message"),
                   let content = msg.nonEmptyStr("content"),
                   !isNonPromptUserContent(content) {
                    snapshot.lastPrompt = content
                }
            }
        }

        if snapshot.cwd == nil && offset > 0 {
            if let headFH = FileHandle(forReadingAtPath: path) {
                defer { try? headFH.close() }
                if let headData = try? headFH.read(upToCount: 16 * 1024) {
                    let headText = String(decoding: headData, as: UTF8.self)
                    for rawLine in headText.split(separator: "\n", omittingEmptySubsequences: true) {
                        guard let lineData = rawLine.data(using: .utf8),
                              let obj = (try? JSONSerialization.jsonObject(with: lineData)) as? [String: Any]
                        else { continue }
                        if let cwd = obj.nonEmptyStr("cwd") {
                            snapshot.cwd = cwd
                            break
                        }
                    }
                }
            }
        }

        if snapshot.contextTokens != nil || snapshot.model != nil {
            let is1M = (snapshot.model?.lowercased().contains("1m") ?? false) || ((snapshot.contextTokens ?? 0) > 200_000)
            snapshot.contextWindow = is1M ? 1_000_000 : 200_000
        }

        return snapshot
    }

    static func scanRecent(excluding liveIds: Set<String>, completion: @escaping ([ClaudeRecentSession]) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let fm = FileManager.default
            let projectsURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects", isDirectory: true)
            guard let projectDirs = try? fm.contentsOfDirectory(
                at: projectsURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                DispatchQueue.main.async { completion([]) }
                return
            }

            let cutoff = Date().addingTimeInterval(-7 * 86400)
            var candidates: [(id: String, url: URL, mtime: Date)] = []

            for dir in projectDirs {
                guard (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                guard let entries = try? fm.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }

                for fileURL in entries {
                    guard fileURL.pathExtension == "jsonl" else { continue }
                    let sessionId = fileURL.deletingPathExtension().lastPathComponent
                    guard !liveIds.contains(sessionId) else { continue }
                    guard let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
                          vals.isRegularFile == true,
                          let mtime = vals.contentModificationDate,
                          mtime >= cutoff
                    else { continue }
                    candidates.append((sessionId, fileURL, mtime))
                }
            }

            candidates.sort { $0.mtime > $1.mtime }

            var results: [ClaudeRecentSession] = []
            for item in candidates.prefix(30) {
                guard let snap = readTail(path: item.url.path) else { continue }
                let cwd = snap.cwd ?? NSHomeDirectory()
                let projectName = URL(fileURLWithPath: cwd).lastPathComponent
                let recent = ClaudeRecentSession(
                    id: item.id,
                    cwd: cwd,
                    projectName: projectName.isEmpty ? cwd : projectName,
                    title: snap.title,
                    lastPrompt: snap.lastPrompt,
                    model: snap.model.map(ClaudeFormatting.formatModelName),
                    transcriptPath: item.url.path,
                    lastActivityAt: item.mtime,
                    costUSD: snap.costUSD
                )
                results.append(recent)
                if results.count >= 24 { break }
            }

            DispatchQueue.main.async {
                completion(results)
            }
        }
    }
}

private struct ClaudeAgyConversationSummary {
    let id: String
    let title: String
    let cwd: String
    let projectName: String
    let isRunning: Bool
    let notFullyIdle: Bool
    let lastModifiedAt: Date
    let transcriptModifiedAt: Date?
    let runningSubagents: Int
    let transcriptPath: String
}

private struct ClaudeAgyTranscriptSnapshot {
    var model: String?
    var contextTokens: Int?
    var contextWindow: Int?
    var lastPrompt: String?
    var lastActivity: String?
    var lastResponseSummary: String?
    var fileModifiedAt: Date?
    var lastLineIndicatesWorking: Bool = false
}

private enum ClaudeAntigravityScanner {
    private static let queue = DispatchQueue(label: "com.leonardocruz.ilhadinamica.agyscanner", qos: .utility)

    static func scanSummaries(completion: @escaping ([ClaudeAgyConversationSummary]) -> Void) {
        queue.async {
            let result = performScanSummaries()
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    private static func performScanSummaries() -> [ClaudeAgyConversationSummary] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let dbPath = home.appendingPathComponent(".gemini/antigravity/conversation_summaries.db").path
        guard FileManager.default.fileExists(atPath: dbPath) else { return [] }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return []
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 200)

        var subagentCounts: [String: Int] = [:]
        var countStmt: OpaquePointer?
        let countSQL = "SELECT parent_conversation_id, COUNT(*) FROM conversation_summaries WHERE parent_conversation_id != '' AND status = 'CASCADE_RUN_STATUS_RUNNING' GROUP BY parent_conversation_id"
        if sqlite3_prepare_v2(db, countSQL, -1, &countStmt, nil) == SQLITE_OK, let countStmt {
            defer { sqlite3_finalize(countStmt) }
            while sqlite3_step(countStmt) == SQLITE_ROW {
                if let ptr = sqlite3_column_text(countStmt, 0) {
                    let parentId = String(cString: ptr)
                    let cnt = Int(sqlite3_column_int(countStmt, 1))
                    subagentCounts[parentId] = cnt
                }
            }
        }

        let cutoff = Date().addingTimeInterval(-7 * 86400)
        var summaries: [ClaudeAgyConversationSummary] = []

        var stmt: OpaquePointer?
        let sql = "SELECT conversation_id, title, preview, status, workspace_uris, last_modified_time, not_fully_idle FROM conversation_summaries WHERE parent_conversation_id = '' AND killed = 0 ORDER BY last_modified_time DESC LIMIT 60"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return []
        }
        defer { sqlite3_finalize(stmt) }

        let fm = FileManager.default
        var rowIndex = 0

        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let idPtr = sqlite3_column_text(stmt, 0) else { continue }
            let id = String(cString: idPtr)
            let rawTitle = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            let preview = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? ""
            let status = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? ""
            let workspacesJSON = sqlite3_column_text(stmt, 4).map { String(cString: $0) } ?? ""
            let modifiedStr = sqlite3_column_text(stmt, 5).map { String(cString: $0) } ?? ""
            let notFullyIdle = (sqlite3_column_int(stmt, 6) != 0)

            let modifiedAt = parseSQLiteTimestamp(modifiedStr) ?? Date.distantPast
            guard modifiedAt >= cutoff else { continue }

            let cwd = parseWorkspaceURI(workspacesJSON) ?? NSHomeDirectory()
            let projectName = URL(fileURLWithPath: cwd).lastPathComponent
            let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? preview : rawTitle
            let transcriptPath = home
                .appendingPathComponent(".gemini/antigravity/brain/\(id)/.system_generated/logs/transcript.jsonl")
                .path

            let isStatusRunning = (status == "CASCADE_RUN_STATUS_RUNNING") || notFullyIdle
            var transcriptModifiedAt: Date? = nil
            if rowIndex < 6 || isStatusRunning {
                if let attrs = try? fm.attributesOfItem(atPath: transcriptPath),
                   let tDate = attrs[.modificationDate] as? Date {
                    transcriptModifiedAt = tDate
                }
            }
            rowIndex += 1

            summaries.append(ClaudeAgyConversationSummary(
                id: id,
                title: title,
                cwd: cwd,
                projectName: projectName.isEmpty ? cwd : projectName,
                isRunning: isStatusRunning,
                notFullyIdle: notFullyIdle,
                lastModifiedAt: modifiedAt,
                transcriptModifiedAt: transcriptModifiedAt,
                runningSubagents: subagentCounts[id] ?? 0,
                transcriptPath: transcriptPath
            ))
        }

        return summaries
    }

    static func readTranscriptTail(path: String, maxBytes: UInt64 = 512 * 1024) -> ClaudeAgyTranscriptSnapshot? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }

        guard let fileSize = try? fh.seekToEnd() else { return nil }
        let offset: UInt64 = fileSize > maxBytes ? fileSize - maxBytes : 0
        guard (try? fh.seek(toOffset: offset)) != nil else { return nil }
        guard let data = try? fh.readToEnd(), !data.isEmpty else { return nil }

        let text = String(decoding: data, as: UTF8.self)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        if offset > 0, !lines.isEmpty {
            lines.removeFirst()
        }

        var snapshot = ClaudeAgyTranscriptSnapshot()
        snapshot.fileModifiedAt = (try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate]) as? Date
        var checkedLatestLine = false

        for rawLine in lines.reversed() {
            guard let lineData = rawLine.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: lineData)) as? [String: Any]
            else { continue }

            let type = obj.str("type")
            if !checkedLatestLine {
                checkedLatestLine = true
                if type == "USER_INPUT" {
                    snapshot.lastLineIndicatesWorking = true
                } else if type == "PLANNER_RESPONSE",
                          let toolCalls = obj.arr("tool_calls"),
                          !toolCalls.isEmpty {
                    snapshot.lastLineIndicatesWorking = true
                }
            }

            if type == "PLANNER_RESPONSE" {
                if snapshot.model == nil, let m = obj.nonEmptyStr("model") {
                    snapshot.model = ClaudeFormatting.formatModelName(m)
                }
                if snapshot.contextTokens == nil {
                    let inp = obj.int("input_tokens")
                    let cacheRead = obj.int("cache_read_tokens")
                    if inp != nil || cacheRead != nil {
                        snapshot.contextTokens = (inp ?? 0) + (cacheRead ?? 0)
                    }
                }
                if snapshot.lastResponseSummary == nil, let c = obj.nonEmptyStr("content") {
                    snapshot.lastResponseSummary = c
                }
                if snapshot.lastActivity == nil {
                    if let toolCalls = obj.arr("tool_calls"), let lastTC = toolCalls.last {
                        let name = lastTC.nonEmptyStr("name") ?? ""
                        let args = lastTC.dict("args") ?? [:]
                        if !name.isEmpty {
                            snapshot.lastActivity = ClaudeCodeMonitorService.describeTool(name, input: args)
                        }
                    } else if obj.nonEmptyStr("content") != nil {
                        snapshot.lastActivity = "Respondendo…"
                    }
                }
            } else if type == "USER_INPUT", snapshot.lastPrompt == nil {
                if let rawContent = obj.nonEmptyStr("content") {
                    snapshot.lastPrompt = extractUserRequest(rawContent)
                }
            }

            if snapshot.model != nil && snapshot.contextTokens != nil && snapshot.lastPrompt != nil && snapshot.lastActivity != nil && snapshot.lastResponseSummary != nil {
                break
            }
        }

        if snapshot.contextTokens != nil || snapshot.model != nil {
            let lowerModel = snapshot.model?.lowercased() ?? ""
            let is1M = lowerModel.contains("gemini") || lowerModel.contains("1m") || ((snapshot.contextTokens ?? 0) > 200_000)
            snapshot.contextWindow = is1M ? 1_000_000 : 200_000
        }

        return snapshot
    }

    private static func parseWorkspaceURI(_ jsonStr: String) -> String? {
        guard let data = jsonStr.data(using: .utf8),
              let arr = (try? JSONSerialization.jsonObject(with: data)) as? [String],
              let first = arr.first
        else { return nil }
        if first.hasPrefix("file://"), let url = URL(string: first) {
            return url.path
        }
        return first
    }

    private static func parseSQLiteTimestamp(_ s: String) -> Date? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let iso = trimmed.replacingOccurrences(of: " ", with: "T")
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: iso) { return d }

        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        if let d = f2.date(from: iso) { return d }

        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        if let dotIdx = trimmed.firstIndex(of: ".") {
            let prefix = String(trimmed[..<dotIdx])
            return df.date(from: prefix)
        }
        return df.date(from: trimmed)
    }

    private static func extractUserRequest(_ raw: String) -> String {
        if let start = raw.range(of: "<USER_REQUEST>"),
           let end = raw.range(of: "</USER_REQUEST>", range: start.upperBound..<raw.endIndex) {
            return String(raw[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private final class ClaudeUsageTracker: @unchecked Sendable {
    private enum SourceKind {
        case claude
        case antigravity
    }

    private struct TurnRecord {
        let timestamp: Date
        let model: String
        let inputTokens: Int
        let outputTokens: Int
        let cacheCreation: Int
        let cacheRead: Int

        var totalTokens: Int {
            inputTokens + outputTokens + cacheCreation + cacheRead
        }
    }

    private struct MonthBucketSummary {
        var tokens: Int = 0
        var messages: Int = 0
    }

    private struct CachedFile {
        let source: SourceKind
        let mtime: Date
        let size: UInt64
        let sessionId: String
        let isRootTranscript: Bool
        let costUSD: Double?
        let records: [TurnRecord]
        let summaryInput: Int
        let summaryOutput: Int
        let summaryCacheCreation: Int
        let summaryCacheRead: Int
        let summaryMessages: Int
        let monthlyBuckets: [String: MonthBucketSummary]
        let modelTotals: [String: Int]
        let activeDayKeys: Set<String>
        let earliestTimestamp: Date?
    }

    private struct MutableAccumulator {
        var input: Int = 0
        var output: Int = 0
        var cacheCreation: Int = 0
        var cacheRead: Int = 0
        var messages: Int = 0
        var sessions = Set<String>()
        var cost: Double = 0

        mutating func add(_ rec: TurnRecord, sessionId: String) {
            input += rec.inputTokens
            output += rec.outputTokens
            cacheCreation += rec.cacheCreation
            cacheRead += rec.cacheRead
            messages += 1
            sessions.insert(sessionId)
        }

        mutating func addSummary(_ cached: CachedFile) {
            input += cached.summaryInput
            output += cached.summaryOutput
            cacheCreation += cached.summaryCacheCreation
            cacheRead += cached.summaryCacheRead
            messages += cached.summaryMessages
            if cached.summaryMessages > 0 {
                sessions.insert(cached.sessionId)
            }
        }

        func freeze() -> AgentTokenBreakdown {
            AgentTokenBreakdown(
                inputTokens: input,
                outputTokens: output,
                cacheCreationTokens: cacheCreation,
                cacheReadTokens: cacheRead,
                messages: messages,
                sessions: sessions.count,
                costUSD: cost
            )
        }
    }

    private struct MutableDayBucket {
        let id: String
        let date: Date
        var claudeTokens: Int = 0
        var agyTokens: Int = 0
        var claudeMessages: Int = 0
        var agyMessages: Int = 0
    }

    private let queue = DispatchQueue(label: "com.leonardocruz.ilhadinamica.claude-usage", qos: .utility)
    private var cache: [String: CachedFile] = [:]

    private lazy var isoWithFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private lazy var isoNoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private lazy var localDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private lazy var localMonthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM"
        return f
    }()

    func scan(force: Bool = false, completion: @escaping (ClaudeLocalPlanUsage) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            if force {
                let cal = Calendar.current
                let startOfToday = cal.startOfDay(for: Date())
                let cutoff30d = cal.date(byAdding: .day, value: -29, to: startOfToday) ?? Date().addingTimeInterval(-30 * 86400)
                self.cache = self.cache.filter { $0.value.mtime < cutoff30d }
            }
            let result = self.performScan()
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    func readSessionTotals(
        sessionId: String,
        transcriptPath: String,
        source: AgentSessionSource,
        completion: @escaping (SessionTokenTotals?) -> Void
    ) {
        queue.async { [weak self] in
            guard let self else { return }
            let cal = Calendar.current
            let startOfToday = cal.startOfDay(for: Date())
            let cutoff30d = cal.date(byAdding: .day, value: -29, to: startOfToday) ?? Date().addingTimeInterval(-30 * 86400)

            var pathsToCheck: [(path: String, isRoot: Bool)] = [(transcriptPath, true)]
            if source == .claudeCode {
                let rootURL = URL(fileURLWithPath: transcriptPath)
                let subagentsDir = rootURL.deletingPathExtension().appendingPathComponent("subagents", isDirectory: true)
                if let subFiles = try? FileManager.default.contentsOfDirectory(
                    at: subagentsDir,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                ) {
                    for subFile in subFiles where subFile.pathExtension == "jsonl" {
                        pathsToCheck.append((subFile.path, false))
                    }
                }
            }

            for item in pathsToCheck {
                guard let meta = self.fileModAndSize(atPath: item.path) else { continue }
                if source == .claudeCode {
                    self.updateClaudeCacheIfNeeded(
                        path: item.path,
                        mtime: meta.mtime,
                        size: meta.size,
                        sessionId: sessionId,
                        isRoot: item.isRoot,
                        retainRecordsSince: cutoff30d
                    )
                } else {
                    self.updateAgyCacheIfNeeded(
                        path: item.path,
                        mtime: meta.mtime,
                        size: meta.size,
                        sessionId: sessionId,
                        retainRecordsSince: cutoff30d
                    )
                }
            }

            var totalSum = 0
            var billableSum = 0
            var found = false
            for cached in self.cache.values where cached.sessionId == sessionId {
                found = true
                let billable = cached.summaryInput + cached.summaryOutput + cached.summaryCacheCreation
                billableSum += billable
                totalSum += billable + cached.summaryCacheRead
            }
            let result = found ? SessionTokenTotals(total: totalSum, billable: billableSum) : nil
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    private func parseDate(_ str: String?) -> Date? {
        guard let str, !str.isEmpty else { return nil }
        return isoWithFrac.date(from: str) ?? isoNoFrac.date(from: str)
    }

    private func fileModAndSize(atPath path: String) -> (mtime: Date, size: UInt64)? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let mtime = attrs[.modificationDate] as? Date else {
            return nil
        }
        let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
        return (mtime, size)
    }

    private func performScan() -> ClaudeLocalPlanUsage {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let cal = Calendar.current
        let now = Date()
        let startOfToday = cal.startOfDay(for: now)
        let cutoff30d = cal.date(byAdding: .day, value: -29, to: startOfToday) ?? now.addingTimeInterval(-30 * 86400)
        let cutoff7d = cal.date(byAdding: .day, value: -6, to: startOfToday) ?? now.addingTimeInterval(-7 * 86400)
        let cutoff5h = now.addingTimeInterval(-5 * 3600)

        var activePaths = Set<String>()

        // 1. Scan all Claude Code transcripts (retaining TurnRecords only for >= cutoff30d)
        let projectsURL = home.appendingPathComponent(".claude/projects", isDirectory: true)
        if let projectDirs = try? fm.contentsOfDirectory(
            at: projectsURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for projDir in projectDirs {
                guard (try? projDir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                guard let entries = try? fm.contentsOfDirectory(
                    at: projDir,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles]
                ) else { continue }

                for entry in entries {
                    if entry.pathExtension == "jsonl" {
                        guard let meta = fileModAndSize(atPath: entry.path) else { continue }
                        let sid = entry.deletingPathExtension().lastPathComponent
                        activePaths.insert(entry.path)
                        updateClaudeCacheIfNeeded(
                            path: entry.path,
                            mtime: meta.mtime,
                            size: meta.size,
                            sessionId: sid,
                            isRoot: true,
                            retainRecordsSince: cutoff30d
                        )
                    } else if (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                        let sid = entry.lastPathComponent
                        let subagentsDir = entry.appendingPathComponent("subagents", isDirectory: true)
                        if let subFiles = try? fm.contentsOfDirectory(
                            at: subagentsDir,
                            includingPropertiesForKeys: nil,
                            options: [.skipsHiddenFiles]
                        ) {
                            for subFile in subFiles where subFile.pathExtension == "jsonl" {
                                guard let meta = fileModAndSize(atPath: subFile.path) else { continue }
                                activePaths.insert(subFile.path)
                                updateClaudeCacheIfNeeded(
                                    path: subFile.path,
                                    mtime: meta.mtime,
                                    size: meta.size,
                                    sessionId: sid,
                                    isRoot: false,
                                    retainRecordsSince: cutoff30d
                                )
                            }
                        }
                    }
                }
            }
        }

        // 2. Scan all Antigravity / Gemini transcripts (all-time summary + 30d records)
        let brainURL = home.appendingPathComponent(".gemini/antigravity/brain", isDirectory: true)
        if let convDirs = try? fm.contentsOfDirectory(
            at: brainURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for convDir in convDirs {
                guard (try? convDir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                let sid = convDir.lastPathComponent
                let tURL = convDir.appendingPathComponent(".system_generated/logs/transcript.jsonl")
                guard let meta = fileModAndSize(atPath: tURL.path) else { continue }
                activePaths.insert(tURL.path)
                updateAgyCacheIfNeeded(
                    path: tURL.path,
                    mtime: meta.mtime,
                    size: meta.size,
                    sessionId: sid,
                    retainRecordsSince: cutoff30d
                )
            }
        }

        cache = cache.filter { activePaths.contains($0.key) }

        var claude5h = MutableAccumulator()
        var claudeToday = MutableAccumulator()
        var claude7d = MutableAccumulator()
        var claude30d = MutableAccumulator()
        var claudeAllTime = MutableAccumulator()

        var agy5h = MutableAccumulator()
        var agyToday = MutableAccumulator()
        var agy7d = MutableAccumulator()
        var agy30d = MutableAccumulator()
        var agyAllTime = MutableAccumulator()

        var claudeModels7d: [String: Int] = [:]
        var claudeModels30d: [String: Int] = [:]
        var claudeModelsAllTime: [String: Int] = [:]
        var agyModels7d: [String: Int] = [:]
        var agyModels30d: [String: Int] = [:]
        var agyModelsAllTime: [String: Int] = [:]

        var claudeActiveDaySet = Set<String>()
        var agyActiveDaySet = Set<String>()
        var claudeFirstDate: Date? = nil
        var agyFirstDate: Date? = nil

        var claudeMonthly: [String: MonthBucketSummary] = [:]
        var agyMonthly: [String: MonthBucketSummary] = [:]

        // Prepare 30 consecutive local days (oldest first)
        var dayBuckets: [MutableDayBucket] = []
        var dayIndexById: [String: Int] = [:]
        for offset in stride(from: -29, through: 0, by: 1) {
            if let dayDate = cal.date(byAdding: .day, value: offset, to: startOfToday) {
                let id = localDayFormatter.string(from: dayDate)
                dayIndexById[id] = dayBuckets.count
                dayBuckets.append(MutableDayBucket(id: id, date: dayDate))
            }
        }

        // 3. Parse ~/.claude/stats-cache.json once for all-time Claude baseline & 30d floor
        let statsCacheURL = home.appendingPathComponent(".claude/stats-cache.json")
        let statsObj: [String: Any]? = {
            guard let data = try? Data(contentsOf: statsCacheURL),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                return nil
            }
            return obj
        }()

        let statsLastComputedDate = statsObj?.nonEmptyStr("lastComputedDate")
        let statsModelUsage = statsObj?.dict("modelUsage")
        let hasStatsModelUsage = (statsModelUsage != nil && !(statsModelUsage?.isEmpty ?? true))

        var statsBaseSessions = 0
        var statsDayTokenMap: [String: Int] = [:]
        var statsDayMessageMap: [String: Int] = [:]

        if let statsObj {
            if let firstStr = statsObj.nonEmptyStr("firstSessionDate"),
               let firstD = parseDate(firstStr) {
                claudeFirstDate = firstD
            }

            if let dailyActivity = statsObj["dailyActivity"] as? [[String: Any]] {
                for entry in dailyActivity {
                    guard let dateStr = entry.nonEmptyStr("date") else { continue }
                    claudeActiveDaySet.insert(dateStr)
                    let msgs = entry.int("messageCount") ?? 0
                    statsDayMessageMap[dateStr] = msgs
                    if dateStr.count >= 7 {
                        let monthKey = String(dateStr.prefix(7))
                        claudeMonthly[monthKey, default: MonthBucketSummary()].messages += msgs
                    }
                }
            }

            if let dailyModelTokens = statsObj["dailyModelTokens"] as? [[String: Any]] {
                for entry in dailyModelTokens {
                    guard let dateStr = entry.nonEmptyStr("date"),
                          let tokensByModel = entry["tokensByModel"] as? [String: Any] else { continue }
                    var statsTotal = 0
                    for (_, val) in tokensByModel {
                        if let n = val as? NSNumber {
                            statsTotal += n.intValue
                        }
                    }
                    statsDayTokenMap[dateStr] = statsTotal
                    claudeActiveDaySet.insert(dateStr)
                    if dateStr.count >= 7 {
                        let monthKey = String(dateStr.prefix(7))
                        claudeMonthly[monthKey, default: MonthBucketSummary()].tokens += statsTotal
                    }
                }
            }

            if hasStatsModelUsage, let statsModelUsage {
                for (rawModel, rawInfo) in statsModelUsage {
                    guard let info = rawInfo as? [String: Any] else { continue }
                    let inp = info.int("inputTokens") ?? 0
                    let out = info.int("outputTokens") ?? 0
                    let cc = info.int("cacheCreationInputTokens") ?? 0
                    let cr = info.int("cacheReadInputTokens") ?? 0
                    claudeAllTime.input += inp
                    claudeAllTime.output += out
                    claudeAllTime.cacheCreation += cc
                    claudeAllTime.cacheRead += cr

                    let display = ClaudeFormatting.formatModelName(rawModel)
                    claudeModelsAllTime[display, default: 0] += (inp + out + cc + cr)
                }
                claudeAllTime.messages = statsObj.int("totalMessages") ?? 0
                statsBaseSessions = statsObj.int("totalSessions") ?? 0
            }
        }

        var postStatsClaudeSessionIds = Set<String>()
        var liveLastComputedClaudeTokens = 0
        var liveLastComputedClaudeMessages = 0
        var liveLastComputedClaudeModels: [String: Int] = [:]

        for cached in cache.values {
            var sessionHad5h = false
            var sessionHadToday = false
            var sessionHad7d = false
            var sessionHad30d = false

            switch cached.source {
            case .antigravity:
                agyAllTime.addSummary(cached)
                for (modelName, tok) in cached.modelTotals {
                    agyModelsAllTime[modelName, default: 0] += tok
                }
                agyActiveDaySet.formUnion(cached.activeDayKeys)
                for (monthKey, bucket) in cached.monthlyBuckets {
                    agyMonthly[monthKey, default: MonthBucketSummary()].tokens += bucket.tokens
                    agyMonthly[monthKey, default: MonthBucketSummary()].messages += bucket.messages
                }
                if let earliest = cached.earliestTimestamp {
                    if agyFirstDate == nil || earliest < agyFirstDate! {
                        agyFirstDate = earliest
                    }
                }

            case .claude:
                if !hasStatsModelUsage {
                    claudeAllTime.addSummary(cached)
                    for (modelName, tok) in cached.modelTotals {
                        claudeModelsAllTime[modelName, default: 0] += tok
                    }
                    claudeActiveDaySet.formUnion(cached.activeDayKeys)
                    for (monthKey, bucket) in cached.monthlyBuckets {
                        claudeMonthly[monthKey, default: MonthBucketSummary()].tokens += bucket.tokens
                        claudeMonthly[monthKey, default: MonthBucketSummary()].messages += bucket.messages
                    }
                    if let earliest = cached.earliestTimestamp {
                        if claudeFirstDate == nil || earliest < claudeFirstDate! {
                            claudeFirstDate = earliest
                        }
                    }
                }
                if cached.isRootTranscript, let cost = cached.costUSD, cost > 0 {
                    claudeAllTime.cost += cost
                }
            }

            for rec in cached.records {
                let dayKey = localDayFormatter.string(from: rec.timestamp)
                let monthKey = localMonthFormatter.string(from: rec.timestamp)
                let tok = rec.totalTokens

                switch cached.source {
                case .claude:
                    if hasStatsModelUsage, let lastDate = statsLastComputedDate {
                        if dayKey > lastDate {
                            claudeAllTime.add(rec, sessionId: cached.sessionId)
                            postStatsClaudeSessionIds.insert(cached.sessionId)
                            claudeActiveDaySet.insert(dayKey)
                            claudeMonthly[monthKey, default: MonthBucketSummary()].tokens += tok
                            claudeMonthly[monthKey, default: MonthBucketSummary()].messages += 1
                            if !rec.model.isEmpty {
                                let display = ClaudeFormatting.formatModelName(rec.model)
                                claudeModelsAllTime[display, default: 0] += tok
                            }
                        } else if dayKey == lastDate {
                            liveLastComputedClaudeTokens += tok
                            liveLastComputedClaudeMessages += 1
                            if !rec.model.isEmpty {
                                let display = ClaudeFormatting.formatModelName(rec.model)
                                liveLastComputedClaudeModels[display, default: 0] += tok
                            }
                        }
                    }

                    guard rec.timestamp >= cutoff30d else { continue }
                    claude30d.add(rec, sessionId: cached.sessionId)
                    sessionHad30d = true
                    if !rec.model.isEmpty {
                        let display = ClaudeFormatting.formatModelName(rec.model)
                        claudeModels30d[display, default: 0] += tok
                    }
                    if rec.timestamp >= cutoff7d {
                        claude7d.add(rec, sessionId: cached.sessionId)
                        sessionHad7d = true
                        if !rec.model.isEmpty {
                            let display = ClaudeFormatting.formatModelName(rec.model)
                            claudeModels7d[display, default: 0] += tok
                        }
                    }
                    if rec.timestamp >= startOfToday {
                        claudeToday.add(rec, sessionId: cached.sessionId)
                        sessionHadToday = true
                    }
                    if rec.timestamp >= cutoff5h {
                        claude5h.add(rec, sessionId: cached.sessionId)
                        sessionHad5h = true
                    }
                    if let idx = dayIndexById[dayKey] {
                        dayBuckets[idx].claudeTokens += tok
                        dayBuckets[idx].claudeMessages += 1
                    }

                case .antigravity:
                    guard rec.timestamp >= cutoff30d else { continue }
                    agy30d.add(rec, sessionId: cached.sessionId)
                    if !rec.model.isEmpty {
                        let display = ClaudeFormatting.formatModelName(rec.model)
                        agyModels30d[display, default: 0] += tok
                    }
                    if rec.timestamp >= cutoff7d {
                        agy7d.add(rec, sessionId: cached.sessionId)
                        if !rec.model.isEmpty {
                            let display = ClaudeFormatting.formatModelName(rec.model)
                            agyModels7d[display, default: 0] += tok
                        }
                    }
                    if rec.timestamp >= startOfToday {
                        agyToday.add(rec, sessionId: cached.sessionId)
                    }
                    if rec.timestamp >= cutoff5h {
                        agy5h.add(rec, sessionId: cached.sessionId)
                    }
                    if let idx = dayIndexById[dayKey] {
                        dayBuckets[idx].agyTokens += tok
                        dayBuckets[idx].agyMessages += 1
                    }
                }
            }

            if cached.source == .claude, cached.isRootTranscript, let cost = cached.costUSD, cost > 0 {
                if sessionHad30d || cached.mtime >= cutoff30d {
                    claude30d.cost += cost
                }
                if sessionHad7d || cached.mtime >= cutoff7d {
                    claude7d.cost += cost
                }
                if sessionHadToday || cached.mtime >= startOfToday {
                    claudeToday.cost += cost
                }
                if sessionHad5h || cached.mtime >= cutoff5h {
                    claude5h.cost += cost
                }
            }
        }

        // Reconcile any mid-day delta on statsLastComputedDate for all-time totals
        if hasStatsModelUsage, let lastDate = statsLastComputedDate {
            let statsLastTokens = statsDayTokenMap[lastDate] ?? 0
            if liveLastComputedClaudeTokens > statsLastTokens {
                let delta = liveLastComputedClaudeTokens - statsLastTokens
                let outDelta = Int(Double(delta) * 0.02)
                let inpDelta = Int(Double(delta) * 0.08)
                let readDelta = max(0, delta - outDelta - inpDelta)
                claudeAllTime.output += outDelta
                claudeAllTime.input += inpDelta
                claudeAllTime.cacheRead += readDelta

                let monthKey = String(lastDate.prefix(7))
                claudeMonthly[monthKey, default: MonthBucketSummary()].tokens += delta

                let liveTotalModels = max(1, liveLastComputedClaudeModels.values.reduce(0, +))
                for (modelName, tok) in liveLastComputedClaudeModels {
                    let share = Int(Double(delta) * (Double(tok) / Double(liveTotalModels)))
                    claudeModelsAllTime[modelName, default: 0] += share
                }
            }

            let statsLastMsgs = statsDayMessageMap[lastDate] ?? 0
            if liveLastComputedClaudeMessages > statsLastMsgs {
                let msgDelta = liveLastComputedClaudeMessages - statsLastMsgs
                claudeAllTime.messages += msgDelta
                let monthKey = String(lastDate.prefix(7))
                claudeMonthly[monthKey, default: MonthBucketSummary()].messages += msgDelta
            }
        }

        // Apply stats-cache dailyModelTokens as floor for pruned historical Claude days within 30d
        for (dateStr, statsTotal) in statsDayTokenMap {
            guard let idx = dayIndexById[dateStr] else { continue }
            let currentClaude = dayBuckets[idx].claudeTokens
            if statsTotal > currentClaude {
                let delta = statsTotal - currentClaude
                dayBuckets[idx].claudeTokens = statsTotal
                let outDelta = Int(Double(delta) * 0.02)
                let inpDelta = Int(Double(delta) * 0.08)
                let readDelta = max(0, delta - outDelta - inpDelta)
                claude30d.output += outDelta
                claude30d.input += inpDelta
                claude30d.cacheRead += readDelta
                if dayBuckets[idx].date >= cutoff7d {
                    claude7d.output += outDelta
                    claude7d.input += inpDelta
                    claude7d.cacheRead += readDelta
                }
            }
        }

        let dailyHistory = dayBuckets.map { b in
            DailyTokenUsage(
                id: b.id,
                date: b.date,
                claudeTokens: b.claudeTokens,
                antigravityTokens: b.agyTokens,
                claudeMessages: b.claudeMessages,
                antigravityMessages: b.agyMessages
            )
        }

        // Build consecutive monthly history from earliest activity month through current month (capped at 18 months)
        let currentMonthStart = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? startOfToday
        let earliestDateCandidates = [claudeFirstDate, agyFirstDate].compactMap { $0 }
        let earliestMonthStart: Date = {
            if let earliest = earliestDateCandidates.min() {
                let start = cal.date(from: cal.dateComponents([.year, .month], from: earliest)) ?? currentMonthStart
                let limit18 = cal.date(byAdding: .month, value: -17, to: currentMonthStart) ?? start
                return max(start, limit18)
            }
            return currentMonthStart
        }()

        var monthlyHistory: [DailyTokenUsage] = []
        var cursorMonth = earliestMonthStart
        while cursorMonth <= currentMonthStart {
            let monthId = localMonthFormatter.string(from: cursorMonth)
            let cBucket = claudeMonthly[monthId] ?? MonthBucketSummary()
            let aBucket = agyMonthly[monthId] ?? MonthBucketSummary()
            monthlyHistory.append(DailyTokenUsage(
                id: monthId,
                date: cursorMonth,
                claudeTokens: cBucket.tokens,
                antigravityTokens: aBucket.tokens,
                claudeMessages: cBucket.messages,
                antigravityMessages: aBucket.messages
            ))
            guard let nextMonth = cal.date(byAdding: .month, value: 1, to: cursorMonth) else { break }
            cursorMonth = nextMonth
        }

        let claudeAllTimeFrozen: AgentTokenBreakdown = {
            if hasStatsModelUsage {
                return AgentTokenBreakdown(
                    inputTokens: claudeAllTime.input,
                    outputTokens: claudeAllTime.output,
                    cacheCreationTokens: claudeAllTime.cacheCreation,
                    cacheReadTokens: claudeAllTime.cacheRead,
                    messages: claudeAllTime.messages,
                    sessions: statsBaseSessions + postStatsClaudeSessionIds.count,
                    costUSD: claudeAllTime.cost
                )
            }
            return claudeAllTime.freeze()
        }()

        let claudeModelSource = claudeModels7d.isEmpty ? claudeModels30d : claudeModels7d
        let topModelsClaude = claudeModelSource
            .sorted { $0.value > $1.value }
            .prefix(4)
            .map { ClaudeModelUsage(name: $0.key, tokens: $0.value) }

        let agyModelSource = agyModels7d.isEmpty ? agyModels30d : agyModels7d
        let topModelsAgy = agyModelSource
            .sorted { $0.value > $1.value }
            .prefix(4)
            .map { ClaudeModelUsage(name: $0.key, tokens: $0.value) }

        let topModelsAllTimeClaude = claudeModelsAllTime
            .sorted { $0.value > $1.value }
            .prefix(4)
            .map { ClaudeModelUsage(name: $0.key, tokens: $0.value) }

        let topModelsAllTimeAgy = agyModelsAllTime
            .sorted { $0.value > $1.value }
            .prefix(4)
            .map { ClaudeModelUsage(name: $0.key, tokens: $0.value) }

        let allActiveDaysSet = claudeActiveDaySet.union(agyActiveDaySet)

        var sessionTotals: [String: SessionTokenTotals] = [:]
        for cached in cache.values {
            let billable = cached.summaryInput + cached.summaryOutput + cached.summaryCacheCreation
            let total = billable + cached.summaryCacheRead
            if let existing = sessionTotals[cached.sessionId] {
                sessionTotals[cached.sessionId] = SessionTokenTotals(
                    total: existing.total + total,
                    billable: existing.billable + billable
                )
            } else {
                sessionTotals[cached.sessionId] = SessionTokenTotals(total: total, billable: billable)
            }
        }

        return ClaudeLocalPlanUsage(
            claude5h: claude5h.freeze(),
            claudeToday: claudeToday.freeze(),
            claude7d: claude7d.freeze(),
            claude30d: claude30d.freeze(),
            claudeAllTime: claudeAllTimeFrozen,
            agy5h: agy5h.freeze(),
            agyToday: agyToday.freeze(),
            agy7d: agy7d.freeze(),
            agy30d: agy30d.freeze(),
            agyAllTime: agyAllTime.freeze(),
            dailyHistory: dailyHistory,
            monthlyHistory: monthlyHistory,
            topModelsClaude: topModelsClaude,
            topModelsAgy: topModelsAgy,
            topModelsAllTimeClaude: topModelsAllTimeClaude,
            topModelsAllTimeAgy: topModelsAllTimeAgy,
            claudeActiveDays: claudeActiveDaySet.count,
            agyActiveDays: agyActiveDaySet.count,
            allActiveDays: allActiveDaysSet.count,
            claudeFirstDate: claudeFirstDate,
            agyFirstDate: agyFirstDate,
            sessionTotals: sessionTotals,
            updatedAt: now
        )
    }

    private func updateClaudeCacheIfNeeded(
        path: String,
        mtime: Date,
        size: UInt64,
        sessionId: String,
        isRoot: Bool,
        retainRecordsSince: Date
    ) {
        if let existing = cache[path], existing.mtime == mtime, existing.size == size {
            return
        }

        guard let data = FileManager.default.contents(atPath: path) else { return }
        let text = String(decoding: data, as: UTF8.self)

        var indexByKey: [String: Int] = [:]
        var dedupRecords: [TurnRecord] = []
        var costUSD: Double?

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let lineData = rawLine.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: lineData)) as? [String: Any]
            else { continue }

            let type = obj.str("type")
            if type == "cost-state" {
                if let c = obj.double("totalCostUSD") {
                    costUSD = c
                }
                continue
            }

            guard type == "assistant",
                  let msg = obj.dict("message"),
                  let usage = msg.dict("usage")
            else { continue }

            guard let ts = parseDate(obj.nonEmptyStr("timestamp")) else { continue }
            let inp = usage.int("input_tokens") ?? 0
            let out = usage.int("output_tokens") ?? 0
            let create = usage.int("cache_creation_input_tokens") ?? 0
            let read = usage.int("cache_read_input_tokens") ?? 0
            let model = msg.nonEmptyStr("model") ?? ""

            let rec = TurnRecord(
                timestamp: ts,
                model: model,
                inputTokens: inp,
                outputTokens: out,
                cacheCreation: create,
                cacheRead: read
            )

            let dedupKey = msg.nonEmptyStr("id") ?? obj.nonEmptyStr("uuid") ?? ""
            if !dedupKey.isEmpty, let existingIdx = indexByKey[dedupKey] {
                if rec.totalTokens >= dedupRecords[existingIdx].totalTokens {
                    dedupRecords[existingIdx] = rec
                }
            } else {
                if !dedupKey.isEmpty {
                    indexByKey[dedupKey] = dedupRecords.count
                }
                dedupRecords.append(rec)
            }
        }

        var sumInp = 0
        var sumOut = 0
        var sumCreate = 0
        var sumRead = 0
        var monthlyBuckets: [String: MonthBucketSummary] = [:]
        var modelTotals: [String: Int] = [:]
        var activeDayKeys = Set<String>()
        var earliestTimestamp: Date? = nil
        var retainedRecords: [TurnRecord] = []

        for rec in dedupRecords {
            sumInp += rec.inputTokens
            sumOut += rec.outputTokens
            sumCreate += rec.cacheCreation
            sumRead += rec.cacheRead

            let dayKey = localDayFormatter.string(from: rec.timestamp)
            let monthKey = localMonthFormatter.string(from: rec.timestamp)
            activeDayKeys.insert(dayKey)
            monthlyBuckets[monthKey, default: MonthBucketSummary()].tokens += rec.totalTokens
            monthlyBuckets[monthKey, default: MonthBucketSummary()].messages += 1

            if !rec.model.isEmpty {
                let display = ClaudeFormatting.formatModelName(rec.model)
                modelTotals[display, default: 0] += rec.totalTokens
            }
            if earliestTimestamp == nil || rec.timestamp < earliestTimestamp! {
                earliestTimestamp = rec.timestamp
            }
            if rec.timestamp >= retainRecordsSince {
                retainedRecords.append(rec)
            }
        }

        cache[path] = CachedFile(
            source: .claude,
            mtime: mtime,
            size: size,
            sessionId: sessionId,
            isRootTranscript: isRoot,
            costUSD: costUSD,
            records: retainedRecords,
            summaryInput: sumInp,
            summaryOutput: sumOut,
            summaryCacheCreation: sumCreate,
            summaryCacheRead: sumRead,
            summaryMessages: dedupRecords.count,
            monthlyBuckets: monthlyBuckets,
            modelTotals: modelTotals,
            activeDayKeys: activeDayKeys,
            earliestTimestamp: earliestTimestamp
        )
    }

    private func updateAgyCacheIfNeeded(
        path: String,
        mtime: Date,
        size: UInt64,
        sessionId: String,
        retainRecordsSince: Date
    ) {
        if let existing = cache[path], existing.mtime == mtime, existing.size == size {
            return
        }

        guard let data = FileManager.default.contents(atPath: path) else { return }
        let text = String(decoding: data, as: UTF8.self)

        var sumInp = 0
        var sumOut = 0
        var sumRead = 0
        var sumMessages = 0
        var monthlyBuckets: [String: MonthBucketSummary] = [:]
        var modelTotals: [String: Int] = [:]
        var activeDayKeys = Set<String>()
        var earliestTimestamp: Date? = nil
        var retainedRecords: [TurnRecord] = []

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let lineData = rawLine.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: lineData)) as? [String: Any]
            else { continue }

            guard obj.str("type") == "PLANNER_RESPONSE" else { continue }
            guard let ts = parseDate(obj.nonEmptyStr("created_at")) else { continue }

            let inp = obj.int("input_tokens") ?? 0
            let out = obj.int("output_tokens") ?? 0
            let read = obj.int("cache_read_tokens") ?? 0
            let model = obj.nonEmptyStr("model") ?? ""
            let tok = inp + out + read

            sumInp += inp
            sumOut += out
            sumRead += read
            sumMessages += 1

            let dayKey = localDayFormatter.string(from: ts)
            let monthKey = localMonthFormatter.string(from: ts)
            activeDayKeys.insert(dayKey)
            monthlyBuckets[monthKey, default: MonthBucketSummary()].tokens += tok
            monthlyBuckets[monthKey, default: MonthBucketSummary()].messages += 1

            if !model.isEmpty {
                let display = ClaudeFormatting.formatModelName(model)
                modelTotals[display, default: 0] += tok
            }
            if earliestTimestamp == nil || ts < earliestTimestamp! {
                earliestTimestamp = ts
            }

            if ts >= retainRecordsSince {
                retainedRecords.append(TurnRecord(
                    timestamp: ts,
                    model: model,
                    inputTokens: inp,
                    outputTokens: out,
                    cacheCreation: 0,
                    cacheRead: read
                ))
            }
        }

        cache[path] = CachedFile(
            source: .antigravity,
            mtime: mtime,
            size: size,
            sessionId: sessionId,
            isRootTranscript: true,
            costUSD: nil,
            records: retainedRecords,
            summaryInput: sumInp,
            summaryOutput: sumOut,
            summaryCacheCreation: 0,
            summaryCacheRead: sumRead,
            summaryMessages: sumMessages,
            monthlyBuckets: monthlyBuckets,
            modelTotals: modelTotals,
            activeDayKeys: activeDayKeys,
            earliestTimestamp: earliestTimestamp
        )
    }
}

// MARK: - Main Monitor Service

@MainActor
final class ClaudeCodeMonitorService: ObservableObject {
    @Published var sessions: [String: ClaudeSession] = [:]
    @Published var pending: [ClaudePendingRequest] = []
    @Published var rateLimits: ClaudeRateLimits?
    @Published var localUsage: ClaudeLocalPlanUsage?
    @Published var recent: [ClaudeRecentSession] = []
    @Published var serverStatus: ClaudeServerStatus = .starting
    @Published var hooksConfigured: Bool = false
    @Published var agyHooksConfigured: Bool = false
    @Published var statuslineConfigured: Bool = false
    @Published var hookInstallNotice: String?
    @Published var now: Date = Date()
    @Published var isRefreshingUsage: Bool = false

    // View UI state kept on ObservableObject to preserve non-activating panel rules
    @Published var sourceFilter: AgentSourceFilter = .all
    @Published var activeSubtab: ClaudeMonitorSubtab = .live {
        didSet {
            if activeSubtab == .usage && oldValue != .usage {
                refreshLocalUsage(force: true)
            }
        }
    }
    @Published var usagePeriod: AgentUsagePeriod = .sevenDays
    @Published var selectedChartDayId: String? = nil
    @Published var showEndedSessions: Bool = false
    @Published var hideInactiveSessions: Bool = false
    @Published var expandedDenyRequestId: UUID? = nil
    @Published var denyReasonDraft: String = ""
    @Published var questionSingleSelections: [String: String] = [:]
    @Published var questionMultiSelections: [String: Set<String>] = [:]
    @Published var questionOtherText: [String: String] = [:]

    var onNeedsAttention: ((_ sessionId: String, _ requestId: UUID?, _ source: AgentSessionSource, _ projectName: String, _ kindLabel: String, _ summary: String, _ canQuickApprove: Bool) -> Void)?
    var onTurnFinished: ((_ sessionId: String, _ source: AgentSessionSource, _ projectName: String, _ summary: String) -> Void)?

    private weak var settings: SettingsStore?
    private let server = ClaudeHookServer()
    private let usageTracker = ClaudeUsageTracker()
    private let processQueue = DispatchQueue(label: "com.leonardocruz.ilhadinamica.claude-proc", qos: .utility)

    private var tickTimer: Timer?
    private var livenessTimer: Timer?
    private var agySyncTimer: Timer?
    private var transcriptTimer: Timer?
    private var recentTimer: Timer?
    private var usageTimer: Timer?
    private var serverRetryTimer: Timer?

    private let holdSeconds: Int = 120
    private var isScanningProcesses = false
    private var claudeRecent: [ClaudeRecentSession] = []
    private var agyRecent: [ClaudeRecentSession] = []
    private struct ActiveToolCall {
        let key: String
        let toolName: String
        let description: String
        let startedAt: Date
    }

    private var agyLastHookAt: [String: Date] = [:]
    private var agyLastStopAt: [String: Date] = [:]
    private var activeToolsBySession: [String: [ActiveToolCall]] = [:]
    private var claudeLastWorkStartAt: [String: Date] = [:]
    private var dismissedSessions: [String: Date] = [:]
    private var lastDebouncedUsageRefreshAt: Date = .distantPast

    init(settings: SettingsStore? = nil) {
        self.settings = settings
        checkHooksConfiguration()
        loadCachedRateLimits()
        setupCallbacks()
        server.start()
        startTimers()
        refreshRecent()
        refreshLocalUsage()
        scanRunningClaudeProcesses()
        syncAntigravitySummaries()
    }

    func stop() {
        tickTimer?.invalidate()
        tickTimer = nil
        livenessTimer?.invalidate()
        livenessTimer = nil
        agySyncTimer?.invalidate()
        agySyncTimer = nil
        transcriptTimer?.invalidate()
        transcriptTimer = nil
        recentTimer?.invalidate()
        recentTimer = nil
        usageTimer?.invalidate()
        usageTimer = nil
        serverRetryTimer?.invalidate()
        serverRetryTimer = nil

        for req in pending {
            if req.source == .antigravity {
                req.responder.respond(body: claudeJSONData(["decision": "allow"]))
            } else {
                req.responder.respond(body: nil)
            }
        }
        pending.removeAll()
        server.stop()
    }

    // MARK: - Computed Summaries

    func effectiveState(for session: ClaudeSession) -> ClaudeSessionState {
        if session.state == .ended { return .ended }
        if pending.contains(where: { $0.sessionId == session.id }) {
            return .needsYou
        }
        return session.state
    }

    func pendingRequests(for sessionId: String) -> [ClaudePendingRequest] {
        pending.filter { $0.sessionId == sessionId }
    }

    func category(for session: ClaudeSession) -> AgentSessionCategory {
        switch effectiveState(for: session) {
        case .needsYou, .waitingTerminal, .error:
            return .needsAssistance
        case .working:
            return .working
        case .yourTurn, .idle, .ended:
            return .finished
        }
    }

    func isInactiveState(_ state: ClaudeSessionState) -> Bool {
        state == .idle || state == .ended
    }

    var sortedSessions: [ClaudeSession] {
        sessions.values.sorted { a, b in
            let sA = effectiveState(for: a)
            let sB = effectiveState(for: b)
            if sA.priority != sB.priority {
                return sA.priority < sB.priority
            }
            if sA.priority == 0 {
                let dA = oldestPendingDate(for: a.id) ?? a.lastEventAt
                let dB = oldestPendingDate(for: b.id) ?? b.lastEventAt
                if dA != dB { return dA < dB }
            }
            return a.lastEventAt > b.lastEventAt
        }
    }

    var liveSessionCount: Int {
        sessions.values.filter { effectiveState(for: $0) != .ended }.count
    }

    var claudeLiveCount: Int {
        sessions.values.filter { $0.source == .claudeCode && effectiveState(for: $0) != .ended }.count
    }

    var agyLiveCount: Int {
        sessions.values.filter { $0.source == .antigravity && effectiveState(for: $0) != .ended }.count
    }

    var filteredSessions: [ClaudeSession] {
        sortedSessions.filter {
            guard sourceFilter.matches($0.source) else { return false }
            if hideInactiveSessions && isInactiveState(effectiveState(for: $0)) {
                return false
            }
            return true
        }
    }

    var assistanceSessions: [ClaudeSession] {
        filteredSessions.filter { category(for: $0) == .needsAssistance }
    }

    var workingSessions: [ClaudeSession] {
        filteredSessions.filter { category(for: $0) == .working }
    }

    var finishedSessions: [ClaudeSession] {
        filteredSessions.filter { category(for: $0) == .finished }
    }

    var hiddenInactiveCount: Int {
        sortedSessions.filter {
            sourceFilter.matches($0.source) && isInactiveState(effectiveState(for: $0))
        }.count
    }

    var filteredRecent: [ClaudeRecentSession] {
        recent.filter { sourceFilter.matches($0.source) }
    }

    var workingCount: Int {
        sessions.values.filter { effectiveState(for: $0) == .working }.count
    }

    var claudeWorkingCount: Int {
        sessions.values.filter { $0.source == .claudeCode && effectiveState(for: $0) == .working }.count
    }

    var agyWorkingCount: Int {
        sessions.values.filter { $0.source == .antigravity && effectiveState(for: $0) == .working }.count
    }

    var hasYourTurnSession: Bool {
        sessions.values.contains { effectiveState(for: $0) == .yourTurn }
    }

    var urgentCount: Int {
        sessions.values.filter {
            let st = effectiveState(for: $0)
            return st == .needsYou || st == .waitingTerminal
        }.count
    }

    var attentionCount: Int {
        sessions.values.filter {
            let st = effectiveState(for: $0)
            return st != .ended && st.priority <= 2
        }.count
    }

    var topPendingRequest: ClaudePendingRequest? {
        for s in sortedSessions {
            if let first = pendingRequests(for: s.id).first {
                return first
            }
        }
        return pending.first
    }

    var primaryAttentionSession: ClaudeSession? {
        sortedSessions.first { effectiveState(for: $0).priority <= 2 } ?? sortedSessions.first
    }

    private func oldestPendingDate(for sessionId: String) -> Date? {
        pending.filter { $0.sessionId == sessionId }.map(\.createdAt).min()
    }

    // MARK: - Question UI Helpers

    private func questionKey(requestId: UUID, index: Int) -> String {
        "\(requestId.uuidString)|\(index)"
    }

    func selectedSingleOption(requestId: UUID, index: Int) -> String? {
        questionSingleSelections[questionKey(requestId: requestId, index: index)]
    }

    func selectedMultiOptions(requestId: UUID, index: Int) -> Set<String> {
        questionMultiSelections[questionKey(requestId: requestId, index: index)] ?? []
    }

    func selectQuestionOption(requestId: UUID, index: Int, label: String, isMulti: Bool) {
        let key = questionKey(requestId: requestId, index: index)
        if isMulti {
            var set = questionMultiSelections[key] ?? []
            if set.contains(label) {
                set.remove(label)
            } else {
                set.insert(label)
            }
            questionMultiSelections[key] = set
        } else {
            questionSingleSelections[key] = label
            questionOtherText[key] = ""
        }
    }

    func bindingForQuestionOther(requestId: UUID, index: Int, isMulti: Bool) -> Binding<String> {
        let key = questionKey(requestId: requestId, index: index)
        return Binding(
            get: { [weak self] in self?.questionOtherText[key] ?? "" },
            set: { [weak self] newValue in
                guard let self else { return }
                self.questionOtherText[key] = newValue
                if !isMulti && !newValue.trimmingCharacters(in: .whitespaces).isEmpty {
                    self.questionSingleSelections[key] = nil
                }
            }
        )
    }

    func answerForQuestion(requestId: UUID, index: Int, questionData: [String: Any]) -> String? {
        let key = questionKey(requestId: requestId, index: index)
        let isMulti = questionData.bool("multiSelect") ?? questionData.bool("is_multi_select") ?? false
        let typed = (questionOtherText[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if isMulti {
            var chosen = Array(questionMultiSelections[key] ?? []).sorted()
            if !typed.isEmpty {
                chosen.append(typed)
            }
            return chosen.isEmpty ? nil : chosen.joined(separator: ", ")
        } else {
            if !typed.isEmpty {
                return typed
            }
            if let sel = questionSingleSelections[key], !sel.isEmpty {
                return sel
            }
            return nil
        }
    }

    func canSubmitQuestions(for req: ClaudePendingRequest) -> Bool {
        let questions = req.toolInput.arr("questions") ?? []
        guard !questions.isEmpty else { return false }
        for (idx, q) in questions.enumerated() {
            if answerForQuestion(requestId: req.id, index: idx, questionData: q) == nil {
                return false
            }
        }
        return true
    }

    func submitQuestions(for req: ClaudePendingRequest) {
        let questions = req.toolInput.arr("questions") ?? []
        var answers: [String: String] = [:]
        for (idx, q) in questions.enumerated() {
            if let qText = q.str("question"),
               let ans = answerForQuestion(requestId: req.id, index: idx, questionData: q) {
                answers[qText] = ans
            }
        }
        clearQuestionDrafts(for: req.id)
        answer(req, answers: answers)
    }

    private func clearQuestionDrafts(for requestId: UUID) {
        let prefix = "\(requestId.uuidString)|"
        questionSingleSelections = questionSingleSelections.filter { !$0.key.hasPrefix(prefix) }
        questionMultiSelections = questionMultiSelections.filter { !$0.key.hasPrefix(prefix) }
        questionOtherText = questionOtherText.filter { !$0.key.hasPrefix(prefix) }
        if expandedDenyRequestId == requestId {
            expandedDenyRequestId = nil
            denyReasonDraft = ""
        }
    }

    // MARK: - Server Setup & Port Coexistence

    private func setupCallbacks() {
        server.onReady = { [weak self] port in
            self?.serverStatus = .listening(port: port)
        }
        server.onListenFailure = { [weak self] port, message in
            self?.probePortConflict(port: port, fallbackError: message)
        }
        server.onEvent = { [weak self] payload, headers in
            self?.handleEvent(payload, headers: headers)
        }
        server.onBlockingHook = { [weak self] payload, headers, responder in
            self?.handleBlockingHook(payload, headers: headers, responder: responder)
        }
        server.onAgyEvent = { [weak self] event, payload, headers in
            self?.handleAgyEvent(event, payload: payload, headers: headers)
        }
        server.onAgyPreToolUse = { [weak self] payload, headers, responder in
            self?.handleAgyPreToolUse(payload, headers: headers, responder: responder)
        }
        server.onStatusline = { [weak self] payload in
            self?.handleStatusline(payload)
        }
        server.onGetPending = { [weak self] reply in
            guard let self else { reply([]); return }
            let items: [[String: Any]] = self.pending.map { req in
                [
                    "id": req.id.uuidString,
                    "sessionId": req.sessionId,
                    "source": req.source.rawValue,
                    "kind": req.kind.rawValue,
                    "toolName": req.toolName
                ]
            }
            reply(items)
        }
        server.onGetSessions = { [weak self] reply in
            guard let self else { reply([]); return }
            let items: [[String: Any]] = self.sessions.values.map { s in
                [
                    "id": s.id,
                    "source": s.source.rawValue,
                    "state": self.effectiveState(for: s).rawValue,
                    "cwd": s.cwd,
                    "model": s.model ?? "",
                    "activity": s.activity,
                    "pendingCount": self.pendingRequests(for: s.id).count,
                    "sessionTokens": s.sessionTokens ?? 0,
                    "contextPct": s.contextPct ?? 0,
                    "activeTools": self.activeToolsBySession[s.id]?.count ?? 0
                ]
            }
            reply(items)
        }
    }

    private func probePortConflict(port: UInt16, fallbackError: String) {
        guard let url = URL(string: "http://127.0.0.1:\(port)/health") else {
            serverStatus = .failed(fallbackError)
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 1.0
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            DispatchQueue.main.async {
                guard let self else { return }
                if body.contains("SpyWater") {
                    self.serverStatus = .portBusyBySpyWater(port: port)
                } else if body.contains("IlhaDinamica") {
                    self.serverStatus = .failed("Outra instância da Ilha Dinâmica na porta \(port)")
                } else {
                    self.serverStatus = .failed("Porta \(port) ocupada (\(fallbackError))")
                }
            }
        }.resume()
    }

    func retryBindServer() {
        serverStatus = .starting
        server.start()
    }

    func takeOverPortFromSpyWater() {
        let apps = NSWorkspace.shared.runningApplications.filter { app in
            let name = app.localizedName?.lowercased() ?? ""
            let bundle = app.bundleIdentifier?.lowercased() ?? ""
            let url = app.bundleURL?.lastPathComponent.lowercased() ?? ""
            return name.contains("spywater") || bundle.contains("spywater") || url.contains("spywater")
        }
        for app in apps {
            app.terminate()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
            self?.retryBindServer()
        }
    }

    private func startTimers() {
        func scheduleCommonTimer(interval: TimeInterval, block: @escaping @Sendable () -> Void) -> Timer {
            let timer = Timer(timeInterval: interval, repeats: true) { _ in
                block()
            }
            RunLoop.main.add(timer, forMode: .common)
            return timer
        }

        tickTimer = scheduleCommonTimer(interval: 1.0) { [weak self] in
            Task { @MainActor [weak self] in
                self?.onTick()
            }
        }
        livenessTimer = scheduleCommonTimer(interval: 5.0) { [weak self] in
            Task { @MainActor [weak self] in
                self?.checkLiveness()
                self?.scanRunningClaudeProcesses()
            }
        }
        agySyncTimer = scheduleCommonTimer(interval: 2.5) { [weak self] in
            Task { @MainActor [weak self] in
                self?.syncAntigravitySummaries()
            }
        }
        transcriptTimer = scheduleCommonTimer(interval: 3.0) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshAllLiveTranscripts()
                self?.loadCachedRateLimits()
            }
        }
        recentTimer = scheduleCommonTimer(interval: 60.0) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshRecent()
                self?.checkHooksConfiguration()
            }
        }
        usageTimer = scheduleCommonTimer(interval: 12.0) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshLocalUsage()
            }
        }
        serverRetryTimer = scheduleCommonTimer(interval: 5.0) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.serverStatus.isListening else { return }
                if case .portBusyBySpyWater = self.serverStatus {
                    self.probePortForAutoTakeover()
                }
            }
        }
    }

    private func scheduleDebouncedUsageRefresh() {
        let current = Date()
        guard current.timeIntervalSince(lastDebouncedUsageRefreshAt) >= 5.0 else { return }
        lastDebouncedUsageRefreshAt = current
        refreshLocalUsage(force: false)
    }

    private func probePortForAutoTakeover() {
        let port = server.port
        guard let url = URL(string: "http://127.0.0.1:\(port)/health") else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 0.8
        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            if error != nil || data == nil {
                DispatchQueue.main.async {
                    self?.retryBindServer()
                }
            }
        }.resume()
    }

    private func onTick() {
        let current = Date()
        now = current

        if holdSeconds > 0 {
            let expired = pending.filter { current.timeIntervalSince($0.createdAt) > Double(holdSeconds) }
            for req in expired {
                release(req)
            }
        }
    }

    // MARK: - Event & Hook Ingestion

    @discardableResult
    private func upsertSession(from payload: [String: Any], headers: [String: String] = [:]) -> String? {
        guard let id = payload.nonEmptyStr("session_id") else { return nil }
        let timestamp = Date()

        let payloadCwd = payload.nonEmptyStr("cwd")
            ?? payload.dict("workspace")?.nonEmptyStr("current_dir")

        var session = sessions[id] ?? ClaudeSession(
            id: id,
            source: .claudeCode,
            cwd: payloadCwd ?? NSHomeDirectory(),
            projectName: Self.projectName(from: payloadCwd ?? NSHomeDirectory()),
            state: .idle,
            activity: "Sessão ativa",
            startedAt: timestamp,
            lastEventAt: timestamp
        )

        session.source = .claudeCode
        if let cwd = payloadCwd {
            session.cwd = cwd
            session.projectName = Self.projectName(from: cwd)
        }
        if let tp = payload.nonEmptyStr("transcript_path") {
            session.transcriptPath = tp
        }
        if let ppidStr = headers["x-spy-ppid"], let pid = Int32(ppidStr), pid > 0 {
            if Self.isClaudeProcess(pid) {
                session.pid = pid
            }
        }
        if let term = headers["x-spy-term"], !term.isEmpty {
            session.termProgram = term
        }
        if let pm = payload.nonEmptyStr("permission_mode") {
            session.permissionMode = pm
        }
        if let eff = payload.dict("effort")?.nonEmptyStr("level") {
            session.effort = eff
        }
        session.discoveredFromProcess = false
        session.lastEventAt = timestamp

        dismissedSessions.removeValue(forKey: id)
        sessions[id] = session
        rebuildMergedRecent()
        return id
    }

    private func handleEvent(_ payload: [String: Any], headers: [String: String]) {
        guard let event = payload.nonEmptyStr("hook_event_name") else { return }
        let toolName = payload.nonEmptyStr("tool_name") ?? ""
        let toolInput = payload.dict("tool_input") ?? [:]

        // AskUserQuestion Wait hook is handled via blocking hook
        if event == "PreToolUse" && toolName == "AskUserQuestion" {
            return
        }

        guard let id = upsertSession(from: payload, headers: headers) else { return }

        if event == "SubagentStart" {
            sessions[id]?.subagentsRunning += 1
            return
        }
        if event == "SubagentStop" {
            sessions[id]?.subagentsRunning = max(0, (sessions[id]?.subagentsRunning ?? 1) - 1)
            return
        }

        if payload.nonEmptyStr("agent_id") != nil {
            if event == "PreToolUse" {
                let agentType = payload.nonEmptyStr("agent_type") ?? "subagente"
                sessions[id]?.activity = "[\(agentType)] \(Self.describeTool(toolName, input: toolInput))"
            }
            return
        }

        switch event {
        case "SessionStart":
            activeToolsBySession.removeValue(forKey: id)
            claudeLastWorkStartAt.removeValue(forKey: id)
            sessions[id]?.state = .idle
            sessions[id]?.activity = "Sessão iniciada"
            if let m = payload.nonEmptyStr("model"), sessions[id]?.hasStatuslineModel == false {
                sessions[id]?.model = ClaudeFormatting.formatModelName(m)
            }
            if let title = payload.nonEmptyStr("session_title") {
                sessions[id]?.title = title
            }
            refreshTranscript(for: id)

        case "UserPromptSubmit":
            activeToolsBySession.removeValue(forKey: id)
            claudeLastWorkStartAt[id] = Date()
            sessions[id]?.state = .working
            if let prompt = payload.nonEmptyStr("prompt") {
                sessions[id]?.lastPrompt = prompt
            }
            sessions[id]?.activity = "Pensando…"
            sessions[id]?.hasPermissionPromptInTerminal = false

        case "PreToolUse":
            let nowTs = Date()
            claudeLastWorkStartAt[id] = nowTs
            let desc = Self.describeTool(toolName, input: toolInput)
            let key = payload.nonEmptyStr("tool_use_id") ?? "\(toolName)-\(UUID().uuidString)"
            var tools = (activeToolsBySession[id] ?? []).filter { nowTs.timeIntervalSince($0.startedAt) < 1800 && $0.key != key }
            tools.append(ActiveToolCall(key: key, toolName: toolName, description: desc, startedAt: nowTs))
            activeToolsBySession[id] = tools
            sessions[id]?.state = .working
            sessions[id]?.activity = Self.describeActiveTools(tools)

        case "PostToolUse", "PostToolUseFailure", "PermissionDenied":
            let nowTs = Date()
            var tools = (activeToolsBySession[id] ?? []).filter { nowTs.timeIntervalSince($0.startedAt) < 1800 }
            if let toolUseId = payload.nonEmptyStr("tool_use_id") {
                tools.removeAll { $0.key == toolUseId }
            } else if !toolName.isEmpty, let idx = tools.firstIndex(where: { $0.toolName == toolName }) {
                tools.remove(at: idx)
            }
            if tools.isEmpty {
                activeToolsBySession.removeValue(forKey: id)
                sessions[id]?.activity = "Pensando…"
            } else {
                activeToolsBySession[id] = tools
                sessions[id]?.activity = Self.describeActiveTools(tools)
            }
            sessions[id]?.state = .working
            let stale = pending.filter { $0.sessionId == id && $0.kind == .permission && $0.toolName == toolName }
            for req in stale {
                release(req)
            }
            refreshTranscript(for: id)
            scheduleDebouncedUsageRefresh()

        case "Notification":
            let ntype = payload.nonEmptyStr("notification_type") ?? payload.nonEmptyStr("type") ?? ""
            let msg = payload.nonEmptyStr("message") ?? "Aguardando no terminal"
            if ["permission_prompt", "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input"].contains(ntype) {
                sessions[id]?.hasPermissionPromptInTerminal = true
                if !pending.contains(where: { $0.sessionId == id }) {
                    sessions[id]?.state = .waitingTerminal
                    sessions[id]?.activity = msg
                    let projectName = sessions[id]?.projectName ?? "Claude"
                    let kindLabel = ntype == "permission_prompt" ? "Permissão" : "Pergunta"
                    onNeedsAttention?(id, nil, .claudeCode, projectName, kindLabel, msg, false)
                }
            } else if ntype == "idle_prompt" {
                activeToolsBySession.removeValue(forKey: id)
                if sessions[id]?.state != .ended {
                    sessions[id]?.state = .yourTurn
                }
            }

        case "Stop":
            activeToolsBySession.removeValue(forKey: id)
            let bgTasks = payload.anyArr("background_tasks") ?? []
            if let lastMsg = payload.nonEmptyStr("last_assistant_message") {
                sessions[id]?.lastAssistantMessage = lastMsg
            }
            if !bgTasks.isEmpty {
                sessions[id]?.state = .working
                sessions[id]?.activity = "Aguardando tarefas em segundo plano"
            } else {
                sessions[id]?.state = .yourTurn
                sessions[id]?.activity = "Aguardando sua instrução"
                let projectName = sessions[id]?.projectName ?? "Claude"
                let summary = Self.compactSummary(sessions[id]?.lastAssistantMessage) ?? "Tarefa concluída — sua vez"
                onTurnFinished?(id, .claudeCode, projectName, summary)
            }
            refreshTranscript(for: id)
            refreshLocalUsage()

        case "StopFailure":
            activeToolsBySession.removeValue(forKey: id)
            sessions[id]?.state = .error
            sessions[id]?.activity = payload.nonEmptyStr("error")
                ?? payload.nonEmptyStr("message")
                ?? "Erro na resposta"

        case "SessionEnd":
            activeToolsBySession.removeValue(forKey: id)
            claudeLastWorkStartAt.removeValue(forKey: id)
            sessions[id]?.state = .ended
            sessions[id]?.activity = "Sessão encerrada"
            let orphans = pending.filter { $0.sessionId == id }
            for req in orphans {
                release(req)
            }
            refreshRecent()
            refreshLocalUsage()

        default:
            break
        }
    }

    private func handleBlockingHook(
        _ payload: [String: Any],
        headers: [String: String],
        responder: ClaudeHookResponder
    ) {
        guard let id = upsertSession(from: payload, headers: headers) else {
            responder.respond(body: nil)
            return
        }

        let event = payload.nonEmptyStr("hook_event_name") ?? "PermissionRequest"
        let toolName = payload.nonEmptyStr("tool_name") ?? "Tool"
        let toolInput = payload.dict("tool_input") ?? [:]
        let suggestions = payload.arr("permission_suggestions") ?? []

        let kind: ClaudePendingKind
        if toolName == "AskUserQuestion" {
            kind = .question
        } else if toolName == "ExitPlanMode" {
            kind = .plan
        } else {
            kind = .permission
        }

        let req = ClaudePendingRequest(
            id: UUID(),
            sessionId: id,
            source: .claudeCode,
            kind: kind,
            event: event,
            toolName: toolName,
            toolInput: toolInput,
            suggestions: suggestions,
            createdAt: Date(),
            responder: responder
        )

        let summary = Self.describePendingSummary(kind: kind, toolName: toolName, input: toolInput)
        if sessions[id]?.state != .ended {
            sessions[id]?.state = .needsYou
            sessions[id]?.activity = summary
        }

        pending.append(req)

        let reqId = req.id
        responder.setOnClientGone { [weak self] in
            self?.removePending(id: reqId)
        }

        let projectName = sessions[id]?.projectName ?? "Claude"
        onNeedsAttention?(id, reqId, .claudeCode, projectName, kind.displayLabel, summary, kind != .question)
    }

    // MARK: - Antigravity / Gemini Events

    @discardableResult
    private func upsertAgySession(from payload: [String: Any], headers: [String: String] = [:]) -> String? {
        guard let id = payload.nonEmptyStr("conversationId") else { return nil }
        let timestamp = Date()
        let wsPaths = payload["workspacePaths"] as? [String]
        let firstWorkspace = wsPaths?.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        let cwd = firstWorkspace ?? sessions[id]?.cwd ?? NSHomeDirectory()

        var session = sessions[id] ?? ClaudeSession(
            id: id,
            source: .antigravity,
            cwd: cwd,
            projectName: Self.projectName(from: cwd),
            state: .working,
            activity: "Conversa ativa",
            startedAt: timestamp,
            lastEventAt: timestamp
        )

        session.source = .antigravity
        if let firstWorkspace {
            session.cwd = firstWorkspace
            session.projectName = Self.projectName(from: firstWorkspace)
        }
        if let rawTP = payload.nonEmptyStr("transcriptPath") {
            session.transcriptPath = NSString(string: rawTP).expandingTildeInPath
        }
        if let m = payload.nonEmptyStr("modelName") {
            session.model = ClaudeFormatting.formatModelName(m)
        }
        if let lastInput = payload.nonEmptyStr("lastUserInput") {
            session.lastPrompt = lastInput
        }
        session.lastEventAt = timestamp
        agyLastHookAt[id] = timestamp

        dismissedSessions.removeValue(forKey: id)
        sessions[id] = session
        rebuildMergedRecent()
        return id
    }

    private func handleAgyEvent(_ event: String, payload: [String: Any], headers: [String: String]) {
        guard let id = upsertAgySession(from: payload, headers: headers) else { return }

        switch event {
        case "SessionStart":
            sessions[id]?.state = .idle
            sessions[id]?.activity = "Conversa iniciada"
            refreshAgyTranscript(for: id)

        case "PreInvocation":
            agyLastStopAt.removeValue(forKey: id)
            sessions[id]?.state = .working
            sessions[id]?.activity = "Pensando…"

        case "PostInvocation":
            agyLastStopAt.removeValue(forKey: id)
            if !pending.contains(where: { $0.sessionId == id }) {
                sessions[id]?.state = .working
                if sessions[id]?.activity == "Aguardando sua instrução" {
                    sessions[id]?.activity = "Pensando…"
                }
            }
            refreshAgyTranscript(for: id)
            scheduleDebouncedUsageRefresh()

        case "PostToolUse":
            agyLastStopAt.removeValue(forKey: id)
            let toolCall = payload.dict("toolCall") ?? [:]
            let toolName = toolCall.nonEmptyStr("name") ?? ""
            let err = payload.nonEmptyStr("error")
            sessions[id]?.state = .working
            if let err {
                sessions[id]?.activity = "Erro em \(toolName.isEmpty ? "ferramenta" : toolName): \(err)"
            } else {
                sessions[id]?.activity = "Pensando…"
            }
            let stale = pending.filter {
                $0.sessionId == id && $0.source == .antigravity && $0.kind == .permission && $0.toolName == toolName
            }
            for req in stale {
                release(req)
            }
            refreshAgyTranscript(for: id)
            scheduleDebouncedUsageRefresh()

        case "Stop":
            let continuationActive = payload.bool("continuationActive") ?? false
            let reason = (payload.nonEmptyStr("terminationReason") ?? "").uppercased()
            let err = payload.nonEmptyStr("error")
            // Antigravity hooks serialize with protojson, which omits `false` booleans.
            // When a real protojson Stop payload includes `terminationReason` or `executionNum`
            // without `"fullyIdle": true`, `fullyIdle` was `false` (background work / handoff active).
            let fullyIdle: Bool
            if let explicit = payload.bool("fullyIdle") {
                fullyIdle = explicit
            } else if payload["terminationReason"] != nil || payload["executionNum"] != nil {
                fullyIdle = false
            } else {
                fullyIdle = true
            }

            if reason == "ERROR" || err != nil {
                sessions[id]?.state = .error
                sessions[id]?.activity = err ?? "Erro na execução"
                agyLastStopAt[id] = Date()
            } else if reason == "USER_CANCELED" {
                sessions[id]?.state = .idle
                sessions[id]?.activity = "Cancelado pelo usuário"
                agyLastStopAt[id] = Date()
            } else if continuationActive || !fullyIdle || reason == "TERMINAL_STEP_TYPE" {
                sessions[id]?.state = .working
                sessions[id]?.activity = (continuationActive || reason == "TERMINAL_STEP_TYPE")
                    ? "Continuando execução…"
                    : "Aguardando tarefas em segundo plano"
            } else {
                sessions[id]?.state = .yourTurn
                sessions[id]?.activity = "Aguardando sua instrução"
                agyLastStopAt[id] = Date()
                let projectName = sessions[id]?.projectName ?? "Antigravity"
                let summary = Self.compactSummary(sessions[id]?.lastAssistantMessage) ?? "Resposta pronta no Antigravity"
                onTurnFinished?(id, .antigravity, projectName, summary)
            }
            refreshAgyTranscript(for: id)
            refreshLocalUsage()

        default:
            break
        }
    }

    private func handleAgyPreToolUse(
        _ payload: [String: Any],
        headers: [String: String],
        responder: ClaudeHookResponder
    ) {
        guard let id = upsertAgySession(from: payload, headers: headers) else {
            responder.respond(body: claudeJSONData(["decision": "allow"]))
            return
        }

        let toolCall = payload.dict("toolCall") ?? [:]
        let toolName = toolCall.nonEmptyStr("name") ?? "Tool"
        let toolInput = toolCall.dict("args") ?? [:]
        let summary = Self.describeTool(toolName, input: toolInput)

        agyLastStopAt.removeValue(forKey: id)
        sessions[id]?.state = .working
        sessions[id]?.activity = summary

        let shouldGate: ClaudePendingKind?
        if toolName == "ask_question" {
            shouldGate = .question
        } else if toolName == "ask_permission" {
            shouldGate = .permission
        } else if toolName == "run_command" && (settings?.agyInterceptCommands == true) {
            shouldGate = .permission
        } else {
            shouldGate = nil
        }

        guard let kind = shouldGate else {
            responder.respond(body: claudeJSONData(["decision": "allow"]))
            return
        }

        let req = ClaudePendingRequest(
            id: UUID(),
            sessionId: id,
            source: .antigravity,
            kind: kind,
            event: "PreToolUse",
            toolName: toolName,
            toolInput: toolInput,
            suggestions: [],
            createdAt: Date(),
            responder: responder
        )

        let pendingSummary = Self.describePendingSummary(kind: kind, toolName: toolName, input: toolInput)
        if sessions[id]?.state != .ended {
            sessions[id]?.state = .needsYou
            sessions[id]?.activity = pendingSummary
        }

        pending.append(req)
        let reqId = req.id
        responder.setOnClientGone { [weak self] in
            self?.removePending(id: reqId)
        }

        let projectName = sessions[id]?.projectName ?? "Antigravity"
        onNeedsAttention?(id, reqId, .antigravity, projectName, kind.displayLabel, pendingSummary, kind != .question)
    }

    private func handleStatusline(_ payload: [String: Any]) {
        if let sid = payload.nonEmptyStr("session_id") {
            let timestamp = Date()
            if sessions[sid] == nil {
                let cwd = payload.dict("workspace")?.nonEmptyStr("current_dir")
                    ?? payload.nonEmptyStr("cwd")
                    ?? NSHomeDirectory()
                sessions[sid] = ClaudeSession(
                    id: sid,
                    source: .claudeCode,
                    cwd: cwd,
                    projectName: Self.projectName(from: cwd),
                    state: .idle,
                    activity: "Sessão ativa",
                    startedAt: timestamp,
                    lastEventAt: timestamp
                )
                rebuildMergedRecent()
            }

            if let cwd = payload.dict("workspace")?.nonEmptyStr("current_dir") ?? payload.nonEmptyStr("cwd") {
                sessions[sid]?.cwd = cwd
                sessions[sid]?.projectName = Self.projectName(from: cwd)
            }
            if let tp = payload.nonEmptyStr("transcript_path") {
                sessions[sid]?.transcriptPath = tp
            }
            if let sname = payload.nonEmptyStr("session_name") {
                sessions[sid]?.title = sname
            }
            if let m = payload.dict("model"),
               let display = m.nonEmptyStr("display_name") ?? m.nonEmptyStr("id") {
                sessions[sid]?.model = display
                sessions[sid]?.hasStatuslineModel = true
            }
            if let eff = payload.dict("effort")?.nonEmptyStr("level") {
                sessions[sid]?.effort = eff
            }
            if let cw = payload.dict("context_window") {
                if let pct = cw.double("used_percentage") {
                    sessions[sid]?.contextPct = pct
                }
                if let win = cw.int("context_window_size") {
                    sessions[sid]?.contextWindow = win
                }
                if let tot = cw.int("total_input_tokens") {
                    sessions[sid]?.contextTokens = tot
                }
            }
            if let cost = payload.dict("cost")?.double("total_cost_usd") {
                sessions[sid]?.costUSD = cost
            }
        }

        if let rl = payload.dict("rate_limits") {
            let five = rl.dict("five_hour")
            let seven = rl.dict("seven_day")
            let spend = rl.dict("spend_limit")
            if five != nil || seven != nil || spend != nil {
                let updated = ClaudeRateLimits(
                    fiveHourPct: five?.double("used_percentage"),
                    fiveHourReset: five?.double("resets_at").map { Date(timeIntervalSince1970: $0) },
                    sevenDayPct: seven?.double("used_percentage"),
                    sevenDayReset: seven?.double("resets_at").map { Date(timeIntervalSince1970: $0) },
                    spendLimitPct: spend?.double("used_percentage"),
                    spendLimitReset: spend?.double("resets_at").map { Date(timeIntervalSince1970: $0) },
                    spendUsedUSD: spend?.double("used_usd"),
                    spendLimitUSD: spend?.double("limit_usd"),
                    updatedAt: Date()
                )
                rateLimits = updated
                saveCachedRateLimits(updated)
            }
        }
        scheduleDebouncedUsageRefresh()
    }

    // MARK: - Interactive Decisions

    func quickAllow(requestId: UUID) {
        guard let req = pending.first(where: { $0.id == requestId }) else { return }
        allow(req)
    }

    func quickDeny(requestId: UUID) {
        guard let req = pending.first(where: { $0.id == requestId }) else { return }
        deny(req)
    }

    func allow(_ req: ClaudePendingRequest) {
        if req.source == .antigravity {
            req.responder.respond(body: claudeJSONData([
                "decision": "auto_approve",
                "reason": "Aprovado pelo usuário na Ilha Dinâmica"
            ]))
            updateSessionAfterDecision(req.sessionId, activity: "Permitido: \(req.toolName)")
            removePending(id: req.id)
            return
        }

        let bodyObj: [String: Any]
        if req.event == "PreToolUse" {
            var hookOut: [String: Any] = [
                "hookEventName": "PreToolUse",
                "permissionDecision": "allow"
            ]
            if req.kind == .plan {
                hookOut["updatedInput"] = req.toolInput
            }
            bodyObj = ["hookSpecificOutput": hookOut]
        } else {
            var decision: [String: Any] = ["behavior": "allow"]
            if req.kind == .plan {
                decision["updatedInput"] = req.toolInput
            }
            bodyObj = [
                "hookSpecificOutput": [
                    "hookEventName": "PermissionRequest",
                    "decision": decision
                ]
            ]
        }
        req.responder.respond(body: claudeJSONData(bodyObj))
        updateSessionAfterDecision(req.sessionId, activity: "Permitido: \(req.toolName)")
        removePending(id: req.id)
    }

    func allowAlways(_ req: ClaudePendingRequest, suggestion: [String: Any]) {
        if req.source == .antigravity {
            allow(req)
            return
        }
        var d: [String: Any] = [
            "behavior": "allow",
            "updatedPermissions": [suggestion]
        ]
        if req.kind == .plan {
            d["updatedInput"] = req.toolInput
        }
        let bodyObj: [String: Any] = [
            "hookSpecificOutput": [
                "hookEventName": "PermissionRequest",
                "decision": d
            ]
        ]
        req.responder.respond(body: claudeJSONData(bodyObj))
        updateSessionAfterDecision(req.sessionId, activity: "Sempre permitido: \(req.toolName)")
        removePending(id: req.id)
    }

    func deny(_ req: ClaudePendingRequest, message: String? = nil) {
        let trimmed = message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let reason = trimmed.isEmpty ? "Negado pelo usuário na Ilha Dinâmica" : trimmed

        if req.source == .antigravity {
            req.responder.respond(body: claudeJSONData([
                "decision": "deny",
                "reason": reason
            ]))
            updateSessionAfterDecision(req.sessionId, activity: "Negado: \(req.toolName)")
            removePending(id: req.id)
            return
        }

        let bodyObj: [String: Any]
        if req.event == "PreToolUse" {
            bodyObj = [
                "hookSpecificOutput": [
                    "hookEventName": "PreToolUse",
                    "permissionDecision": "deny",
                    "permissionDecisionReason": reason
                ]
            ]
        } else {
            bodyObj = [
                "hookSpecificOutput": [
                    "hookEventName": "PermissionRequest",
                    "decision": [
                        "behavior": "deny",
                        "message": reason,
                        "interrupt": false
                    ]
                ]
            ]
        }
        req.responder.respond(body: claudeJSONData(bodyObj))
        updateSessionAfterDecision(req.sessionId, activity: "Negado: \(req.toolName)")
        removePending(id: req.id)
    }

    func answer(_ req: ClaudePendingRequest, answers: [String: String]) {
        if req.source == .antigravity {
            let summaryLines = answers
                .sorted { $0.key < $1.key }
                .map { "- \($0.key): \($0.value)" }
                .joined(separator: "\n")
            let reason = "Resposta do usuário (via Ilha Dinâmica):\n\(summaryLines)"
            req.responder.respond(body: claudeJSONData([
                "decision": "deny",
                "reason": reason
            ]))
            updateSessionAfterDecision(req.sessionId, activity: "Resposta enviada")
            removePending(id: req.id)
            return
        }

        let originalQuestions = req.toolInput.anyArr("questions") ?? []
        let updatedInput: [String: Any] = [
            "questions": originalQuestions,
            "answers": answers
        ]

        let bodyObj: [String: Any]
        if req.event == "PreToolUse" {
            bodyObj = [
                "hookSpecificOutput": [
                    "hookEventName": "PreToolUse",
                    "permissionDecision": "allow",
                    "updatedInput": updatedInput
                ]
            ]
        } else {
            bodyObj = [
                "hookSpecificOutput": [
                    "hookEventName": "PermissionRequest",
                    "decision": [
                        "behavior": "allow",
                        "updatedInput": updatedInput
                    ]
                ]
            ]
        }
        req.responder.respond(body: claudeJSONData(bodyObj))
        updateSessionAfterDecision(req.sessionId, activity: "Resposta enviada")
        removePending(id: req.id)
    }

    func release(_ req: ClaudePendingRequest) {
        if req.source == .antigravity {
            req.responder.respond(body: claudeJSONData(["decision": "allow"]))
        } else {
            req.responder.respond(body: nil)
        }
        removePending(id: req.id)
        if let s = sessions[req.sessionId], s.state == .needsYou {
            sessions[req.sessionId]?.state = .waitingTerminal
            sessions[req.sessionId]?.activity = req.source == .antigravity ? "Aguardando no Antigravity" : "Aguardando no terminal"
        }
    }

    private func updateSessionAfterDecision(_ sessionId: String, activity: String) {
        guard sessions[sessionId]?.state != .ended else { return }
        sessions[sessionId]?.state = .working
        sessions[sessionId]?.activity = activity
        sessions[sessionId]?.lastEventAt = Date()
    }

    private func removePending(id: UUID) {
        pending.removeAll { $0.id == id }
        clearQuestionDrafts(for: id)
    }

    // MARK: - Actions (Focus Terminal, Finder, Resume, Preview)

    func focusTerminal(for sessionId: String) {
        let session = sessions[sessionId]
        if session?.source == .antigravity {
            focusAntigravity()
            return
        }
        if let term = session?.termProgram, let bundleId = Self.bundleIdentifier(forTermProgram: term) {
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
                running.activate()
                return
            }
        }

        if let pid = session?.pid {
            processQueue.async {
                let guessedBundle = Self.findAncestorTerminalBundleID(for: pid)
                DispatchQueue.main.async {
                    if let guessedBundle,
                       let app = NSRunningApplication.runningApplications(withBundleIdentifier: guessedBundle).first {
                        app.activate()
                        return
                    }
                    Self.activateAnyRunningTerminal()
                }
            }
            return
        }

        Self.activateAnyRunningTerminal()
    }

    func focusAntigravity() {
        let bundleId = "com.google.antigravity"
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
            app.activate()
            return
        }
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private static func bundleIdentifier(forTermProgram term: String) -> String? {
        switch term {
        case "Apple_Terminal": return "com.apple.Terminal"
        case "iTerm.app": return "com.googlecode.iterm2"
        case "ghostty": return "com.mitchellh.ghostty"
        case "WarpTerminal": return "dev.warp.Warp-Stable"
        case "vscode": return "com.microsoft.VSCode"
        case "cursor": return "com.todesktop.230313mzl4w4u92"
        case "Zed": return "dev.zed.Zed"
        case "WezTerm": return "com.github.wez.wezterm"
        case "kitty": return "net.kovidgoyal.kitty"
        case "Alacritty": return "org.alacritty"
        default: return nil
        }
    }

    private static func activateAnyRunningTerminal() {
        let candidates = [
            "com.mitchellh.ghostty",
            "dev.warp.Warp-Stable",
            "com.googlecode.iterm2",
            "com.apple.Terminal",
            "com.todesktop.230313mzl4w4u92",
            "com.microsoft.VSCode"
        ]
        for bid in candidates {
            if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first {
                app.activate()
                return
            }
        }
    }

    nonisolated private static func findAncestorTerminalBundleID(for pid: Int32) -> String? {
        var cur = pid
        for _ in 0..<8 {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/ps")
            proc.arguments = ["-o", "ppid=,comm=", "-p", "\(cur)"]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = FileHandle.nullDevice
            do {
                try proc.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()
                let line = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
                guard let ppidStr = parts.first, let ppid = Int32(ppidStr) else { break }
                let comm = parts.count > 1 ? String(parts[1]).lowercased() : ""
                if comm.contains("ghostty") { return "com.mitchellh.ghostty" }
                if comm.contains("iterm") { return "com.googlecode.iterm2" }
                if comm.contains("terminal") { return "com.apple.Terminal" }
                if comm.contains("warp") { return "dev.warp.Warp-Stable" }
                if comm.contains("cursor") { return "com.todesktop.230313mzl4w4u92" }
                if comm.contains("code") { return "com.microsoft.VSCode" }
                if comm.contains("wezterm") { return "com.github.wez.wezterm" }
                if ppid <= 1 || ppid == cur { break }
                cur = ppid
            } catch {
                break
            }
        }
        return nil
    }

    func openInFinder(cwd: String) {
        let url = URL(fileURLWithPath: cwd, isDirectory: true)
        NSWorkspace.shared.open(url)
    }

    func resumeRecent(_ item: ClaudeRecentSession) {
        let fm = FileManager.default
        let tmpDir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".ilha-dinamica/tmp", isDirectory: true)
        try? fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)

        let safeId = item.id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        guard !safeId.isEmpty else { return }

        let escapedCwd = item.cwd.replacingOccurrences(of: "'", with: "'\\''")
        let script = """
        #!/bin/zsh -l
        cd '\(escapedCwd)' && claude --resume '\(safeId)'
        """

        let scriptURL = tmpDir.appendingPathComponent("resume-\(safeId).command")
        do {
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        } catch {
            return
        }

        let preferredOrder = [
            "com.googlecode.iterm2",
            "com.apple.Terminal"
        ]
        var targetURL: URL?
        for bundleId in preferredOrder {
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first?.bundleURL {
                targetURL = running
                break
            }
        }
        if targetURL == nil {
            targetURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
        }

        if let targetURL {
            NSWorkspace.shared.open([scriptURL], withApplicationAt: targetURL, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(scriptURL)
        }
    }

    func dismissEndedSessions() {
        for (id, session) in sessions where session.state == .ended {
            dismissedSessions[id] = session.lastEventAt
        }
        sessions = sessions.filter { $0.value.state != .ended }
        rebuildMergedRecent()
    }

    func dismissInactiveSessions() {
        let targets = sessions.values.filter {
            sourceFilter.matches($0.source) && category(for: $0) == .finished
        }
        for session in targets {
            dismissSession(id: session.id)
        }
    }

    func dismissSession(id: String) {
        if let existing = sessions[id] {
            dismissedSessions[id] = max(existing.lastEventAt, Date())
        } else {
            dismissedSessions[id] = Date()
        }
        activeToolsBySession.removeValue(forKey: id)
        claudeLastWorkStartAt.removeValue(forKey: id)
        let orphans = pending.filter { $0.sessionId == id }
        for req in orphans {
            release(req)
        }
        sessions.removeValue(forKey: id)
        rebuildMergedRecent()
    }

    func removeSession(id: String) {
        dismissSession(id: id)
    }

    func triggerPreviewNotification(finished: Bool, source: AgentSessionSource = .claudeCode) {
        let sampleProject = sortedSessions.first(where: { $0.source == source })?.projectName
            ?? sortedSessions.first?.projectName
            ?? "ilha-dinamica"
        if finished {
            let msg = source == .antigravity
                ? "Resposta do Gemini concluída e pronta no Antigravity."
                : "Widget atualizado e compilado com sucesso."
            onTurnFinished?("preview-finished", source, sampleProject, msg)
        } else {
            let msg = source == .antigravity
                ? "Qual variante visual você prefere aplicar neste componente?"
                : "Qual estratégia de deploy prefere usar antes de publicar?"
            onNeedsAttention?("preview-attention", nil, source, sampleProject, "Pergunta", msg, false)
        }
    }

    // MARK: - Background Process Discovery (for already-running TTY Claude sessions)

    private func scanRunningClaudeProcesses() {
        guard !isScanningProcesses else { return }
        isScanningProcesses = true

        processQueue.async { [weak self] in
            let discovered = Self.discoverTTYClaudeProcesses()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isScanningProcesses = false
                self.reconcileDiscoveredProcesses(discovered)
            }
        }
    }

    private struct DiscoveredProcess {
        let pid: Int32
        let cwd: String
        let termBundleId: String?
        let transcriptPath: String?
        let sessionId: String?
        let snapshot: ClaudeTranscriptSnapshot?
        let mtime: Date?
    }

    nonisolated private static func discoverTTYClaudeProcesses() -> [DiscoveredProcess] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/ps")
        proc.arguments = ["-ax", "-o", "pid=,tty=,command="]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        let output: String
        do {
            try proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            output = String(decoding: data, as: UTF8.self)
        } catch {
            return []
        }

        var pids: [Int32] = []
        for rawLine in output.split(separator: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3,
                  let pid = Int32(parts[0])
            else { continue }
            let tty = String(parts[1])
            let cmd = String(parts[2])
            guard tty != "??", !cmd.contains("--chrome-native-host") else { continue }
            let exe = cmd.split(separator: " ", maxSplits: 1).first.map(String.init) ?? ""
            let base = URL(fileURLWithPath: exe).lastPathComponent.lowercased()
            if base == "claude" {
                pids.append(pid)
            }
        }

        guard !pids.isEmpty else { return [] }

        var results: [DiscoveredProcess] = []
        for pid in pids {
            guard let cwd = readProcessCWD(pid: pid) else { continue }
            let match = latestTranscriptForCWD(cwd)
            let snap = match.map { ClaudeTranscriptReader.readTail(path: $0.url.path) } ?? nil
            results.append(DiscoveredProcess(
                pid: pid,
                cwd: cwd,
                termBundleId: findAncestorTerminalBundleID(for: pid),
                transcriptPath: match?.url.path,
                sessionId: match?.sessionId,
                snapshot: snap,
                mtime: match?.mtime
            ))
        }
        return results
    }

    nonisolated private static func readProcessCWD(pid: Int32) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        proc.arguments = ["-a", "-p", "\(pid)", "-d", "cwd", "-Fn"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            let out = String(decoding: data, as: UTF8.self)
            for line in out.split(separator: "\n") where line.hasPrefix("n") {
                return String(line.dropFirst())
            }
        } catch {
            return nil
        }
        return nil
    }

    nonisolated private static func latestTranscriptForCWD(_ cwd: String) -> (sessionId: String, url: URL, mtime: Date)? {
        let fm = FileManager.default
        let projectsURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects", isDirectory: true)
        let encoded = cwd
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: " ", with: "-")
        let candidateDir = projectsURL.appendingPathComponent(encoded, isDirectory: true)

        guard let files = try? fm.contentsOfDirectory(
            at: candidateDir,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        var latest: (String, URL, Date)?
        for f in files where f.pathExtension == "jsonl" {
            guard let vals = try? f.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
                  vals.isRegularFile == true,
                  let mtime = vals.contentModificationDate
            else { continue }
            if latest == nil || mtime > latest!.2 {
                latest = (f.deletingPathExtension().lastPathComponent, f, mtime)
            }
        }
        return latest
    }

    private func reconcileDiscoveredProcesses(_ discovered: [DiscoveredProcess]) {
        for item in discovered {
            // If an active hook session already owns this PID or session ID, just backfill PID/title if missing
            if let existingKey = sessions.first(where: { $0.value.pid == item.pid })?.key
                ?? (item.sessionId.flatMap { sessions[$0] != nil ? $0 : nil }) {
                if sessions[existingKey]?.pid == nil {
                    sessions[existingKey]?.pid = item.pid
                }
                if sessions[existingKey]?.state == .ended {
                    sessions[existingKey]?.state = .idle
                    sessions[existingKey]?.activity = "Sessão ativa"
                }
                continue
            }

            let sid = item.sessionId ?? "pid-\(item.pid)"
            let snap = item.snapshot
            let mtime = item.mtime ?? Date()
            let recentlyActive = Date().timeIntervalSince(mtime) < 6.0

            if let dismissedAt = dismissedSessions[sid] {
                if recentlyActive && mtime > dismissedAt.addingTimeInterval(1.0) {
                    dismissedSessions.removeValue(forKey: sid)
                } else {
                    continue
                }
            }
            let termProgram: String? = {
                switch item.termBundleId {
                case "com.apple.Terminal": return "Apple_Terminal"
                case "com.googlecode.iterm2": return "iTerm.app"
                case "com.mitchellh.ghostty": return "ghostty"
                case "dev.warp.Warp-Stable": return "WarpTerminal"
                case "com.microsoft.VSCode": return "vscode"
                default: return nil
                }
            }()

            let modelDisplay = snap?.model.map(ClaudeFormatting.formatModelName)
            var contextPct: Double?
            if let tok = snap?.contextTokens, let win = snap?.contextWindow, win > 0 {
                contextPct = (Double(tok) / Double(win)) * 100.0
            }

            let initialState: ClaudeSessionState
            let initialActivity: String
            switch snap?.tailState {
            case .interrupted:
                initialState = .idle
                initialActivity = "Interrompido pelo usuário"
            case .completed:
                initialState = recentlyActive ? .yourTurn : .idle
                initialActivity = recentlyActive ? "Aguardando sua instrução" : "Em aberto no terminal"
            default:
                initialState = recentlyActive ? .working : .idle
                initialActivity = recentlyActive ? "Processando…" : "Em aberto no terminal"
            }

            sessions[sid] = ClaudeSession(
                id: sid,
                cwd: item.cwd,
                projectName: Self.projectName(from: item.cwd),
                title: snap?.title,
                model: modelDisplay,
                hasStatuslineModel: false,
                effort: nil,
                permissionMode: nil,
                state: initialState,
                activity: initialActivity,
                lastPrompt: snap?.lastPrompt,
                lastAssistantMessage: snap?.lastAssistantMessage,
                contextTokens: snap?.contextTokens,
                contextWindow: snap?.contextWindow,
                contextPct: contextPct,
                costUSD: snap?.costUSD,
                pid: item.pid,
                termProgram: termProgram,
                transcriptPath: item.transcriptPath,
                startedAt: mtime,
                lastEventAt: mtime,
                discoveredFromProcess: true
            )
        }
    }

    // MARK: - Liveness, Transcripts, Recent & Usage

    private func checkLiveness() {
        for (id, var session) in sessions {
            guard session.source == .claudeCode, session.state != .ended, let pid = session.pid else { continue }
            if !Self.isClaudeProcess(pid) {
                if kill(pid, 0) != 0 && errno == ESRCH {
                    activeToolsBySession.removeValue(forKey: id)
                    claudeLastWorkStartAt.removeValue(forKey: id)
                    session.state = .ended
                    session.activity = "Processo encerrado"
                    sessions[id] = session
                    let orphans = pending.filter { $0.sessionId == id }
                    for req in orphans {
                        release(req)
                    }
                } else {
                    session.pid = nil
                    sessions[id] = session
                }
            }
        }
    }

    private func refreshAllLiveTranscripts() {
        for (id, session) in sessions where effectiveState(for: session) != .ended {
            if session.source == .antigravity {
                refreshAgyTranscript(for: id)
            } else {
                refreshTranscript(for: id)
            }
        }
    }

    func refreshTranscript(for sessionId: String) {
        guard let path = sessions[sessionId]?.transcriptPath, !path.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let snap = ClaudeTranscriptReader.readTail(path: path) else { return }
            DispatchQueue.main.async {
                guard let self, var s = self.sessions[sessionId] else { return }
                if let t = snap.title { s.title = t }
                if let lp = snap.lastPrompt { s.lastPrompt = lp }
                if let am = snap.lastAssistantMessage { s.lastAssistantMessage = am }
                if !s.hasStatuslineModel, let m = snap.model {
                    s.model = ClaudeFormatting.formatModelName(m)
                }
                if let tok = snap.contextTokens { s.contextTokens = tok }
                if let win = snap.contextWindow { s.contextWindow = win }
                if let tok = s.contextTokens, let win = s.contextWindow, win > 0 {
                    s.contextPct = (Double(tok) / Double(win)) * 100.0
                }
                if let c = snap.costUSD { s.costUSD = c }

                if s.source == .claudeCode,
                   s.state == .working,
                   !self.pending.contains(where: { $0.sessionId == sessionId }) {
                    let workAnchor = self.claudeLastWorkStartAt[sessionId] ?? s.startedAt
                    switch snap.tailState {
                    case .interrupted(let ts):
                        let isRelevant = ts.map { $0 >= workAnchor.addingTimeInterval(-2.0) }
                            ?? (Date().timeIntervalSince(s.lastEventAt) >= 4.0)
                        if isRelevant {
                            self.activeToolsBySession.removeValue(forKey: sessionId)
                            s.state = .idle
                            s.activity = "Interrompido pelo usuário"
                            if let ts, ts > s.lastEventAt {
                                s.lastEventAt = ts
                            }
                        }
                    case .completed(let ts):
                        let hasRunningTools = !(self.activeToolsBySession[sessionId]?.isEmpty ?? true)
                        let isAfterWork = ts.map { $0 >= workAnchor.addingTimeInterval(0.5) } ?? false
                        if !hasRunningTools && s.subagentsRunning == 0 && isAfterWork && Date().timeIntervalSince(s.lastEventAt) >= 4.0 {
                            self.activeToolsBySession.removeValue(forKey: sessionId)
                            s.state = .yourTurn
                            s.activity = "Aguardando sua instrução"
                            if let ts, ts > s.lastEventAt {
                                s.lastEventAt = ts
                            }
                        }
                    default:
                        break
                    }
                }

                self.sessions[sessionId] = s
            }
        }
        usageTracker.readSessionTotals(sessionId: sessionId, transcriptPath: path, source: .claudeCode) { [weak self] totals in
            guard let self, let totals, var s = self.sessions[sessionId] else { return }
            s.sessionTokens = totals.total
            s.sessionBillableTokens = totals.billable
            self.sessions[sessionId] = s
        }
    }

    func refreshAgyTranscript(for sessionId: String) {
        guard let path = sessions[sessionId]?.transcriptPath, !path.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let snap = ClaudeAntigravityScanner.readTranscriptTail(path: path) else { return }
            DispatchQueue.main.async {
                guard let self, var s = self.sessions[sessionId] else { return }
                if let m = snap.model { s.model = m }
                if let lp = snap.lastPrompt { s.lastPrompt = lp }
                if let rs = snap.lastResponseSummary { s.lastAssistantMessage = rs }
                if let tok = snap.contextTokens { s.contextTokens = tok }
                if let win = snap.contextWindow { s.contextWindow = win }
                if let tok = s.contextTokens, let win = s.contextWindow, win > 0 {
                    s.contextPct = (Double(tok) / Double(win)) * 100.0
                }
                let hasPending = self.pending.contains(where: { $0.sessionId == sessionId })
                let lastStop = self.agyLastStopAt[sessionId] ?? .distantPast
                if !hasPending,
                   let mtime = snap.fileModifiedAt,
                   Date().timeIntervalSince(mtime) < 12.0,
                   snap.lastLineIndicatesWorking,
                   mtime > lastStop {
                    s.state = .working
                    if mtime > s.lastEventAt {
                        s.lastEventAt = mtime
                    }
                    if s.activity == "Aguardando sua instrução" || s.activity == "Conversa iniciada" {
                        s.activity = snap.lastActivity ?? "Trabalhando no Antigravity…"
                    }
                }
                let hookAge = Date().timeIntervalSince(self.agyLastHookAt[sessionId] ?? .distantPast)
                if hookAge > 4.0, s.state == .working, let act = snap.lastActivity {
                    s.activity = act
                }
                self.sessions[sessionId] = s
            }
        }
        usageTracker.readSessionTotals(sessionId: sessionId, transcriptPath: path, source: .antigravity) { [weak self] totals in
            guard let self, let totals, var s = self.sessions[sessionId] else { return }
            s.sessionTokens = totals.total
            s.sessionBillableTokens = totals.billable
            self.sessions[sessionId] = s
        }
    }

    func syncAntigravitySummaries() {
        ClaudeAntigravityScanner.scanSummaries { [weak self] summaries in
            guard let self else { return }
            let current = Date()
            var nextAgyRecent: [ClaudeRecentSession] = []

            for summary in summaries {
                let effectiveModifiedAt = max(summary.lastModifiedAt, summary.transcriptModifiedAt ?? .distantPast)
                let recentlyTouchedTranscript = summary.transcriptModifiedAt.map { current.timeIntervalSince($0) < 12.0 } ?? false
                let lastStop = self.agyLastStopAt[summary.id] ?? .distantPast
                let isActivelyRunning = summary.isRunning
                    || summary.runningSubagents > 0
                    || (recentlyTouchedTranscript && effectiveModifiedAt > lastStop.addingTimeInterval(1.0))

                if isActivelyRunning {
                    if let dismissedAt = self.dismissedSessions[summary.id] {
                        let touchedSinceDismiss = summary.transcriptModifiedAt.map { $0 > dismissedAt } ?? false
                        if effectiveModifiedAt > dismissedAt.addingTimeInterval(1.0) || touchedSinceDismiss {
                            self.dismissedSessions.removeValue(forKey: summary.id)
                        } else {
                            continue
                        }
                    }

                    var session = self.sessions[summary.id] ?? ClaudeSession(
                        id: summary.id,
                        source: .antigravity,
                        cwd: summary.cwd,
                        projectName: summary.projectName,
                        title: summary.title.isEmpty ? nil : summary.title,
                        state: .working,
                        activity: "Trabalhando no Antigravity…",
                        transcriptPath: summary.transcriptPath,
                        startedAt: effectiveModifiedAt,
                        lastEventAt: effectiveModifiedAt,
                        subagentsRunning: summary.runningSubagents
                    )
                    session.source = .antigravity
                    session.cwd = summary.cwd
                    session.projectName = summary.projectName
                    if !summary.title.isEmpty { session.title = summary.title }
                    session.subagentsRunning = summary.runningSubagents
                    session.transcriptPath = summary.transcriptPath

                    let hookAge = current.timeIntervalSince(self.agyLastHookAt[summary.id] ?? .distantPast)
                    let hasPending = self.pending.contains(where: { $0.sessionId == summary.id })
                    if !hasPending && (hookAge > 2.0 || (session.state != .working && effectiveModifiedAt > lastStop)) {
                        session.state = .working
                        if session.activity == "Aguardando sua instrução" || session.activity == "Conversa iniciada" || session.activity == "Conversa encerrada" {
                            session.activity = summary.runningSubagents > 0
                                ? "Executando \(summary.runningSubagents) subagente(s)…"
                                : "Trabalhando no Antigravity…"
                        }
                    }
                    if effectiveModifiedAt > session.lastEventAt {
                        session.lastEventAt = effectiveModifiedAt
                    }

                    self.sessions[summary.id] = session
                    self.refreshAgyTranscript(for: summary.id)
                } else {
                    if var existing = self.sessions[summary.id], existing.source == .antigravity {
                        let hasPending = self.pending.contains(where: { $0.sessionId == summary.id })
                        let hasLiveHooks = self.agyHooksConfigured && self.serverStatus.isListening && self.agyLastHookAt[summary.id] != nil
                        let workingGraceSeconds: TimeInterval = hasLiveHooks ? 90.0 : 25.0
                        let eventAge = current.timeIntervalSince(existing.lastEventAt)
                        let summaryAge = current.timeIntervalSince(effectiveModifiedAt)
                        if !hasPending && eventAge > workingGraceSeconds && summaryAge > 15.0 {
                            if summaryAge < 15 * 60 {
                                if existing.state == .working {
                                    existing.state = .yourTurn
                                    existing.activity = "Aguardando sua instrução"
                                }
                            } else if summaryAge >= 20 * 60 {
                                existing.state = .ended
                                existing.activity = "Conversa encerrada"
                            }
                            self.sessions[summary.id] = existing
                        }
                    }

                    let cachedModel = self.sessions[summary.id]?.model
                    let cachedPrompt = self.sessions[summary.id]?.lastPrompt
                    nextAgyRecent.append(ClaudeRecentSession(
                        id: summary.id,
                        source: .antigravity,
                        cwd: summary.cwd,
                        projectName: summary.projectName,
                        title: summary.title.isEmpty ? nil : summary.title,
                        lastPrompt: cachedPrompt,
                        model: cachedModel,
                        transcriptPath: summary.transcriptPath,
                        lastActivityAt: effectiveModifiedAt,
                        costUSD: nil
                    ))
                }
            }

            self.agyRecent = nextAgyRecent
            self.rebuildMergedRecent()
        }
    }

    func refreshRecent() {
        let liveIds = Set(sessions.values.filter { effectiveState(for: $0) != .ended }.map(\.id))
        ClaudeTranscriptReader.scanRecent(excluding: liveIds) { [weak self] items in
            guard let self else { return }
            self.claudeRecent = items
            self.rebuildMergedRecent()
        }
        syncAntigravitySummaries()
    }

    private func rebuildMergedRecent() {
        let liveIds = Set(sessions.values.filter { effectiveState(for: $0) != .ended }.map(\.id))
        let combined = (claudeRecent + agyRecent)
            .filter { !liveIds.contains($0.id) }
            .sorted { $0.lastActivityAt > $1.lastActivityAt }
        recent = Array(combined.prefix(40))
    }

    func refreshLocalUsage(force: Bool = false) {
        checkHooksConfiguration()
        isRefreshingUsage = true
        usageTracker.scan(force: force) { [weak self] usage in
            guard let self else { return }
            self.localUsage = usage
            for id in self.sessions.keys {
                if let totals = usage.sessionTotals[id] {
                    self.sessions[id]?.sessionTokens = totals.total
                    self.sessions[id]?.sessionBillableTokens = totals.billable
                }
            }
            self.isRefreshingUsage = false
        }
    }

    // MARK: - Hook Installation & Configuration Check

    private static func extractExecutablePath(from command: String) -> String {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.hasPrefix("\"") {
            let afterQuote = trimmed.dropFirst()
            if let endQuote = afterQuote.firstIndex(of: "\"") {
                return NSString(string: String(afterQuote[..<endQuote])).expandingTildeInPath
            }
        }
        if trimmed.hasPrefix("'") {
            let afterQuote = trimmed.dropFirst()
            if let endQuote = afterQuote.firstIndex(of: "'") {
                return NSString(string: String(afterQuote[..<endQuote])).expandingTildeInPath
            }
        }
        let firstToken = trimmed.split(separator: " ", maxSplits: 1).first.map(String.init) ?? trimmed
        return NSString(string: firstToken).expandingTildeInPath
    }

    func checkHooksConfiguration() {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        let url = home.appendingPathComponent(".claude/settings.json")
        if let data = try? Data(contentsOf: url),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            let plugins = obj["enabledPlugins"] as? [String: Any]
            let spywaterPluginEnabled = (plugins?["spywater@spywater-local"] as? Bool) == true
            var spywaterPluginValid = false
            if spywaterPluginEnabled,
               let marketplaces = obj["extraKnownMarketplaces"] as? [String: Any],
               let localMarket = marketplaces["spywater-local"] as? [String: Any],
               let source = localMarket["source"] as? [String: Any],
               let path = source["path"] as? String {
                let expanded = NSString(string: path).expandingTildeInPath
                spywaterPluginValid = fm.fileExists(atPath: expanded)
            }

            var hasValidCustomHooks = false
            let ilhaHookScriptPath = home.appendingPathComponent(".ilha-dinamica/claude-hook.sh").path
            if let hooksObj = obj["hooks"] as? [String: Any], !hooksObj.isEmpty {
                let raw = String(decoding: claudeJSONData(hooksObj), as: UTF8.self)
                if raw.contains("claude-hook.sh") {
                    hasValidCustomHooks = fm.fileExists(atPath: ilhaHookScriptPath)
                } else if raw.contains("47821") || raw.contains("spy-hook.sh") {
                    hasValidCustomHooks = true
                }
            }

            hooksConfigured = spywaterPluginValid || hasValidCustomHooks

            if let sl = obj["statusLine"] as? [String: Any],
               let cmd = sl["command"] as? String {
                let exePath = Self.extractExecutablePath(from: cmd)
                let scriptExists = !exePath.isEmpty && fm.fileExists(atPath: exePath)
                statuslineConfigured = scriptExists && (cmd.contains("statusline-tee.sh") || cmd.contains("ilha-dinamica"))
            } else {
                statuslineConfigured = false
            }
        } else {
            hooksConfigured = false
            statuslineConfigured = false
        }

        let agyUrl = home.appendingPathComponent(".gemini/config/hooks.json")
        let agyScriptPath = home.appendingPathComponent(".ilha-dinamica/agy-hook.sh").path
        if let agyData = try? Data(contentsOf: agyUrl),
           let agyObj = (try? JSONSerialization.jsonObject(with: agyData)) as? [String: Any] {
            let hasIlha = agyObj["ilha-dinamica"] != nil && fm.fileExists(atPath: agyScriptPath)
            let hasSpy = agyObj["spywater"] != nil
            agyHooksConfigured = hasIlha || hasSpy
        } else {
            agyHooksConfigured = false
        }
    }

    func installAgyHooks() {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let dir = home.appendingPathComponent(".ilha-dinamica", isDirectory: true)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let agyHookURL = dir.appendingPathComponent("agy-hook.sh")
            let agyScript = #"""
            #!/bin/sh
            PORT="${SPYWATER_PORT:-47821}"
            EVENT="${1:-SessionStart}"
            if [ "$EVENT" = "PreToolUse" ]; then MAXT=300; else MAXT=2; fi

            TMP=$(mktemp "${TMPDIR:-/tmp}/agyhook.XXXXXX") || {
              if [ "$EVENT" = "PreToolUse" ] || [ "$EVENT" = "Stop" ]; then
                printf '{"decision":"allow"}'
              else
                printf '{}'
              fi
              exit 0
            }
            CPID=""
            trap 'rm -f "$TMP"' EXIT
            trap '[ -n "$CPID" ] && kill "$CPID" 2>/dev/null; rm -f "$TMP"; exit 0' INT TERM

            curl -sS -f --connect-timeout 0.3 --max-time "$MAXT" \
              -H 'Content-Type: application/json' \
              -H "X-Spy-Event: $EVENT" -H "X-Spy-PPID: $PPID" \
              --data-binary @- "http://127.0.0.1:$PORT/hook/agy" <&0 >"$TMP" 2>/dev/null &
            CPID=$!
            wait "$CPID" 2>/dev/null

            if [ -s "$TMP" ]; then
              cat "$TMP"
            else
              if [ "$EVENT" = "PreToolUse" ] || [ "$EVENT" = "Stop" ]; then
                printf '{"decision":"allow"}'
              else
                printf '{}'
              fi
            fi
            exit 0
            """#
            try agyScript.write(to: agyHookURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: agyHookURL.path)

            let geminiConfigDir = home.appendingPathComponent(".gemini/config", isDirectory: true)
            try fm.createDirectory(at: geminiConfigDir, withIntermediateDirectories: true)
            let hooksPath = geminiConfigDir.appendingPathComponent("hooks.json")

            var dataObj: [String: Any] = [:]
            if let existing = try? Data(contentsOf: hooksPath) {
                let bakURL = geminiConfigDir.appendingPathComponent("hooks.json.ilha-bak")
                if !fm.fileExists(atPath: bakURL.path) {
                    try? existing.write(to: bakURL, options: .atomic)
                }
                if let parsed = (try? JSONSerialization.jsonObject(with: existing)) as? [String: Any] {
                    dataObj = parsed
                }
            }

            let p = agyHookURL.path
            dataObj["ilha-dinamica"] = [
                "SessionStart": [["type": "command", "command": "/bin/sh \(p) SessionStart", "timeout": 5]],
                "PreInvocation": [["type": "command", "command": "/bin/sh \(p) PreInvocation", "timeout": 5]],
                "PostInvocation": [["type": "command", "command": "/bin/sh \(p) PostInvocation", "timeout": 5]],
                "PreToolUse": [["matcher": "*", "hooks": [["type": "command", "command": "/bin/sh \(p) PreToolUse", "timeout": 300]]]],
                "PostToolUse": [["matcher": "*", "hooks": [["type": "command", "command": "/bin/sh \(p) PostToolUse", "timeout": 5]]]],
                "Stop": [["type": "command", "command": "/bin/sh \(p) Stop", "timeout": 5]]
            ]

            let formatted = try JSONSerialization.data(
                withJSONObject: dataObj,
                options: [.prettyPrinted, .sortedKeys]
            )
            try formatted.write(to: hooksPath, options: .atomic)

            checkHooksConfiguration()
            hookInstallNotice = "Hooks do Antigravity/Gemini configurados em ~/.gemini/config/hooks.json."
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
                self?.hookInstallNotice = nil
            }
        } catch {
            hookInstallNotice = "Erro ao configurar hooks Gemini: \(error.localizedDescription)"
        }
    }

    func installStandaloneHooks() {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let dir = home.appendingPathComponent(".ilha-dinamica", isDirectory: true)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)

            let hookScriptURL = dir.appendingPathComponent("claude-hook.sh")
            let hookScript = #"""
            #!/usr/bin/env bash
            MODE="${1:-event}"
            PORT="${SPYWATER_PORT:-47821}"
            URL="http://127.0.0.1:${PORT}/hook"
            BODY="$(cat)"
            TERM_HDR="${TERM_PROGRAM:-}"

            if [ "$MODE" = "wait" ]; then
                OUT=$(printf '%s' "$BODY" | curl -sS --max-time 86400 --connect-timeout 1 \
                    -X POST -H 'Content-Type: application/json' \
                    -H 'X-Spy-Mode: wait' \
                    -H "X-Spy-PPID: $PPID" \
                    -H "X-Spy-Term: $TERM_HDR" \
                    --data-binary @- "$URL" 2>/dev/null)
                if [ -n "$OUT" ]; then
                    printf '%s\n' "$OUT"
                fi
                exit 0
            fi

            printf '%s' "$BODY" | curl -sS --max-time 2 --connect-timeout 0.5 \
                -X POST -H 'Content-Type: application/json' \
                -H 'X-Spy-Mode: event' \
                -H "X-Spy-PPID: $PPID" \
                -H "X-Spy-Term: $TERM_HDR" \
                --data-binary @- "$URL" >/dev/null 2>&1 || true
            exit 0
            """#
            try hookScript.write(to: hookScriptURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hookScriptURL.path)

            let statuslineURL = dir.appendingPathComponent("statusline-tee.sh")
            let ilhaOrigFile = dir.appendingPathComponent("statusline-original").path
            let spyOrigFile = home.appendingPathComponent(".spywater/statusline-original").path
            let statuslineScript = #"""
            #!/usr/bin/env bash
            PORT="${SPYWATER_PORT:-47821}"
            INPUT="$(cat)"
            printf '%s' "$INPUT" | curl -sS --max-time 1 --connect-timeout 0.3 \
                -X POST -H 'Content-Type: application/json' \
                --data-binary @- "http://127.0.0.1:${PORT}/statusline" >/dev/null 2>&1 || true
            ORIG_CMD=""
            if [ -f "\#(ilhaOrigFile)" ]; then
                ORIG_CMD="$(cat "\#(ilhaOrigFile)")"
            elif [ -f "\#(spyOrigFile)" ]; then
                ORIG_CMD="$(cat "\#(spyOrigFile)")"
            fi
            if [ -n "$ORIG_CMD" ]; then
                printf '%s' "$INPUT" | bash -c "$ORIG_CMD"
                exit $?
            fi
            exit 0
            """#
            try statuslineScript.write(to: statuslineURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: statuslineURL.path)

            let claudeDir = home.appendingPathComponent(".claude", isDirectory: true)
            try fm.createDirectory(at: claudeDir, withIntermediateDirectories: true)
            let settingsURL = claudeDir.appendingPathComponent("settings.json")

            var settingsObj: [String: Any] = [:]
            if let existing = try? Data(contentsOf: settingsURL) {
                let bakURL = claudeDir.appendingPathComponent("settings.json.ilha-bak")
                if !fm.fileExists(atPath: bakURL.path) {
                    try? existing.write(to: bakURL, options: .atomic)
                }
                if let parsed = (try? JSONSerialization.jsonObject(with: existing)) as? [String: Any] {
                    settingsObj = parsed
                }
            }

            let hookPath = hookScriptURL.path
            var hooks = settingsObj["hooks"] as? [String: Any] ?? [:]

            func makeEntry(matcher: String?, mode: String, timeout: Int?) -> [String: Any] {
                var hookDef: [String: Any] = [
                    "type": "command",
                    "command": "\"\(hookPath)\" \(mode)"
                ]
                if let timeout {
                    hookDef["timeout"] = timeout
                } else {
                    hookDef["async"] = true
                }
                var entry: [String: Any] = ["hooks": [hookDef]]
                if let matcher {
                    entry["matcher"] = matcher
                }
                return entry
            }

            let eventSpecs: [(String, String?, String, Int?)] = [
                ("SessionStart", "*", "event", 5),
                ("SessionEnd", nil, "event", nil),
                ("UserPromptSubmit", nil, "event", 5),
                ("Notification", "*", "event", nil),
                ("Stop", nil, "event", 5),
                ("StopFailure", "*", "event", nil),
                ("SubagentStart", "*", "event", nil),
                ("SubagentStop", "*", "event", nil),
                ("PreToolUse", "*", "event", 5),
                ("PreToolUse", "AskUserQuestion", "wait", 86400),
                ("PostToolUse", "*", "event", nil),
                ("PostToolUseFailure", "*", "event", nil),
                ("PermissionDenied", "*", "event", nil),
                ("PermissionRequest", "*", "wait", 86400)
            ]

            for (eventName, matcher, mode, timeout) in eventSpecs {
                var arr = hooks[eventName] as? [[String: Any]] ?? []
                arr.removeAll { entry in
                    let raw = String(decoding: claudeJSONData(entry), as: UTF8.self)
                    return raw.contains("claude-hook.sh")
                }
                arr.append(makeEntry(matcher: matcher, mode: mode, timeout: timeout))
                hooks[eventName] = arr
            }
            settingsObj["hooks"] = hooks

            let existingStatuslineCmd = (settingsObj["statusLine"] as? [String: Any])?["command"] as? String
            let existingStatuslineExe = existingStatuslineCmd.map(Self.extractExecutablePath(from:)) ?? ""
            let needsStatuslineInstall: Bool = {
                guard let cmd = existingStatuslineCmd, !cmd.isEmpty else { return true }
                if !fm.fileExists(atPath: existingStatuslineExe) { return true }
                return !cmd.contains("ilha-dinamica/statusline-tee.sh")
            }()

            if needsStatuslineInstall {
                if let cmd = existingStatuslineCmd,
                   !cmd.isEmpty,
                   !cmd.contains("statusline-tee.sh"),
                   fm.fileExists(atPath: existingStatuslineExe),
                   !fm.fileExists(atPath: ilhaOrigFile) {
                    try? cmd.write(toFile: ilhaOrigFile, atomically: true, encoding: .utf8)
                }
                settingsObj["statusLine"] = [
                    "type": "command",
                    "command": statuslineURL.path
                ]
            }

            let formatted = try JSONSerialization.data(
                withJSONObject: settingsObj,
                options: [.prettyPrinted, .sortedKeys]
            )
            try formatted.write(to: settingsURL, options: .atomic)

            checkHooksConfiguration()
            hookInstallNotice = "Hooks e statusline do Claude configurados!"
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
                self?.hookInstallNotice = nil
            }
        } catch {
            hookInstallNotice = "Erro ao configurar hooks: \(error.localizedDescription)"
        }
    }

    // MARK: - Rate Limits Cache (~/.spywater/rate-limits-cache.json)

    private static var rateLimitsCacheURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".spywater/rate-limits-cache.json")
    }

    private func loadCachedRateLimits() {
        let url = Self.rateLimitsCacheURL
        guard let data = try? Data(contentsOf: url),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else { return }

        let current = Date()
        var fivePct = obj.double("fiveHourPct")
        var fiveReset = obj.double("fiveHourReset").map { Date(timeIntervalSince1970: $0) }
        if let r = fiveReset, r <= current {
            fivePct = nil
            fiveReset = nil
        }

        var sevenPct = obj.double("sevenDayPct")
        var sevenReset = obj.double("sevenDayReset").map { Date(timeIntervalSince1970: $0) }
        if let r = sevenReset, r <= current {
            sevenPct = nil
            sevenReset = nil
        }

        var spendPct = obj.double("spendLimitPct")
        var spendReset = obj.double("spendLimitReset").map { Date(timeIntervalSince1970: $0) }
        var spendUsed = obj.double("spendUsedUSD")
        var spendLim = obj.double("spendLimitUSD")
        if let r = spendReset, r <= current {
            spendPct = nil
            spendReset = nil
            spendUsed = nil
            spendLim = nil
        }

        guard fivePct != nil || sevenPct != nil || spendPct != nil else { return }
        let updated = obj.double("updatedAt").map { Date(timeIntervalSince1970: $0) } ?? current
        rateLimits = ClaudeRateLimits(
            fiveHourPct: fivePct,
            fiveHourReset: fiveReset,
            sevenDayPct: sevenPct,
            sevenDayReset: sevenReset,
            spendLimitPct: spendPct,
            spendLimitReset: spendReset,
            spendUsedUSD: spendUsed,
            spendLimitUSD: spendLim,
            updatedAt: updated
        )
    }

    private func saveCachedRateLimits(_ rl: ClaudeRateLimits) {
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".spywater", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        var obj: [String: Any] = ["updatedAt": rl.updatedAt.timeIntervalSince1970]
        if let v = rl.fiveHourPct { obj["fiveHourPct"] = v }
        if let d = rl.fiveHourReset { obj["fiveHourReset"] = d.timeIntervalSince1970 }
        if let v = rl.sevenDayPct { obj["sevenDayPct"] = v }
        if let d = rl.sevenDayReset { obj["sevenDayReset"] = d.timeIntervalSince1970 }
        if let v = rl.spendLimitPct { obj["spendLimitPct"] = v }
        if let d = rl.spendLimitReset { obj["spendLimitReset"] = d.timeIntervalSince1970 }
        if let v = rl.spendUsedUSD { obj["spendUsedUSD"] = v }
        if let v = rl.spendLimitUSD { obj["spendLimitUSD"] = v }

        let data = claudeJSONData(obj)
        try? data.write(to: Self.rateLimitsCacheURL, options: .atomic)
    }

    // MARK: - Process & String Helpers

    private static func isClaudeProcess(_ pid: Int32) -> Bool {
        var buf = [CChar](repeating: 0, count: 256)
        let len = proc_name(pid, &buf, UInt32(buf.count))
        guard len > 0 else { return false }
        let name = String(cString: buf).lowercased()
        return name.contains("claude") || name.contains("node")
    }

    private static func projectName(from cwd: String) -> String {
        let comp = URL(fileURLWithPath: cwd).lastPathComponent
        return comp.isEmpty ? cwd : comp
    }

    private static func compactSummary(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        let oneLine = text.replacingOccurrences(of: "\n", with: " ")
        return oneLine.count > 100 ? String(oneLine.prefix(100)) + "…" : oneLine
    }

    private static func describeActiveTools(_ tools: [ActiveToolCall]) -> String {
        guard let latest = tools.last else { return "Pensando…" }
        if tools.count == 1 {
            return latest.description
        }
        return "\(latest.description) (+\(tools.count - 1))"
    }

    nonisolated static func describePendingSummary(kind: ClaudePendingKind, toolName: String, input: [String: Any]) -> String {
        switch kind {
        case .question:
            if let firstQ = input.arr("questions")?.first?.nonEmptyStr("question") ?? input.nonEmptyStr("question") {
                return firstQ.count > 90 ? String(firstQ.prefix(90)) + "…" : firstQ
            }
            return "Aguardando sua resposta"
        case .plan:
            return "Plano pronto para aprovação"
        case .permission:
            return describeTool(toolName, input: input)
        }
    }

    nonisolated static func describeTool(_ name: String, input: [String: Any]) -> String {
        switch name {
        case "Bash":
            let cmd = input.str("command") ?? ""
            let firstLine = cmd.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? cmd
            let truncated = firstLine.count > 80 ? String(firstLine.prefix(80)) + "…" : firstLine
            return truncated.isEmpty ? "Bash" : "$ \(truncated)"
        case "run_command":
            let cmd = input.str("CommandLine") ?? ""
            let firstLine = cmd.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? cmd
            let truncated = firstLine.count > 80 ? String(firstLine.prefix(80)) + "…" : firstLine
            return truncated.isEmpty ? "Comando" : "$ \(truncated)"
        case "Edit", "Write", "MultiEdit", "NotebookEdit":
            let filePath = input.str("file_path") ?? input.str("notebook_path") ?? ""
            let base = filePath.isEmpty ? "" : URL(fileURLWithPath: filePath).lastPathComponent
            return base.isEmpty ? "Editando arquivo" : "Editando \(base)"
        case "edit_file", "replace_file_content", "multi_replace_file_content", "write_file", "write_to_file":
            let filePath = input.str("Path") ?? input.str("TargetFile") ?? ""
            let base = filePath.isEmpty ? "" : URL(fileURLWithPath: filePath).lastPathComponent
            return base.isEmpty ? "Editando arquivo" : "Editando \(base)"
        case "Read":
            let filePath = input.str("file_path") ?? ""
            let base = filePath.isEmpty ? "" : URL(fileURLWithPath: filePath).lastPathComponent
            return base.isEmpty ? "Lendo arquivo" : "Lendo \(base)"
        case "read_file", "view_file":
            let filePath = input.str("Path") ?? input.str("AbsolutePath") ?? ""
            let base = filePath.isEmpty ? "" : URL(fileURLWithPath: filePath).lastPathComponent
            return base.isEmpty ? "Lendo arquivo" : "Lendo \(base)"
        case "Grep", "Glob":
            let pat = input.str("pattern") ?? ""
            let trunc = pat.count > 50 ? String(pat.prefix(50)) + "…" : pat
            return trunc.isEmpty ? "Buscando" : "Buscando \(trunc)"
        case "grep_search":
            let pat = input.str("Query") ?? ""
            let trunc = pat.count > 50 ? String(pat.prefix(50)) + "…" : pat
            return trunc.isEmpty ? "Buscando" : "Buscando \(trunc)"
        case "find_by_name":
            let pat = input.str("Pattern") ?? ""
            let trunc = pat.count > 50 ? String(pat.prefix(50)) + "…" : pat
            return trunc.isEmpty ? "Buscando" : "Buscando \(trunc)"
        case "list_dir":
            let dirPath = input.str("DirectoryPath") ?? ""
            let base = dirPath.isEmpty ? "" : URL(fileURLWithPath: dirPath).lastPathComponent
            return base.isEmpty ? "Listando pasta" : "Listando \(base)"
        case "WebFetch", "WebSearch", "search_web", "read_url_content":
            let q = input.str("url") ?? input.str("Url") ?? input.str("query") ?? ""
            let trunc = q.count > 60 ? String(q.prefix(60)) + "…" : q
            return trunc.isEmpty ? "Web" : "Web: \(trunc)"
        case "Agent", "Task":
            let desc = input.str("description") ?? ""
            return desc.isEmpty ? "Subagente" : "Subagente: \(desc)"
        case "invoke_subagent":
            let role = input.str("Role") ?? ""
            return role.isEmpty ? "Subagente" : "Subagente: \(role)"
        case "AskUserQuestion", "ask_question":
            return "Aguardando resposta"
        case "ExitPlanMode":
            return "Plano pronto para aprovação"
        case "ask_permission":
            let action = input.nonEmptyStr("Action") ?? ""
            let target = input.nonEmptyStr("Target") ?? ""
            let combined = [action, target].filter { !$0.isEmpty }.joined(separator: " ")
            return combined.isEmpty ? "Solicitando permissão" : "Permissão: \(combined)"
        default:
            if name.hasPrefix("mcp__") {
                let parts = name.dropFirst(5).split(separator: "__", maxSplits: 1)
                if parts.count == 2 {
                    return "MCP \(parts[0]) › \(parts[1])"
                }
            }
            return name.isEmpty ? "Executando ferramenta" : name
        }
    }
}
