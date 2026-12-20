import SwiftUI
import UIKit
import AVKit

/// "Ferric Pocket": a full-screen brushed-steel faceplate built round an upright black cassette.
/// The faceplate is rendered artwork (Art/pocket-face.jpg, 3 px per point) laid out in a 360 × 780 design space,
/// the same coordinates as preview/pocket.html. The cassette, spools, tape, button symbols, counter and lights
/// are drawn live on top, and invisible controls sit over the buttons, door, counter and wheel.
struct PocketView: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var deck: DeckAnimator
    @EnvironmentObject private var store: VoiceBreakStore
    @Binding var showLibrary: Bool
    var doorOpen: Bool
    @State private var showRecorder = false
    @State private var showSettings = false

    var body: some View {
        PocketPlayer(showLibrary: $showLibrary, showRecorder: $showRecorder, showSettings: $showSettings, doorOpen: doorOpen)
            .onChange(of: deck.tapeType) { _ in deck.sounds.play(.keyUp) }
            .onChange(of: deck.noiseReduction) { _ in deck.sounds.play(.keyUp) }
            .sheet(isPresented: $showRecorder) {
                RecorderView().environmentObject(music).environmentObject(store)
            }
            .sheet(isPresented: $showSettings) {
                PocketSettings(showLibrary: $showLibrary)
                    .environmentObject(music).environmentObject(deck).environmentObject(store)
            }
    }
}

/// Everything that used to sit under the player: the song, tape settings, loading and voice breaks.
/// Opened by tapping the counter window.
struct PocketSettings: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var deck: DeckAnimator
    @EnvironmentObject private var store: VoiceBreakStore
    @Environment(\.dismiss) private var dismiss
    @Binding var showLibrary: Bool
    @AppStorage("skin") private var skin = "pocket"
    @State private var showBreaks = false

    var body: some View {
        let f = deck.frame
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(f.title).font(.title3.weight(.bold)).lineLimit(2)
                        Text(f.artist).foregroundColor(.secondary).lineLimit(1)
                        ProgressView(value: f.progress).tint(PocketArt.copper).padding(.top, 6)
                        HStack {
                            Text(PocketArt.clock(f.time))
                            Spacer()
                            Text("-" + PocketArt.clock(max(0, f.duration - f.time)))
                        }
                        .font(.caption.monospacedDigit()).foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                    if music.breakNow != nil {
                        Button("Skip voice break") { music.skipBreak() }
                    }
                    HStack {
                        Button { Task { await music.previous() } } label: { Label("Previous", systemImage: "backward.end.fill") }
                        Spacer()
                        Button { Task { await music.next() } } label: { Label("Next", systemImage: "forward.end.fill") }
                    }
                    .buttonStyle(.borderless)
                }

                Section("Tape") {
                    Picker("Tape type", selection: $deck.tapeType) {
                        Text("Normal").tag(0); Text("Chrome").tag(1); Text("Metal").tag(2)
                    }
                    Picker("Noise reduction", selection: $deck.noiseReduction) {
                        Text("Off").tag(0); Text("NR").tag(1); Text("NR+").tag(2)
                    }
                    VStack(alignment: .leading) {
                        Text("Hiss")
                        Slider(value: $deck.hissLevel, in: 0...1)
                    }
                    Toggle("Spool up and slow down", isOn: $music.spool)
                    Toggle("Key sounds", isOn: $deck.keySounds)
                }

                Section {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showLibrary = true }
                    } label: { Label("Load a tape", systemImage: "eject.fill") }
                    .disabled(!music.isAuthorized)
                    Button { showBreaks = true } label: { Label("Voice breaks", systemImage: "mic.fill") }
                    HStack {
                        Label("Audio output", systemImage: "airplayaudio")
                        Spacer()
                        RoutePicker(visible: true).frame(width: 34, height: 34)
                    }
                    Picker("Look", selection: $skin) {
                        Text("Pocket").tag("pocket"); Text("Deck").tag("deck")
                    }
                }
            }
            .tint(PocketArt.copper)
            .navigationTitle("Ferric")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showBreaks) {
                BreaksView().environmentObject(music).environmentObject(store)
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The faceplate with its touch targets.
struct PocketPlayer: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var deck: DeckAnimator
    @Binding var showLibrary: Bool
    @Binding var showRecorder: Bool
    @Binding var showSettings: Bool
    var doorOpen: Bool
    @State private var wheelStart: Double?
    @State private var pressed: PocketArt.KeyID?

    static let size = CGSize(width: 360, height: 780)

    var body: some View {
        let f = deck.frame
        let art = f.artwork ?? music.currentTape?.artwork
        GeometryReader { geo in
            let s = min(geo.size.width / Self.size.width, geo.size.height / Self.size.height)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawFace(&ctx, frame: f, pressed: pressed, noiseReduction: deck.noiseReduction)
                }
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawCassetteWell(&ctx, frame: f, art: art)
                }
                .scaleEffect(doorOpen ? 1.03 : 1, anchor: UnitPoint(x: PocketArt.windowRect.midX / Self.size.width, y: PocketArt.windowRect.midY / Self.size.height))
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawGlass(&ctx)
                }
                // The glass door hinges along its top edge and flips up to change the tape.
                .rotation3DEffect(.degrees(doorOpen ? 72 : 0), axis: (x: 1, y: 0, z: 0),
                                  anchor: UnitPoint(x: 0.5, y: PocketArt.windowRect.minY / Self.size.height), perspective: 0.45)

                controls(s: s, f: f)
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.75), value: doorOpen)
            .frame(width: Self.size.width * s, height: Self.size.height * s)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .background(Color(hex: 0x8E8C89))
    }

    @ViewBuilder private func controls(s: CGFloat, f: DeckFrame) -> some View {
        ForEach(PocketArt.keys) { key in
            hit(key.rect.insetBy(dx: -4, dy: -6), s: s, label: key.label) {
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                deck.sounds.play(.keyDown)
                pressed = key.id
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { if pressed == key.id { pressed = nil } }
                switch key.id {
                case .stop:
                    if f.isPlaying || f.seek != 0 {
                        deck.sounds.play(.keyUp, after: 0.09)   // the latched button pops back up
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
        hit(PocketArt.windowRect, s: s, label: "Cassette door, \(f.title)") {
            showLibrary = true
        }
        .accessibilityHint("Flips the door up to change the tape")

        hit(PocketArt.counterRect.insetBy(dx: -10, dy: -10), s: s, label: "Counter, \(PocketArt.clock(f.time))") {
            UISelectionFeedbackGenerator().selectionChanged()
            showSettings = true
        }
        .accessibilityHint("Opens the song and tape settings")

        // Thumbwheel: drag up or down to set the hiss.
        Color.clear
            .contentShape(Rectangle())
            .frame(width: 60 * s, height: 110 * s)
            .position(x: PocketArt.wheelRect.midX * s, y: PocketArt.wheelRect.midY * s)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { g in
                        if wheelStart == nil { wheelStart = deck.hissLevel; UISelectionFeedbackGenerator().selectionChanged() }
                        let v = min(1, max(0, (wheelStart ?? 0) - g.translation.height / (200 * s)))
                        if Int(v * 20) != Int(deck.hissLevel * 20) { UISelectionFeedbackGenerator().selectionChanged() }   // detents
                        deck.hissLevel = v
                    }
                    .onEnded { _ in wheelStart = nil }
            )
            .accessibilityElement()
            .accessibilityLabel("Hiss wheel")
            .accessibilityValue("\(Int(deck.hissLevel * 100))")
            .accessibilityAdjustableAction { dir in
                deck.hissLevel = min(1, max(0, deck.hissLevel + (dir == .increment ? 0.1 : -0.1)))
            }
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
    enum KeyID: String, Hashable { case rec, stop, rew, ff, play }
    struct Key: Identifiable { let id: KeyID; let rect: CGRect; let label: String; let caption: String }

    // Measured from the artwork (px / 3).
    static let keys: [Key] = [
        Key(id: .rec, rect: CGRect(x: 45.3, y: 494, width: 43.4, height: 66.3), label: "Record a voice break", caption: "REC"),
        Key(id: .stop, rect: CGRect(x: 101.3, y: 494, width: 43.4, height: 66.3), label: "Stop or eject", caption: "STOP"),
        Key(id: .rew, rect: CGRect(x: 157, y: 494, width: 43.7, height: 66.3), label: "Rewind", caption: "REW"),
        Key(id: .ff, rect: CGRect(x: 213, y: 494, width: 43.3, height: 66.3), label: "Fast forward", caption: "FF"),
        Key(id: .play, rect: CGRect(x: 268.7, y: 494, width: 43.6, height: 66.3), label: "Play", caption: "PLAY"),
    ]

    static let face = UIImage(named: "pocket-face.jpg")
    static let windowRect = CGRect(x: 79, y: 99.7, width: 204.3, height: 265.3)
    static let windowRadius: CGFloat = 22
    static let counterRect = CGRect(x: 136.7, y: 397.7, width: 87, height: 22.3)
    static let wheelRect = CGRect(x: 40, y: 657, width: 17, height: 78)
    static let nrLED = CGPoint(x: 283.7, y: 703.7), playLED = CGPoint(x: 310.3, y: 703.7)
    // The cassette (240 × 380 of its own) sits centred in the window.
    static let cassetteScale: CGFloat = 0.64
    static let cassetteOrigin = CGPoint(x: windowRect.midX - 120 * cassetteScale, y: windowRect.midY - 190 * cassetteScale)

    // Palette
    static let text = Color(hex: 0xEFE9E2), textDim = Color(hex: 0xB5ACA3), textFaint = Color(hex: 0x9B928A)
    static let copper = Color(hex: 0xC8794A)
    static let etch = Color(hex: 0x2B2927)
    static let labelWhite = Color(hex: 0xF4F2EE)
    static let hubWhite = Color(hex: 0xE9E6DF)

    static let silver = Gradient(colors: [Color(hex: 0xE6E3DD), Color(hex: 0xA9A59E)])
    static let shellGrad = Gradient(stops: [.init(color: Color(hex: 0x2A2A2C), location: 0), .init(color: Color(hex: 0x232325), location: 0.6),
                                           .init(color: Color(hex: 0x1B1B1D), location: 1)])
    static let tape = Gradient(stops: [.init(color: Color(hex: 0x4A2C1C), location: 0.6), .init(color: Color(hex: 0x2A170D), location: 0.94),
                                      .init(color: Color(hex: 0x160C07), location: 1)])

    /// Dark lettering etched into the steel.
    static func etched(_ s: String, _ size: CGFloat, _ weight: Font.Weight = .semibold, tracking: CGFloat = 1, opacity: Double = 0.6) -> Text {
        Text(s).font(.system(size: size, weight: weight)).tracking(tracking).foregroundColor(etch.opacity(opacity))
    }

    /// The faceplate, button symbols and states, etching, counter and lights.
    static func drawFace(_ ctx: inout GraphicsContext, frame f: DeckFrame, pressed: KeyID?, noiseReduction: Int) {
        if let face { ctx.draw(Image(uiImage: face), in: CGRect(origin: .zero, size: PocketPlayer.size)) }

        ctx.draw(etched("FERRIC", 11, .heavy, tracking: 5, opacity: 0.55), at: CGPoint(x: 180, y: 450))
        ctx.draw(etched("STEREO CASSETTE PLAYER", 6.5, .medium, tracking: 1.6, opacity: 0.6), at: CGPoint(x: 180, y: 464))

        for key in keys {
            let latched = (key.id == .play && f.isPlaying) || (key.id == .ff && f.seek > 0) || (key.id == .rew && f.seek < 0)
            let down = latched || pressed == key.id
            let r = key.rect.insetBy(dx: 3, dy: 3)
            if down {
                // A pushed-in button: darker, with its top lip in shadow.
                ctx.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(.black.opacity(0.22)))
                ctx.fill(Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: 5), cornerRadius: 3),
                         with: .linearGradient(Gradient(colors: [.black.opacity(0.35), .clear]), startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.minY + 5)))
            }
            let ink = key.id == .rec ? Color(hex: 0xC8322A) : (key.id == .play ? Color(hex: 0x4E220E) : Color(hex: 0x2F2C2A))
            ctx.drawLayer { l in
                l.translateBy(x: key.rect.midX, y: key.rect.midY + (down ? 1.5 : 0))
                l.scaleBy(x: 1.15, y: 1.15)
                l.fill(symbol(key.id, at: .zero), with: .color(ink.opacity(key.id == .rec ? 0.95 : 0.75)))
            }
            ctx.draw(etched(key.caption, 7.5, opacity: 0.8), at: CGPoint(x: key.rect.midX, y: key.rect.maxY + 11.5))
        }

        // Counter: elapsed time in white figures on the black drum.
        ctx.draw(Text(clock(f.time)).font(.system(size: 15, weight: .semibold, design: .monospaced)).foregroundColor(Color(hex: 0xEDEAE4)),
                 at: CGPoint(x: counterRect.midX, y: counterRect.midY + 0.5))

        // Lights and their etching; the hiss wheel's label.
        let nrOn = noiseReduction > 0
        led(&ctx, nrLED, on: nrOn, lit: Color(hex: 0x6BE38A))
        led(&ctx, playLED, on: f.isPlaying || f.seek != 0, lit: Color(hex: 0xFF7A3D))
        ctx.draw(etched(noiseReduction == 2 ? "NR+" : "NR", 7, opacity: 0.75), at: CGPoint(x: nrLED.x, y: nrLED.y + 18.5))
        ctx.draw(etched("PLAY", 7, opacity: 0.75), at: CGPoint(x: playLED.x, y: playLED.y + 18.5))
        ctx.draw(etched("HISS", 7, opacity: 0.75), at: CGPoint(x: wheelRect.maxX + 15, y: wheelRect.midY - 2), anchor: .leading)
    }

    static func led(_ ctx: inout GraphicsContext, _ c: CGPoint, on: Bool, lit: Color) {
        guard on else { return }   // unlit, the artwork's own lens shows
        ctx.drawLayer { l in
            l.addFilter(.blur(radius: 4))
            l.fill(Path(ellipseIn: CGRect(x: c.x - 7, y: c.y - 7, width: 14, height: 14)), with: .color(lit.opacity(0.75)))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)), with: .color(lit))
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 2.2, y: c.y - 3, width: 3, height: 2)), with: .color(.white.opacity(0.7)))
    }

    /// The dark well behind the glass, and the cassette in it.
    static func drawCassetteWell(_ ctx: inout GraphicsContext, frame f: DeckFrame, art: UIImage?) {
        let well = Path(roundedRect: windowRect, cornerRadius: windowRadius)
        ctx.fill(well, with: .color(Color(hex: 0x0B0A0A)))
        ctx.drawLayer { c in
            c.clip(to: well)
            c.translateBy(x: cassetteOrigin.x, y: cassetteOrigin.y)
            c.scaleBy(x: cassetteScale, y: cassetteScale)
            drawCassette(&c, frame: f, art: art)
        }
        // Soft shadow where the well meets the frame
        ctx.stroke(well, with: .color(.black.opacity(0.6)), lineWidth: 3)
    }

    /// The smoked glass door: tint, its reflection and a thin edge.
    static func drawGlass(_ ctx: inout GraphicsContext) {
        let glass = Path(roundedRect: windowRect, cornerRadius: windowRadius)
        ctx.fill(glass, with: .linearGradient(Gradient(colors: [Color(hex: 0x1C1A19, opacity: 0.22), Color(hex: 0x0B0A0A, opacity: 0.45)]),
                                              startPoint: CGPoint(x: 0, y: windowRect.minY), endPoint: CGPoint(x: 0, y: windowRect.maxY)))
        ctx.fill(glass, with: .linearGradient(Gradient(stops: [.init(color: .white.opacity(0), location: 0.20), .init(color: .white.opacity(0.16), location: 0.26),
                                                                .init(color: .white.opacity(0.04), location: 0.42), .init(color: .white.opacity(0), location: 0.47)]),
                                              startPoint: CGPoint(x: windowRect.minX, y: windowRect.minY),
                                              endPoint: CGPoint(x: windowRect.maxX, y: windowRect.maxY)))
        ctx.stroke(Path(roundedRect: windowRect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: windowRadius - 0.5), with: .color(.white.opacity(0.18)), lineWidth: 1)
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

    static func drawCassette(_ ctx: inout GraphicsContext, frame f: DeckFrame, art: UIImage?) {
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
        let labelRect = CGRect(x: 14, y: 14, width: 176, height: 352)
        let label = Path(roundedRect: labelRect, cornerRadius: 5)
        ctx.fill(label, with: .color(Color(hex: 0x141415)))
        // A picture label: the album (or playlist) artwork printed across it, darkened so the lettering reads.
        if let art {
            ctx.drawLayer { l in
                l.clip(to: label)
                let k = max(labelRect.width / art.size.width, labelRect.height / art.size.height)
                let w = art.size.width * k, h = art.size.height * k
                l.draw(Image(uiImage: art), in: CGRect(x: labelRect.midX - w / 2, y: labelRect.midY - h / 2, width: w, height: h))
                l.fill(label, with: .linearGradient(Gradient(colors: [.black.opacity(0.25), .black.opacity(0.55)]),
                                                    startPoint: CGPoint(x: 0, y: labelRect.minY), endPoint: CGPoint(x: 0, y: labelRect.maxY)))
            }
        }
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

// MARK: - Audio output picker

private struct RoutePicker: UIViewRepresentable {
    var visible = false
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = visible ? UIColor(red: 0.78, green: 0.47, blue: 0.29, alpha: 1) : .clear
        v.activeTintColor = visible ? .systemGreen : .clear
        v.prioritizesVideoDevices = false
        return v
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
