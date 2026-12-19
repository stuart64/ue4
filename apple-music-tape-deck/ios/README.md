# Ferric for iPhone

A native SwiftUI tape player for Apple Music, built on Apple's MusicKit framework. It has two looks, switched at the top of the screen:

- **Pocket** (the default): a compact gunmetal personal cassette player, barely bigger than its tape. Soft-touch keys on the top edge (Stop, Rew, FF and a copper Play), a tinted glass door showing a clear-shell cassette that tilts open when you load a tape, a knurled side wheel for hiss, and a headphone socket that picks the audio output (AirPods, Bluetooth, AirPlay). The song, progress and tape type (Normal, Chrome, Metal: less hiss as you go) sit below the player. A web preview of this look is in `preview/pocket.html`.
- **Deck**: the hi-fi cassette deck with VU meters, counter and piano keys.

Both share:

- Cassette with spinning reels, tape packs that move left to right, and reels that spin up and coast down
- Keys with haptics. Rew and FF latch and really wind through the track. On the Deck, long-press the keys for previous and next track; the Pocket has small skip buttons.
- The track title and artist are handwritten on the cassette label, with the album art beside them
- "Load a tape" shelf: search the Apple Music catalogue or pick one of your library playlists
- Hiss (fader on the Deck, thumbwheel on the Pocket) that lays tape hiss over the music
- Lock Screen and Control Center controls come from Apple's music player automatically

## What you need

- A Mac with Xcode 15 or later
- A paid Apple Developer Program membership (MusicKit for apps isn't available on free accounts)
- An iPhone on iOS 16 or later with an Apple Music subscription. The Simulator can't play Apple Music.

## Set up

1. **Register the App ID.** In the developer portal, open Certificates, Identifiers & Profiles → Identifiers → +. Make an App ID with a bundle ID such as `com.yourname.ferric`. Then on its **App Services** tab, tick **MusicKit**. No developer token is needed: iOS creates one automatically for apps with this service.
2. **Generate the project.** Install XcodeGen (`brew install xcodegen`), then in this folder:
   ```sh
   xcodegen generate
   open Ferric.xcodeproj
   ```
   If you'd rather not use XcodeGen, create a new iOS App project in Xcode (SwiftUI, iOS 16), delete its generated Swift files and drag in the `Ferric` folder. Then add the **Privacy – Media Library Usage Description** key to Info.plist.
3. **Sign it.** In the target's Signing & Capabilities tab, pick your team and set the bundle identifier to the App ID from step 1. Or fill in `DEVELOPMENT_TEAM` and `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml` before generating.
4. **Run it on your iPhone.** Choose your phone as the run destination and press Run. Allow Apple Music access when asked, then press **Eject** or **Load a tape**.

## Honest limits

- **No audio processing on Apple Music.** Apple doesn't give apps access to Apple Music audio. So wow, flutter, saturation and tape age, which the web version applies to local files, can't be applied here.
- **The VU meters are animated, not measured,** for the same reason.
- **Hiss is a separate sound.** It plays alongside the music rather than being mixed into it. It hasn't been tested on a device yet: if turning it on pauses the music, set Hiss to 0 and tell me.
- **This code hasn't been compiled yet.** It was written without access to Xcode, so the first build may throw a few small errors. Paste them back and I'll fix them.
