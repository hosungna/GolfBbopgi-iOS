import SwiftUI
import UIKit

// Height of the 2×2 player-card grid (2 × 82pt cards + 9pt gap) — the cup stage matches it.
private let STAGE_HEIGHT: CGFloat = 173

// MARK: - Model

final class GolfGameModel: ObservableObject {
    @Published var settings: AppSettings {
        didSet { GameStore.saveSettings(settings) }
    }
    @Published var sticks: [Stick]? {
        didSet { GameStore.saveCurrentSticks(sticks) }
    }
    @Published var history: [DrawRecord] {
        didSet { GameStore.saveHistory(history) }
    }
    @Published var session: PickSession? {
        didSet { GameStore.saveSession(session) }
    }

    init() {
        settings = GameStore.loadSettings()
        sticks = GameStore.loadCurrentSticks()
        history = GameStore.loadHistory()
        session = GameStore.loadSession()
    }

    var strings: Strings { Strings(lang: settings.lang) }

    func playerNames() -> [String] {
        let s = strings
        return (0..<PLAYER_COUNT).map { i -> String in
            let raw: String = settings.names.indices.contains(i) ? settings.names[i] : ""
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? s.playerN(i + 1) : trimmed
        }
    }

    func setLang(_ lang: Lang) {
        if settings.lang != lang { settings.lang = lang }
    }

    func setJokerScore(_ score: Int) {
        if settings.jokerScore != score { settings.jokerScore = score }
    }

    func setName(_ idx: Int, _ name: String) {
        var list = settings.names
        while list.count < PLAYER_COUNT { list.append("") }
        if idx >= 0 && idx < PLAYER_COUNT {
            list[idx] = name
            settings.names = list
        }
    }

    func recordDraw(_ finalSticks: [Stick], names: [String]) {
        let rec = DrawRecord(
            sticks: finalSticks,
            names: names,
            jokerScore: settings.jokerScore,
            timeMillis: Int64(Date().timeIntervalSince1970 * 1000)
        )
        history = addHistory(history, rec)
        sticks = finalSticks
    }

    func clearHistory() {
        history = []
    }
}

enum Haptics {
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let g = UIImpactFeedbackGenerator(style: style)
        g.prepare()
        g.impactOccurred()
    }

    static func tick() {
        let g = UISelectionFeedbackGenerator()
        g.prepare()
        g.selectionChanged()
    }
}

// MARK: - Phases

enum DrawPhase: Int {
    case idle = 0
    case shaking = 1
    case picking = 2
    case complete = 3
}

enum StageMode: Int {
    case cup = 0
    case pick = 1
    case grid = 2
}

// MARK: - Root view

struct ContentView: View {
    @StateObject private var model = GolfGameModel()
    @StateObject private var ads = AdsManager()

    @State private var shaking = false
    @State private var quickAfterShake = false
    @State private var drawToken = 0
    @State private var revealKey = 0
    @State private var revealingSlot: Int? = nil
    @State private var showHistory = false
    @State private var editIndex: Int? = nil
    @State private var editText = ""
    @State private var editPresented = false

    private var strings: Strings { model.strings }
    private var names: [String] { model.playerNames() }

    private var picking: Bool {
        if shaking { return false }
        guard let s = model.session else { return false }
        return !s.isComplete
    }

    private var phase: DrawPhase {
        if shaking { return .shaking }
        if picking { return .picking }
        if model.sticks != nil { return .complete }
        return .idle
    }

    private var stageMode: StageMode {
        switch phase {
        case .shaking: return .cup
        case .picking: return .pick
        default: return .grid
        }
    }

    private var editPlaceholder: String {
        if let idx = editIndex { return strings.playerN(idx + 1) }
        return ""
    }

    var body: some View {
        ZStack {
            Palette.paperBg.ignoresSafeArea()
            VStack(spacing: 0) {
                TopBarView(strings: strings, onLang: { lang in model.setLang(lang) }, onHistory: { showHistory = true })
                ScrollView {
                    VStack(spacing: 9) {
                        stageView
                        if picking, let session = model.session {
                            PlayerGridView(
                                sticks: (0..<PLAYER_COUNT).map { p in session.stickOf(p) },
                                names: names,
                                jokerScore: model.settings.jokerScore,
                                strings: strings,
                                popSignal: 0,
                                editEnabled: false,
                                highlightPlayer: session.turn,
                                waiting: true,
                                onEdit: { _ in }
                            )
                        }
                        PairingCardView(
                            phase: phase,
                            sticks: model.sticks,
                            session: model.session,
                            names: names,
                            jokerScore: model.settings.jokerScore,
                            strings: strings
                        )
                        JokerScoreCardView(
                            selected: model.settings.jokerScore,
                            strings: strings,
                            onSelect: { score in model.setJokerScore(score) }
                        )
                        drawButton
                        if phase != .shaking {
                            secondaryButton
                        }
                        if model.sticks != nil || model.session != nil {
                            resetButton
                        }
                        Spacer().frame(height: 2)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                BannerAdContainer(adUnitID: AdsManager.bannerUnitID, background: Palette.paperBg)
                    .background(Palette.paperBg.ignoresSafeArea(edges: .bottom))
            }
            if showHistory {
                ZStack(alignment: .bottom) {
                    Color.black.opacity(0.35)
                        .ignoresSafeArea()
                        .onTapGesture { showHistory = false }
                    HistorySheetView(
                        history: model.history,
                        strings: strings,
                        onClear: { model.clearHistory() },
                        onDismiss: { showHistory = false }
                    )
                }
            }
        }
        .alert(strings.editNameTitle, isPresented: $editPresented) {
            TextField(editPlaceholder, text: $editText)
            Button(strings.save) { saveEdit() }
            Button(strings.cancel, role: .cancel) { editIndex = nil }
        }
        .onChange(of: editText) { newValue in
            if newValue.count > 12 { editText = String(newValue.prefix(12)) }
        }
        .onAppear { ads.start() }
    }

    // MARK: Stage

    @ViewBuilder private var stageView: some View {
        ZStack {
            switch stageMode {
            case .cup:
                DrawCupStageView(drawToken: drawToken, onEnd: { onShakeEnd() })
                    .transition(.opacity)
            case .pick:
                if let session = model.session {
                    PickRowStageView(
                        session: session,
                        names: names,
                        strings: strings,
                        revealingSlot: revealingSlot,
                        onPick: { slot in pickStick(slot) }
                    )
                    .transition(.opacity)
                }
            case .grid:
                PlayerGridView(
                    sticks: model.sticks?.map { Optional($0) },
                    names: names,
                    jokerScore: model.settings.jokerScore,
                    strings: strings,
                    popSignal: picking ? 0 : revealKey,
                    editEnabled: phase == .idle || phase == .complete,
                    highlightPlayer: nil,
                    waiting: false,
                    onEdit: { idx in startEdit(idx) }
                )
                .transition(.opacity)
            }
        }
        .frame(height: STAGE_HEIGHT)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: stageMode)
    }

    // MARK: Buttons

    private var drawEnabled: Bool {
        return phase == .idle || phase == .complete
    }

    private var drawTitle: String {
        switch phase {
        case .shaking: return strings.drawShuffling
        case .picking: return strings.drawPicking
        case .idle: return strings.drawButton
        case .complete: return strings.drawAgain
        }
    }

    private var drawButton: some View {
        Button(action: { startDraw(quick: false) }) {
            Text(drawTitle)
                .font(.system(size: 24, weight: .heavy))
                .tracking(1)
                .foregroundColor(drawEnabled ? Palette.gold : Palette.gold.opacity(0.85))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 72)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(drawEnabled ? Palette.emerald : Palette.emeraldLight)
                        .shadow(color: Color.black.opacity(drawEnabled ? 0.18 : 0), radius: 4, x: 0, y: 2)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Palette.gold, lineWidth: 2.5)
                )
        }
        .buttonStyle(.plain)
        .disabled(!drawEnabled)
    }

    private var secondaryButton: some View {
        Button(action: {
            if phase == .picking {
                autoPickRest()
            } else {
                startDraw(quick: true)
            }
        }) {
            Text(phase == .picking ? strings.autoPickRest : strings.quickDraw)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Palette.emerald)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var resetButton: some View {
        Button(action: { resetAll() }) {
            Text(strings.resetHide)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Palette.emerald.opacity(shaking ? 0.4 : 1.0))
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Palette.emerald.opacity(shaking ? 0.35 : 0.75), lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
        .disabled(shaking)
    }

    // MARK: Actions

    private func startEdit(_ idx: Int) {
        editIndex = idx
        editText = model.settings.names.indices.contains(idx) ? model.settings.names[idx] : ""
        editPresented = true
    }

    private func saveEdit() {
        if let idx = editIndex {
            let trimmed = editText.trimmingCharacters(in: .whitespacesAndNewlines)
            model.setName(idx, String(trimmed.prefix(12)))
        }
        editIndex = nil
    }

    private func startDraw(quick: Bool) {
        if shaking { return }
        let fresh = PickSession(deck: shuffledDeck(), picks: [])
        model.session = fresh
        revealingSlot = nil
        quickAfterShake = quick
        Haptics.impact(.medium)
        if UIAccessibility.isReduceMotionEnabled {
            // System "Reduce Motion" is on: skip the cup shake — pick right away, or deal all.
            if quick { completeSession(autoPickRemaining(fresh)) }
        } else {
            drawToken += 1
            shaking = true
        }
    }

    private func onShakeEnd() {
        shaking = false
        guard let s = model.session else { return }
        if quickAfterShake {
            completeSession(autoPickRemaining(s))
        }
    }

    private func completeSession(_ final: PickSession) {
        guard let finalSticks = sticksFromSession(final) else { return }
        model.recordDraw(finalSticks, names: names)
        revealKey += 1
        shaking = false
        quickAfterShake = false
        revealingSlot = nil
        Haptics.impact(.heavy)
    }

    private func pickStick(_ slot: Int) {
        guard let s = model.session else { return }
        if shaking || s.isComplete || s.isTaken(slot) || slot < 0 || slot >= s.deck.count { return }
        let next = pickSlot(s, slot)
        model.session = next
        revealingSlot = slot
        Haptics.tick()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            if revealingSlot == slot {
                revealingSlot = nil
            }
        }
        if next.isComplete {
            completeSession(next)
        }
    }

    private func autoPickRest() {
        guard let s = model.session else { return }
        if shaking || s.isComplete { return }
        completeSession(autoPickRemaining(s))
    }

    private func resetAll() {
        if shaking { return }
        Haptics.tick()
        revealingSlot = nil
        model.session = nil
        model.sticks = nil
    }
}

// MARK: - Top bar

struct TopBarView: View {
    let strings: Strings
    let onLang: (Lang) -> Void
    let onHistory: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(strings.appName)
                    .font(.system(size: 21, weight: .heavy))
                    .foregroundColor(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(strings.tagline)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Palette.gold)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: { onHistory() }) {
                Image(systemName: "list.bullet")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Palette.gold)
                    .frame(width: 38, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.12))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(strings.historyTitle)

            Spacer().frame(width: 4)

            LangToggleView(lang: strings.lang, onLang: onLang)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Palette.emerald.ignoresSafeArea(edges: .top))
    }
}

struct LangToggleView: View {
    let lang: Lang
    let onLang: (Lang) -> Void

    var body: some View {
        HStack(spacing: 0) {
            segment(.KO, label: "KO")
            segment(.EN, label: "EN")
        }
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Palette.gold.opacity(0.9), lineWidth: 1)
        )
    }

    private func segment(_ option: Lang, label: String) -> some View {
        let selected = (lang == option)
        return Button(action: {
            if !selected { onLang(option) }
        }) {
            Text(label)
                .font(.system(size: 11, weight: .heavy))
                .foregroundColor(selected ? Palette.onGold : Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(selected ? Palette.gold : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Pick your own stick (5 fanned mystery sticks)

struct PickRowStageView: View {
    let session: PickSession
    let names: [String]
    let strings: Strings
    let revealingSlot: Int?
    let onPick: (Int) -> Void

    private var prompt: String {
        if session.isComplete { return strings.pickDone }
        let name = (session.turn >= 0 && session.turn < names.count) ? names[session.turn] : ""
        return strings.pickPrompt(name)
    }

    private func initialOf(_ idx: Int?) -> String {
        guard let i = idx, i >= 0, i < names.count else { return "" }
        return String(names[i].prefix(1))
    }

    var body: some View {
        VStack(spacing: 3) {
            Text(prompt)
                .font(.system(size: 14.5, weight: .heavy))
                .foregroundColor(Palette.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .center)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<STICK_COUNT, id: \.self) { slot in
                    stickSlotView(slot)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(colors: [Palette.emerald, Palette.emeraldDeep], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Palette.gold, lineWidth: 2)
        )
    }

    @ViewBuilder private func stickSlotView(_ slot: Int) -> some View {
        let center = CGFloat(STICK_COUNT - 1) / 2.0
        let rot = (CGFloat(slot) - center) * 3.5
        let owner = session.picks.firstIndex(of: slot)
        let taken = (owner != nil)
        let isRevealing = taken && revealingSlot == slot
        ZStack(alignment: .bottom) {
            if isRevealing && slot < session.deck.count {
                RevealedStickView(stick: session.deck[slot], number: slot + 1, strings: strings)
            } else if taken {
                MysteryStickBackView(number: slot + 1, ownerInitial: initialOf(owner), dim: true)
            } else if session.isComplete {
                MysteryStickBackView(number: slot + 1, ownerInitial: nil, dim: true)
            } else {
                MysteryStickBackView(number: slot + 1, ownerInitial: nil, dim: false)
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .onTapGesture { onPick(slot) }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 112, alignment: .bottom)
        .rotationEffect(.degrees(Double(rot)), anchor: UnitPoint(x: 0.5, y: 0.92))
    }
}

/// Face-down wooden mystery stick: gold-rimmed back with its slot number (1..5) and a big gold ?.
struct MysteryStickBackView: View {
    let number: Int
    let ownerInitial: String?
    let dim: Bool

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(Palette.gold)
                    .frame(width: 19, height: 19)
                Text("\(number)")
                    .font(.system(size: 10.5, weight: .heavy))
                    .foregroundColor(Palette.onGold)
            }
            if ownerInitial == nil {
                Text("?")
                    .font(.system(size: 23, weight: .heavy))
                    .foregroundColor(Palette.gold)
            } else {
                ZStack {
                    Circle()
                        .stroke(Palette.gold, lineWidth: 1.5)
                        .frame(width: 23, height: 23)
                    Text(ownerInitial ?? "")
                        .font(.system(size: 11.5, weight: .heavy))
                        .foregroundColor(Color.white)
                }
                Text("✓")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(Palette.gold)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [Palette.woodLight, Palette.woodMid, Palette.woodDark], startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Palette.gold, lineWidth: 2)
        )
        .opacity(dim ? 0.42 : 1.0)
    }
}

/// The brief spring reveal: the picked stick turns over in its color (Red / Green / Black Joker ★).
struct RevealedStickView: View {
    let stick: Stick
    let number: Int
    let strings: Strings

    @State private var revealScale: CGFloat = 0.72

    private var bg: Color {
        switch stick {
        case .RED: return Palette.redStick
        case .GREEN: return Palette.greenStick
        case .JOKER: return Palette.jokerDark
        }
    }

    private var fg: Color {
        return stick == .JOKER ? Palette.gold : Color.white
    }

    private var glyph: String {
        switch stick {
        case .RED: return "🔴"
        case .GREEN: return "🟢"
        case .JOKER: return "★"
        }
    }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(Palette.gold)
                    .frame(width: 19, height: 19)
                Text("\(number)")
                    .font(.system(size: 10.5, weight: .heavy))
                    .foregroundColor(Palette.onGold)
            }
            Text(glyph)
                .font(.system(size: 22, weight: .heavy))
                .foregroundColor(fg)
                .lineLimit(1)
            Text(strings.stickName(stick))
                .font(.system(size: 10.5, weight: .heavy))
                .foregroundColor(fg)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(bg))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.gold, lineWidth: 2.5))
        .scaleEffect(revealScale)
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                revealScale = 1.0
            }
        }
    }
}

// MARK: - 2×2 player card grid

struct PlayerGridView: View {
    let sticks: [Stick?]?
    let names: [String]
    let jokerScore: Int
    let strings: Strings
    let popSignal: Int
    let editEnabled: Bool
    let highlightPlayer: Int?
    let waiting: Bool
    let onEdit: (Int) -> Void

    private func stickFor(_ p: Int) -> Stick? {
        guard let list = sticks, p >= 0, p < list.count else { return nil }
        return list[p]
    }

    var body: some View {
        VStack(spacing: 9) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(0..<2, id: \.self) { col in
                        let p = row * 2 + col
                        PlayerCardView(
                            name: (p >= 0 && p < names.count) ? names[p] : "",
                            stick: stickFor(p),
                            jokerScore: jokerScore,
                            popSignal: popSignal,
                            editEnabled: editEnabled,
                            highlighted: highlightPlayer == p,
                            waiting: waiting,
                            strings: strings,
                            onEdit: { onEdit(p) }
                        )
                    }
                }
            }
        }
    }
}

struct PlayerCardView: View {
    let name: String
    let stick: Stick?
    let jokerScore: Int
    let popSignal: Int
    let editEnabled: Bool
    let highlighted: Bool
    let waiting: Bool
    let strings: Strings
    let onEdit: () -> Void

    @State private var popScale: CGFloat = 1.0

    private var bg: Color {
        if let s = stick {
            switch s {
            case .RED: return Palette.redStick
            case .GREEN: return Palette.greenStick
            case .JOKER: return Palette.jokerDark
            }
        }
        return highlighted ? Palette.highlightBg : Palette.cardWhite
    }

    private var borderColor: Color {
        if let s = stick {
            switch s {
            case .RED: return Palette.redStick
            case .GREEN: return Palette.greenStick
            case .JOKER: return Palette.gold
            }
        }
        return highlighted ? Palette.gold : Palette.borderSoft
    }

    private var fg: Color {
        return stick == nil ? Palette.ink : Color.white
    }

    private var borderWidth: CGFloat {
        if stick == .JOKER || highlighted { return 2.5 }
        return 1.5
    }

    private var hintText: String {
        if highlighted { return strings.pickTurnHint }
        if waiting { return strings.pickWait }
        return strings.tapToEdit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text(name)
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundColor(fg)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "pencil")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(fg.opacity(0.7))
            }
            if let st = stick {
                HStack(spacing: 4) {
                    StickBadgeView(stick: st, strings: strings)
                    if st == .JOKER {
                        JokerScorePillView(text: strings.jokerScoreChip(jokerScore))
                    }
                }
            } else {
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .stroke(highlighted ? Palette.gold : Palette.borderSoft, lineWidth: 1.5)
                            .frame(width: 20, height: 20)
                        Text("?")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(highlighted ? Palette.emerald : Palette.muted)
                    }
                    Text(hintText)
                        .font(.system(size: 10.5, weight: highlighted ? Font.Weight.bold : Font.Weight.regular))
                        .foregroundColor(highlighted ? Palette.emerald : Palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(bg)
                .shadow(color: Color.black.opacity((stick == nil && !highlighted) ? 0.06 : 0.12), radius: 2, x: 0, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(borderColor, lineWidth: borderWidth)
        )
        .scaleEffect(popScale)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture {
            if editEnabled { onEdit() }
        }
        .onAppear {
            if popSignal > 0 { pop() }
        }
        .onChange(of: popSignal) { newValue in
            if newValue > 0 { pop() }
        }
    }

    private func pop() {
        popScale = 0.84
        withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) {
            popScale = 1.0
        }
    }
}

struct StickBadgeView: View {
    let stick: Stick
    let strings: Strings

    private var label: String {
        switch stick {
        case .RED: return "🔴 " + strings.stickRed
        case .GREEN: return "🟢 " + strings.stickGreen
        case .JOKER: return "⭐ " + strings.stickJoker
        }
    }

    private var bg: Color {
        return stick == .JOKER ? Palette.gold : Color.white.opacity(0.18)
    }

    private var border: Color {
        return stick == .JOKER ? Palette.gold : Color.white.opacity(0.55)
    }

    private var fg: Color {
        return stick == .JOKER ? Palette.onGold : Color.white
    }

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .heavy))
            .foregroundColor(fg)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(bg))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(border, lineWidth: 1))
    }
}

struct JokerScorePillView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .heavy))
            .foregroundColor(Palette.gold)
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.pillDark))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Palette.gold, lineWidth: 1.2))
    }
}

// MARK: - Team pairing readout

struct PairingCardView: View {
    let phase: DrawPhase
    let sticks: [Stick]?
    let session: PickSession?
    let names: [String]
    let jokerScore: Int
    let strings: Strings

    private var hasResult: Bool {
        return phase == .complete && sticks != nil
    }

    var body: some View {
        content
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Palette.cardWhite)
                    .shadow(color: Color.black.opacity(hasResult ? 0.10 : 0.05), radius: 2, x: 0, y: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(hasResult ? Palette.gold : Palette.borderSoft, lineWidth: 1.5)
            )
    }

    @ViewBuilder private var content: some View {
        if phase == .shaking {
            Text(strings.drawShuffling)
                .font(.system(size: 16, weight: .heavy))
                .foregroundColor(Palette.emerald)
        } else if phase == .picking {
            Text(strings.pickProgress(session?.picks.count ?? 0, PLAYER_COUNT))
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(Palette.emerald)
        } else if let st = sticks, st.count >= PLAYER_COUNT {
            VStack(spacing: 2) {
                teamLine(st)
                    .font(.system(size: 15, weight: .heavy))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let leftover = leftoverForSticks(st) {
                    Text(strings.pickLeftover(strings.stickPlainLabel(leftover)))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Palette.muted)
                        .multilineTextAlignment(.center)
                }
            }
        } else {
            HStack(spacing: 8) {
                DrawCupView()
                    .frame(width: 58, height: 62)
                Text(strings.drawPrompt)
                    .font(.system(size: 13))
                    .foregroundColor(Palette.muted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }

    private func teamLine(_ st: [Stick]) -> Text {
        let suffix = strings.jokerSuffix(jokerScore)
        let redText = strings.teamSideText(indices: redTeamIndices(st), sticks: st, names: names, jokerSuffix: suffix)
        let greenText = strings.teamSideText(indices: greenTeamIndices(st), sticks: st, names: names, jokerSuffix: suffix)
        return Text("🔴 " + redText)
            .foregroundColor(Palette.redStick)
            + Text("   VS   ")
            .foregroundColor(Palette.muted)
            + Text("🟢 " + greenText)
            .foregroundColor(Palette.greenStick)
    }
}

// MARK: - Joker score selector (7 chips in 2 rows)

struct JokerScoreCardView: View {
    let selected: Int
    let strings: Strings
    let onSelect: (Int) -> Void

    private var firstRow: [Int] { Array(JOKER_SCORE_OPTIONS.prefix(4)) }
    private var secondRow: [Int] { Array(JOKER_SCORE_OPTIONS.dropFirst(4)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(strings.jokerScoreLabel)
                .font(.system(size: 13, weight: .heavy))
                .foregroundColor(Palette.emerald)
            HStack(spacing: 6) {
                ForEach(firstRow, id: \.self) { score in
                    chip(score)
                }
            }
            HStack(spacing: 6) {
                ForEach(secondRow, id: \.self) { score in
                    chip(score)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Palette.cardWhite)
                .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Palette.borderSoft, lineWidth: 1)
        )
    }

    private func chip(_ score: Int) -> some View {
        let isSelected = (score == selected)
        return Button(action: { onSelect(score) }) {
            Text(strings.jokerScoreChip(score))
                .font(.system(size: 11.5, weight: isSelected ? Font.Weight.heavy : Font.Weight.semibold))
                .foregroundColor(isSelected ? Color.white : Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(isSelected ? Palette.emerald : Palette.paperBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(isSelected ? Palette.gold : Palette.borderSoft, lineWidth: isSelected ? 1.5 : 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - History sheet (last 10 draws + clear)

struct HistorySheetView: View {
    let history: [DrawRecord]
    let strings: Strings
    let onClear: () -> Void
    let onDismiss: () -> Void

    private var rows: [DrawRecord] { Array(history.prefix(HISTORY_MAX)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(strings.historyTitle)
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundColor(Palette.emerald)
                Spacer()
                if !history.isEmpty {
                    Button(action: { onClear() }) {
                        Text(strings.historyClear)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Palette.redStick)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if history.isEmpty {
                Text(strings.historyEmpty)
                    .font(.system(size: 13))
                    .foregroundColor(Palette.muted)
                    .padding(.vertical, 22)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<rows.count, id: \.self) { i in
                            if i > 0 {
                                Rectangle()
                                    .fill(Palette.borderSoft.opacity(0.6))
                                    .frame(height: 1)
                            }
                            HistoryRowView(record: rows[i], strings: strings)
                        }
                    }
                }
                .frame(maxHeight: 460)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.cardWhite)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct HistoryRowView: View {
    let record: DrawRecord
    let strings: Strings

    var body: some View {
        let suffix = strings.jokerSuffix(record.jokerScore)
        let redText = strings.teamSideText(indices: redTeamIndices(record.sticks), sticks: record.sticks, names: record.names, jokerSuffix: suffix)
        let greenText = strings.teamSideText(indices: greenTeamIndices(record.sticks), sticks: record.sticks, names: record.names, jokerSuffix: suffix)
        return VStack(alignment: .leading, spacing: 3) {
            Text(strings.formatTime(millis: record.timeMillis))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(Palette.muted)
            HStack(alignment: .top, spacing: 8) {
                Text("🔴 " + redText)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundColor(Palette.redStick)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("🟢 " + greenText)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundColor(Palette.greenStick)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
