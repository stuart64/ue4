import SwiftUI
import UIKit
import AVKit
import MusicKit

/// "Ferric Pocket": a personal cassette player skin. Keys on the top edge, a smoked cassette door,
/// a ribbed thumbwheel on the side and a headphone socket that picks the audio output.
struct PocketView: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var deck: DeckAnimator
    @Binding var showLibrary: Bool
    var doorOpen: Bool

    private let body1 = Color(hex: 0xB8432F)
    private let body2 = Color(hex: 0x7E2617)
    private let engrave = Color(hex: 0xF6E3D2)

    var body: some View {
        let f = deck.frame
        VStack(spacing: 0) {
            topKeys(f)
                .padding(.horizontal, 28)
                .zIndex(0)

            ZStack(alignment: .trailing) {
                VStack(spacing: 14) {
                    header(f)
                    door(f)
                    footer(f)
                }
                .padding(.leading, 18)
                .padding(.trailing, 40)
                .padding(.vertical, 18)

                ThumbWheel(value: $deck.hissLevel)
                    .frame(width: 26, height: 150)
                    .offset(x: 8)
                    .accessibilityLabel("Hiss wheel")
                    .accessibilityValue("\(Int(deck.hissLevel * 100))")
                    .accessibilityAdjustableAction { dir in
                        deck.hissLevel = min(1, max(0, deck.hissLevel + (dir == .increment ? 0.1 : -0.1)))
                    }
            }
            .background(
                RoundedRectangle(cornerRadius: 26)
                    .fill(LinearGradient(colors: [body1, body2], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.18), lineWidth: 1).padding(1))
                    .shadow(color: .black.opacity(0.6), radius: 26, y: 20)
            )
            .zIndex(1)
        }
    }

    // MARK: Keys on the top edge

    private func topKeys(_ f: DeckFrame) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            TopKey(symbol: "stop.fill", label: "Stop/Eject", latched: false, wide: true) {
                if f.isPlaying || f.seek != 0 { music.stop() } else { showLibrary = true }
            }
            TopKey(symbol: "backward.fill", label: "Rew", latched: f.seek < 0) { music.wind(forward: false) }
            TopKey(symbol: "forward.fill", label: "FF", latched: f.seek > 0) { music.wind(forward: true) }
            TopKey(symbol: "play.fill", label: "Play", latched: f.isPlaying, accent: true) {
                Task { await music.play() }
            }
        }
    }

    // MARK: Body

    private func header(_ f: DeckFrame) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 0) {
                Text("FERRIC").font(.system(size: 26, weight: .black)).tracking(1)
                Text("Pocket stereo cassette player").font(.system(size: 12, weight: .medium)).opacity(0.85)
            }
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(f.isPlaying ? Color(hex: 0xFFD447) : Color(hex: 0x4A1A10))
                    .frame(width: 9, height: 9)
                    .shadow(color: f.isPlaying ? Color(hex: 0xFFD447) : .clear, radius: 5)
                Text("Batt").font(.system(size: 12, weight: .semibold))
            }
        }
        .foregroundColor(engrave)
    }

    private func door(_ f: DeckFrame) -> some View {
        VStack(spacing: 8) {
            CassetteView(frame: f)
                .padding(10)
            HStack {
                Text("Auto reverse").font(.system(size: 12, weight: .semibold))
                Spacer()
                ReverseArrows(direction: f.seek < 0 ? -1 : (f.isPlaying || f.seek > 0 ? 1 : 0))
            }
            .foregroundColor(.white.opacity(0.75))
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [Color(hex: 0x2B2321, opacity: 0.92), Color(hex: 0x120E0D, opacity: 0.96)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .topLeading, endPoint: .center))
                .allowsHitTesting(false)
        )
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.black.opacity(0.7), lineWidth: 2))
        .rotation3DEffect(.degrees(doorOpen ? -32 : 0), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.6)
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: doorOpen)
        .onTapGesture { showLibrary = true }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the door to load a tape")
    }

    private func footer(_ f: DeckFrame) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(spacing: 2) {
                RoutePicker()
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color(hex: 0x1A1110)))
                    .overlay(Circle().stroke(Color(hex: 0xD9D6CF), lineWidth: 3))
                Text("Phones").font(.system(size: 11, weight: .semibold))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(f.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Text(timeLine(f)).font(.system(size: 12).monospacedDigit()).opacity(0.85)
            }
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Button { Task { await music.previous() } } label: { Image(systemName: "backward.end.fill") }
                    .frame(width: 44, height: 30)
                    .accessibilityLabel("Previous track")
                Button { Task { await music.next() } } label: { Image(systemName: "forward.end.fill") }
                    .frame(width: 44, height: 30)
                    .accessibilityLabel("Next track")
            }
            .font(.system(size: 14, weight: .bold))
        }
        .foregroundColor(engrave)
    }

    private func timeLine(_ f: DeckFrame) -> String {
        func fmt(_ t: TimeInterval) -> String { let s = max(0, Int(t)); return "\(s / 60):" + String(format: "%02d", s % 60) }
        return f.duration > 0 ? "\(fmt(f.time)) / \(fmt(f.duration))" : f.artist
    }
}

// MARK: - Top-edge key

private struct TopKey: View {
    let symbol: String
    let label: String
    var latched: Bool
    var wide = false
    var accent = false
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .heavy))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(TopKeyStyle(latched: latched, accent: accent))
        .frame(maxWidth: wide ? .infinity : nil)
        .frame(minWidth: 60)
        .accessibilityLabel(label)
        .accessibilityAddTraits(latched ? .isSelected : [])
    }
}

private struct TopKeyStyle: ButtonStyle {
    var latched: Bool
    var accent: Bool

    func makeBody(configuration: Configuration) -> some View {
        let down = latched || configuration.isPressed
        return configuration.label
            .foregroundColor(accent ? Color(hex: 0x7E2617) : Color(hex: 0x3A3631))
            .frame(height: 30)
            .padding(.bottom, 8)
            .background(
                UnevenTopRounded()
                    .fill(LinearGradient(colors: [Color(hex: 0xF4F2EE), Color(hex: 0xBDB8AF)], startPoint: .top, endPoint: .bottom))
            )
            .overlay(UnevenTopRounded().stroke(Color.black.opacity(0.25), lineWidth: 1))
            .offset(y: down ? 14 : 4)
            .frame(height: 38, alignment: .top)
            .clipped()
            .animation(.easeOut(duration: 0.06), value: down)
            .contentShape(Rectangle())
    }
}

/// Rounded on top only: the part of a key that sticks out of the player's top edge.
private struct UnevenTopRounded: Shape {
    func path(in r: CGRect) -> Path {
        let c = 6.0
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.addQuadCurve(to: CGPoint(x: r.minX + c, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + c), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Thumbwheel

/// A ribbed wheel set into the side of the player; drag up or down to turn it.
struct ThumbWheel: View {
    @Binding var value: Double
    @State private var dragStart: Double?

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let wheel = Path(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: 6)
            ctx.fill(wheel, with: .linearGradient(Gradient(colors: [Color(hex: 0x5A5650), Color(hex: 0xD9D6CF), Color(hex: 0x8A867E)]),
                                                 startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: w, y: 0)))
            // Ribs move with the value; spacing shrinks toward the ends, as on a cylinder.
            let turn = value * 14
            for i in -20...20 {
                let a = (Double(i) + turn.truncatingRemainder(dividingBy: 1)) * 0.16
                guard abs(a) < .pi / 2 else { continue }
                let y = h / 2 - sin(a) * h / 2
                let shade = 0.25 + 0.5 * cos(a)
                ctx.fill(Path(CGRect(x: 2, y: y - 0.75, width: w - 4, height: 1.5)), with: .color(.black.opacity(shade)))
            }
            ctx.fill(wheel, with: .linearGradient(Gradient(colors: [.black.opacity(0.55), .clear, .clear, .black.opacity(0.55)]),
                                                 startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: h)))
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { g in
                    if dragStart == nil { dragStart = value; UISelectionFeedbackGenerator().selectionChanged() }
                    value = min(1, max(0, (dragStart ?? value) - g.translation.height / 300))
                }
                .onEnded { _ in dragStart = nil }
        )
    }
}

// MARK: - Auto-reverse arrows

private struct ReverseArrows: View {
    let direction: Int   // -1 left lit, 1 right lit, 0 both dim

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "arrowtriangle.left.fill").opacity(direction < 0 ? 1 : 0.3)
            Image(systemName: "arrowtriangle.right.fill").opacity(direction > 0 ? 1 : 0.3)
        }
        .font(.system(size: 11))
        .foregroundColor(Color(hex: 0xFFD447))
        .accessibilityHidden(true)
    }
}

// MARK: - Headphone socket = audio output picker

private struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = UIColor(white: 0.85, alpha: 1)
        v.activeTintColor = UIColor(red: 1, green: 0.83, blue: 0.28, alpha: 1)
        v.prioritizesVideoDevices = false
        return v
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
