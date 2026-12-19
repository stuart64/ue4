import SwiftUI
import MusicKit

struct ContentView: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var deck: DeckAnimator
    @State private var showLibrary = false
    @State private var showOffer = false
    @AppStorage("skin") private var skin = "pocket"

    var body: some View {
        Group {
            if skin == "pocket" { pocketScreen } else { deckScreen }
        }
        .sheet(isPresented: $showLibrary) {
            LibraryView().environmentObject(music)
        }
        .musicSubscriptionOffer(isPresented: $showOffer)
    }

    private var skinSwitch: some View {
        Picker("Look", selection: $skin) {
            Text("Pocket").tag("pocket")
            Text("Deck").tag("deck")
        }
        .pickerStyle(.segmented)
        .frame(width: 170)
    }

    private var gates: some View {
        Group {
            if music.authStatus != .authorized {
                accessCard
            } else if !music.canPlayCatalog {
                subscriptionCard
            }
        }
    }

    private var messageLine: some View {
        Group {
            if let msg = music.message {
                Text(msg)
                    .font(.footnote)
                    .foregroundColor(Color(hex: 0xFFB36B))
                    .onTapGesture { music.message = nil }
            }
        }
    }

    // MARK: Pocket player

    private var pocketScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack { Spacer(); skinSwitch }
                gates
                PocketView(showLibrary: $showLibrary, doorOpen: showLibrary)
                    .padding(.horizontal, 6)
                    .padding(.top, 12)
                messageLine
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(
            RadialGradient(colors: [Color(hex: 0x34302D), Color(hex: 0x151312)], center: UnitPoint(x: 0.5, y: 0.18), startRadius: 0, endRadius: 560)
                .ignoresSafeArea()
        )
    }

    // MARK: Deck

    private var deckScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center) {
                    Text("Ferric")
                        .font(.system(size: 40, weight: .heavy))
                        .foregroundColor(Color(hex: 0xF3ECE4))
                    Spacer()
                    skinSwitch
                }
                .padding(.top, 8)

                gates

                deckBody

                messageLine

                Button {
                    showLibrary = true
                } label: {
                    Label("Load a tape", systemImage: "eject.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(.ferricAccent)
                .disabled(music.authStatus != .authorized)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(
            RadialGradient(colors: [Color(hex: 0x3A2A22), .ferricGround], center: .top, startRadius: 0, endRadius: 700)
                .ignoresSafeArea()
        )
    }

    private var deckBody: some View {
        let f = deck.frame
        return HStack(spacing: 0) {
            WoodCheek()
            VStack(spacing: 14) {
                HStack {
                    (Text("FERRIC") + Text("·").foregroundColor(.ferricAccent) + Text("90"))
                        .font(.system(size: 20, weight: .heavy))
                    Spacer()
                    Circle()
                        .fill(f.isPlaying ? Color(hex: 0xFF3B14) : Color(hex: 0x5A1C0C))
                        .frame(width: 10, height: 10)
                        .shadow(color: f.isPlaying ? .ferricAccent : .clear, radius: 5)
                    Text("Play").font(.footnote)
                }
                .foregroundColor(.ferricInk)

                CassetteView(frame: f)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [Color(hex: 0x0E0D0C), Color(hex: 0x22201D)], startPoint: .top, endPoint: .bottom)))

                HStack(spacing: 8) {
                    VUMeter(db: f.vuL, channel: "L", lit: f.isPlaying)
                    VUMeter(db: f.vuR, channel: "R", lit: f.isPlaying)
                }

                HStack {
                    TapeCounter(value: f.counter)
                        .onTapGesture { deck.resetCounter() }
                        .accessibilityHint("Tap to reset")
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(format(f.time)).font(.system(size: 20, weight: .semibold).monospacedDigit())
                        Text("-" + format(max(0, f.duration - f.time))).font(.footnote.monospacedDigit())
                    }
                    .foregroundColor(Color(hex: 0xFFB36B))
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x0C0B0A)))

                keys

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Hiss").font(.footnote.weight(.semibold))
                        Spacer()
                        Text("\(Int(deck.hissLevel * 100))").font(.footnote.monospacedDigit())
                    }
                    Slider(value: $deck.hissLevel, in: 0...1)
                        .tint(Color(hex: 0x141210))
                        .accessibilityLabel("Hiss level")
                }
                .foregroundColor(Color(hex: 0x2D2A26))
            }
            .padding(14)
            .background(BrushedAluminium())
            WoodCheek()
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.55), radius: 24, y: 18)
    }

    private var keys: some View {
        let f = deck.frame
        return HStack(spacing: 5) {
            PianoKey(symbol: "circle.fill", label: "Noise", latched: deck.noiseLatched, tint: .ferricRed) {
                deck.noiseLatched.toggle()
            }
            PianoKey(symbol: "backward.fill", label: "Rew", latched: f.seek < 0) {
                music.wind(forward: false)
            }
            PianoKey(symbol: "play.fill", label: "Play", latched: f.isPlaying) {
                Task { await music.play() }
            }
            PianoKey(symbol: "forward.fill", label: "FF", latched: f.seek > 0) {
                music.wind(forward: true)
            }
            PianoKey(symbol: "stop.fill", label: "Stop") {
                music.stop()
            }
            PianoKey(symbol: "eject.fill", label: "Eject") {
                music.stop()
                showLibrary = true
            }
        }
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x141210)))
        .contextMenu {
            Button("Previous track") { Task { await music.previous() } }
            Button("Next track") { Task { await music.next() } }
        }
    }

    // MARK: Gates

    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connect Apple Music").font(.headline)
            Text("Ferric plays your Apple Music library and the full catalogue through the deck.")
                .font(.subheadline).foregroundColor(.secondary)
            Button("Allow access") { Task { await music.requestAccess() } }
                .buttonStyle(.borderedProminent).tint(.ferricAccent)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
    }

    private var subscriptionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("No Apple Music subscription found").font(.headline)
            Text("You can browse, but playing catalogue songs needs an active subscription.")
                .font(.subheadline).foregroundColor(.secondary)
            if music.canOfferSubscription {
                Button("See Apple Music offer") { showOffer = true }
                    .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
    }

    private func format(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}
