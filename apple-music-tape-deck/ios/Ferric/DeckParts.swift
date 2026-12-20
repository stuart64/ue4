import SwiftUI
import UIKit

// MARK: - Cassette

/// The cassette in the deck window, drawn in a 400 × 252 design space and scaled to fit.
struct CassetteView: View {
    let frame: DeckFrame

    private let labelInk = Color(hex: 0x1F3F8F)

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width / 400
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    drawShell(&ctx)
                    drawLabel(&ctx)
                    drawWindow(&ctx)
                    drawBase(&ctx)
                }
                if let art = frame.artwork {
                    Image(uiImage: art).resizable().scaledToFill()
                        .frame(width: 48 * s, height: 48 * s)
                        .clipShape(RoundedRectangle(cornerRadius: 3 * s))
                        .offset(x: 38 * s, y: 96 * s)
                }
            }
        }
        .aspectRatio(400.0 / 252.0, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Cassette: \(frame.title), \(frame.artist)")
    }

    private func drawShell(_ ctx: inout GraphicsContext) {
        let shell = Path(roundedRect: CGRect(x: 6, y: 6, width: 388, height: 240), cornerRadius: 14)
        ctx.fill(shell, with: .linearGradient(Gradient(colors: [Color(hex: 0x3A3836), Color(hex: 0x1C1B1A)]),
                                              startPoint: CGPoint(x: 200, y: 6), endPoint: CGPoint(x: 200, y: 246)))
        ctx.stroke(shell, with: .color(.black), lineWidth: 2)
        for p in [CGPoint(x: 20, y: 20), CGPoint(x: 380, y: 20), CGPoint(x: 20, y: 232), CGPoint(x: 380, y: 232)] {
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(Color(hex: 0x141312)))
        }
    }

    private func drawLabel(_ ctx: inout GraphicsContext) {
        ctx.fill(Path(roundedRect: CGRect(x: 28, y: 22, width: 344, height: 150), cornerRadius: 6), with: .color(Color(hex: 0xEFE9DE)))
        ctx.fill(Path(roundedRect: CGRect(x: 28, y: 22, width: 344, height: 26), cornerRadius: 6), with: .color(.ferricRed))
        ctx.fill(Path(CGRect(x: 28, y: 40, width: 344, height: 8)), with: .color(.ferricRed))
        ctx.fill(Path(CGRect(x: 28, y: 48, width: 344, height: 5)), with: .color(Color(hex: 0x1D1B19)))
        ctx.draw(Text("A").font(.system(size: 15, weight: .heavy)).foregroundColor(.white), at: CGPoint(x: 44, y: 35))
        ctx.draw(Text("C90 · FERRIC").font(.system(size: 11, weight: .semibold)).foregroundColor(.white),
                 at: CGPoint(x: 360, y: 35), anchor: .trailing)
        for y in [82.0, 158.0] {
            var line = Path(); line.move(to: CGPoint(x: 44, y: y)); line.addLine(to: CGPoint(x: 356, y: y))
            ctx.stroke(line, with: .color(Color(hex: 0xB9B0A2)), lineWidth: 1)
        }
        ctx.draw(Text(String(frame.title.prefix(30))).font(.custom("Noteworthy-Bold", size: 21)).foregroundColor(labelInk),
                 at: CGPoint(x: 200, y: 68))
        ctx.draw(Text(String(frame.artist.prefix(44))).font(.custom("Noteworthy-Light", size: 14)).foregroundColor(labelInk.opacity(0.85)),
                 at: CGPoint(x: 200, y: 166))
    }

    private func drawWindow(_ ctx: inout GraphicsContext) {
        let window = Path(roundedRect: CGRect(x: 96, y: 92, width: 208, height: 58), cornerRadius: 29)
        ctx.fill(window, with: .linearGradient(Gradient(colors: [Color(hex: 0x5B4F47, opacity: 0.55), Color(hex: 0x1A1513, opacity: 0.85)]),
                                               startPoint: CGPoint(x: 200, y: 92), endPoint: CGPoint(x: 200, y: 150)))
        let tape = Gradient(colors: [Color(hex: 0x3B2216), Color(hex: 0x22130C)])
        ctx.drawLayer { layer in
            layer.clip(to: window)
            for (cx, r) in [(138.0, frame.packL), (262.0, frame.packR)] {
                let c = CGPoint(x: cx, y: 121)
                layer.fill(Path(ellipseIn: CGRect(x: cx - r, y: 121 - r, width: r * 2, height: r * 2)),
                           with: .radialGradient(tape, center: c, startRadius: r * 0.6, endRadius: r))
            }
        }
        drawReel(&ctx, center: CGPoint(x: 138, y: 121), angle: frame.reelAngleL)
        drawReel(&ctx, center: CGPoint(x: 262, y: 121), angle: frame.reelAngleR)
        ctx.fill(Path(roundedRect: CGRect(x: 186, y: 104, width: 28, height: 34), cornerRadius: 3), with: .color(Color(hex: 0x0F0E0D, opacity: 0.6)))
        ctx.stroke(window, with: .color(Color(hex: 0x121110)), lineWidth: 2)
        ctx.fill(window, with: .linearGradient(Gradient(colors: [.white.opacity(0.16), .white.opacity(0)]),
                                               startPoint: CGPoint(x: 96, y: 92), endPoint: CGPoint(x: 200, y: 150)))
    }

    private func drawReel(_ ctx: inout GraphicsContext, center: CGPoint, angle: Double) {
        ctx.drawLayer { l in
            l.translateBy(x: center.x, y: center.y)
            l.rotate(by: .degrees(angle))
            let hub = Color(hex: 0xF2EFE9)
            l.fill(Path(ellipseIn: CGRect(x: -17, y: -17, width: 34, height: 34)), with: .color(hub))
            l.fill(Path(ellipseIn: CGRect(x: -9, y: -9, width: 18, height: 18)), with: .color(Color(hex: 0x1D1B19)))
            for i in 0..<6 {
                var tooth = Path(CGRect(x: -2, y: -9.5, width: 4, height: 4))
                tooth = tooth.applying(CGAffineTransform(rotationAngle: Double(i) * .pi / 3))
                l.fill(tooth, with: .color(hub))
            }
        }
    }

    private func drawBase(_ ctx: inout GraphicsContext) {
        var base = Path()
        base.move(to: CGPoint(x: 86, y: 246)); base.addLine(to: CGPoint(x: 104, y: 194))
        base.addLine(to: CGPoint(x: 296, y: 194)); base.addLine(to: CGPoint(x: 314, y: 246)); base.closeSubpath()
        ctx.fill(base, with: .color(Color(hex: 0x2A2826)))
        ctx.stroke(base, with: .color(Color(hex: 0x0D0C0B)), lineWidth: 2)
        let dark = Color(hex: 0x0D0C0B)
        for x in [128.0, 272.0] { ctx.fill(Path(ellipseIn: CGRect(x: x - 6, y: 216, width: 12, height: 12)), with: .color(dark)) }
        for x in [170.0, 218.0] { ctx.fill(Path(roundedRect: CGRect(x: x, y: 214, width: 12, height: 12), cornerRadius: 2), with: .color(dark)) }
        var tape = Path(); tape.move(to: CGPoint(x: 104, y: 238)); tape.addLine(to: CGPoint(x: 296, y: 238))
        ctx.stroke(tape, with: .color(Color(hex: 0x5A3A28)), lineWidth: 3)
    }
}

// MARK: - VU meter

struct VUMeter: View {
    let db: Double
    let channel: String
    var lit: Bool

    private static let marks: [Double] = [-20, -10, -7, -5, -3, -2, -1, 0, 1, 2, 3]
    private static func angle(_ db: Double) -> Double { -48 + (db + 20) / 23 * 96 }

    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 200
            ctx.scaleBy(x: s, y: s)
            let pivot = CGPoint(x: 100, y: 112)
            func pt(_ a: Double, _ r: Double) -> CGPoint {
                let t = (a - 90) * .pi / 180
                return CGPoint(x: pivot.x + r * cos(t), y: pivot.y + r * sin(t))
            }
            var red = Path()
            red.addArc(center: pivot, radius: 78, startAngle: .degrees(Self.angle(0) - 90), endAngle: .degrees(Self.angle(3) - 90), clockwise: false)
            ctx.stroke(red, with: .color(.ferricRed), lineWidth: 6)
            for m in Self.marks {
                let a = Self.angle(m), col: Color = m > 0 ? .ferricRed : Color(hex: 0x1D1B19)
                var tick = Path(); tick.move(to: pt(a, 70)); tick.addLine(to: pt(a, 82))
                ctx.stroke(tick, with: .color(col), lineWidth: 1.6)
                if [-20, -10, -5, -3, 0, 3].contains(m) {
                    ctx.draw(Text(m > 0 ? "+\(Int(m))" : "\(Int(m))").font(.system(size: 10)).foregroundColor(col), at: pt(a, 94))
                }
            }
            ctx.draw(Text("VU").font(.system(size: 13, weight: .heavy)).foregroundColor(Color(hex: 0x1D1B19)), at: CGPoint(x: 100, y: 76))
            ctx.draw(Text(channel).font(.system(size: 11, weight: .semibold)).foregroundColor(Color(hex: 0x1D1B19)), at: CGPoint(x: 16, y: 108))
            var needle = Path(); needle.move(to: pivot); needle.addLine(to: pt(Self.angle(max(-20, db)), 90))
            ctx.stroke(needle, with: .color(.black), lineWidth: 1.6)
            ctx.fill(Path(ellipseIn: CGRect(x: 93, y: 105, width: 14, height: 14)), with: .color(Color(hex: 0x1D1B19)))
        }
        .aspectRatio(200.0 / 120.0, contentMode: .fit)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: lit ? [Color(hex: 0xFFE8BD), Color(hex: 0xFFCF7A)] : [Color(hex: 0xFFF1D6), Color(hex: 0xF4D9A8)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x0B0A09), lineWidth: 2))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityHidden(true)
    }
}

// MARK: - Counter

struct TapeCounter: View {
    let value: Int
    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(String(format: "%03d", value).enumerated()), id: \.offset) { _, digit in
                Text(String(digit))
                    .font(.system(size: 22, weight: .semibold).monospacedDigit())
                    .foregroundColor(Color(hex: 0xF4F1EA))
                    .frame(width: 26, height: 36)
                    .background(LinearGradient(colors: [Color(hex: 0x2A2826), Color(hex: 0x0B0A09), Color(hex: 0x0B0A09), Color(hex: 0x2A2826)],
                                               startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Counter \(value)")
    }
}

// MARK: - Piano keys

struct PianoKeyStyle: ButtonStyle {
    var latched: Bool
    var tint: Color = Color(hex: 0x4A463F)

    func makeBody(configuration: Configuration) -> some View {
        let down = latched || configuration.isPressed
        return configuration.label
            .foregroundColor(tint)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(
                UnevenRoundedRectangleCompat()
                    .fill(LinearGradient(colors: [Color(hex: 0xFBFAF7), Color(hex: 0xD8D4CC), Color(hex: 0xB8B3A9)],
                                         startPoint: .top, endPoint: .bottom))
            )
            .background(
                UnevenRoundedRectangleCompat()
                    .fill(Color(hex: 0x6F6A61))
                    .offset(y: down ? 2 : 7)
            )
            .offset(y: down ? 5 : 0)
            .shadow(color: .black.opacity(0.6), radius: down ? 2 : 5, y: down ? 3 : 9)
            .animation(.easeOut(duration: 0.06), value: down)
    }
}

/// Square top, rounded bottom, like a piano-key transport button.
struct UnevenRoundedRectangleCompat: Shape {
    func path(in r: CGRect) -> Path {
        let top = 4.0, bottom = 8.0
        var p = Path()
        p.move(to: CGPoint(x: r.minX + top, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - top, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + top), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: r.maxX - bottom, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + bottom, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - bottom), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + top))
        p.addQuadCurve(to: CGPoint(x: r.minX + top, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        return p
    }
}

struct PianoKey: View {
    @EnvironmentObject private var deck: DeckAnimator
    let symbol: String
    let label: String
    var latched = false
    var tint: Color = Color(hex: 0x4A463F)
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            deck.sounds.play(.keyDown)
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 17, weight: .bold))
                Text(label).font(.system(size: 12, weight: .semibold))
            }
            .padding(.bottom, 4)
        }
        .buttonStyle(PianoKeyStyle(latched: latched, tint: tint))
        .accessibilityLabel(label)
        .accessibilityAddTraits(latched ? .isSelected : [])
    }
}

// MARK: - Panels

struct BrushedAluminium: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xD9D6CF), Color(hex: 0xA9A59C)], startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                var x = 0.0
                while x < size.width {
                    ctx.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(.white.opacity(0.05)))
                    x += 3
                }
            }
        }
    }
}

struct WoodCheek: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0x3B2317), Color(hex: 0x6B3F27), Color(hex: 0x3B2317)], startPoint: .leading, endPoint: .trailing)
            .frame(width: 12)
    }
}
