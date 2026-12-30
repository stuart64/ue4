# Melee

A karate fight you play by ear. Press buttons on a game controller to punch and kick an
opponent, and hear it built live from your own recordings. There are no visuals of the fight,
only a control panel for the sounds.

Runs as a standalone app, a VST3 instrument, and an Audio Unit on macOS. Built with JUCE 8;
SDL 3 reads the controller.

## Build

Needs CMake 3.22 or newer and a C++ compiler (Xcode on macOS, Visual Studio 2022 on Windows).
JUCE and SDL download themselves the first time.

    cmake -B build -DCMAKE_BUILD_TYPE=Release
    cmake --build build --config Release --parallel

The results are in `build/Melee_artefacts/Release/`. On Linux, install JUCE's usual packages first
(ALSA, X11, Xrandr, Xinerama, Xcursor, freetype, fontconfig) plus `libudev-dev`.

## Controls

| Move | Xbox / PlayStation | Key | MIDI hit |
|---|---|---|---|
| Jab | X / Square | J | 36 |
| Cross | Y / Triangle | I | 37 |
| Uppercut | RB / R1 | O | 38 |
| Front kick | A / Cross | K | 39 |
| Roundhouse | B / Circle | L | 40 |
| Spin kick | RT / R2 | P | 41 |
| Body fall | View / Share | N | 42 |
| Footstep | left stick, while moving | M | 43 |

| While playing | Controller | Key |
|---|---|---|
| Step away / step in | left stick | A / D |
| Defend up, down, left, right | D-pad | arrow keys |
| Opponent blocks | hold LB / L1 | hold G |
| Hit harder | squeeze LT / L2 | hold Shift |
| Bend pitch, up to an octave | right stick | |
| Record to WAV | Menu / Options | R |

Step back and strikes start to miss: the uppercut first, then punches, then kicks. The opponent
also blocks now and then (**Opponent guard**), and falls when stamina runs out (**Knockdowns**).

### The opponent's attacks

You hear each attack before it lands, and defend by pressing the direction it comes from. Your first
press counts. Get it right and it is blocked, and the opponent can't guard for a second, so hit back.
Get it wrong, or too late, and you are hit.

- **Left** and **right** come from that speaker, so use headphones or stereo speakers.
- **Up** and **down** are pitched higher and lower, because stereo can't place a sound above or below
  you. Give them clearly different samples to make them easier to tell apart.
- **Time to contact** on each direction sets how much warning you get. It starts at 800 ms and goes up to two seconds.
- **Opponent attacks** sets how often they come. At 0 % they never do. The opponent waits for you to
  make a move, and stops after eight seconds without one.

In these four banks Whoosh, Gi and Kiai are the warning; Impact, Body and Reaction play when you are
hit (Reaction is your own voice), and Block plays when you defend.

The controller works while the Melee window is open. Recordings go to `Documents/Melee Recordings`.

## Samples

Each move has seven slots, and each slot takes any number of recordings. A hit picks one at
random and never repeats the last one.

| Layer | Plays on | Starts |
|---|---|---|
| Whoosh | hit, miss, block | so that its loudest moment lands on contact |
| Gi | hit, miss, block | with the press |
| Kiai | hit, miss, block | with the press |
| Impact | hit | on contact |
| Body | hit | on contact |
| Block | block | on contact |
| Reaction | hit | 60 ms after contact |

**Shared** is the bank to fill first. Any punch, kick or opponent attack with an empty slot plays the Shared samples
through its own controls. Body fall and Footstep only play their own samples.

Drop files on a slot, or use **Load sample folder**, which sorts files by the words in their names:

    impact_01.wav            Shared, Impact
    jab_whoosh_01.wav        Jab, Whoosh
    Roundhouse/kiai 2.wav    Roundhouse, Kiai
    bodyfall_01.wav          Body fall, Impact
    footstep_03.wav          Footstep, Impact
    opponent_left_01.wav     From left, Whoosh
    opponent_up_gi_01.wav    From up, Gi

Move words: `jab cross upper front round spin fall step`. Layer words are in `Source/Moves.h`.
Loading a folder replaces only the slots it has files for.

Projects store the paths of samples, not the audio, so keep the files where they are.
Until anything is loaded, plain noise stands in so you can check the controls.

## In a DAW

Controller hits are also sent out as MIDI notes, so you can record a performance and edit it.
A miss is the hit note plus 12, a block is plus 24, and velocity is power. Opponent attacks (44 to 47: up,
down, left, right) send two notes: plus 12 when you hear it coming, then plus 36 if it lands or plus 48 if
you defend.

## Extending it

| File | Holds |
|---|---|
| `Source/Moves.h` | Tables of moves, layers, names, default timing and MIDI notes. A new row adds its parameters, slots and controls |
| `Source/Engine.*` | Sample playback, layering, room and output |
| `Source/Fight.h` | Distance, blocking, stamina, knockdowns, the opponent's attacks |
| `Source/Gamepad.*` | Controller mapping |
| `Source/PluginProcessor.*` | Parameters, sample slots, MIDI, recording, saving |
| `Source/PluginEditor.*` | The window |

A new move also needs a button in `Gamepad::poll`.

Tests: configure with `-DMELEE_TESTS=ON`, build the `MeleeTests` target and run it.

## Licences

JUCE is AGPLv3 or commercial: check its terms before distributing a closed-source build. SDL is zlib.

## Phone version

`phone/index.html` is the same fight as a single web page, with touch controls and samples recorded or
loaded on the phone. Its sample export is named so that **Load sample folder** sorts it.
`node phone/test.cjs <folder>` plays it in Chromium (needs Playwright).
