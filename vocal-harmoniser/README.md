# Vocal harmoniser

Sing a melody and up to six extra voices, made from your own singing, fill in the chord. A single `index.html` with no build step.

- **Chords:** follow the melody automatically, tap them live (or keys 1 to 7), or type a progression with a tempo
- **Voices:** Top, High, Double, Low, Lower and Bass, each with its own level
- **Takes:** the dry vocal is kept, so chords and voices can be changed after singing; saves a stereo WAV
- Opens existing solo-vocal recordings too

Browsers only allow the microphone on HTTPS or localhost. To run it locally:

    python3 -m http.server 8000

then open http://localhost:8000. Use wired headphones to avoid feedback and Bluetooth delay.

## How it works

YIN-style pitch tracking runs every 256 samples. Harmonies use pitch-synchronous overlap-add, which moves the pitch but keeps the vowel shape. Everything runs in an AudioWorklet in the browser; no audio is uploaded.
