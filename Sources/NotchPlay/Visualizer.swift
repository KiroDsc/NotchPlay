import SwiftUI

// *3 barres alignées sur la baseline du bas : basse / mid / aigu.*
// *HONNÊTE : pas une vraie FFT, mais chaque barre a sa propre fréquence et amplitude*
// *(basse = lente + haute, aigu = rapide + courte) → l'œil lit "basse/mid/aigu".*
// *Fige à la pause. Pour une vraie FFT il faudrait ScreenCaptureKit audio, lourd.*
struct AudioBars: View {
    let elapsed: Double
    let playing: Bool
    let color: Color

    @State private var phase: Double = 0
    private let timer = Timer.publish(every: 1/30, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            bar(freq: 0.9, ampl: 1.0, offset: 0.0)   // basse — lente, ample
            bar(freq: 2.1, ampl: 0.8, offset: 1.2)   // mid
            bar(freq: 3.6, ampl: 0.6, offset: 2.5)   // aigu — rapide, courte
        }
        .frame(height: 16)
        .onReceive(timer) { _ in if playing { phase += 1/30 } }
    }

    private func bar(freq: Double, ampl: Double, offset: Double) -> some View {
        let h: CGFloat
        if playing {
            let t = phase * freq * 2 * .pi + offset
            let v = (sin(t) + 0.6 * sin(t * 1.9) + 0.4 * sin(t * 3.1)) / 2
            h = 3 + CGFloat(abs(v) * ampl) * 12
        } else {
            h = 3
        }
        return Capsule().fill(color).frame(width: 2.5, height: h)
    }
}

// *Anneau de minuteur — même esprit que CoverWithRing mais avec le temps restant au centre.*
struct TimerRing: View {
    let remaining: TimeInterval
    let total: TimeInterval
    let size: CGFloat
    let color: Color

    private var progress: Double {
        guard total > 0 else { return 0 }
        return 1.0 - (remaining / total)
    }

    private var shortLabel: String {
        let s = Int(remaining.rounded())
        if s >= 3600 { return "\(s/3600)h" }
        if s >= 60  { return "\(s/60)m" }
        return "\(s)s"
    }

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: 1.5)
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(1, progress))))
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.9), value: progress)
            Text(shortLabel)
                .font(.system(size: size * 0.32, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }
        .frame(width: size, height: size)
    }
}

// *Cover avec anneau de progression autour — SwiftUI Circle trimmée.*
struct CoverWithRing: View {
    let image: NSImage?
    let progress: Double   // 0..1
    let size: CGFloat
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: 1.5)

            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(1, progress))))
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.5), value: progress)

            Group {
                if let img = image {
                    Image(nsImage: img).resizable().scaledToFill()
                } else {
                    Circle().fill(color.opacity(0.08))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: size * 0.32))
                                .foregroundStyle(color.opacity(0.4))
                        )
                }
            }
            .frame(width: size - 6, height: size - 6)
            .clipShape(Circle())
        }
        .frame(width: size, height: size)
    }
}
