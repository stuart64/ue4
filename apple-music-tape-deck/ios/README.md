# Ferric for iPhone

A native SwiftUI tape player for the playlists in your music library, including Apple Music playlists you've added. It has two looks, switched at the top of the screen:

- **Pocket** (the default): a Walkman-style player filling the screen, held upright. A blue anodised body has a glass window up top with a black ribbed cassette lying on its side behind it: a picture label printed with the playing song's album artwork (or the playlist's), the actual cover as a small sticker, a silver pinstripe, white sprocket hubs side by side, a yellow 90 and the song title handwritten across the top. The spools turn and the tape runs from the left spool to the right. Below is a brushed silver panel with the counter (the time; tap it for settings), NR and Play lights, TAPE and NR slide switches, and five chunky piano keys along the bottom: Rec, Stop, Rew, FF and Play, which stay pushed in while latched. The knurled wheel on the right side sets the hiss. The body is one photo-real image made with AI image generation (`Ferric/Art/pocket-plate.jpg`), and the light on the metal and the reflection on the glass move as you tilt the phone. Tap the glass to change the tape: the door flips up from its top edge. Jolt the phone and the reels lurch and the music warbles. A web preview of this look is in `preview/pocket.html`.
- **Deck**: the hi-fi cassette deck with VU meters, counter and piano keys.

Both share:

- Cassette with spinning reels, tape packs that move left to right, and reels that spin up and coast down
- Keys with haptics. Rew and FF latch and really wind through the track. On the Deck, long-press the keys for previous and next track; on the Pocket, skip songs from the settings opened by the counter.
- The track title and artist are handwritten on the cassette label, with the album art beside them
- "Load a tape" shelf: pick one of the playlists in your music library
- Hiss (fader on the Deck, side wheel on the Pocket) that lays tape hiss over the music

## What you need

- A Mac with Xcode 15 or later
- An iPhone on iOS 16 or later with playlists in its Music app
- A free Apple ID is enough. Ferric uses Apple's MediaPlayer framework, so there is no MusicKit setup and no paid developer account. With a free account, the app stops opening after 7 days: plug the phone in and press Run in Xcode again to renew it.

## Set up

1. **Generate the project.** Install XcodeGen (`brew install xcodegen`), then in this folder:
   ```sh
   xcodegen generate
   open Ferric.xcodeproj
   ```
2. **Sign it.** In the target's Signing & Capabilities tab, tick Automatically manage signing, pick your team (a free "Personal Team" works) and set a unique bundle identifier such as `com.yourname.ferric`.
3. **Run it on your iPhone.** Turn on Developer Mode on the phone (Settings › Privacy & Security), choose the phone as the run destination and press Run. The first time, trust the developer in Settings › General › VPN & Device Management.
4. **Use it.** Allow access to your music, then press Stop/Eject, tap the door or press Load a tape, and pick a playlist.

## Tape feel

- **Rew and FF:** latch like a real deck and work from anywhere: press Rew, FF or Play at any time without Stop. Winding is quiet, runs at about 14× speed and carries on into the next or previous song.
- **Wobble:** a sharp jolt makes the reels lurch and the music warble. Apple Music audio can't be processed by apps, so the warble is made by nudging the Music app's speed for a moment; it can sound a little rough. Switch it off in the counter's settings.
- **Spool up and slow down:** the reels and motor sound spin up when you press Play and coast down on Stop, while the music starts and stops cleanly. "Bend the pitch too" (in the counter's settings, off by default) also drags the music's speed in three steps; changing the Music app's speed makes it re-time its audio, so that option can stutter.
- **Key sounds:** mechanical key clunks, the motor spinning up and winding down, a whir while winding, and the door popping open. They are generated in code and mix over the music. Switch them off below the player.
- **Tape type** (Normal, Chrome, Metal) and **noise reduction** (Off, NR, NR+) both cut the hiss; a green NR light shows on the player when noise reduction is on.

## Voice breaks

Record up to 30 seconds of your voice and have it play between songs, like a mixtape.

- Press the red **REC** key on the player (or **Voice breaks › Record a voice break**), talk, then name the clip and choose which song it plays before. It defaults to the next song.
- **Voice breaks** lists the loaded playlist's songs. Use the microphone button on a song to put a break before it (a new recording or one you already have), and swipe a break to remove it. A break before the first song plays as an intro.
- When a song ends, the music pauses, the break plays (the reels keep turning and the label shows it), then the next song starts. Press Stop, or "Skip voice break", to cut it short.
- Recordings stay on the phone, inside Ferric.

Because the songs play in the Music app, Ferric has to keep running to notice when a song ends. While a playlist with breaks is loaded, Ferric keeps a silent audio channel open so iOS lets it run in the background. With shuffle on, a break can only start once its song has begun, so you may hear a split second of the song first.

## How it plays

Ferric drives the Music app's own player. Whatever the Music app is playing shows up on the tape player, and Ferric's keys control it. Songs keep playing when you leave the app, and the Lock Screen shows the Music app's controls.

## Honest limits

- **No audio processing on Apple Music.** Apple doesn't give apps access to Apple Music audio. So wow, flutter, saturation and tape age, which the web version applies to local files, can't be applied here.
- **The VU meters are animated, not measured,** for the same reason.
- **Hiss is a separate sound.** It plays alongside the Music app rather than being mixed into the song, and is set to mix rather than interrupt. It hasn't been tested on a device yet.
- **This code hasn't been compiled yet.** It was written without access to Xcode, so the first build may throw a few small errors. Paste them back and I'll fix them.
