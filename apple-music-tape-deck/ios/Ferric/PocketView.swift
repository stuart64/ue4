import SwiftUI
import UIKit
import AVKit

/// "Ferric Pocket": an original compact personal cassette player look.
/// A portrait player built round an upright black cassette, drawn in a 360 × 600 design space (the same coordinates as preview/pocket.html) and scaled to fit;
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

    static let size = CGSize(width: 360, height: 600)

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
                // The door hinges at its bottom edge and tips forward.
                .rotation3DEffect(.degrees(doorOpen ? -22 : 0), axis: (x: 1, y: 0, z: 0),
                                  anchor: UnitPoint(x: 0.5, y: PocketArt.doorRect.maxY / Self.size.height), perspective: 0.5)
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: doorOpen)

                controls(s: s, f: f)
            }
        }
        .aspectRatio(Self.size.width / Self.size.height, contentMode: .fit)
    }

    @ViewBuilder private func controls(s: CGFloat, f: DeckFrame) -> some View {
        ForEach(PocketArt.keys) { key in
            hit(key.rect.insetBy(dx: -2, dy: -10), s: s, label: key.label) {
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
        hit(PocketArt.doorRect, s: s, label: "Cassette door, \(f.title)") {
            showLibrary = true
        }
        .accessibilityHint("Opens the door to load a tape")

        // Side wheel on the left edge: drag up or down to set the hiss.
        Color.clear
            .contentShape(Rectangle())
            .frame(width: 40 * s, height: 120 * s)
            .position(x: 20 * s, y: PocketArt.wheelY * s)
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
            .frame(width: 44 * s, height: 34 * s)
            .position(x: 56 * s, y: 50 * s)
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
        Key(id: .rec, rect: CGRect(x: 92, y: 26, width: 40, height: 22), label: "Record a voice break", caption: "REC"),
        Key(id: .stop, rect: CGRect(x: 138, y: 26, width: 44, height: 22), label: "Stop or eject", caption: "STOP"),
        Key(id: .rew, rect: CGRect(x: 188, y: 26, width: 38, height: 22), label: "Rewind", caption: "REW"),
        Key(id: .ff, rect: CGRect(x: 232, y: 26, width: 38, height: 22), label: "Fast forward", caption: "FF"),
        Key(id: .play, rect: CGRect(x: 276, y: 26, width: 48, height: 22), label: "Play", caption: "PLAY"),
    ]

    static let bodyRect = CGRect(x: 24, y: 40, width: 312, height: 540)
    static let doorRect = CGRect(x: 40, y: 74, width: 280, height: 448)
    static let wheelY: CGFloat = 290

    // Palette
    static let text = Color(hex: 0xEFE9E2), textDim = Color(hex: 0xB5ACA3), textFaint = Color(hex: 0x9B928A)
    static let copper = Color(hex: 0xC8794A)
    static let engrave = Color(hex: 0xD9D3CC)
    static let labelWhite = Color(hex: 0xF4F2EE)
    static let hubWhite = Color(hex: 0xE9E6DF)

    static let metal = Gradient(stops: [.init(color: Color(hex: 0x77736F), location: 0), .init(color: Color(hex: 0x58544F), location: 0.45),
                                       .init(color: Color(hex: 0x36332F), location: 1)])
    static let keyGrad = Gradient(colors: [Color(hex: 0xCFCAC3), Color(hex: 0x8F8A84)])
    static let copperGrad = Gradient(colors: [Color(hex: 0xE3A274), Color(hex: 0xA05A33)])
    static let knurl = Gradient(colors: [Color(hex: 0x3B3835), Color(hex: 0xA9A49D), Color(hex: 0x3B3835)])
    static let silver = Gradient(colors: [Color(hex: 0xE6E3DD), Color(hex: 0xA9A59E)])
    static let shellGrad = Gradient(stops: [.init(color: Color(hex: 0x2A2A2C), location: 0), .init(color: Color(hex: 0x232325), location: 0.6),
                                           .init(color: Color(hex: 0x1B1B1D), location: 1)])
    static let tape = Gradient(stops: [.init(color: Color(hex: 0x4A2C1C), location: 0.6), .init(color: Color(hex: 0x2A170D), location: 0.94),
                                      .init(color: Color(hex: 0x160C07), location: 1)])

    static func caps(_ s: String, _ size: CGFloat, _ weight: Font.Weight = .semibold, tracking: CGFloat = 1, opacity: Double = 0.55) -> Text {
        Text(s).font(.system(size: size, weight: weight)).tracking(tracking).foregroundColor(engrave.opacity(opacity))
    }

    /// Body, keys, wheel and engraving (everything except the door).
    static func drawPlayer(_ ctx: inout GraphicsContext, frame f: DeckFrame, hiss: Double, noiseReduction: Int) {
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 10))
            l.fill(Path(ellipseIn: CGRect(x: 30, y: 581, width: 300, height: 18)), with: .color(.black.opacity(0.6)))
        }

        // Side wheel, behind the left edge
        let wheel = CGRect(x: 14, y: wheelY - 40, width: 14, height: 80)
        ctx.fill(Path(roundedRect: wheel, cornerRadius: 5), with: .linearGradient(knurl, startPoint: CGPoint(x: 14, y: 0), endPoint: CGPoint(x: 28, y: 0)))
        let turn = (hiss * 10).truncatingRemainder(dividingBy: 1)
        for i in -12...12 {
            let a = (Double(i) + turn) * 0.22
            guard abs(a) < .pi / 2 else { continue }
            let y = wheelY - sin(a) * 40
            ctx.fill(Path(CGRect(x: 15, y: y - 0.6, width: 12, height: 1.2)), with: .color(.black.opacity(0.2 + 0.45 * cos(a))))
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
        let body = Path(roundedRect: bodyRect, cornerRadius: 24)
        ctx.fill(body, with: .linearGradient(metal, startPoint: CGPoint(x: bodyRect.minX, y: bodyRect.minY), endPoint: CGPoint(x: bodyRect.maxX, y: bodyRect.maxY)))
        ctx.drawLayer { l in
            l.clip(to: body)
            var x = bodyRect.minX
            while x < bodyRect.maxX { l.fill(Path(CGRect(x: x, y: bodyRect.minY, width: 1, height: bodyRect.height)), with: .color(.white.opacity(0.045))); x += 2 }
            l.fill(Path(CGRect(x: 24, y: 40, width: 312, height: 10)),
                   with: .linearGradient(Gradient(colors: [Color(hex: 0x9A958F), Color(hex: 0x6F6A65)]), startPoint: CGPoint(x: 0, y: 40), endPoint: CGPoint(x: 0, y: 50)))
            l.fill(Path(CGRect(x: 24, y: 49, width: 312, height: 1)), with: .color(.black.opacity(0.35)))
            l.fill(Path(bodyRect), with: .linearGradient(Gradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.03),
                                                                         .init(color: .clear, location: 0.97), .init(color: .black.opacity(0.45), location: 1)]),
                                                        startPoint: CGPoint(x: bodyRect.minX, y: 0), endPoint: CGPoint(x: bodyRect.maxX, y: 0)))
        }
        ctx.stroke(Path(roundedRect: bodyRect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 23.5), with: .color(.white.opacity(0.14)), lineWidth: 1)

        // Headphone socket and captions
        ctx.fill(Path(roundedRect: CGRect(x: 44, y: 42, width: 24, height: 6), cornerRadius: 3), with: .color(Color(hex: 0x1A1817)))
        ctx.draw(caps("PHONES", 6.5), at: CGPoint(x: 56, y: 60))
        for key in keys { ctx.draw(caps(key.caption, 6.5), at: CGPoint(x: key.rect.midX, y: 60)) }

        // Engraving along the bottom, the NR light and the play light
        ctx.draw(caps("FERRIC", 10, .bold, tracking: 3.4, opacity: 0.72), at: CGPoint(x: 42, y: 548.5), anchor: .leading)
        ctx.draw(caps("STEREO CASSETTE PLAYER", 7, .medium, tracking: 1.3, opacity: 0.45), at: CGPoint(x: 42, y: 563.5), anchor: .leading)
        let nrOn = noiseReduction > 0
        ctx.draw(caps(noiseReduction == 2 ? "NR+" : "NR", 7, opacity: nrOn ? 0.7 : 0.45), at: CGPoint(x: 270, y: 557.5), anchor: .trailing)
        ctx.fill(Path(ellipseIn: CGRect(x: 273.4, y: 554.9, width: 5.2, height: 5.2)),
                 with: .color(nrOn ? Color(hex: 0x6BE38A) : Color(hex: 0x1D2E22)))
        ctx.draw(caps("BATT", 7, opacity: 0.45), at: CGPoint(x: 318, y: 557.5), anchor: .trailing)
        let lit = f.isPlaying || f.seek != 0
        if lit {
            ctx.drawLayer { l in
                l.addFilter(.blur(radius: 3))
                l.fill(Path(ellipseIn: CGRect(x: 319, y: 552.5, width: 10, height: 10)), with: .color(Color(hex: 0xFF7A3D).opacity(0.8)))
            }
        }
        ctx.fill(Path(ellipseIn: CGRect(x: 321.4, y: 554.9, width: 5.2, height: 5.2)), with: .color(lit ? Color(hex: 0xFF7A3D) : Color(hex: 0x3A1D12)))
        ctx.drawLayer { l in
            l.translateBy(x: 7.5, y: wheelY)
            l.rotate(by: .degrees(-90))
            l.draw(caps("HISS", 6.5, opacity: 0.5), at: .zero, anchor: .center)
        }
    }

    /// Door, glass and the upright ribbed black cassette behind it.
    /// The cassette is drawn in its own 240 × 380 space, head edge on the right.
    static func drawDoor(_ ctx: inout GraphicsContext, frame f: DeckFrame) {
        let door = Path(roundedRect: doorRect, cornerRadius: 12)
        ctx.fill(door, with: .color(Color(hex: 0x131111)))
        ctx.stroke(Path(roundedRect: doorRect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 11.5), with: .color(.black.opacity(0.6)), lineWidth: 1)

        ctx.drawLayer { c in
            c.translateBy(x: 48, y: 89)
            c.scaleBy(x: 1.1, y: 1.1)
            drawCassette(&c, frame: f)
        }

        // Tinted glass and its reflection
        ctx.fill(door, with: .linearGradient(Gradient(colors: [Color(hex: 0x1C1A19, opacity: 0.25), Color(hex: 0x0B0A0A, opacity: 0.5)]),
                                             startPoint: CGPoint(x: 0, y: doorRect.minY), endPoint: CGPoint(x: 0, y: doorRect.maxY)))
        ctx.fill(door, with: .linearGradient(Gradient(stops: [.init(color: .white.opacity(0), location: 0.22), .init(color: .white.opacity(0.12), location: 0.27),
                                                               .init(color: .white.opacity(0.03), location: 0.40), .init(color: .white.opacity(0), location: 0.44)]),
                                             startPoint: CGPoint(x: doorRect.minX, y: doorRect.minY),
                                             endPoint: CGPoint(x: doorRect.maxX, y: doorRect.minY + doorRect.height * 0.7)))
    }

    static let shellPath: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 8, y: 0))
        p.addLine(to: CGPoint(x: 196, y: 0))
        p.addQuadCurve(to: CGPoint(x: 204, y: 8), control: CGPoint(x: 204, y: 0))
        p.addLine(to: CGPoint(x: 204, y: 40))
        p.addLine(to: CGPoint(x: 232, y: 64))
        p.addQuadCurve(to: CGPoint(x: 240, y: 80), control: CGPoint(x: 240, y: 70))
        p.addLine(to: CGPoint(x: 240, y: 318))
        p.addQuadCurve(to: CGPoint(x: 232, y: 332), control: CGPoint(x: 240, y: 328))
        p.addLine(to: CGPoint(x: 204, y: 352))
        p.addLine(to: CGPoint(x: 204, y: 372))
        p.addQuadCurve(to: CGPoint(x: 196, y: 380), control: CGPoint(x: 204, y: 380))
        p.addLine(to: CGPoint(x: 8, y: 380))
        p.addQuadCurve(to: CGPoint(x: 0, y: 372), control: CGPoint(x: 0, y: 380))
        p.addLine(to: CGPoint(x: 0, y: 8))
        p.addQuadCurve(to: CGPoint(x: 8, y: 0), control: CGPoint(x: 0, y: 0))
        p.closeSubpath()
        return p
    }()

    static func drawCassette(_ ctx: inout GraphicsContext, frame f: DeckFrame) {
        let silverShade = GraphicsContext.Shading.linearGradient(silver, startPoint: CGPoint(x: 14, y: 14), endPoint: CGPoint(x: 190, y: 366))

        // Ribbed black shell
        ctx.fill(shellPath, with: .linearGradient(shellGrad, startPoint: .zero, endPoint: CGPoint(x: 240, y: 0)))
        ctx.drawLayer { l in
            l.clip(to: shellPath)
            var y = 0.0
            while y < 380 {
                l.fill(Path(CGRect(x: 0, y: y, width: 240, height: 1.1)), with: .color(.black.opacity(0.35)))
                l.fill(Path(CGRect(x: 0, y: y + 1.1, width: 240, height: 0.6)), with: .color(.white.opacity(0.05)))
                y += 3.2
            }
        }
        ctx.stroke(shellPath, with: .color(.white.opacity(0.12)), lineWidth: 1)

        // Head openings
        for (x, y, r) in [(222.0, 92.0, 7.0), (220, 128, 6.5), (220, 268, 6.5), (222, 304, 7)] {
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: 0x050505)))
        }

        // Black label with a silver pinstripe, and the inner frame round the reels
        ctx.fill(Path(roundedRect: CGRect(x: 14, y: 14, width: 176, height: 352), cornerRadius: 5), with: .color(Color(hex: 0x141415)))
        ctx.stroke(Path(roundedRect: CGRect(x: 20, y: 20, width: 164, height: 340), cornerRadius: 4), with: silverShade, lineWidth: 1.3)
        ctx.stroke(Path(roundedRect: CGRect(x: 52, y: 44, width: 96, height: 292), cornerRadius: 3), with: silverShade, lineWidth: 1.3)
        var tabs = Path()
        for x in [94.0, 98, 102] {
            tabs.move(to: CGPoint(x: x, y: 20)); tabs.addLine(to: CGPoint(x: x, y: 44))
            tabs.move(to: CGPoint(x: x, y: 336)); tabs.addLine(to: CGPoint(x: x, y: 360))
        }
        ctx.stroke(tabs, with: silverShade, lineWidth: 1.1)

        // Window plate
        ctx.fill(Path(roundedRect: CGRect(x: 62, y: 58, width: 76, height: 264), cornerRadius: 6), with: .color(Color(hex: 0x2B2B2D)))
        ctx.stroke(Path(roundedRect: CGRect(x: 62.5, y: 58.5, width: 75, height: 263), cornerRadius: 5.5), with: .color(.black.opacity(0.6)), lineWidth: 1)

        // Centre window: the tape packs show through it, running from the top spool to the bottom one.
        let top = CGPoint(x: 94, y: 110), bottom = CGPoint(x: 94, y: 268)
        let rMin = 30.0, rMax = 86.0, area = rMax * rMax - rMin * rMin
        let p = min(1, max(0, f.progress))
        let rTop = (rMin * rMin + area * (1 - p)).squareRoot(), rBottom = (rMin * rMin + area * p).squareRoot()
        let win = CGRect(x: 66, y: 142, width: 56, height: 96)
        let winPath = Path(roundedRect: win, cornerRadius: 3)
        ctx.fill(winPath, with: .color(Color(hex: 0x0E0D0D)))
        ctx.drawLayer { l in
            l.clip(to: winPath)
            for (c, r) in [(top, rTop), (bottom, rBottom)] {
                l.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                       with: .radialGradient(tape, center: c, startRadius: 0, endRadius: r))
            }
            l.fill(Path(win), with: .linearGradient(Gradient(colors: [Color(hex: 0x8F9496, opacity: 0.5), Color(hex: 0xC9CDCE, opacity: 0.42), Color(hex: 0x8F9496, opacity: 0.5)]),
                                                    startPoint: CGPoint(x: win.minX, y: 0), endPoint: CGPoint(x: win.maxX, y: 0)))
        }
        var ticks = Path()
        for i in 0..<9 {
            let y = 150.0 + Double(i) * 10
            ticks.move(to: CGPoint(x: 90, y: y)); ticks.addLine(to: CGPoint(x: 90 + (i % 2 == 1 ? 6 : 10), y: y))
        }
        ctx.stroke(ticks, with: .color(.white.opacity(0.45)), lineWidth: 0.7)
        ctx.stroke(winPath, with: .color(.black.opacity(0.7)), lineWidth: 1)

        // Sprocket hubs
        hub(&ctx, top, f.reelAngleL)
        hub(&ctx, bottom, f.reelAngleR)

        // Lettering, running up the label
        rotated(&ctx, at: CGPoint(x: 181, y: 76)) { l in
            l.draw(Text("90").font(.system(size: 26, weight: .heavy)).foregroundColor(Color(hex: 0xF2C230)), at: CGPoint(x: 0, y: -9), anchor: .leading)
        }
        rotated(&ctx, at: CGPoint(x: 172, y: 330)) { l in
            l.draw(Text("FERRIC").font(.system(size: 27, weight: .black)).tracking(1.5).foregroundColor(labelWhite), at: CGPoint(x: 0, y: -9.5), anchor: .leading)
            l.draw(Text("HIGH OUTPUT").font(.system(size: 9, weight: .semibold)).tracking(1.6).foregroundColor(labelWhite.opacity(0.8)),
                   at: CGPoint(x: 132, y: -4.2), anchor: .leading)
        }
        // The song title, handwritten in white paint pen down the left column
        rotated(&ctx, at: CGPoint(x: 40, y: 322)) { l in
            l.draw(Text(String(f.title.prefix(26))).font(.custom("Noteworthy-Bold", size: 17)).foregroundColor(labelWhite.opacity(0.92)),
                   at: CGPoint(x: 0, y: -6), anchor: .leading)
        }
    }

    // MARK: Helpers

    /// Draws in a layer turned a quarter left about `p`, so text runs bottom to top.
    static func rotated(_ ctx: inout GraphicsContext, at p: CGPoint, _ draw: (inout GraphicsContext) -> Void) {
        ctx.drawLayer { l in
            l.translateBy(x: p.x, y: p.y)
            l.rotate(by: .degrees(-90))
            draw(&l)
        }
    }

    /// A white sprocket ring with six teeth, like the hubs on a black cassette.
    static func hub(_ ctx: inout GraphicsContext, _ c: CGPoint, _ angle: Double) {
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 21, y: c.y - 21, width: 42, height: 42)), with: .color(Color(hex: 0x0B0B0B)))
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 21, y: c.y - 21, width: 42, height: 42)), with: .color(.black), lineWidth: 1)
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 15, y: c.y - 15, width: 30, height: 30)), with: .color(hubWhite), lineWidth: 4)
        ctx.drawLayer { l in
            l.translateBy(x: c.x, y: c.y)
            l.rotate(by: .degrees(angle))
            for i in 0..<6 {
                let tooth = Path(roundedRect: CGRect(x: -2.2, y: -15, width: 4.4, height: 5.5), cornerRadius: 1)
                    .applying(CGAffineTransform(rotationAngle: Double(i) * .pi / 3))
                l.fill(tooth, with: .color(hubWhite))
            }
            l.fill(Path(ellipseIn: CGRect(x: -8, y: -8, width: 16, height: 16)), with: .color(Color(hex: 0x2A2826)))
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
