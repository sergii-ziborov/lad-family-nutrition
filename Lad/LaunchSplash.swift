import SwiftUI

/// The first screen after the system launch screen. It starts from exactly the
/// same picture (same colour, same pot in the same place), so the hand-off is
/// invisible, and then the pot comes alive: steam rises, the name appears and
/// a short line says what is being prepared. In the New Year season the garland,
/// snow, trees and decorated pot fade in over the same first frame.
struct LaunchSplash: View {
    static let potSide: CGFloat = 220
    static var duration: UInt64 {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--splash-hold") { return 600_000_000_000 }
        if ProcessInfo.processInfo.arguments.contains("--screenshots") { return 0 }
        #endif
        // A moment longer in the season, so the decoration is seen and not just flashed.
        let mode = UserDefaults.standard.string(forKey: FestiveSeason.modeKey) ?? FestiveSeason.automatic
        return FestiveSeason.isOn(mode) ? 1_900_000_000 : 1_300_000_000
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.festive) private var festive
    @State private var appeared = false
    @State private var start = Date()

    var body: some View {
        ZStack(alignment: .top) {
            Palette.canvas.ignoresSafeArea()
            scene
            if festive { Garland().padding(.top, 4).modifier(FadeIn(shown: appeared)) }
        }
        .onAppear { start = .now; appeared = true }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "Ladlekin"))
    }

    private var scene: some View {
        ZStack {
            // Fades in after the hand-off, because the system launch screen has none of it.
            if festive { WinterGround().modifier(FadeIn(shown: appeared)) }
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSince(start)
                // A slow breath, starting from exactly the launch-screen size.
                let breath = reduceMotion ? 1 : 1 + 0.018 * (1 - cos(min(time, 60) * 2 * .pi / 2.8)) / 2
                ZStack {
                    Image("SplashPot").resizable().interpolation(.high)
                    if festive {
                        Image("SplashPotFestive").resizable().interpolation(.high).modifier(FadeIn(shown: appeared))
                    }
                }
                    .frame(width: Self.potSide, height: Self.potSide)
                    .scaleEffect(breath, anchor: .bottom)
                    .overlay(alignment: .top) {
                        if !reduceMotion {
                            SteamWisps(time: time)
                                .frame(width: 140, height: 130)
                                .offset(x: -10, y: -82)
                                .opacity(min(1, time / 0.6))
                        }
                    }
            }
            .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(verbatim: "Ladlekin")
                    .font(.system(size: 34, weight: .semibold, design: .serif))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: festive ? FestiveSeason.greeting(.now) : L10n.text("Меню, покупки и замеры"))
                    .font(.subheadline.weight(festive ? .semibold : .regular))
                    .foregroundStyle(festive ? Palette.terracotta : Palette.muted)
                LoadingDots(animated: !reduceMotion).padding(.top, 6)
            }
            .offset(y: Self.potSide / 2 + 62)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 10)
            .animation(.easeOut(duration: 0.45).delay(0.1), value: appeared)
            if festive {
                Snowfall(count: 70, color: Color(red: 0.60, green: 0.73, blue: 0.76)).modifier(FadeIn(shown: appeared))
            }
        }
        // Centre on the whole screen, as the system launch screen does.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }
}

private struct FadeIn: ViewModifier {
    let shown: Bool
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).animation(.easeOut(duration: 0.55), value: shown)
    }
}

/// Snowy hills with a few spruces along the bottom edge.
private struct WinterGround: View {
    private struct Spruce { let x, height, depth: CGFloat }
    private static let spruces = [
        Spruce(x: 0.07, height: 118, depth: 0), Spruce(x: 0.19, height: 82, depth: 1), Spruce(x: 0.34, height: 58, depth: 1),
        Spruce(x: 0.70, height: 64, depth: 1), Spruce(x: 0.83, height: 96, depth: 1), Spruce(x: 0.95, height: 132, depth: 0)
    ]

    var body: some View {
        Canvas { context, size in
            let floor = size.height
            hill(&context, size: size, top: floor - 118, wave: 20, shift: 0.4, color: Color(red: 0.90, green: 0.93, blue: 0.92))
            for spruce in Self.spruces where spruce.depth == 1 { draw(spruce, &context, size: size, base: floor - 92) }
            hill(&context, size: size, top: floor - 78, wave: 16, shift: 2.3, color: Color(red: 0.95, green: 0.97, blue: 0.96))
            for spruce in Self.spruces where spruce.depth == 0 { draw(spruce, &context, size: size, base: floor - 48) }
            hill(&context, size: size, top: floor - 40, wave: 10, shift: 4.1, color: .white)
        }
    }

    private func hill(_ context: inout GraphicsContext, size: CGSize, top: CGFloat, wave: CGFloat, shift: Double, color: Color) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for step in 0...48 {
            let t = Double(step) / 48
            path.addLine(to: CGPoint(x: size.width * t, y: top - wave * sin(t * 2 * .pi + shift)))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }

    private func draw(_ spruce: Spruce, _ context: inout GraphicsContext, size: CGSize, base: CGFloat) {
        let center = size.width * spruce.x
        let green = spruce.depth == 0 ? Palette.sage : Color(red: 0.55, green: 0.67, blue: 0.59)
        let frost = Color(red: 0.89, green: 0.94, blue: 0.94)
        // From the lowest tier up, so every tier lies over the one below it.
        for tier in (0..<3).reversed() {
            let step = CGFloat(tier)
            let top = base - spruce.height + step * spruce.height * 0.24
            let bottom = top + spruce.height * 0.46
            let half = spruce.height * (0.17 + 0.085 * step)
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center + half * x, y: top + (bottom - top) * y) }
            var branch = Path()
            branch.move(to: point(0, 0))
            branch.addQuadCurve(to: point(1, 1), control: point(0.35, 0.74))
            branch.addQuadCurve(to: point(-1, 1), control: point(0, 1.12))
            branch.addQuadCurve(to: point(0, 0), control: point(-0.35, 0.74))
            context.fill(branch, with: .color(green))
            // Snow lying on the tips of the branches.
            var snow = Path()
            snow.move(to: point(-1, 1))
            snow.addQuadCurve(to: point(-0.42, 0.66), control: point(-0.58, 0.86))
            snow.addQuadCurve(to: point(-0.30, 0.90), control: point(-0.26, 0.76))
            snow.addQuadCurve(to: point(-1, 1), control: point(-0.62, 0.90))
            snow.move(to: point(1, 1))
            snow.addQuadCurve(to: point(0.42, 0.66), control: point(0.58, 0.86))
            snow.addQuadCurve(to: point(0.22, 0.86), control: point(0.24, 0.72))
            snow.addQuadCurve(to: point(1, 1), control: point(0.58, 0.90))
            context.fill(snow, with: .color(frost))
        }
    }
}

/// Three soft wisps of steam that rise, sway and fade, each on its own beat.
private struct SteamWisps: View {
    let time: TimeInterval

    var body: some View {
        Canvas { context, size in
            for wisp in 0..<3 {
                let period = 2.8
                let phase = (time / period + Double(wisp) / 3).truncatingRemainder(dividingBy: 1)
                let baseX = size.width * (0.28 + 0.22 * CGFloat(wisp))
                let rise = CGFloat(phase) * size.height * 0.45
                var path = Path()
                let bottom = size.height - rise
                path.move(to: CGPoint(x: baseX, y: bottom))
                let steps = 30
                let length = size.height * 0.55
                for step in 1...steps {
                    let t = CGFloat(step) / CGFloat(steps)
                    let y = bottom - length * t
                    let sway = sin(Double(t) * 1.25 * .pi + time * 1.3 + Double(wisp) * 1.9) * Double(3 + 9 * t)
                    path.addLine(to: CGPoint(x: baseX + CGFloat(sway), y: y))
                }
                // Fade in at the pot, fade out as it rises.
                let opacity = sin(phase * .pi) * 0.7
                context.stroke(path, with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0), Palette.muted.opacity(opacity * 0.5), Color.white.opacity(0)]),
                    startPoint: CGPoint(x: baseX, y: bottom),
                    endPoint: CGPoint(x: baseX, y: bottom - length)),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            }
        }
        .blur(radius: 4)
    }
}

private struct LoadingDots: View {
    let animated: Bool
    @State private var lit = false

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(index == 1 ? Palette.terracotta : Palette.sage)
                    .frame(width: 7, height: 7)
                    .opacity(animated ? (lit ? 1 : 0.25) : 0.6)
                    .scaleEffect(animated && lit ? 1 : 0.7)
                    .animation(animated ? .easeInOut(duration: 0.55).repeatForever().delay(Double(index) * 0.18) : nil, value: lit)
            }
        }
        .onAppear { lit = true }
    }
}
