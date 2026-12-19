# Ferric tape deck

A cassette-deck interface for music playback, as a single `index.html` with no build step.

- Spinning reels whose tape packs grow and shrink with track progress
- Ballistic VU needles, a 3-digit tape counter, piano-key transport (Rew, Play, FF, Stop, Eject)
- Motor spin-up on Play and a pitch-dropping tape stop on Stop
- Tape character faders: wow, flutter, hiss, saturation and tape age (high-frequency loss)
- Sources: a demo loop generated in the browser, your own audio files, or Apple Music

Keys: Space play/pause, Left/Right arrows seek, E eject.

## Using Apple Music

Apple Music playback goes through Apple's MusicKit JS, which needs:

1. An Apple Developer Program membership.
2. A MusicKit key (Certificates, Identifiers & Profiles → Keys → enable MusicKit). You get a `.p8` private key, a Key ID and your Team ID.
3. A **developer token**: a JWT signed ES256 with that key, header `{"alg":"ES256","kid":"<KEY_ID>"}` and payload `{"iss":"<TEAM_ID>","iat":<now>,"exp":<now + up to 6 months>}`. You can add `"origin":["https://your-site.example"]` to lock it to your domain.
4. The page served over HTTPS from your own site (GitHub Pages, Netlify and similar work). MusicKit will not load from `file://` or from sandboxed hosts.

Open the page, choose **Apple Music**, paste the token, click **Connect** and sign in with an Apple Music subscription. You can then search the catalogue or open your library playlists.

### Limitation

Apple Music streams are DRM-protected (EME). Browsers do not let Web Audio read protected audio, so with Apple Music you get the deck, the reels, simulated meters and an added hiss layer. Wow, flutter, saturation and tape age only work on the demo and on local files.

Don't commit a developer token to a public repository; the page keeps it only in your browser's localStorage.

## iPhone app

A native SwiftUI version that plays Apple Music through MusicKit is in [`ios/`](ios/README.md).
