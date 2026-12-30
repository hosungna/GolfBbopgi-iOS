import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// 골프 뽑기 (Golf Bbopgi) v1.0.5 — pure one-screen color-draw logic.
// Swift port of the Android GameLogic.kt so the rules match 1:1.
// ─────────────────────────────────────────────────────────────────────────────

let PLAYER_COUNT = 4
let STICK_COUNT = 5 // the whole pool is dealt as 5 mystery sticks (4 picked + 1 leftover)
let HISTORY_MAX = 10
let MIN_JOKER_SCORE = -1
let MAX_JOKER_SCORE = 5 // 양파 +5 (Double Par +5)
let DOUBLE_PAR_JOKER_SCORE = MAX_JOKER_SCORE
let DEFAULT_JOKER_SCORE = 1 // 보기 +1

enum Lang: String, Codable {
    case KO
    case EN
}

enum Stick: String, Codable {
    case RED
    case GREEN
    case JOKER
}

/// The exact 5-stick pool that is shuffled for every draw.
let STICK_POOL: [Stick] = [.RED, .RED, .GREEN, .GREEN, .JOKER]

/// Joker score chips: Birdie -1, Par 0, Bogey +1 (default), Double +2, Triple +3, Quad +4, 양파 +5.
let JOKER_SCORE_OPTIONS: [Int] = [-1, 0, 1, 2, 3, 4, 5]

struct AppSettings: Codable, Equatable {
    var names: [String] = ["", "", "", ""] // blank → localized "Player N" default
    var jokerScore: Int = DEFAULT_JOKER_SCORE
    var lang: Lang = .KO
}

struct DrawRecord: Codable, Equatable {
    var sticks: [Stick]
    var names: [String]
    var jokerScore: Int
    var timeMillis: Int64
}

// ── Interactive "pick your own stick" (v1.0.5) ──────────────────────────────

/// One interactive draw in progress: the 5 shuffled mystery sticks in slot order plus the
/// slot each player tapped so far — `picks[p]` is the slot player p took (players 0..3 pick
/// in turn). Nobody can take a slot twice and the last free slot is the leftover stick.
struct PickSession: Equatable {
    let deck: [Stick]
    var picks: [Int] = []

    /// The player whose turn it is (0..3), or PLAYER_COUNT once everyone has picked.
    var turn: Int { picks.count }

    var isComplete: Bool { picks.count >= PLAYER_COUNT }

    /// Slots that are still face-down and pickable, in slot order.
    var remainingSlots: [Int] { deck.indices.filter { !picks.contains($0) } }

    /// The single stick nobody picked — only once all 4 players have picked.
    var leftover: Stick? {
        if !isComplete { return nil }
        let remaining = remainingSlots
        guard remaining.count == 1 else { return nil }
        let slot = remaining[0]
        return deck.indices.contains(slot) ? deck[slot] : nil
    }

    func isTaken(_ slot: Int) -> Bool { picks.contains(slot) }

    /// The slot player [player] picked, or nil if that player has not picked yet.
    func slotOf(_ player: Int) -> Int? {
        if player >= 0 && player < picks.count { return picks[player] }
        return nil
    }

    /// The stick player [player] picked, or nil if that player has not picked yet.
    func stickOf(_ player: Int) -> Stick? {
        guard let slot = slotOf(player), deck.indices.contains(slot) else { return nil }
        return deck[slot]
    }
}

// ── Draw ─────────────────────────────────────────────────────────────────────

/// The 5-stick deck in slot order (slots 0..4), shuffled from the exact pool [R, R, G, G, J].
func shuffledDeck() -> [Stick] {
    return STICK_POOL.shuffled()
}

/// True when [deck] is exactly the 5-stick pool in some order (2 Red, 2 Green, 1 Joker).
func isValidDeck(_ deck: [Stick]) -> Bool {
    return deck.count == STICK_COUNT
        && deck.filter { $0 == .RED }.count == 2
        && deck.filter { $0 == .GREEN }.count == 2
        && deck.filter { $0 == .JOKER }.count == 1
}

/// Applies one player's tap on [slot]. Returns the same session untouched when the pick is
/// invalid (slot out of range, already taken, or the draw is already complete).
func pickSlot(_ session: PickSession, _ slot: Int) -> PickSession {
    if session.isComplete || slot < 0 || slot >= session.deck.count || session.isTaken(slot) {
        return session
    }
    var next = session
    next.picks.append(slot)
    return next
}

/// Auto-pick ("나머지 자동 뽑기" / Quick Draw): each player still waiting takes the lowest
/// free slot in turn order. The last free slot stays as the leftover stick.
func autoPickRemaining(_ session: PickSession) -> PickSession {
    var s = session
    while !s.isComplete {
        guard let slot = s.remainingSlots.first else { break }
        s = pickSlot(s, slot)
    }
    return s
}

/// The 4 sticks per player (0..3) once everyone has picked; nil while picking is still in progress.
func sticksFromSession(_ session: PickSession) -> [Stick]? {
    if !session.isComplete { return nil }
    return session.picks.map { session.deck[$0] }
}

/// The single stick left out of a 4-stick draw, derived from the pool minus [sticks] (nil if invalid).
func leftoverForSticks(_ sticks: [Stick]) -> Stick? {
    var left = STICK_POOL
    for s in sticks {
        if let idx = left.firstIndex(of: s) {
            left.remove(at: idx)
        } else {
            return nil
        }
    }
    return left.count == 1 ? left[0] : nil
}

// ── Team pairing ─────────────────────────────────────────────────────────────

/// Team rule (always 2 vs 2):
///  - 2 Red + 2 Green            → Red team vs Green team
///  - 2 Red + 1 Green + Joker    → Red team vs (Green + Joker) team
///  - 1 Red + 2 Green + Joker    → (Red + Joker) team vs Green team
func redTeamIndices(_ sticks: [Stick]) -> [Int] {
    let reds = (0..<PLAYER_COUNT).filter { sticks.count > $0 && sticks[$0] == .RED }
    if reds.count == 2 { return reds }
    guard let joker = (0..<PLAYER_COUNT).first(where: { sticks.count > $0 && sticks[$0] == .JOKER }) else {
        return reds
    }
    return (reds + [joker]).sorted()
}

func greenTeamIndices(_ sticks: [Stick]) -> [Int] {
    let red = redTeamIndices(sticks)
    return (0..<PLAYER_COUNT).filter { !red.contains($0) }
}

func jokerIndexOf(_ sticks: [Stick]) -> Int {
    return (0..<PLAYER_COUNT).first(where: { sticks.count > $0 && sticks[$0] == .JOKER }) ?? -1
}

func hasJoker(_ indices: [Int], _ sticks: [Stick]) -> Bool {
    return indices.contains { $0 >= 0 && $0 < sticks.count && sticks[$0] == .JOKER }
}

// ── Formatting ───────────────────────────────────────────────────────────────

/// "+1", "0", "-1", "+2" … "+5"
func scoreNum(_ score: Int) -> String {
    return score > 0 ? "+\(score)" : "\(score)"
}

func sticksToCode(_ sticks: [Stick]) -> String {
    return sticks.map { s -> String in
        switch s {
        case .RED: return "R"
        case .GREEN: return "G"
        case .JOKER: return "J"
        }
    }.joined()
}

/// Parses a 4-letter code ("RGGR"); returns nil when the length or pool bounds are invalid.
func sticksFromCode(_ code: String) -> [Stick]? {
    if code.count != PLAYER_COUNT { return nil }
    var out: [Stick] = []
    for ch in code {
        switch ch {
        case "R": out.append(.RED)
        case "G": out.append(.GREEN)
        case "J": out.append(.JOKER)
        default: return nil
        }
    }
    let valid = out.filter { $0 == .RED }.count <= 2
        && out.filter { $0 == .GREEN }.count <= 2
        && out.filter { $0 == .JOKER }.count <= 1
    return valid ? out : nil
}

/// Compact persistence code for an in-progress session: "RGGRJ" or "RGGRJ:2,0,4" (deck + picked slots).
func sessionToCode(_ session: PickSession) -> String {
    let deckCode = sticksToCode(session.deck)
    if session.picks.isEmpty { return deckCode }
    return deckCode + ":" + session.picks.map { String($0) }.joined(separator: ",")
}

/// Parses [sessionToCode]'s output back; returns nil for anything that is not a valid deck + picks.
func sessionFromCode(_ code: String) -> PickSession? {
    if code.isEmpty { return nil }
    let parts = code.split(separator: ":", maxSplits: 1).map { String($0) }
    let deckStr = parts[0]
    if deckStr.count != STICK_COUNT { return nil }
    var deck: [Stick] = []
    for ch in deckStr {
        switch ch {
        case "R": deck.append(.RED)
        case "G": deck.append(.GREEN)
        case "J": deck.append(.JOKER)
        default: return nil
        }
    }
    if !isValidDeck(deck) { return nil }
    var picks: [Int] = []
    if parts.count == 2 && !parts[1].isEmpty {
        for part in parts[1].split(separator: ",") {
            guard let slot = Int(part) else { return nil }
            if slot < 0 || slot >= deck.count || picks.contains(slot) || picks.count >= PLAYER_COUNT {
                return nil
            }
            picks.append(slot)
        }
    }
    return PickSession(deck: deck, picks: picks)
}

// ── History helpers (newest first, capped at HISTORY_MAX) ────────────────────

func addHistory(_ history: [DrawRecord], _ record: DrawRecord) -> [DrawRecord] {
    return Array(([record] + history).prefix(HISTORY_MAX))
}

// ── Persistence (UserDefaults + Codable, zero extra dependencies) ────────────

enum GameStore {
    private static let keySettings = "golfbbopgi_settings_v2"
    private static let keyCurrent = "golfbbopgi_current_v1"
    private static let keyHistory = "golfbbopgi_history_v1"
    private static let keySession = "golfbbopgi_session_v1"

    private static func normalize(_ s: AppSettings) -> AppSettings {
        var names = s.names
        while names.count < PLAYER_COUNT { names.append("") }
        let trimmed: [String] = Array(names.prefix(PLAYER_COUNT)).map { String($0.prefix(12)) }
        let score = min(max(s.jokerScore, MIN_JOKER_SCORE), MAX_JOKER_SCORE)
        return AppSettings(names: trimmed, jokerScore: score, lang: s.lang)
    }

    static func loadSettings() -> AppSettings {
        guard let data = UserDefaults.standard.data(forKey: keySettings),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return normalize(decoded)
    }

    static func saveSettings(_ s: AppSettings) {
        if let data = try? JSONEncoder().encode(normalize(s)) {
            UserDefaults.standard.set(data, forKey: keySettings)
        }
    }

    static func loadCurrentSticks() -> [Stick]? {
        guard let code = UserDefaults.standard.string(forKey: keyCurrent) else { return nil }
        return sticksFromCode(code)
    }

    static func saveCurrentSticks(_ sticks: [Stick]?) {
        if let s = sticks {
            UserDefaults.standard.set(sticksToCode(s), forKey: keyCurrent)
        } else {
            UserDefaults.standard.removeObject(forKey: keyCurrent)
        }
    }

    static func loadHistory() -> [DrawRecord] {
        guard let data = UserDefaults.standard.data(forKey: keyHistory),
              let list = try? JSONDecoder().decode([DrawRecord].self, from: data) else {
            return []
        }
        return Array(list.prefix(HISTORY_MAX))
    }

    static func saveHistory(_ history: [DrawRecord]) {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: keyHistory)
        }
    }

    static func loadSession() -> PickSession? {
        guard let code = UserDefaults.standard.string(forKey: keySession) else { return nil }
        return sessionFromCode(code)
    }

    static func saveSession(_ session: PickSession?) {
        if let s = session {
            UserDefaults.standard.set(sessionToCode(s), forKey: keySession)
        } else {
            UserDefaults.standard.removeObject(forKey: keySession)
        }
    }
}
