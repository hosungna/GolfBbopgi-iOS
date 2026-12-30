# Golf Bbopgi (골프 뽑기) — iOS (SwiftUI)

Native SwiftUI iOS app for **Golf Bbopgi (골프 뽑기)**, matching the Android v1.0.5 feature set: a 4-player color draw-stick game. Tap **Start Draw** → the Masters Emerald & Gold draw cup shakes for ~0.65s → 5 face-down mystery sticks (Red, Red, Green, Green, Black Joker) fan out → each player in turn taps a stick to pick it → the 2×2 player grid, team pairing (🔴 Red vs 🟢 Green, Joker joins the single-stick team) and Joker score (Birdie −1 … 양파 +5) show on one screen. Includes Quick Draw / Auto-pick rest, 7 Joker-score chips, editable player names, last-10 draw history, instant KO/EN switch, and a bottom AdMob banner with ATT.

## Identifiers

| Item | Value |
| --- | --- |
| Apple Developer Team | `LK6D22CWRJ` (Individual — Hosung Na) |
| Bundle ID | `com.hosungna.golfbbopgi` |
| App Store Connect App ID | 6854276197 (`Golf Bbopgi`, primary language Korean) |
| Provisioning profile | `Golf Bbopgi App Store` (id `29ML3W65VN`, IOS_APP_STORE, Distribution cert `4N4J929LPK`) |
| Deployment target | iOS 16.0 |
| Version | 1.0.0 (Build 1) |
| AdMob publisher | `pub-2947983745736162` (hosungna.cpa@gmail.com) |
| AdMob iOS App ID | `ca-app-pub-2947983745736162~9961644019` |
| AdMob iOS Banner unit | `ca-app-pub-2947983745736162/1264896343` |

## Project layout

```
project.yml                     XcodeGen spec (project source of truth)
GolfBbopgi.xcodeproj/           Committed Xcode project + shared scheme (used by Codemagic)
GolfBbopgi/
  GolfBbopgiApp.swift           @main App entry
  ContentView.swift             GolfGameModel + all screens (top bar, stage, pick row, 2×2 grid,
                                pairing card, joker score chips, history sheet, rename alert)
  GameLogic.swift               Pure draw / pick-session / team / persistence logic (port of GameLogic.kt)
  DrawCupView.swift             SwiftUI Canvas draw-cup artwork + 0.65s shake animation (port of DrawCupAnimation.kt)
  Strings.swift                 English / 한국어 labels (instant in-app switch)
  Theme.swift                   Masters Emerald & Gold palette
  Ads.swift                     ATT request → MobileAds.shared.start(), banner view
  Info.plist                    GADApplicationIdentifier, 50 SKAdNetworkItems, ATT usage text
  Assets.xcassets/AppIcon       1024×1024 App Icon (no alpha)
codemagic.yaml                  Codemagic workflows: iOS Release -> TestFlight, Simulator build
```

## Play rules (same as Android v1.0.5)

- Pool: 🔴 Red ×2, 🟢 Green ×2, ⚫ Joker ×1 (5 sticks, shuffled every draw).
- Each of 4 players taps one of the 5 mystery sticks in turn; the 4th picked slot ends the draw and the single unpicked stick is the leftover.
- Teams: 2 Reds vs 2 Greens; if the Joker was drawn it joins the team that only got one stick.
- Joker score chips: 버디 −1 / 파 0 / 보기 +1 (default) / 더블 +2 / 트리플 +3 / 쿼드 +4 / 양파 +5 (EN: Birdie −1 … Double Par +5 / Max +5).
- Quick Draw (한번에 뽑기) and Auto-pick rest (나머지 자동 뽑기) skip the manual picking; Reduce Motion skips the cup shake.
- History: last 10 draws, newest first. Settings, names, current sticks and the in-progress pick session persist in UserDefaults.
