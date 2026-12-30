import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// Golf Bbopgi v1.0.5 — draw-stick cup (뽑기 통) artwork + shake animation.
// Swift port of the Android Compose Canvas DrawCupAnimation.kt:
// a Masters Emerald & Gold cup drawn entirely with SwiftUI Canvas — zero image
// assets, zero animation libraries. Shown while a draw runs (~0.65s), then
// hands off to the 5 mystery sticks that each player taps to pick their own.
// ─────────────────────────────────────────────────────────────────────────────

/// Total length of the cup shake/spin animation (seconds).
let DRAW_CUP_DURATION: Double = 0.65

/// Light haptic ticks fired while the cup shakes.
private let CUP_TICK_COUNT = 7

// ── Geometry (all proportional to s = min(w, h * 0.9) so one drawing fits both
//    the big stage cup and the small resting cup on the idle card) ───────────

struct CupGeometry {
    let s: CGFloat
    let cx: CGFloat
    let cy: CGFloat
    let mouthY: CGFloat
    let mouthRx: CGFloat
    let mouthRy: CGFloat
    let rimW: CGFloat
    let outerRx: CGFloat
    let outerRy: CGFloat
    let botY: CGFloat
    let botRx: CGFloat
    let botRy: CGFloat
    let stickW: CGFloat
    let stickLen: CGFloat

    init(w: CGFloat, h: CGFloat) {
        let s = min(w, h * 0.9)
        self.s = s
        cx = w / 2
        cy = h / 2
        mouthY = cy - 0.06 * s
        mouthRx = 0.27 * s
        mouthRy = 0.075 * s
        rimW = 0.040 * s
        outerRx = mouthRx + rimW * 0.75
        outerRy = mouthRy + rimW * 0.30
        botY = cy + 0.42 * s
        botRx = 0.205 * s
        botRy = 0.055 * s
        stickW = 0.060 * s
        stickLen = 0.40 * s
    }

    /// Rocking pivot (front of the cup base) as a fraction of canvas height.
    func pivotYFraction(h: CGFloat) -> CGFloat {
        return h > 0 ? (cy + 0.46 * s) / h : 0.85
    }

    /// Half width of the bowed cup side at fraction f (0 = mouth, 1 = base).
    func halfWidthAt(_ f: CGFloat) -> CGFloat {
        let p0 = mouthRx
        let p1 = mouthRx * 0.92
        let p2 = botRx
        let inv = 1 - f
        return inv * inv * p0 + 2 * inv * f * p1 + f * f * p2
    }
}

private struct CupStickArt {
    let color: Color
    let angleDeg: CGFloat
    let popWeight: CGFloat
    let isJoker: Bool
}

private let CUP_STICKS: [CupStickArt] = [
    CupStickArt(color: CupPalette.red, angleDeg: -24, popWeight: 0.82, isJoker: false),
    CupStickArt(color: CupPalette.green, angleDeg: -12, popWeight: 1.00, isJoker: false),
    CupStickArt(color: CupPalette.joker, angleDeg: 0, popWeight: 1.12, isJoker: true),
    CupStickArt(color: CupPalette.green, angleDeg: 12, popWeight: 1.00, isJoker: false),
    CupStickArt(color: CupPalette.red, angleDeg: 24, popWeight: 0.82, isJoker: false)
]

// ── Path helpers ─────────────────────────────────────────────────────────────

/// An elliptical arc (angles in degrees, 0° = right, increasing clockwise on screen).
func ellipticalArcPath(center: CGPoint, rx: CGFloat, ry: CGFloat, startDeg: CGFloat, endDeg: CGFloat) -> Path {
    var p = Path()
    p.addArc(
        center: .zero,
        radius: 1,
        startAngle: .degrees(Double(startDeg)),
        endAngle: .degrees(Double(endDeg)),
        clockwise: false
    )
    let t = CGAffineTransform(translationX: center.x, y: center.y).scaledBy(x: rx, y: ry)
    return p.applying(t)
}

/// A rounded-rect stick body with a soft highlight and, on the Joker stick, its tiny gold star.
func starPath(cx: CGFloat, cy: CGFloat, outerR: CGFloat, innerR: CGFloat? = nil, points: Int = 5) -> Path {
    let inner = innerR ?? (outerR * 0.42)
    var path = Path()
    let step = CGFloat.pi / CGFloat(points)
    var angle = -CGFloat.pi / 2
    for i in 0..<(points * 2) {
        let r = (i % 2 == 0) ? outerR : inner
        let x = cx + r * cos(angle)
        let y = cy + r * sin(angle)
        if i == 0 {
            path.move(to: CGPoint(x: x, y: y))
        } else {
            path.addLine(to: CGPoint(x: x, y: y))
        }
        angle += step
    }
    path.closeSubpath()
    return path
}

private func cylinderBandPath(g: CupGeometry, fromFraction: CGFloat, toFraction: CGFloat) -> Path {
    let y1 = g.mouthY + fromFraction * (g.botY - g.mouthY)
    let y2 = g.mouthY + toFraction * (g.botY - g.mouthY)
    let x1 = g.halfWidthAt(fromFraction)
    let x2 = g.halfWidthAt(toFraction)
    let bow = 0.050 * g.s
    var p = Path()
    p.move(to: CGPoint(x: g.cx - x1, y: y1))
    p.addQuadCurve(to: CGPoint(x: g.cx + x1, y: y1), control: CGPoint(x: g.cx, y: y1 + bow))
    p.addLine(to: CGPoint(x: g.cx + x2, y: y2))
    p.addQuadCurve(to: CGPoint(x: g.cx - x2, y: y2), control: CGPoint(x: g.cx, y: y2 + bow))
    p.closeSubpath()
    return p
}

// ── Artwork ──────────────────────────────────────────────────────────────────

private func drawCupSticks(ctx: inout GraphicsContext, g: CupGeometry, stickPop: CGFloat, stickFan: CGFloat) {
    let pivot = CGPoint(x: g.cx, y: g.mouthY)
    let half = g.stickW * 0.5
    for st in CUP_STICKS {
        var fanExtra: CGFloat = 0
        if st.angleDeg < 0 {
            fanExtra = -stickFan * 9
        } else if st.angleDeg > 0 {
            fanExtra = stickFan * 9
        }
        ctx.drawLayer { layer in
            layer.translateBy(x: pivot.x, y: pivot.y)
            layer.rotate(by: .degrees(Double(st.angleDeg + fanExtra)))
            layer.translateBy(x: -pivot.x, y: -pivot.y)
            let lift = stickPop * g.s * 0.075 * st.popWeight
            let top = g.mouthY - g.stickLen - lift
            let bottom = g.mouthY + g.mouthRy * 1.8
            let rect = CGRect(x: g.cx - half, y: top, width: g.stickW, height: bottom - top)
            layer.fill(Path(roundedRect: rect, cornerRadius: half), with: .color(st.color))
            // Soft highlight along the left edge of each stick
            let hiRect = CGRect(
                x: g.cx - half * 0.62,
                y: top + half * 0.95,
                width: g.stickW * 0.24,
                height: (bottom - top) - half * 2.2
            )
            let hiAlpha: Double = st.isJoker ? 0.16 : 0.26
            layer.fill(
                Path(roundedRect: hiRect, cornerRadius: g.stickW * 0.10),
                with: .color(Color.white.opacity(hiAlpha))
            )
            // Tiny gold star on the black Joker stick
            if st.isJoker {
                layer.fill(
                    starPath(cx: g.cx, cy: top + g.stickW * 1.15, outerR: g.stickW * 0.42),
                    with: .color(CupPalette.gold)
                )
            }
        }
    }
}

func drawCupArt(ctx: inout GraphicsContext, size: CGSize, stickPop: CGFloat, stickFan: CGFloat) {
    let g = CupGeometry(w: size.width, h: size.height)
    let cx = g.cx

    // 1. Soft table shadow under the cup
    let shadowRect = CGRect(
        x: cx - g.botRx * 1.45,
        y: g.botY + g.botRy * 0.55,
        width: g.botRx * 2.9,
        height: g.botRy * 1.3
    )
    ctx.fill(Path(ellipseIn: shadowRect), with: .color(Color.black.opacity(0.20)))

    // 2. Rounded base (lower half of the bottom ellipse)
    let baseRect = CGRect(x: cx - g.botRx, y: g.botY - g.botRy, width: g.botRx * 2, height: g.botRy * 2)
    ctx.fill(
        Path(ellipseIn: baseRect),
        with: .linearGradient(
            Gradient(colors: [CupPalette.woodDeep, CupPalette.woodDark, CupPalette.woodMid, CupPalette.woodDark, CupPalette.woodDeep]),
            startPoint: CGPoint(x: cx - g.botRx, y: 0),
            endPoint: CGPoint(x: cx + g.botRx, y: 0)
        )
    )

    // 3. Tapered wooden body with gently bowed sides
    var body = Path()
    body.move(to: CGPoint(x: cx - g.mouthRx, y: g.mouthY))
    body.addQuadCurve(
        to: CGPoint(x: cx - g.botRx, y: g.botY),
        control: CGPoint(x: cx - g.mouthRx * 0.92, y: (g.mouthY + g.botY) * 0.5)
    )
    body.addLine(to: CGPoint(x: cx + g.botRx, y: g.botY))
    body.addQuadCurve(
        to: CGPoint(x: cx + g.mouthRx, y: g.mouthY),
        control: CGPoint(x: cx + g.mouthRx * 0.92, y: (g.mouthY + g.botY) * 0.5)
    )
    body.closeSubpath()
    let bodyGradient = Gradient(stops: [
        .init(color: CupPalette.woodDeep, location: 0.00),
        .init(color: CupPalette.woodDark, location: 0.14),
        .init(color: CupPalette.woodLight, location: 0.34),
        .init(color: CupPalette.woodMid, location: 0.48),
        .init(color: CupPalette.woodDark, location: 0.78),
        .init(color: CupPalette.woodDeep, location: 1.00)
    ])
    ctx.fill(
        body,
        with: .linearGradient(
            bodyGradient,
            startPoint: CGPoint(x: cx - g.mouthRx, y: 0),
            endPoint: CGPoint(x: cx + g.mouthRx, y: 0)
        )
    )

    // 4. Gold band with an emerald inlay around the upper body
    let goldBand = cylinderBandPath(g: g, fromFraction: 0.17, toFraction: 0.33)
    ctx.fill(
        goldBand,
        with: .linearGradient(
            Gradient(colors: [CupPalette.goldDark, CupPalette.gold, CupPalette.goldLight, CupPalette.gold, CupPalette.goldDark]),
            startPoint: CGPoint(x: 0, y: g.mouthY + 0.17 * (g.botY - g.mouthY)),
            endPoint: CGPoint(x: 0, y: g.mouthY + 0.33 * (g.botY - g.mouthY))
        )
    )
    let emeraldInlay = cylinderBandPath(g: g, fromFraction: 0.225, toFraction: 0.275)
    ctx.fill(
        emeraldInlay,
        with: .linearGradient(
            Gradient(colors: [CupPalette.emerald, CupPalette.emeraldDeep]),
            startPoint: CGPoint(x: 0, y: g.mouthY + 0.225 * (g.botY - g.mouthY)),
            endPoint: CGPoint(x: 0, y: g.mouthY + 0.275 * (g.botY - g.mouthY))
        )
    )

    // 5. Small gold crest dot on the lower body
    let crestY = g.mouthY + 0.62 * (g.botY - g.mouthY)
    let crestR = 0.030 * g.s
    ctx.fill(
        Path(ellipseIn: CGRect(x: cx - crestR, y: crestY - crestR, width: crestR * 2, height: crestR * 2)),
        with: .color(CupPalette.gold.opacity(0.92))
    )
    let crestInR = 0.013 * g.s
    ctx.fill(
        Path(ellipseIn: CGRect(x: cx - crestInR, y: crestY - crestInR, width: crestInR * 2, height: crestInR * 2)),
        with: .color(CupPalette.emeraldDeep)
    )

    // 6. Brushed-gold rim (outer ellipse)
    let rimRect = CGRect(x: cx - g.outerRx, y: g.mouthY - g.outerRy, width: g.outerRx * 2, height: g.outerRy * 2)
    ctx.fill(
        Path(ellipseIn: rimRect),
        with: .linearGradient(
            Gradient(colors: [CupPalette.goldLight, CupPalette.gold, CupPalette.goldDark]),
            startPoint: CGPoint(x: 0, y: g.mouthY - g.outerRy),
            endPoint: CGPoint(x: 0, y: g.mouthY + g.outerRy)
        )
    )

    // Glossy sheen on the back-left of the rim
    let sheenRx = g.outerRx - g.rimW * 0.34
    let sheenRy = g.outerRy - g.rimW * 0.12
    let sheen = ellipticalArcPath(center: CGPoint(x: cx, y: g.mouthY), rx: sheenRx, ry: sheenRy, startDeg: 205, endDeg: 260)
    ctx.stroke(
        sheen,
        with: .color(Color.white.opacity(0.55)),
        style: StrokeStyle(lineWidth: g.rimW * 0.28, lineCap: .round)
    )

    // 7. Dark mouth opening
    let mouthRect = CGRect(x: cx - g.mouthRx, y: g.mouthY - g.mouthRy, width: g.mouthRx * 2, height: g.mouthRy * 2)
    let mouthPath = Path(ellipseIn: mouthRect)
    ctx.drawLayer { layer in
        layer.clip(to: mouthPath)
        layer.fill(
            mouthPath,
            with: .radialGradient(
                Gradient(colors: [Color(hex: 0x3E2712), CupPalette.mouthDark, Color(hex: 0x150C05)]),
                center: CGPoint(x: cx, y: g.mouthY + g.mouthRy * 0.2),
                startRadius: 0,
                endRadius: g.mouthRx
            )
        )
    }

    // 8. The five sticks — clipped at the front inner lip so their bases stay inside the cup
    var frontLipClip = Path()
    frontLipClip.move(to: CGPoint(x: 0, y: 0))
    frontLipClip.addLine(to: CGPoint(x: size.width, y: 0))
    frontLipClip.addLine(to: CGPoint(x: size.width, y: g.mouthY))
    frontLipClip.addLine(to: CGPoint(x: cx + g.mouthRx, y: g.mouthY))
    frontLipClip.addPath(ellipticalArcPath(center: CGPoint(x: cx, y: g.mouthY), rx: g.mouthRx, ry: g.mouthRy, startDeg: 0, endDeg: 180))
    frontLipClip.addLine(to: CGPoint(x: 0, y: g.mouthY))
    frontLipClip.closeSubpath()
    ctx.drawLayer { layer in
        layer.clip(to: frontLipClip)
        drawCupSticks(ctx: &layer, g: g, stickPop: stickPop, stickFan: stickFan)
    }

    // 9. Front lip (lower half of the gold ring) drawn over the stick bases
    let lipRx = g.mouthRx + g.rimW * 0.38
    let lipRy = g.mouthRy + g.rimW * 0.15
    let lip = ellipticalArcPath(center: CGPoint(x: cx, y: g.mouthY), rx: lipRx, ry: lipRy, startDeg: 0, endDeg: 180)
    ctx.stroke(lip, with: .color(CupPalette.gold), style: StrokeStyle(lineWidth: g.rimW * 0.72, lineCap: .round))
    let lipSheen = ellipticalArcPath(center: CGPoint(x: cx, y: g.mouthY + g.rimW * 0.10), rx: lipRx, ry: lipRy, startDeg: 30, endDeg: 95)
    ctx.stroke(
        lipSheen,
        with: .color(CupPalette.goldLight.opacity(0.85)),
        style: StrokeStyle(lineWidth: g.rimW * 0.22, lineCap: .round)
    )
}

// ── Public views ─────────────────────────────────────────────────────────────

/// The 뽑기 통 artwork. Default values draw the calm resting cup (idle state);
/// the animation parameters are supplied by DrawCupStageView.
struct DrawCupView: View {
    var rotationDeg: CGFloat = 0
    var jitterFraction: CGFloat = 0
    var scale: CGFloat = 1
    var stickPop: CGFloat = 0
    var stickFan: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let g = CupGeometry(w: w, h: h)
            Canvas { context, size in
                drawCupArt(ctx: &context, size: size, stickPop: stickPop, stickFan: stickFan)
            }
            .rotationEffect(.degrees(Double(rotationDeg)), anchor: UnitPoint(x: 0.5, y: g.pivotYFraction(h: h)))
            .offset(x: jitterFraction * w)
            .scaleEffect(scale)
        }
    }
}

/// Emerald & gold stage that replaces the stage while the cup shakes.
/// Plays one ~0.65s wobble/jitter/stick-pop animation for every drawToken, then
/// calls onEnd exactly once.
struct DrawCupStageView: View {
    let drawToken: Int
    let onEnd: () -> Void

    @State private var startDate: Date = Date()

    private func progress(_ date: Date) -> CGFloat {
        let elapsed = date.timeIntervalSince(startDate)
        let t = elapsed / DRAW_CUP_DURATION
        if t < 0 { return 0 }
        if t > 1 { return 1 }
        return CGFloat(t)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(LinearGradient(colors: [CupPalette.emerald, CupPalette.emeraldDeep], startPoint: .top, endPoint: .bottom))
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [CupPalette.gold.opacity(0.22), CupPalette.gold.opacity(0)],
                            center: .center,
                            startRadius: 0,
                            endRadius: h * 0.62
                        )
                    )
                    .frame(width: h * 1.24, height: h * 1.24)
                    .position(x: w / 2, y: h * 0.52)
                TimelineView(.animation) { timeline in
                    let t = progress(timeline.date)
                    let decay = 1 - t
                    let rotationDeg = 14 * sin(Double(t) * Double.pi * 7) * Double(decay)
                    let jitterFraction = 0.042 * sin(Double(t) * Double.pi * 9) * Double(decay)
                    let pop = CGFloat((0.5 - 0.5 * cos(Double(t) * Double.pi * 8)) * (0.55 + 0.45 * Double(decay)))
                    let fan = CGFloat(sin(Double(t) * Double.pi * 5) * Double(decay))
                    let scale = CGFloat(0.94 + 0.06 * Double(t) + 0.06 * sin(Double(t) * Double.pi))
                    DrawCupView(
                        rotationDeg: CGFloat(rotationDeg),
                        jitterFraction: CGFloat(jitterFraction),
                        scale: scale,
                        stickPop: pop,
                        stickFan: fan
                    )
                    .padding(.vertical, 6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(CupPalette.gold, lineWidth: 2)
            )
        }
        .task(id: drawToken) {
            startDate = Date()
            let gen = UIImpactFeedbackGenerator(style: .light)
            gen.prepare()
            let interval = DRAW_CUP_DURATION / Double(CUP_TICK_COUNT)
            for _ in 0..<CUP_TICK_COUNT {
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                if Task.isCancelled { return }
                gen.impactOccurred(intensity: 0.6)
            }
            if Task.isCancelled { return }
            onEnd()
        }
    }
}
