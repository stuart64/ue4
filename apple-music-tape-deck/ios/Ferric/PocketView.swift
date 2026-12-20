import SwiftUI
import UIKit
import AVKit

/// "Ferric Pocket": a full-screen personal cassette player whose door is almost all tape, like a Walkman-style portable.
/// Laid out in a 360 × 780 design space (the same coordinates as preview/pocket.html) and scaled to fit.
/// The brushed aluminium, keys and thumbwheel are rendered artwork (Art/); the light on the metal and glass moves as
/// you tilt the phone. The cassette, spools, tape, counter, switches and lights are drawn live.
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
                    if music.spool {
                        Toggle("Bend the pitch too (can stutter)", isOn: $music.bendPitch)
                    }
                    Toggle("Wobble when the phone is jolted", isOn: $music.wobbleOnShake)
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

/// The player: a big cassette behind a glass door, with the transport buttons and small switches underneath.
struct PocketPlayer: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var deck: DeckAnimator
    @Binding var showLibrary: Bool
    @Binding var showRecorder: Bool
    @Binding var showSettings: Bool
    var doorOpen: Bool
    @StateObject private var light = MotionLight()
    @State private var wheelStart: Double?
    @State private var pressed: PocketArt.KeyID?

    static let size = CGSize(width: 360, height: 780)

    var body: some View {
        let f = deck.frame
        let art = f.artwork ?? music.currentTape?.artwork
        let tilt = light.tilt
        GeometryReader { geo in
            let s = min(geo.size.width / Self.size.width, geo.size.height / Self.size.height)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawBody(&ctx, frame: f, tilt: tilt, pressed: pressed, tapeType: deck.tapeType, noiseReduction: deck.noiseReduction, hiss: deck.hissLevel)
                }
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawCassetteWell(&ctx, frame: f, art: art)
                }
                .scaleEffect(doorOpen ? 1.02 : 1, anchor: UnitPoint(x: 0.5, y: PocketArt.windowRect.midY / Self.size.height))
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    PocketArt.drawGlass(&ctx, tilt: tilt)
                }
                // The glass door hinges along its top edge and flips up to change the tape.
                .rotation3DEffect(.degrees(doorOpen ? 70 : 0), axis: (x: 1, y: 0, z: 0),
                                  anchor: UnitPoint(x: 0.5, y: PocketArt.windowRect.minY / Self.size.height), perspective: 0.4)

                controls(s: s, f: f)
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.75), value: doorOpen)
            .frame(width: Self.size.width * s, height: Self.size.height * s)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .background(Color(hex: 0x0E0D0C))
        .onAppear {
            light.onJolt = { [weak m = music, weak d = deck] strength in
                d?.jolt(strength: strength)
                m?.wobble(strength: strength)
            }
            light.start()
        }
        .onDisappear { light.stop() }
    }

    @ViewBuilder private func controls(s: CGFloat, f: DeckFrame) -> some View {
        ForEach(PocketArt.keys) { key in
            hit(key.rect.insetBy(dx: -6, dy: -6), s: s, label: key.label) {
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                deck.sounds.play(.keyDown)
                pressed = key.id
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { if pressed == key.id { pressed = nil } }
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
        hit(PocketArt.windowRect, s: s, label: "Cassette door, \(f.title)") {
            showLibrary = true
        }
        .accessibilityHint("Flips the door up to change the tape")

        hit(PocketArt.counterRect.insetBy(dx: -8, dy: -10), s: s, label: "Counter, \(PocketArt.clock(f.time))") {
            UISelectionFeedbackGenerator().selectionChanged()
            showSettings = true
        }
        .accessibilityHint("Opens the song and tape settings")

        // Slide switches: tap to move to the next position.
        hit(PocketArt.tapeSwitch.insetBy(dx: -6, dy: -12), s: s, label: "Tape type, \(["Normal", "Chrome", "Metal"][deck.tapeType])") {
            UISelectionFeedbackGenerator().selectionChanged()
            deck.tapeType = (deck.tapeType + 1) % 3
        }
        hit(PocketArt.nrSwitch.insetBy(dx: -6, dy: -12), s: s, label: "Noise reduction, \(["Off", "NR", "NR plus"][deck.noiseReduction])") {
            UISelectionFeedbackGenerator().selectionChanged()
            deck.noiseReduction = (deck.noiseReduction + 1) % 3
        }

        // Thumbwheel: drag up or down to set the hiss.
        Color.clear
            .contentShape(Rectangle())
            .frame(width: 56 * s, height: 90 * s)
            .position(x: PocketArt.wheelRect.midX * s, y: PocketArt.wheelRect.midY * s)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { g in
                        if wheelStart == nil { wheelStart = deck.hissLevel; UISelectionFeedbackGenerator().selectionChanged() }
                        let v = min(1, max(0, (wheelStart ?? 0) - g.translation.height / (160 * s)))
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
    struct Key: Identifiable {
        let id: KeyID; let rect: CGRect; let label: String
        var image: UIImage? { UIImage(named: "pocket-button-\(id.rawValue)") }
    }

    // Design space 360 × 780. The door clears the Dynamic Island; everything you press sits underneath it.
    static let doorFrame = CGRect(x: 14, y: 54, width: 332, height: 512)
    static let windowRect = CGRect(x: 18, y: 58, width: 324, height: 504)
    static let windowRadius: CGFloat = 16
    // The cassette (240 × 380 of its own) nearly fills the window.
    static let cassetteScale: CGFloat = 1.3
    static let cassetteOrigin = CGPoint(x: windowRect.midX - 120 * cassetteScale, y: windowRect.midY - 190 * cassetteScale)
    static let counterRect = CGRect(x: 264, y: 576, width: 74, height: 22)
    // Transport buttons: the rendered buttons at 0.85 size, in a row under the door.
    static let buttonSize = CGSize(width: 36.8, height: 56.4)
    static let keys: [Key] = {
        let ids: [(KeyID, String)] = [(.rec, "Record a voice break"), (.stop, "Stop or eject"), (.rew, "Rewind"), (.ff, "Fast forward"), (.play, "Play")]
        return ids.enumerated().map { i, k in
            Key(id: k.0, rect: CGRect(x: 59.5 + CGFloat(i) * 50.8, y: 612, width: buttonSize.width, height: buttonSize.height), label: k.1)
        }
    }()
    static let tapeSwitch = CGRect(x: 22, y: 694, width: 70, height: 11)
    static let nrSwitch = CGRect(x: 112, y: 694, width: 70, height: 11)
    static let wheelRect = CGRect(x: 318, y: 682, width: 16, height: 56)
    static let nrLED = CGPoint(x: 216, y: 699), playLED = CGPoint(x: 246, y: 699)

    static let plate = UIImage(named: "pocket-plate.jpg")
    static let wheel = UIImage(named: "pocket-wheel")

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

    /// Dark lettering etched into the aluminium.
    static func etched(_ s: String, _ size: CGFloat, _ weight: Font.Weight = .semibold, tracking: CGFloat = 1, opacity: Double = 0.7) -> Text {
        Text(s).font(.system(size: size, weight: weight)).tracking(tracking).foregroundColor(etch.opacity(opacity))
    }

    static var bodyPath: Path { Path(CGRect(x: 0, y: 0, width: 360, height: 780)) }

    /// Keys, the aluminium body and its moving light, door frame, etching, counter, switches, lights and wheel.
    static func drawBody(_ ctx: inout GraphicsContext, frame f: DeckFrame, tilt: CGPoint, pressed: KeyID?, tapeType: Int, noiseReduction: Int, hiss: Double) {
        // Brushed aluminium body
        let body = bodyPath
        ctx.drawLayer { l in
            l.clip(to: body)
            if let plate { l.draw(Image(uiImage: plate), in: CGRect(x: 0, y: 0, width: 360, height: 780)) }
            // Moving light. Brushed metal throws a streak across its grain, so the highlight is a wide
            // horizontal band that slides up and down as you tilt, plus a soft bloom that follows left and right.
            let bandY = 390 - tilt.y * 470
            l.fill(Path(CGRect(x: 0, y: bandY - 160, width: 360, height: 320)),
                   with: .linearGradient(Gradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.38), location: 0.5),
                                                          .init(color: .white.opacity(0), location: 1)]),
                                         startPoint: CGPoint(x: 0, y: bandY - 160), endPoint: CGPoint(x: 0, y: bandY + 160)))
            let bloom = CGPoint(x: 180 + tilt.x * 320, y: bandY)
            l.fill(Path(CGRect(x: 0, y: 0, width: 360, height: 780)),
                   with: .radialGradient(Gradient(colors: [.white.opacity(0.32), .white.opacity(0)]), center: bloom, startRadius: 0, endRadius: 260))
            // Darker away from the light
            l.fill(Path(CGRect(x: 0, y: 0, width: 360, height: 780)),
                   with: .linearGradient(Gradient(colors: [.black.opacity(0.22), .clear, .black.opacity(0.28)]),
                                         startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 360, y: 0)))
        }

        // Door frame, a dark bevel round the glass
        let frame = Path(roundedRect: doorFrame, cornerRadius: windowRadius + 4)
        ctx.fill(frame, with: .linearGradient(Gradient(colors: [Color(hex: 0x3A3836), Color(hex: 0x1A1918)]),
                                              startPoint: CGPoint(x: 0, y: doorFrame.minY), endPoint: CGPoint(x: 0, y: doorFrame.maxY)))
        ctx.stroke(Path(roundedRect: doorFrame.insetBy(dx: -0.5, dy: -0.5), cornerRadius: windowRadius + 4.5), with: .color(.white.opacity(0.35)), lineWidth: 1)

        // Etching
        ctx.draw(etched("FERRIC", 11, .heavy, tracking: 4.5, opacity: 0.65), at: CGPoint(x: 22, y: 582), anchor: .leading)
        ctx.draw(etched("STEREO CASSETTE PLAYER", 6, .medium, tracking: 1.4, opacity: 0.55), at: CGPoint(x: 22, y: 596), anchor: .leading)

        // Transport buttons. A latched or pressed button is pushed in: darker, its top lip in shadow.
        for key in keys {
            let r = key.rect
            if let img = key.image {
                ctx.draw(Image(uiImage: img), in: r.insetBy(dx: -r.width * 10 / 130, dy: -r.height * 10 / 199))
            }
            let latched = (key.id == .play && f.isPlaying) || (key.id == .ff && f.seek > 0) || (key.id == .rew && f.seek < 0)
            let down = latched || pressed == key.id
            let face = r.insetBy(dx: 2.5, dy: 2.5)
            if down {
                ctx.fill(Path(roundedRect: face, cornerRadius: 5), with: .color(.black.opacity(0.22)))
                ctx.fill(Path(roundedRect: CGRect(x: face.minX, y: face.minY, width: face.width, height: 5), cornerRadius: 3),
                         with: .linearGradient(Gradient(colors: [.black.opacity(0.35), .clear]), startPoint: CGPoint(x: 0, y: face.minY), endPoint: CGPoint(x: 0, y: face.minY + 5)))
            }
            let ink = key.id == .rec ? Color(hex: 0xC8322A) : (key.id == .play ? Color(hex: 0x4E220E) : Color(hex: 0x2F2C2A))
            ctx.drawLayer { l in
                l.translateBy(x: r.midX, y: r.midY + (down ? 1.5 : 0))
                l.fill(symbol(key.id, at: .zero), with: .color(ink.opacity(key.id == .rec ? 0.95 : 0.75)))
            }
        }

        // Counter window: the time in white on black. Tap it for settings.
        let cw = Path(roundedRect: counterRect, cornerRadius: 4)
        ctx.fill(cw, with: .color(Color(hex: 0x0D0C0C)))
        ctx.stroke(cw, with: .color(.white.opacity(0.5)), lineWidth: 1)
        ctx.draw(Text(clock(f.time)).font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundColor(Color(hex: 0xEDEAE4)),
                 at: CGPoint(x: counterRect.midX, y: counterRect.midY + 0.5))

        // Slide switches with their positions etched underneath
        slideSwitch(&ctx, tapeSwitch, title: "TAPE", stops: ["NORM", "CrO2", "METAL"], at: tapeType)
        slideSwitch(&ctx, nrSwitch, title: "NR", stops: ["OFF", "NR", "NR+"], at: noiseReduction)

        // Lights
        led(&ctx, nrLED, on: noiseReduction > 0, lit: Color(hex: 0x6BE38A))
        led(&ctx, playLED, on: f.isPlaying || f.seek != 0, lit: Color(hex: 0xFF7A3D))
        ctx.draw(etched("NR", 6, opacity: 0.6), at: CGPoint(x: nrLED.x, y: nrLED.y + 13))
        ctx.draw(etched("PLAY", 6, opacity: 0.6), at: CGPoint(x: playLED.x, y: playLED.y + 13))

        // Thumbwheel in its slot; its ridges catch the light as it turns.
        if let wheel { ctx.draw(Image(uiImage: wheel), in: wheelRect) }
        let turn = (hiss * 8).truncatingRemainder(dividingBy: 1)
        ctx.drawLayer { l in
            l.clip(to: Path(roundedRect: wheelRect.insetBy(dx: 3, dy: 5), cornerRadius: 6))
            for i in 0..<6 {
                let y = wheelRect.minY + 5 + (Double(i) + turn) / 6 * (wheelRect.height - 10)
                l.fill(Path(CGRect(x: wheelRect.minX, y: y, width: wheelRect.width, height: 1.2)), with: .color(.white.opacity(0.25)))
            }
        }
        ctx.drawLayer { l in
            l.translateBy(x: wheelRect.minX - 8, y: wheelRect.midY)
            l.rotate(by: .degrees(-90))
            l.draw(etched("HISS", 6, opacity: 0.6), at: .zero, anchor: .center)
        }
    }

    static func slideSwitch(_ ctx: inout GraphicsContext, _ r: CGRect, title: String, stops: [String], at pos: Int) {
        ctx.draw(etched(title, 6, .bold, tracking: 1.2, opacity: 0.65), at: CGPoint(x: r.minX, y: r.minY - 8), anchor: .leading)
        let slot = Path(roundedRect: r, cornerRadius: r.height / 2)
        ctx.fill(slot, with: .color(Color(hex: 0x151413)))
        ctx.stroke(slot, with: .color(.white.opacity(0.45)), lineWidth: 0.8)
        let step = (r.width - 22) / CGFloat(stops.count - 1)
        let knob = CGRect(x: r.minX + 1 + step * CGFloat(pos), y: r.minY - 2, width: 20, height: r.height + 4)
        ctx.fill(Path(roundedRect: knob, cornerRadius: 3),
                 with: .linearGradient(Gradient(colors: [Color(hex: 0xE4E1DC), Color(hex: 0x9C9893)]), startPoint: CGPoint(x: 0, y: knob.minY), endPoint: CGPoint(x: 0, y: knob.maxY)))
        for i in 0..<3 {
            let x = knob.midX - 4 + CGFloat(i) * 4
            ctx.fill(Path(CGRect(x: x, y: knob.minY + 3, width: 1, height: knob.height - 6)), with: .color(.black.opacity(0.3)))
        }
        for (i, name) in stops.enumerated() {
            ctx.draw(etched(name, 5.5, opacity: i == pos ? 0.8 : 0.5), at: CGPoint(x: r.minX + 11 + step * CGFloat(i), y: r.maxY + 9))
        }
    }

    static func led(_ ctx: inout GraphicsContext, _ c: CGPoint, on: Bool, lit: Color) {
        if on {
            ctx.drawLayer { l in
                l.addFilter(.blur(radius: 3.5))
                l.fill(Path(ellipseIn: CGRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12)), with: .color(lit.opacity(0.75)))
            }
        }
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3.2, y: c.y - 3.2, width: 6.4, height: 6.4)), with: .color(on ? lit : Color(hex: 0x2A2625)))
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 3.7, y: c.y - 3.7, width: 7.4, height: 7.4)), with: .color(.white.opacity(0.5)), lineWidth: 0.7)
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
        ctx.stroke(well, with: .color(.black.opacity(0.6)), lineWidth: 3)
    }

    /// The smoked glass door: tint, a reflection that moves as you tilt the phone, and a thin edge.
    static func drawGlass(_ ctx: inout GraphicsContext, tilt: CGPoint) {
        let glass = Path(roundedRect: windowRect, cornerRadius: windowRadius)
        ctx.fill(glass, with: .linearGradient(Gradient(colors: [Color(hex: 0x1C1A19, opacity: 0.2), Color(hex: 0x0B0A0A, opacity: 0.4)]),
                                              startPoint: CGPoint(x: 0, y: windowRect.minY), endPoint: CGPoint(x: 0, y: windowRect.maxY)))
        let shift = CGSize(width: tilt.x * 230, height: -tilt.y * 380)
        ctx.drawLayer { l in
            l.clip(to: glass)
            l.translateBy(x: shift.width, y: shift.height)
            l.fill(Path(windowRect.insetBy(dx: -300, dy: -300)),
                   with: .linearGradient(Gradient(stops: [.init(color: .white.opacity(0), location: 0.40), .init(color: .white.opacity(0.2), location: 0.46),
                                                          .init(color: .white.opacity(0.04), location: 0.55), .init(color: .white.opacity(0), location: 0.6)]),
                                         startPoint: CGPoint(x: windowRect.minX - 200, y: windowRect.minY - 200),
                                         endPoint: CGPoint(x: windowRect.maxX + 200, y: windowRect.maxY + 200)))
        }
        ctx.stroke(Path(roundedRect: windowRect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: windowRadius - 0.5), with: .color(.white.opacity(0.16)), lineWidth: 1)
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
        // The real cover as a small square sticker, sharp and undimmed, at the top of the left column.
        if let art {
            ctx.drawLayer { l in
                l.translateBy(x: 43, y: 50)
                l.rotate(by: .degrees(-4))
                let sticker = CGRect(x: -22, y: -22, width: 44, height: 44)
                l.drawLayer { sh in
                    sh.addFilter(.shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 1))
                    sh.fill(Path(roundedRect: sticker, cornerRadius: 1.5), with: .color(Color(hex: 0xF4F2EE)))
                }
                l.draw(Image(uiImage: art), in: sticker.insetBy(dx: 2, dy: 2))
            }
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
