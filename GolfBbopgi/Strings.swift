import Foundation

/// Every visible label in the app, in the currently chosen in-app language (KO / EN).
/// Mirrors the Android res/values/strings.xml + res/values-ko/strings.xml word for word.
struct Strings {
    let lang: Lang

    var isKO: Bool { lang == .KO }

    // App
    var appName: String { isKO ? "골프 뽑기" : "Golf Bbopgi" }
    var tagline: String { isKO ? "4인 색깔 뽑기" : "4-player color draw" }

    // Common
    var langKo: String { "KO" }
    var langEn: String { "EN" }
    var save: String { isKO ? "저장" : "Save" }
    var cancel: String { isKO ? "취소" : "Cancel" }

    // Players
    func playerN(_ n: Int) -> String { isKO ? "플레이어 \(n)" : "Player \(n)" }
    var editNameTitle: String { isKO ? "이름 변경" : "Edit name" }
    var tapToEdit: String { isKO ? "탭하여 이름 변경" : "Tap to rename" }

    // Sticks
    var stickRed: String { isKO ? "빨강" : "RED" }
    var stickGreen: String { isKO ? "초록" : "GREEN" }
    var stickJoker: String { isKO ? "조커" : "JOKER" }

    func stickName(_ stick: Stick) -> String {
        switch stick {
        case .RED: return stickRed
        case .GREEN: return stickGreen
        case .JOKER: return stickJoker
        }
    }

    /// "🔴 빨강" / "🟢 초록" / "★ 조커" — plain label for the leftover stick line.
    func stickPlainLabel(_ stick: Stick) -> String {
        switch stick {
        case .RED: return "🔴 " + stickRed
        case .GREEN: return "🟢 " + stickGreen
        case .JOKER: return "★ " + stickJoker
        }
    }

    // Joker score
    var jokerScoreLabel: String { isKO ? "조커 점수" : "Joker score" }
    var jokerBirdie: String { isKO ? "버디 -1" : "Birdie -1" }
    var jokerPar: String { isKO ? "파 0" : "Par 0" }
    var jokerBogey: String { isKO ? "보기 +1" : "Bogey +1" }
    var jokerDouble: String { isKO ? "더블 +2" : "Double +2" }
    var jokerTriple: String { isKO ? "트리플 +3" : "Triple +3" }
    var jokerQuad: String { isKO ? "쿼드 +4" : "Quad +4" }
    var jokerDoublePar: String { isKO ? "양파 +5" : "Double Par +5" }
    var jokerDoubleParShort: String { isKO ? "양파 +5" : "Max +5" }

    /// Full label for the team readout and history: "버디 -1" … "쿼드 +4", "양파 +5" / "Double Par +5".
    func jokerScoreLabelFor(_ score: Int) -> String {
        switch score {
        case -1: return jokerBirdie
        case 0: return jokerPar
        case 1: return jokerBogey
        case 2: return jokerDouble
        case 3: return jokerTriple
        case 4: return jokerQuad
        default: return jokerDoublePar
        }
    }

    /// Compact label for the selector chips and the player-card Joker pill: +5 is "양파 +5" / "Max +5".
    func jokerScoreChip(_ score: Int) -> String {
        if score >= DOUBLE_PAR_JOKER_SCORE { return jokerDoubleParShort }
        return jokerScoreLabelFor(score)
    }

    /// Suffix after the Joker team in the pairing readout and history: "+1", "0", "-1" … and the named "양파 +5" for +5.
    func jokerSuffix(_ score: Int) -> String {
        if score >= DOUBLE_PAR_JOKER_SCORE { return jokerDoublePar }
        return scoreNum(score)
    }

    // Draw
    var drawPrompt: String { isKO ? "아래 [뽑기 시작] 버튼을 눌러 막대를 뽑아보세요" : "Tap Start Draw to pick your stick" }
    var drawButton: String { isKO ? "뽑기 시작" : "Start Draw" }
    var drawAgain: String { isKO ? "다시 뽑기" : "Draw again" }
    var drawShuffling: String { isKO ? "뽑는 중..." : "Drawing..." }
    var drawPicking: String { isKO ? "고르는 중..." : "Picking..." }
    var quickDraw: String { isKO ? "한번에 뽑기" : "Quick Draw" }
    var autoPickRest: String { isKO ? "나머지 자동 뽑기" : "Auto-pick rest" }
    var resetHide: String { isKO ? "숨기기" : "Reset" }

    // Pick your own stick (v1.0.5)
    func pickPrompt(_ name: String) -> String {
        return isKO ? "\(name) 차례 · 막대를 고르세요" : "\(name)'s turn · Pick a stick"
    }
    var pickDone: String { isKO ? "뽑기 완료" : "Draw complete" }
    func pickProgress(_ n: Int, _ total: Int) -> String {
        return isKO ? "\(n) / \(total) 선택됨" : "\(n) of \(total) picked"
    }
    func pickLeftover(_ label: String) -> String {
        return isKO ? "남은 막대: \(label)" : "Leftover: \(label)"
    }
    var pickTurnHint: String { isKO ? "막대를 고르세요" : "Pick a stick" }
    var pickWait: String { isKO ? "대기" : "Waiting" }

    // History
    var historyTitle: String { isKO ? "최근 뽑기 기록" : "Recent draws" }
    var historyClear: String { isKO ? "지우기" : "Clear" }
    var historyEmpty: String { isKO ? "아직 뽑은 기록이 없습니다." : "No draws yet." }

    /// e.g. "민수 · 지영 (양파 +5)" — names joined by dots, Joker prefixed with ⚫ and its team
    /// suffixed with the Joker score e.g. (+1) or (양파 +5).
    func teamSideText(indices: [Int], sticks: [Stick], names: [String], jokerSuffix: String) -> String {
        let members: String = indices.map { i -> String in
            let n = (i >= 0 && i < names.count) ? names[i] : ""
            let isJoker = (i >= 0 && i < sticks.count && sticks[i] == .JOKER)
            return isJoker ? "⚫ \(n)" : n
        }.joined(separator: " · ")
        return hasJoker(indices, sticks) ? "\(members) (\(jokerSuffix))" : members
    }

    func formatTime(millis: Int64) -> String {
        if millis <= 0 { return "" }
        let date = Date(timeIntervalSince1970: Double(millis) / 1000.0)
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        f.locale = Locale(identifier: isKO ? "ko_KR" : "en_US")
        return f.string(from: date)
    }
}
