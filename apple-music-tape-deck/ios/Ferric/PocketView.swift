import SwiftUI
import UIKit
import AVKit

/// "Ferric Pocket": an original compact personal cassette player look.
/// The player is drawn in a 360 × 300 design space (the same coordinates as preview/pocket.html) and scaled to fit;
/// invisible controls sit on top of the drawn keys, door, wheel and headphone socket.
/// Song details and settings sit below the player as ordinary app UI.
struct PocketView: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var deck: DeckAnimator
    @EnvironmentObject private var store: VoiceBreakStore
    @Binding var showLibrary: Bool
    var doorOpen: Bool
    @State private var showRecorder = false
    @State private var showBreaks = false

    var body: some View {
        let f = deck.frame
        VStack(alignment: .leading, spacing: 0) {
            PocketPlayer(showLibrary: $showLibrary, showRecorder: $showRecorder, doorOpen: doorOpen)
                .onChange(of: deck.tapeType) { _ in deck.sounds.play(.keyUp) }
                .onChange(of: deck.noiseReduction) { _ in deck.sounds.play(.keyUp) }

            VStack(alignment: .leading, spacing: 4) {
                Text(f.title)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(PocketArt.text)
                    .lineLimit(2)
                Text(f.artist)
                    .font(.system(size: 17))
                    .foregroundColor(PocketArt.textDim)
                    .lineLimit(1)
                if music.breakNow != nil {
                    Button("Skip voice break") { music.skipBreak() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(PocketArt.copper)
                        .padding(.top, 6)
                }
            }
            .padding(.top, 26)

            ProgressLine(progress: f.progress)
                .padding(.top, 18)
            HStack {
                Text(PocketArt.clock(f.time))
                Spacer()
                Text("-" + PocketArt.clock(max(0, f.duration - f.time)))
            }
            .font(.system(size: 13).monospacedDigit())
            .foregroundColor(PocketArt.textFaint)
            .padding(.top, 6)

            Text("Tape type")
                .font(.system(size: 13))
                .foregroundColor(PocketArt.textFaint)
                .padding(.top, 22)
            Picker("Tape type", selection: $deck.tapeType) {
                Text("Normal").tag(0)
                Text("Chrome").tag(1)
                Text("Metal").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.top, 8)

            Text("Noise reduction")
                .font(.system(size: 13))
                .foregroundColor(PocketArt.textFaint)
                .padding(.top, 18)
            Picker("Noise reduction", selection: $deck.noiseReduction) {
                Text("Off").tag(0)
                Text("NR").tag(1)
                Text("NR+").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.top, 8)

            VStack(spacing: 0) {
                Toggle("Spool up and slow down", isOn: $music.spool)
                    .padding(.vertical, 10)
                Divider().overlay(Color(hex: 0x3A3532))
                Toggle("Key sounds", isOn: $deck.keySounds)
                    .padding(.vertical, 10)
            }
            .font(.system(size: 16))
            .foregroundColor(PocketArt.text)
            .tint(PocketArt.copper)
            .padding(.top, 14)

            Button {
                showLibrary = true
            } label: {
                Text("Load a tape")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundColor(Color(hex: 0x1B1816))
                    .background(RoundedRectangle(cornerRadius: 14).fill(PocketArt.text))
            }
            .buttonStyle(.plain)
            .padding(.top, 22)
            .disabled(!music.isAuthorized)

            Button {
                showBreaks = true
            } label: {
                Label("Voice breaks", systemImage: "mic.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundColor(PocketArt.text)
                    .background(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0x4A4440), lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .padding(.top, 10)
        }
        .sheet(isPresented: $showRecorder) {
            RecorderView().environmentObject(music).environmentObject(store)
        }
        .sheet(isPresented: $showBreaks) {
            BreaksView().environmentObject(music).environmentObject(store)
        }
    }
}

private struct ProgressLine: View {
    let progress: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0x3A3532))
                Capsule().fill(PocketArt.copper).frame(width: g.size.width * progress)
            }
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}

/// The drawn player with its touch targets.
struct PocketPlayer: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var deck: DeckAnimator
    @Binding var showLibrary: Bool
    @Binding var showRecorder: Bool
    var doorOpen: Bool
    @State private var wheelStart: Double?

    static let size = CGSize(width: 360, height: 300)

    var body: some View {
        let f = deck.frame
        GeometryReader { geo in
            let s = geo.size.width / Self.size.width
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawPlayer(&ctx, frame: f, hiss: deck.hissLevel, noiseReduction: deck.noiseReduction)
                }
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawDoor(&ctx, frame: f)
                }
                .rotation3DEffect(.degrees(doorOpen ? -26 : 0), axis: (x: 1, y: 0, z: 0),
                                  anchor: UnitPoint(x: 0.5, y: 252 / Self.size.height), perspective: 0.5)
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: doorOpen)

                controls(s: s, f: f)
            }
        }
        .aspectRatio(Self.size.width / Self.size.height, contentMode: .fit)
    }

    @ViewBuilder private func controls(s: CGFloat, f: DeckFrame) -> some View {
        ForEach(PocketArt.keys) { key in
            hit(key.rect.insetBy(dx: -1, dy: -10), s: s, label: key.label) {
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                deck.sounds.play(.keyDown)
                switch key.id {
                case .stop:
                    if f.isPlaying || f.seek != 0 {
                        deck.sounds.play(.keyUp, after: 0.09)   // the latched key pops back up
                        music.stop()
                    } else {
                        showLibrary = true
                    }
                case .rew: music.wind(forward: false)
                case .ff: music.wind(forward: true)
                case .play: Task { await music.play() }
                case .rec: showRecorder = true
                }
            }
        }
        hit(CGRect(x: 34, y: 88, width: 292, height: 164), s: s, label: "Cassette door, \(f.title)") {
            showLibrary = true
        }
        .accessibilityHint("Opens the door to load a tape")

        // Side wheel: drag up or down to set the hiss.
        Color.clear
            .contentShape(Rectangle())
            .frame(width: 40 * s, height: 110 * s)
            .position(x: 342 * s, y: 131 * s)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { g in
                        if wheelStart == nil { wheelStart = deck.hissLevel; UISelectionFeedbackGenerator().selectionChanged() }
                        deck.hissLevel = min(1, max(0, (wheelStart ?? 0) - g.translation.height / (200 * s)))
                    }
                    .onEnded { _ in wheelStart = nil }
            )
            .accessibilityElement()
            .accessibilityLabel("Hiss wheel")
            .accessibilityValue("\(Int(deck.hissLevel * 100))")
            .accessibilityAdjustableAction { dir in
                deck.hissLevel = min(1, max(0, deck.hissLevel + (dir == .increment ? 0.1 : -0.1)))
            }

        // Headphone socket picks the audio output (AirPods, Bluetooth, AirPlay).
        RoutePicker()
            .frame(width: 44 * s, height: 30 * s)
            .position(x: 49 * s, y: 66 * s)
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
    enum KeyID: Hashable { case rec, stop, rew, ff, play }
    struct Key: Identifiable { let id: KeyID; let rect: CGRect; let label: String; let caption: String }

    static let keys: [Key] = [
        Key(id: .rec, rect: CGRect(x: 100, y: 44, width: 44, height: 22), label: "Record a voice break", caption: "REC"),
        Key(id: .stop, rect: CGRect(x: 150, y: 44, width: 44, height: 22), label: "Stop or eject", caption: "STOP"),
        Key(id: .rew, rect: CGRect(x: 198, y: 44, width: 36, height: 22), label: "Rewind", caption: "REW"),
        Key(id: .ff, rect: CGRect(x: 238, y: 44, width: 36, height: 22), label: "Fast forward", caption: "FF"),
        Key(id: .play, rect: CGRect(x: 278, y: 44, width: 48, height: 22), label: "Play", caption: "PLAY"),
    ]

    // Palette
    static let text = Color(hex: 0xEFE9E2), textDim = Color(hex: 0xB5ACA3), textFaint = Color(hex: 0x9B928A)
    static let copper = Color(hex: 0xC8794A)
    static let engrave = Color(hex: 0xD9D3CC)
    static let tapeBrown = Color(hex: 0x3D2418)

    static let metal = Gradient(stops: [.init(color: Color(hex: 0x7A7672), location: 0), .init(color: Color(hex: 0x5D5955), location: 0.12),
                                       .init(color: Color(hex: 0x46423F), location: 0.85), .init(color: Color(hex: 0x34312E), location: 1)])
    static let keyGrad = Gradient(colors: [Color(hex: 0xCFCAC3), Color(hex: 0x8F8A84)])
    static let copperGrad = Gradient(colors: [Color(hex: 0xE3A274), Color(hex: 0xA05A33)])
    static let knurl = Gradient(colors: [Color(hex: 0x3B3835), Color(hex: 0xA9A49D), Color(hex: 0x3B3835)])
    static let tape = Gradient(stops: [.init(color: Color(hex: 0x3D2418), location: 0.5), .init(color: Color(hex: 0x25150D), location: 0.92),
                                      .init(color: Color(hex: 0x160C07), location: 1)])

    static func caps(_ s: String, _ size: CGFloat, _ weight: Font.Weight = .semibold, tracking: CGFloat = 1, opacity: Double = 0.55) -> Text {
        Text(s).font(.system(size: size, weight: weight)).tracking(tracking).foregroundColor(engrave.opacity(opacity))
    }

    /// Body, keys, wheel and engraving (everything except the door).
    static func drawPlayer(_ ctx: inout GraphicsContext, frame f: DeckFrame, hiss: Double, noiseReduction: Int) {
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 10))
            l.fill(Path(ellipseIn: CGRect(x: 30, y: 281, width: 300, height: 18)), with: .color(.black.opacity(0.6)))
        }

        // Side wheel, behind the right edge
        let wheel = CGRect(x: 332, y: 96, width: 14, height: 70)
        ctx.fill(Path(roundedRect: wheel, cornerRadius: 5), with: .linearGradient(knurl, startPoint: CGPoint(x: 332, y: 0), endPoint: CGPoint(x: 346, y: 0)))
        let turn = (hiss * 10).truncatingRemainder(dividingBy: 1)
        for i in -12...12 {
            let a = (Double(i) + turn) * 0.22
            guard abs(a) < .pi / 2 else { continue }
            let y = 131 - sin(a) * 35
            ctx.fill(Path(CGRect(x: 333, y: y - 0.6, width: 12, height: 1.2)), with: .color(.black.opacity(0.2 + 0.45 * cos(a))))
        }

        // Keys, behind the top edge; a latched key sits lower.
        for key in keys {
            let down = (key.id == .play && f.isPlaying) || (key.id == .ff && f.seek > 0) || (key.id == .rew && f.seek < 0)
            let r = key.rect.offsetBy(dx: 0, dy: down ? 8 : 0)
            let isPlay = key.id == .play
            ctx.fill(Path(roundedRect: r, cornerRadius: 5),
                     with: .linearGradient(isPlay ? copperGrad : keyGrad, startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.maxY)))
            ctx.fill(Path(roundedRect: CGRect(x: r.minX + 1, y: r.minY + 1, width: r.width - 2, height: 3), cornerRadius: 1.5), with: .color(.white.opacity(0.45)))
            let ink = key.id == .rec ? Color(hex: 0xD0342A) : (isPlay ? Color(hex: 0x5A2A12) : Color(hex: 0x3A3633))
            ctx.fill(symbol(key.id, at: CGPoint(x: r.midX, y: r.minY + 9)), with: .color(ink.opacity(key.id == .rec ? 1 : 0.85)))
        }

        // Body
        let bodyRect = CGRect(x: 20, y: 58, width: 320, height: 216)
        let body = Path(roundedRect: bodyRect, cornerRadius: 16)
        ctx.fill(body, with: .linearGradient(metal, startPoint: CGPoint(x: 0, y: 58), endPoint: CGPoint(x: 0, y: 274)))
        ctx.drawLayer { l in
            l.clip(to: body)
            var y = 58.0
            while y < 274 { l.fill(Path(CGRect(x: 20, y: y, width: 320, height: 1)), with: .color(.white.opacity(0.05))); y += 2 }
            l.fill(Path(CGRect(x: 20, y: 58, width: 320, height: 10)),
                   with: .linearGradient(Gradient(colors: [Color(hex: 0x9A958F), Color(hex: 0x6F6A65)]), startPoint: CGPoint(x: 0, y: 58), endPoint: CGPoint(x: 0, y: 68)))
            l.fill(Path(CGRect(x: 20, y: 67, width: 320, height: 1)), with: .color(.black.opacity(0.35)))
            l.fill(Path(bodyRect), with: .linearGradient(Gradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.04),
                                                                         .init(color: .clear, location: 0.96), .init(color: .black.opacity(0.4), location: 1)]),
                                                        startPoint: CGPoint(x: 20, y: 0), endPoint: CGPoint(x: 340, y: 0)))
        }
        ctx.stroke(Path(roundedRect: bodyRect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 15.5), with: .color(.white.opacity(0.14)), lineWidth: 1)

        // Headphone socket and captions
        ctx.fill(Path(roundedRect: CGRect(x: 38, y: 60, width: 22, height: 6), cornerRadius: 3), with: .color(Color(hex: 0x1A1817)))
        ctx.draw(caps("PHONES", 7), at: CGPoint(x: 49, y: 78))
        for key in keys { ctx.draw(caps(key.caption, 6.5), at: CGPoint(x: key.rect.midX, y: 78)) }

        // Engraving along the bottom, and the play light
        ctx.draw(caps("FERRIC", 9, .bold, tracking: 3, opacity: 0.7), at: CGPoint(x: 36, y: 263), anchor: .leading)
        ctx.draw(caps("STEREO CASSETTE PLAYER", 7, .medium, tracking: 1.2, opacity: 0.45), at: CGPoint(x: 94, y: 263.5), anchor: .leading)
        ctx.draw(caps("BATT", 7, opacity: 0.45), at: CGPoint(x: 310, y: 263.5), anchor: .trailing)
        // Noise reduction light
        let nrOn = noiseReduction > 0
        ctx.draw(caps(noiseReduction == 2 ? "NR+" : "NR", 7, opacity: nrOn ? 0.7 : 0.35), at: CGPoint(x: 268, y: 263.5), anchor: .trailing)
        ctx.fill(Path(ellipseIn: CGRect(x: 271.4, y: 260.4, width: 5.2, height: 5.2)),
                 with: .color(nrOn ? Color(hex: 0x6BE38A) : Color(hex: 0x1D2E22)))
        let lit = f.isPlaying || f.seek != 0
        if lit {
            ctx.drawLayer { l in
                l.addFilter(.blur(radius: 3))
                l.fill(Path(ellipseIn: CGRect(x: 313, y: 258, width: 10, height: 10)), with: .color(Color(hex: 0xFF7A3D).opacity(0.8)))
            }
        }
        ctx.fill(Path(ellipseIn: CGRect(x: 315.4, y: 260.4, width: 5.2, height: 5.2)), with: .color(lit ? Color(hex: 0xFF7A3D) : Color(hex: 0x3A1D12)))
        ctx.drawLayer { l in
            l.translateBy(x: 352, y: 112)
            l.rotate(by: .degrees(90))
            l.draw(caps("HISS", 6.5, opacity: 0.5), at: .zero, anchor: .leading)
        }
    }

    /// Door, glass and the clear-shell cassette behind it.
    static func drawDoor(_ ctx: inout GraphicsContext, frame f: DeckFrame) {
        let doorRect = CGRect(x: 34, y: 88, width: 292, height: 164)
        let door = Path(roundedRect: doorRect, cornerRadius: 9)
        ctx.fill(door, with: .color(Color(hex: 0x141211)))
        ctx.stroke(Path(roundedRect: doorRect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 8.5), with: .color(.black.opacity(0.6)), lineWidth: 1)

        // Clear shell with the tape packs showing through it
        let shellRect = CGRect(x: 46, y: 98, width: 268, height: 144)
        let shell = Path(roundedRect: shellRect, cornerRadius: 7)
        // The animator's pack radii run 19…42; this cassette's run 13…44.
        let rl = 13 + (f.packL - 19) / 23 * 31, rr = 13 + (f.packR - 19) / 23 * 31
        ctx.drawLayer { l in
            l.clip(to: shell)
            l.fill(Path(shellRect), with: .linearGradient(Gradient(colors: [Color(hex: 0xD9DFE0, opacity: 0.42), Color(hex: 0x9EA7AA, opacity: 0.34)]),
                                                         startPoint: CGPoint(x: 0, y: 98), endPoint: CGPoint(x: 0, y: 242)))
            for (cx, r) in [(118.0, rl), (242.0, rr)] {
                l.fill(Path(ellipseIn: CGRect(x: cx - r, y: 167 - r, width: r * 2, height: r * 2)),
                       with: .radialGradient(tape, center: CGPoint(x: cx, y: 167), startRadius: 0, endRadius: r))
            }
        }
        ctx.stroke(Path(roundedRect: shellRect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 6.5), with: .color(.white.opacity(0.28)), lineWidth: 1)

        // Label strip, handwritten
        ctx.fill(Path(roundedRect: CGRect(x: 62, y: 106, width: 236, height: 30), cornerRadius: 3), with: .color(Color(hex: 0xF3EFE6)))
        ctx.fill(Path(roundedRect: CGRect(x: 62, y: 106, width: 8, height: 30), cornerRadius: 2), with: .color(copper))
        ctx.draw(Text(String(f.title.prefix(30))).font(.custom("Noteworthy-Bold", size: 15)).foregroundColor(Color(hex: 0x2A2A2A)),
                 at: CGPoint(x: 80, y: 121), anchor: .leading)
        ctx.draw(Text("A").font(.system(size: 8, weight: .bold)).foregroundColor(Color(hex: 0x2A2A2A).opacity(0.55)),
                 at: CGPoint(x: 292, y: 122), anchor: .trailing)

        reel(&ctx, CGPoint(x: 118, y: 167), f.reelAngleL)
        reel(&ctx, CGPoint(x: 242, y: 167), f.reelAngleR)
        ctx.fill(Path(roundedRect: CGRect(x: 146, y: 152, width: 68, height: 30), cornerRadius: 4), with: .color(.black.opacity(0.16)))

        // Bottom bridge with the tape running across the head opening
        var bridge = Path()
        bridge.move(to: CGPoint(x: 88, y: 242)); bridge.addLine(to: CGPoint(x: 98, y: 216))
        bridge.addLine(to: CGPoint(x: 262, y: 216)); bridge.addLine(to: CGPoint(x: 272, y: 242)); bridge.closeSubpath()
        ctx.fill(bridge, with: .color(Color(hex: 0xCFD5D6, opacity: 0.3)))
        ctx.stroke(bridge, with: .color(.white.opacity(0.2)), lineWidth: 1)
        var tapeLine = Path(); tapeLine.move(to: CGPoint(x: 104, y: 234)); tapeLine.addLine(to: CGPoint(x: 256, y: 234))
        ctx.stroke(tapeLine, with: .color(tapeBrown), lineWidth: 2.5)
        for x in [118.0, 242] {
            ctx.fill(Path(ellipseIn: CGRect(x: x - 3, y: 224, width: 6, height: 6)), with: .color(.black.opacity(0.35)))
        }
        for p in [CGPoint(x: 54, y: 106), CGPoint(x: 306, y: 106), CGPoint(x: 54, y: 234), CGPoint(x: 306, y: 234), CGPoint(x: 180, y: 238)] {
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 2.6, y: p.y - 2.6, width: 5.2, height: 5.2)), with: .color(Color(hex: 0xC9C3BB).opacity(0.8)))
            var slot = Path(); slot.move(to: CGPoint(x: p.x - 1.5, y: p.y)); slot.addLine(to: CGPoint(x: p.x + 1.5, y: p.y))
            ctx.stroke(slot, with: .color(Color(hex: 0x555555)), lineWidth: 0.7)
        }

        // Tinted glass and its reflection
        ctx.fill(door, with: .linearGradient(Gradient(colors: [Color(hex: 0x1C1A19, opacity: 0.45), Color(hex: 0x0B0A0A, opacity: 0.7)]),
                                             startPoint: CGPoint(x: 0, y: 88), endPoint: CGPoint(x: 0, y: 252)))
        ctx.fill(door, with: .linearGradient(Gradient(stops: [.init(color: .white.opacity(0), location: 0.30), .init(color: .white.opacity(0.13), location: 0.34),
                                                               .init(color: .white.opacity(0.03), location: 0.46), .init(color: .white.opacity(0), location: 0.5)]),
                                             startPoint: CGPoint(x: 34, y: 88), endPoint: CGPoint(x: 326, y: 88 + 164 * 0.55)))
    }

    // MARK: Helpers

    static func reel(_ ctx: inout GraphicsContext, _ c: CGPoint, _ angle: Double) {
        ctx.drawLayer { l in
            l.translateBy(x: c.x, y: c.y)
            l.rotate(by: .degrees(angle))
            let hub = Color(hex: 0xF4F1EC)
            l.fill(Path(ellipseIn: CGRect(x: -11, y: -11, width: 22, height: 22)), with: .color(hub))
            l.fill(Path(ellipseIn: CGRect(x: -6, y: -6, width: 12, height: 12)), with: .color(Color(hex: 0x1A1817)))
            for i in 0..<6 {
                let tooth = Path(CGRect(x: -1.3, y: -6.4, width: 2.6, height: 2.6)).applying(CGAffineTransform(rotationAngle: Double(i) * .pi / 3))
                l.fill(tooth, with: .color(hub))
            }
        }
    }

    /// Transport symbols drawn as paths, centred on c.
    static func symbol(_ id: KeyID, at c: CGPoint) -> Path {
        var p = Path()
        func tri(_ tip: CGPoint, _ dx: Double) {
            p.move(to: tip); p.addLine(to: CGPoint(x: tip.x + dx, y: tip.y - 5)); p.addLine(to: CGPoint(x: tip.x + dx, y: tip.y + 5)); p.closeSubpath()
        }
        switch id {
        case .rec: p.addEllipse(in: CGRect(x: c.x - 4.5, y: c.y - 4.5, width: 9, height: 9))
        case .stop: p.addRect(CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8))
        case .rew: tri(CGPoint(x: c.x - 8, y: c.y), 7); tri(c, 7)
        case .ff: tri(CGPoint(x: c.x + 8, y: c.y), -7); tri(c, -7)
        case .play:
            p.move(to: CGPoint(x: c.x - 4, y: c.y - 6)); p.addLine(to: CGPoint(x: c.x + 6, y: c.y)); p.addLine(to: CGPoint(x: c.x - 4, y: c.y + 6)); p.closeSubpath()
        }
        return p
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}

// MARK: - Headphone socket = audio output picker (invisible, over the drawn socket)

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
