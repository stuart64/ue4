import SwiftUI
import UIKit
import AVKit
import MusicKit

/// "Ferric Pocket": an original personal cassette player look.
/// Everything is drawn in a 360 × 648 design space (the same coordinates as preview/pocket.html)
/// and scaled to the screen; invisible controls sit on top of the drawn keys, door, wheel and switches.
struct PocketView: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var deck: DeckAnimator
    @Binding var showLibrary: Bool
    var doorOpen: Bool

    @State private var wheelStart: Double?

    static let size = CGSize(width: 360, height: 648)

    var body: some View {
        let f = deck.frame
        GeometryReader { geo in
            let s = geo.size.width / Self.size.width
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawBody(&ctx, frame: f, hiss: deck.hissLevel, tapeType: deck.tapeType)
                }
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawDoor(&ctx, frame: f)
                }
                .rotation3DEffect(.degrees(doorOpen ? -28 : 0), axis: (x: 1, y: 0, z: 0),
                                  anchor: UnitPoint(x: 0.5, y: 422 / Self.size.height), perspective: 0.5)
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: doorOpen)

                controls(s: s, f: f)
            }
        }
        .aspectRatio(Self.size.width / Self.size.height, contentMode: .fit)
    }

    // MARK: Touch targets over the drawing

    @ViewBuilder private func controls(s: CGFloat, f: DeckFrame) -> some View {
        ForEach(PocketArt.keys) { key in
            hit(key.rect.insetBy(dx: 0, dy: -6), s: s, label: key.label) {
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                switch key.id {
                case .stop: if f.isPlaying || f.seek != 0 { music.stop() } else { showLibrary = true }
                case .rew: music.wind(forward: false)
                case .ff: music.wind(forward: true)
                case .play: Task { await music.play() }
                }
            }
        }
        hit(CGRect(x: 28, y: 126, width: 304, height: 296), s: s, label: "Cassette door, \(f.title)") {
            showLibrary = true
        }
        .accessibilityHint("Opens the door to load a tape")

        // Thumbwheel: drag up or down.
        Color.clear
            .contentShape(Rectangle())
            .frame(width: 40 * s, height: 170 * s)
            .position(x: 349 * s, y: 281 * s)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { g in
                        if wheelStart == nil { wheelStart = deck.hissLevel; UISelectionFeedbackGenerator().selectionChanged() }
                        deck.hissLevel = min(1, max(0, (wheelStart ?? 0) - g.translation.height / (260 * s)))
                    }
                    .onEnded { _ in wheelStart = nil }
            )
            .accessibilityElement()
            .accessibilityLabel("Hiss wheel")
            .accessibilityValue("\(Int(deck.hissLevel * 100))")
            .accessibilityAdjustableAction { dir in
                deck.hissLevel = min(1, max(0, deck.hissLevel + (dir == .increment ? 0.1 : -0.1)))
            }

        // Tape type switch: Normal, CrO2, Metal.
        hit(CGRect(x: 112, y: 480, width: 108, height: 64), s: s, label: "Tape type, \(PocketArt.tapeTypes[deck.tapeType])") {
            UISelectionFeedbackGenerator().selectionChanged()
            deck.tapeType = (deck.tapeType + 1) % 3
        }

        hit(CGRect(x: 232, y: 474, width: 44, height: 44), s: s, label: "Previous track") { Task { await music.previous() } }
        hit(CGRect(x: 276, y: 474, width: 44, height: 44), s: s, label: "Next track") { Task { await music.next() } }

        // Phones socket picks the output (AirPods, Bluetooth, AirPlay).
        RoutePicker()
            .frame(width: 44 * s, height: 44 * s)
            .position(x: 70 * s, y: 496 * s)
            .accessibilityLabel("Audio output")
    }

    private func hit(_ r: CGRect, s: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Color.clear.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .frame(width: r.width * s, height: r.height * s)
            .position(x: r.midX * s, y: r.midY * s)
            .accessibilityLabel(label)
    }
}

// MARK: - Drawing

enum PocketArt {
    enum KeyID: Hashable { case stop, rew, ff, play }
    struct Key: Identifiable { let id: KeyID; let rect: CGRect; let label: String; let caption: String }

    static let keys: [Key] = [
        Key(id: .stop, rect: CGRect(x: 38, y: 6, width: 86, height: 40), label: "Stop or eject", caption: "STOP·EJECT"),
        Key(id: .rew, rect: CGRect(x: 130, y: 6, width: 56, height: 40), label: "Rewind", caption: "REW"),
        Key(id: .ff, rect: CGRect(x: 192, y: 6, width: 56, height: 40), label: "Fast forward", caption: "FF"),
        Key(id: .play, rect: CGRect(x: 254, y: 6, width: 68, height: 40), label: "Play", caption: "PLAY"),
    ]
    static let tapeTypes = ["Normal", "Chrome", "Metal"]

    // Palette
    static let shellHi = Color(hex: 0xC9503A), shellMid = Color(hex: 0xA5361F), shellLo = Color(hex: 0x6D1F12)
    static let cream = Color(hex: 0xF6E3D2)
    static let stripeA = Color(hex: 0xF2C14E), stripeB = Color(hex: 0xF08A4B), stripeC = Color(hex: 0xF4E6D2)
    static let ink = Color(hex: 0x3A3631)
    static let amberText = Color(hex: 0xFFB347)
    static let labelBlue = Color(hex: 0x2F6D8F), labelInk = Color(hex: 0x23408A)

    static let aluV = Gradient(colors: [Color(hex: 0xECEAE5), Color(hex: 0xC9C5BC), Color(hex: 0xA7A298)])
    static let aluH = Gradient(stops: [.init(color: Color(hex: 0x8F8A81), location: 0), .init(color: Color(hex: 0xF3F1EC), location: 0.35),
                                      .init(color: Color(hex: 0xD6D2CA), location: 0.65), .init(color: Color(hex: 0x7D786F), location: 1)])
    static let chrome = Gradient(stops: [.init(color: .white, location: 0), .init(color: Color(hex: 0xB9B6B0), location: 0.5),
                                        .init(color: Color(hex: 0x55524D), location: 1)])
    static let bevel = Gradient(stops: [.init(color: .white.opacity(0.45), location: 0), .init(color: .white.opacity(0), location: 0.5),
                                       .init(color: .black.opacity(0), location: 0.5), .init(color: .black.opacity(0.5), location: 1)])

    static func font(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight) }

    // MARK: Body, keys, wheel, plate

    static func drawBody(_ ctx: inout GraphicsContext, frame f: DeckFrame, hiss: Double, tapeType: Int) {
        // Floor shadow
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 9))
            l.fill(Path(ellipseIn: CGRect(x: 30, y: 632, width: 300, height: 20)), with: .color(.black.opacity(0.55)))
        }

        // Keys sit behind the shell and drop into it when latched.
        for key in keys {
            let down = (key.id == .play && f.isPlaying) || (key.id == .ff && f.seek > 0) || (key.id == .rew && f.seek < 0)
            let r = key.rect.offsetBy(dx: 0, dy: down ? 14 : 0)
            let cap = Path(roundedRect: r, cornerRadius: 7)
            ctx.fill(cap, with: .linearGradient(aluH, startPoint: CGPoint(x: r.minX, y: 0), endPoint: CGPoint(x: r.maxX, y: 0)))
            ctx.fill(Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: 6), cornerRadius: 3), with: .color(.white.opacity(0.5)))
            ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 6.5), with: .color(.black.opacity(0.3)), lineWidth: 1)
            ctx.fill(symbol(key.id, at: CGPoint(x: r.midX, y: r.minY + 18)), with: .color(key.id == .play ? shellMid : ink))
        }

        // Thumbwheel, also behind the shell edge.
        let wheel = CGRect(x: 338, y: 206, width: 22, height: 150)
        ctx.fill(Path(roundedRect: wheel, cornerRadius: 7), with: .linearGradient(aluH, startPoint: CGPoint(x: 338, y: 0), endPoint: CGPoint(x: 360, y: 0)))
        let turn = hiss * 14
        for i in -20...20 {
            let a = (Double(i) + turn.truncatingRemainder(dividingBy: 1)) * 0.16
            guard abs(a) < .pi / 2 else { continue }
            let y = 281 - sin(a) * 75
            ctx.fill(Path(CGRect(x: 340, y: y - 0.8, width: 18, height: 1.6)), with: .color(.black.opacity(0.15 + 0.45 * cos(a))))
        }
        ctx.fill(Path(roundedRect: wheel, cornerRadius: 7), with: .linearGradient(bevel, startPoint: CGPoint(x: 338, y: 206), endPoint: CGPoint(x: 360, y: 356)))

        // Shell
        let shellRect = CGRect(x: 10, y: 34, width: 340, height: 600)
        let shell = Path(roundedRect: shellRect, cornerRadius: 36)
        ctx.fill(shell, with: .linearGradient(Gradient(stops: [.init(color: shellHi, location: 0), .init(color: shellMid, location: 0.55), .init(color: shellLo, location: 1)]),
                                              startPoint: CGPoint(x: 10, y: 34), endPoint: CGPoint(x: 130, y: 634)))
        ctx.stroke(Path(roundedRect: shellRect.insetBy(dx: 1, dy: 1), cornerRadius: 35),
                   with: .linearGradient(bevel, startPoint: CGPoint(x: 10, y: 34), endPoint: CGPoint(x: 350, y: 634)), lineWidth: 2.5)
        ctx.stroke(Path(roundedRect: shellRect.insetBy(dx: 8, dy: 8), cornerRadius: 30), with: .color(.black.opacity(0.18)), lineWidth: 1)

        // Key captions and wheel caption printed on the shell
        for key in keys {
            ctx.draw(Text(key.caption).font(font(8)).tracking(0.8).foregroundColor(cream.opacity(0.8)), at: CGPoint(x: key.rect.midX, y: 47))
        }
        ctx.drawLayer { l in
            l.translateBy(x: 344, y: 372)
            l.rotate(by: .degrees(-90))
            l.draw(Text("HISS").font(font(8)).tracking(1).foregroundColor(cream.opacity(0.8)), at: .zero, anchor: .trailing)
        }

        // Stripes and logo
        for (i, c) in [stripeA, stripeB, stripeC].enumerated() {
            ctx.fill(Path(CGRect(x: 10, y: 92 + Double(i) * 7, width: 340, height: 4)), with: .color(c))
        }
        let logo = Text("FERRIC").font(.system(size: 30, weight: .black)).tracking(2)
        ctx.draw(logo.foregroundColor(.black.opacity(0.35)), at: CGPoint(x: 34, y: 80), anchor: .bottomLeading)
        ctx.draw(logo.foregroundColor(cream), at: CGPoint(x: 33, y: 79), anchor: .bottomLeading)
        ctx.fill(Path(roundedRect: CGRect(x: 168, y: 60, width: 96, height: 22), cornerRadius: 11), with: .color(.black.opacity(0.22)))
        ctx.draw(Text("POCKET STEREO").font(font(11)).tracking(1).foregroundColor(cream), at: CGPoint(x: 216, y: 71))
        circle(&ctx, CGPoint(x: 318, y: 71), 9, .radialGradient(chrome, center: CGPoint(x: 314, y: 67), startRadius: 0, endRadius: 11))
        let lit = f.isPlaying || f.seek != 0
        circle(&ctx, CGPoint(x: 318, y: 71), 5.5, lit
               ? GraphicsContext.Shading.radialGradient(Gradient(colors: [Color(hex: 0xFFF6C8), Color(hex: 0xFFD447), Color(hex: 0xB37A00)]), center: CGPoint(x: 316, y: 69), startRadius: 0, endRadius: 7)
               : GraphicsContext.Shading.color(Color(hex: 0x4A1A10)))
        if lit {
            ctx.drawLayer { l in
                l.addFilter(.blur(radius: 4))
                l.fill(Path(ellipseIn: CGRect(x: 310, y: 63, width: 16, height: 16)), with: .color(Color(hex: 0xFFD447).opacity(0.6)))
            }
        }

        drawPlate(&ctx, frame: f, tapeType: tapeType)

        for p in [CGPoint(x: 30, y: 54), CGPoint(x: 330, y: 54), CGPoint(x: 30, y: 614), CGPoint(x: 330, y: 614)] {
            screw(&ctx, p, 4.5)
        }
    }

    static func drawPlate(_ ctx: inout GraphicsContext, frame f: DeckFrame, tapeType: Int) {
        let r = CGRect(x: 28, y: 440, width: 304, height: 166)
        let plate = Path(roundedRect: r, cornerRadius: 20)
        ctx.stroke(plate.offsetBy(dx: 0, dy: 1), with: .color(.black.opacity(0.25)), lineWidth: 1)
        ctx.fill(plate, with: .linearGradient(aluV, startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.maxY)))
        ctx.drawLayer { l in
            l.clip(to: plate)
            var x = r.minX
            while x < r.maxX {
                l.fill(Path(CGRect(x: x, y: r.minY, width: 1, height: r.height)), with: .color(.white.opacity(0.10)))
                x += 3
            }
        }
        ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 19.5), with: .color(.white.opacity(0.7)), lineWidth: 1)

        // Time window
        let win = Path(roundedRect: CGRect(x: 44, y: 456, width: 272, height: 46), cornerRadius: 8)
        ctx.fill(win, with: .linearGradient(Gradient(colors: [Color(hex: 0x1A0F08), Color(hex: 0x2A1A0E)]), startPoint: CGPoint(x: 0, y: 456), endPoint: CGPoint(x: 0, y: 502)))
        ctx.stroke(win, with: .color(.black.opacity(0.6)), lineWidth: 1.5)
        ctx.draw(Text(clock(f.time)).font(.system(size: 20, weight: .semibold, design: .monospaced)).foregroundColor(amberText),
                 at: CGPoint(x: 58, y: 479), anchor: .leading)
        ctx.draw(Text("/ " + clock(f.duration)).font(.system(size: 13, design: .monospaced)).foregroundColor(amberText.opacity(0.7)),
                 at: CGPoint(x: 302, y: 480), anchor: .trailing)
        ctx.fill(Path(roundedRect: CGRect(x: 120, y: 476, width: 120, height: 4), cornerRadius: 2), with: .color(amberText.opacity(0.18)))
        ctx.fill(Path(roundedRect: CGRect(x: 120, y: 476, width: 120 * f.progress, height: 4), cornerRadius: 2), with: .color(amberText))

        // Phones socket
        circle(&ctx, CGPoint(x: 70, y: 552), 17, .radialGradient(chrome, center: CGPoint(x: 63, y: 546), startRadius: 0, endRadius: 22))
        circle(&ctx, CGPoint(x: 70, y: 552), 11, .color(Color(hex: 0x1A1110)))
        circle(&ctx, CGPoint(x: 70, y: 552), 5, .color(.black))
        ctx.draw(Text("PHONES").font(font(10)).tracking(1).foregroundColor(Color(hex: 0x4A463F)), at: CGPoint(x: 70, y: 586))

        // Tape type switch
        ctx.fill(Path(roundedRect: CGRect(x: 118, y: 542, width: 96, height: 20), cornerRadius: 10), with: .color(Color(hex: 0x2A2826)))
        let knob = CGRect(x: 120 + Double(tapeType) * 30, y: 544, width: 32, height: 16)
        ctx.fill(Path(roundedRect: knob, cornerRadius: 8), with: .linearGradient(aluH, startPoint: CGPoint(x: knob.minX, y: 0), endPoint: CGPoint(x: knob.maxX, y: 0)))
        for (i, name) in ["NORM", "CrO₂", "METAL"].enumerated() {
            ctx.draw(Text(name).font(font(9)).foregroundColor(Color(hex: 0x4A463F).opacity(i == tapeType ? 1 : 0.6)),
                     at: CGPoint(x: 136 + Double(i) * 30, y: 577))
        }
        ctx.draw(Text("tape type").font(.system(size: 9)).foregroundColor(Color(hex: 0x4A463F).opacity(0.7)), at: CGPoint(x: 166, y: 590))

        // Skip buttons
        for (cx, forward) in [(254.0, false), (298.0, true)] {
            let c = CGPoint(x: cx, y: 552)
            circle(&ctx, c, 18, .linearGradient(aluH, startPoint: CGPoint(x: cx - 18, y: 0), endPoint: CGPoint(x: cx + 18, y: 0)))
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - 18, y: 534, width: 36, height: 36)), with: .color(.black.opacity(0.3)), lineWidth: 1)
            ctx.fill(symbol(forward ? .ff : .rew, at: c), with: .color(ink))
        }
    }

    // MARK: Door and cassette

    static func drawDoor(_ ctx: inout GraphicsContext, frame f: DeckFrame) {
        let doorRect = CGRect(x: 28, y: 126, width: 304, height: 296)
        let door = Path(roundedRect: doorRect, cornerRadius: 20)
        ctx.fill(door.offsetBy(dx: 0, dy: 3), with: .color(.black.opacity(0.35)))
        ctx.fill(door, with: .linearGradient(Gradient(colors: [Color(hex: 0x3B2F2C, opacity: 0.93), Color(hex: 0x0F0B0A, opacity: 0.97)]),
                                             startPoint: CGPoint(x: 0, y: 126), endPoint: CGPoint(x: 0, y: 422)))
        ctx.stroke(Path(roundedRect: doorRect.insetBy(dx: 1, dy: 1), cornerRadius: 19), with: .color(.white.opacity(0.12)), lineWidth: 1)

        // Open tab
        var tab = Path()
        tab.move(to: CGPoint(x: 150, y: 126)); tab.addLine(to: CGPoint(x: 210, y: 126))
        tab.addQuadCurve(to: CGPoint(x: 204, y: 134), control: CGPoint(x: 210, y: 134))
        tab.addLine(to: CGPoint(x: 156, y: 134))
        tab.addQuadCurve(to: CGPoint(x: 150, y: 126), control: CGPoint(x: 150, y: 134))
        ctx.fill(tab, with: .color(.black.opacity(0.45)))
        ctx.draw(Text("▲ OPEN").font(font(10)).tracking(1.5).foregroundColor(.white.opacity(0.5)), at: CGPoint(x: 180, y: 146))

        ctx.drawLayer { l in
            l.translateBy(x: 38, y: 170)
            drawCassette(&l, frame: f)
        }

        // Reflection streak
        ctx.fill(door, with: .linearGradient(Gradient(stops: [.init(color: .white.opacity(0), location: 0.42), .init(color: .white.opacity(0.16), location: 0.47),
                                                               .init(color: .white.opacity(0.04), location: 0.55), .init(color: .white.opacity(0), location: 0.6)]),
                                             startPoint: CGPoint(x: 28, y: 126), endPoint: CGPoint(x: 332, y: 422)))

        ctx.fill(Path(CGRect(x: 40, y: 356, width: 280, height: 1)), with: .color(.white.opacity(0.08)))
        ctx.draw(Text("AUTO REVERSE").font(font(11)).tracking(1).foregroundColor(.white.opacity(0.55)), at: CGPoint(x: 44, y: 374), anchor: .leading)
        let amber = Color(hex: 0xFFD447)
        var left = Path(); left.move(to: CGPoint(x: 276, y: 374)); left.addLine(to: CGPoint(x: 285, y: 368)); left.addLine(to: CGPoint(x: 285, y: 380)); left.closeSubpath()
        var right = Path(); right.move(to: CGPoint(x: 302, y: 374)); right.addLine(to: CGPoint(x: 293, y: 368)); right.addLine(to: CGPoint(x: 293, y: 380)); right.closeSubpath()
        ctx.fill(left, with: .color(amber.opacity(f.seek < 0 ? 1 : 0.25)))
        ctx.fill(right, with: .color(amber.opacity(f.isPlaying || f.seek > 0 ? 1 : 0.25)))

        // Hinge
        ctx.fill(Path(roundedRect: CGRect(x: 60, y: 398, width: 240, height: 10), cornerRadius: 5), with: .color(.black.opacity(0.5)))
        ctx.fill(Path(roundedRect: CGRect(x: 62, y: 399, width: 236, height: 4), cornerRadius: 2),
                 with: .linearGradient(aluH, startPoint: CGPoint(x: 62, y: 0), endPoint: CGPoint(x: 298, y: 0)))
    }

    /// Cassette in its own 284 × 180 space.
    static func drawCassette(_ ctx: inout GraphicsContext, frame f: DeckFrame) {
        let body = Path(roundedRect: CGRect(x: 0, y: 0, width: 284, height: 180), cornerRadius: 10)
        ctx.fill(body, with: .linearGradient(Gradient(colors: [Color(hex: 0xE9E5DC), Color(hex: 0xC9C3B6)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 180)))
        ctx.stroke(Path(roundedRect: CGRect(x: 0.5, y: 0.5, width: 283, height: 179), cornerRadius: 9.5), with: .color(.black.opacity(0.25)), lineWidth: 1)
        for x in [6.0, 12, 269, 275] {
            ctx.fill(Path(roundedRect: CGRect(x: x, y: 40, width: 3, height: 60), cornerRadius: 1.5), with: .color(.black.opacity(0.12)))
        }

        // Label
        ctx.fill(Path(roundedRect: CGRect(x: 22, y: 12, width: 240, height: 112), cornerRadius: 5), with: .color(Color(hex: 0xFBF7EF)))
        ctx.fill(Path(roundedRect: CGRect(x: 22, y: 12, width: 240, height: 22), cornerRadius: 5), with: .color(labelBlue))
        ctx.fill(Path(CGRect(x: 22, y: 26, width: 240, height: 8)), with: .color(labelBlue))
        ctx.fill(Path(CGRect(x: 22, y: 34, width: 240, height: 3)), with: .color(stripeA))
        ctx.draw(Text("A").font(.system(size: 12, weight: .black)).foregroundColor(.white), at: CGPoint(x: 32, y: 24), anchor: .leading)
        ctx.draw(Text("C60 · HIGH BIAS").font(font(9)).tracking(0.5).foregroundColor(.white), at: CGPoint(x: 252, y: 24), anchor: .trailing)
        for y in [56.0, 116] {
            var line = Path(); line.move(to: CGPoint(x: 32, y: y)); line.addLine(to: CGPoint(x: 252, y: y))
            ctx.stroke(line, with: .color(Color(hex: 0xC9C0B0)), lineWidth: 0.8)
        }
        ctx.draw(Text(String(f.title.prefix(28))).font(.custom("Noteworthy-Bold", size: 17)).foregroundColor(labelInk),
                 at: CGPoint(x: 142, y: 52), anchor: .bottom)
        ctx.draw(Text(String(f.artist.prefix(40))).font(.custom("Noteworthy-Light", size: 11)).foregroundColor(labelInk.opacity(0.85)),
                 at: CGPoint(x: 142, y: 68))

        // Window with tape packs and reels
        let window = Path(roundedRect: CGRect(x: 74, y: 78, width: 136, height: 44), cornerRadius: 22)
        ctx.fill(window, with: .color(Color(hex: 0x1A1412)))
        // Pack radii from the animator run 19…42 for the deck; map them to this smaller window (14…31).
        let rl = 14 + (f.packL - 19) / 23 * 17, rr = 14 + (f.packR - 19) / 23 * 17
        let tape = Gradient(stops: [.init(color: Color(hex: 0x4A2A1A), location: 0.55), .init(color: Color(hex: 0x2C170D), location: 0.9),
                                   .init(color: Color(hex: 0x1C0F08), location: 1)])
        ctx.drawLayer { l in
            l.clip(to: window)
            for (cx, r) in [(103.0, rl), (181.0, rr)] {
                l.fill(Path(ellipseIn: CGRect(x: cx - r, y: 100 - r, width: r * 2, height: r * 2)),
                       with: .radialGradient(tape, center: CGPoint(x: cx, y: 100), startRadius: 0, endRadius: r))
            }
        }
        reel(&ctx, CGPoint(x: 103, y: 100), f.reelAngleL)
        reel(&ctx, CGPoint(x: 181, y: 100), f.reelAngleR)
        ctx.fill(Path(roundedRect: CGRect(x: 128, y: 88, width: 28, height: 24), cornerRadius: 2), with: .color(Color(hex: 0x0D0A09).opacity(0.55)))
        ctx.stroke(window, with: .color(.black.opacity(0.5)), lineWidth: 1.5)

        // Bottom bridge
        var bridge = Path()
        bridge.move(to: CGPoint(x: 62, y: 180)); bridge.addLine(to: CGPoint(x: 74, y: 142))
        bridge.addLine(to: CGPoint(x: 210, y: 142)); bridge.addLine(to: CGPoint(x: 222, y: 180)); bridge.closeSubpath()
        ctx.fill(bridge, with: .color(Color(hex: 0xD7D1C4)))
        ctx.stroke(bridge, with: .color(.black.opacity(0.2)), lineWidth: 1)
        var tapeLine = Path(); tapeLine.move(to: CGPoint(x: 80, y: 168)); tapeLine.addLine(to: CGPoint(x: 204, y: 168))
        ctx.stroke(tapeLine, with: .color(Color(hex: 0x4A2A1A)), lineWidth: 3)
        let dark = Color(hex: 0x3A3632)
        circle(&ctx, CGPoint(x: 96, y: 160), 4, .color(dark))
        circle(&ctx, CGPoint(x: 188, y: 160), 4, .color(dark))
        ctx.fill(Path(roundedRect: CGRect(x: 124, y: 154, width: 9, height: 9), cornerRadius: 1.5), with: .color(dark))
        ctx.fill(Path(roundedRect: CGRect(x: 151, y: 154, width: 9, height: 9), cornerRadius: 1.5), with: .color(dark))

        for p in [CGPoint(x: 10, y: 10), CGPoint(x: 274, y: 10), CGPoint(x: 10, y: 170), CGPoint(x: 274, y: 170), CGPoint(x: 142, y: 172)] {
            screw(&ctx, p, 3.2)
        }
    }

    // MARK: Helpers

    static func reel(_ ctx: inout GraphicsContext, _ c: CGPoint, _ angle: Double) {
        ctx.drawLayer { l in
            l.translateBy(x: c.x, y: c.y)
            l.rotate(by: .degrees(angle))
            let hub = Color(hex: 0xF7F4EE)
            l.fill(Path(ellipseIn: CGRect(x: -13, y: -13, width: 26, height: 26)), with: .color(hub))
            l.stroke(Path(ellipseIn: CGRect(x: -13, y: -13, width: 26, height: 26)), with: .color(.black.opacity(0.25)), lineWidth: 1)
            l.fill(Path(ellipseIn: CGRect(x: -7, y: -7, width: 14, height: 14)), with: .color(Color(hex: 0x1D1B19)))
            for i in 0..<6 {
                let tooth = Path(CGRect(x: -1.6, y: -7.4, width: 3.2, height: 3.2)).applying(CGAffineTransform(rotationAngle: Double(i) * .pi / 3))
                l.fill(tooth, with: .color(hub))
            }
        }
    }

    static func screw(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: Double) {
        circle(&ctx, c, r, .radialGradient(chrome, center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.3), startRadius: 0, endRadius: r * 1.2))
        var cross = Path()
        cross.move(to: CGPoint(x: c.x - r * 0.6, y: c.y)); cross.addLine(to: CGPoint(x: c.x + r * 0.6, y: c.y))
        cross.move(to: CGPoint(x: c.x, y: c.y - r * 0.6)); cross.addLine(to: CGPoint(x: c.x, y: c.y + r * 0.6))
        ctx.stroke(cross, with: .color(Color(hex: 0x3A3632)), lineWidth: r * 0.28)
    }

    static func circle(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: Double, _ shading: GraphicsContext.Shading) {
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: shading)
    }

    /// Transport symbols drawn as paths, centred on c.
    static func symbol(_ id: KeyID, at c: CGPoint) -> Path {
        var p = Path()
        func tri(_ tip: CGPoint, _ dx: Double) {
            p.move(to: tip); p.addLine(to: CGPoint(x: tip.x + dx, y: tip.y - 6)); p.addLine(to: CGPoint(x: tip.x + dx, y: tip.y + 6)); p.closeSubpath()
        }
        switch id {
        case .stop: p.addRect(CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10))
        case .rew: tri(CGPoint(x: c.x - 9, y: c.y), 8); tri(c, 8)
        case .ff: tri(CGPoint(x: c.x + 9, y: c.y), -8); tri(c, -8)
        case .play:
            p.move(to: CGPoint(x: c.x - 5, y: c.y - 7)); p.addLine(to: CGPoint(x: c.x + 7, y: c.y)); p.addLine(to: CGPoint(x: c.x - 5, y: c.y + 7)); p.closeSubpath()
        }
        return p
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}

// MARK: - Phones socket = audio output picker (invisible, over the drawn socket)

private struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = .clear
        v.activeTintColor = .clear
        v.prioritizesVideoDevices = false
        return v
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
