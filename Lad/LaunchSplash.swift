import SwiftUI

/// The first screen after the system launch screen. It starts from exactly the
/// same picture (same colour, same pot in the same place), so the hand-off is
/// invisible, and then the pot comes alive: steam rises, the name appears and
/// a short line says what is being prepared.
struct LaunchSplash: View {
    static let potSide: CGFloat = 220
    static var duration: UInt64 {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--splash-hold") { return 600_000_000_000 }
        if ProcessInfo.processInfo.arguments.contains("--screenshots") { return 0 }
        #endif
        return 1_300_000_000
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.festive) private var festive
    @State private var appeared = false
    @State private var start = Date()

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()
            if festive {
                // Fades in after the hand-off, because the system launch screen has no snow.
                Snowfall(count: 46, color: Color(red: 0.70, green: 0.80, blue: 0.80))
                    .opacity(appeared ? 1 : 0).animation(.easeOut(duration: 0.6), value: appeared)
            }
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let time = timeline.date.timeIntervalSince(start)
                // A slow breath, starting from exactly the launch-screen size.
                let breath = reduceMotion ? 1 : 1 + 0.018 * (1 - cos(min(time, 60) * 2 * .pi / 2.8)) / 2
                Image("SplashPot")
                    .resizable()
                    .interpolation(.high)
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
                Text(verbatim: L10n.text("Меню, покупки и замеры"))
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
                LoadingDots(animated: !reduceMotion).padding(.top, 6)
            }
            .offset(y: Self.potSide / 2 + 62)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 10)
            .animation(.easeOut(duration: 0.45).delay(0.1), value: appeared)
        }
        // Centre on the whole screen, as the system launch screen does.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .onAppear { start = .now; appeared = true }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "Ladlekin"))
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
