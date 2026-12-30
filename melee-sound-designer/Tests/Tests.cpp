// Drives the real processor, fight rules and gamepad code without a window or a sound card.
#include <iostream>
#include <set>
#include <SDL3/SDL.h>
#include "Fight.h"
#include "Gamepad.h"
#include "PluginProcessor.h"

static int failures = 0;
static void check (bool ok, const juce::String& what)
{
    std::cout << (ok ? "  ok    " : "  FAIL  ") << what << std::endl;
    if (! ok) ++failures;
}

static constexpr double rate = 48000;

// A click at `clickAt` seconds, so the place it lands in the output shows the timing.
static juce::File makeSample (const juce::File& f, double clickAt = 0, double seconds = 0.3, double fileRate = rate)
{
    f.getParentDirectory().createDirectory();
    juce::AudioBuffer<float> b (1, (int) (seconds * fileRate));
    b.clear();
    for (int i = 0; i < 48; ++i) b.setSample (0, (int) (clickAt * fileRate) + i, 0.5f * (1.0f - (float) i / 48.0f));
    std::unique_ptr<juce::OutputStream> stream = f.createOutputStream();
    auto w = juce::WavAudioFormat().createWriterFor (stream, juce::AudioFormatWriterOptions().withSampleRate (fileRate).withNumChannels (1).withBitsPerSample (24));
    w->writeFromAudioSampleBuffer (b, 0, b.getNumSamples());
    return f;
}

struct Output { juce::AudioBuffer<float> audio; std::vector<juce::MidiMessage> midi; };
static Output run (MeleeProcessor& p, double seconds, const juce::MidiBuffer& first = {})
{
    Output out;
    const int blocks = (int) (seconds * rate / 256);
    out.audio.setSize (2, blocks * 256);
    for (int i = 0; i < blocks; ++i)
    {
        juce::AudioBuffer<float> b (out.audio.getArrayOfWritePointers(), 2, i * 256, 256);
        juce::MidiBuffer m;
        if (i == 0) m = first;
        p.processBlock (b, m);
        for (auto e : m) out.midi.push_back (e.getMessage());
    }
    return out;
}
static double peakTime (const Output& o)
{
    int at = 0;
    for (int i = 0; i < o.audio.getNumSamples(); ++i)
        if (std::abs (o.audio.getSample (0, i)) > std::abs (o.audio.getSample (0, at))) at = i;
    return at / rate;
}
static float level (const Output& o) { return o.audio.getMagnitude (0, o.audio.getNumSamples()); }
static void set (MeleeProcessor& p, const juce::String& id, float v)
{
    auto* x = p.state.getParameter (id);
    jassert (x != nullptr);
    x->setValueNotifyingHost (x->convertTo0to1 (v));
}

int main()
{
    juce::ScopedJuceInitialiser_GUI init;
    const auto dir = juce::File::createTempFile ("melee");
    dir.createDirectory();

    std::cout << "File names" << std::endl;
    const auto matches = [] (const char* name, int bank, int layer)
    {
        int b, l;
        const bool ok = MeleeProcessor::matchFileName (name, b, l);
        check ((ok ? l : -1) == layer && (! ok || b == bank), name);
    };
    matches ("Jab/Whoosh/01.wav", Jab, Whoosh);
    matches ("cross_impact_03.wav", Cross, Impact);
    matches ("RoundhouseKiai2.wav", Roundhouse, Kiai);
    matches ("Impacts/hit 01.wav", Shared, Impact);
    matches ("front_kick_block.wav", FrontKick, Block);
    matches ("front_block_kick.wav", FrontKick, Block);
    matches ("spin kick grunt.wav", SpinKick, Reaction);
    matches ("BodyFall_01.wav", Fall, Impact);
    matches ("footsteps 1.wav", Step, Impact);
    matches ("uppercut-gi.aif", Uppercut, Gi);
    matches ("opponent_left_01.wav", FromLeft, Whoosh);
    matches ("Opponent/Up/gi 2.wav", FromUp, Gi);
    matches ("opponent down upper kiai.wav", FromDown, Kiai);
    matches ("jab_left_impact.wav", Jab, Impact);
    matches ("ambience.wav", Shared, -1);

    std::cout << "Playing" << std::endl;
    auto p = std::make_unique<MeleeProcessor>();
    p->setPlayConfigDetails (0, 2, rate, 256);
    p->prepareToPlay (rate, 256);
    set (*p, "room", 0);
    for (int m = 0; m < numMoves; ++m)
        for (int l = 0; l < numLayers; ++l) { set (*p, MeleeProcessor::paramId (m, l, "random"), 0); set (*p, MeleeProcessor::paramId (m, l, "chance"), 1); }

    p->play ({ Jab, Outcome::Hit, 0.6f });
    check (level (run (*p, 1)) > 0.05f, "guide sounds play while nothing is loaded");

    const auto impact = makeSample (dir.getChildFile ("lib/impact_01.wav"));
    check (p->setSamples (Shared, Impact, { impact.getFullPathName() }).loaded == 1, "loads a wav");
    p->play ({ Jab, Outcome::Miss, 0.6f });
    check (level (run (*p, 1)) == 0.0f, "guide sounds stop once something is loaded, and a miss has no impact");
    p->play ({ Jab, Outcome::Block, 0.6f });
    check (level (run (*p, 1)) == 0.0f, "a block has no impact layer");
    p->play ({ Fall, Outcome::Hit, 0.6f });
    check (level (run (*p, 1)) == 0.0f, "a fall does not borrow a punch from the Shared bank");
    p->play ({ Cross, Outcome::Hit, 0.6f });
    auto out = run (*p, 1);
    check (level (out) > 0.1f && std::abs (peakTime (out) - 0.130) < 0.002, "impact lands at the contact time: " + juce::String (peakTime (out) * 1000, 1) + " of 130 ms");
    set (*p, "cross_impact_timing", 50);
    p->play ({ Cross, Outcome::Hit, 0.6f });
    out = run (*p, 1);
    check (std::abs (peakTime (out) - 0.180) < 0.002, "timing moves a layer: " + juce::String (peakTime (out) * 1000, 1) + " of 180 ms");
    set (*p, "cross_impact_timing", 0);

    check (out.midi.size() == 2 && out.midi[0].isNoteOn() && out.midi[0].getNoteNumber() == noteFor (Cross, Outcome::Hit) && out.midi[1].isNoteOff(), "a controller hit leaves as a note on and off");
    juce::MidiBuffer note;
    note.addEvent (juce::MidiMessage::noteOn (1, noteFor (Cross, Outcome::Hit), 0.6f), 100);
    out = run (*p, 1, note);
    check (std::abs (peakTime (out) - 0.130 - 100 / rate) < 0.002 && out.midi.empty(), "the same note played back lands on time and is not echoed");
    Hit seen;
    check (p->nextMidiHit (seen) && seen.move == Cross, "the window is told about MIDI hits");

    p->setSamples (Shared, Impact, {});
    for (double clickAt : { 0.05, 0.5 })
    {
        p->setSamples (Shared, Whoosh, { makeSample (dir.getChildFile ("w" + juce::String (clickAt) + ".wav"), clickAt, 0.8).getFullPathName() });
        p->play ({ Roundhouse, Outcome::Miss, 0.6f });
        const auto t = peakTime (run (*p, 1.5));
        check (std::abs (t - 0.210) < 0.002, "whoosh peak at " + juce::String (clickAt * 1000) + " ms in the file lands on contact: " + juce::String (t * 1000, 1) + " of 210 ms");
    }
    p->setSamples (Shared, Whoosh, {});
    p->setSamples (Jab, Impact, { makeSample (dir.getChildFile ("r.wav"), 0.1, 0.4, 44100).getFullPathName() });
    p->play ({ Jab, Outcome::Hit, 0.6f });
    const auto t = peakTime (run (*p, 1));
    check (std::abs (t - 0.090) < 0.003, "leading silence is skipped, 44.1 kHz file: " + juce::String (t * 1000, 1) + " of 90 ms");

    for (int i = 0; i < 60; ++i) p->play ({ Jab, Outcome::Hit, 1.0f });
    out = run (*p, 1);
    check (level (out) <= 1.0f && level (out) > 0.5f, "sixty hits at once stay below full scale: " + juce::String (level (out), 3));

    for (int m : { FromLeft, FromRight })
    {
        p->setSamples (m, Whoosh, { makeSample (dir.getChildFile ("o.wav"), 0.1).getFullPathName() });
        p->play ({ m, Outcome::Miss, 0.7f });
        out = run (*p, 1.5);
        const float l = out.audio.getMagnitude (0, 0, out.audio.getNumSamples()), r = out.audio.getMagnitude (1, 0, out.audio.getNumSamples());
        check (m == FromLeft ? l > r * 5 : r > l * 5, juce::String (moves[(size_t) m].name) + " is heard on that side");
        check (out.midi.size() == 2 && out.midi[0].getNoteNumber() == noteFor (m, Outcome::Miss), "and leaves as a swing-only note");
    }
    p->setSamples (Shared, Block, { makeSample (dir.getChildFile ("b.wav")).getFullPathName() });
    Hit landing { FromUp, Outcome::Block, 0.7f };
    landing.contactOnly = true;
    p->play (landing);
    out = run (*p, 1);
    check (peakTime (out) < 0.003 && level (out) > 0.1f, "a landing sounds at once");
    note.clear();
    note.addEvent (juce::MidiMessage::noteOn (1, out.midi[0].getNoteNumber(), 0.7f), 0);
    out = run (*p, 1, note);
    check (peakTime (out) < 0.003 && level (out) > 0.1f, "and plays back the same from its MIDI note");
    check (p->state.getRawParameterValue ("opp_up_whoosh_pitch")->load() > 5 && p->state.getRawParameterValue ("opp_down_whoosh_pitch")->load() < -5, "up is pitched above down by default");

    check (p->startRecording().isEmpty(), "recording starts");
    p->play ({ Jab, Outcome::Hit, 0.6f });
    out = run (*p, 1);
    const auto take = p->stopRecording();
    {
        juce::WavAudioFormat wav;
        std::unique_ptr<juce::AudioFormatReader> reader (wav.createReaderFor (take.createInputStream().release(), true));
        juce::AudioBuffer<float> back (2, out.audio.getNumSamples());
        bool same = reader != nullptr && reader->lengthInSamples == back.getNumSamples() && reader->read (&back, 0, back.getNumSamples(), 0, true, true);
        for (int i = 0; same && i < back.getNumSamples(); ++i) same = std::abs (back.getSample (0, i) - out.audio.getSample (0, i)) < 1.0e-5f;
        check (same && level (out) > 0.1f, "the recorded WAV matches what was played");
    }
    take.deleteFile();

    std::cout << "Saving" << std::endl;
    juce::MemoryBlock saved;
    set (*p, "jab_impact_pitch", -5);
    p->getStateInformation (saved);
    MeleeProcessor q;
    q.setStateInformation (saved.getData(), (int) saved.getSize());
    check (q.sampleFiles (Jab, Impact) == p->sampleFiles (Jab, Impact) && std::abs (q.state.getRawParameterValue ("jab_impact_pitch")->load() + 5) < 0.06f, "samples and settings come back");
    dir.getChildFile ("r.wav").deleteFile();
    MeleeProcessor q2;
    q2.setStateInformation (saved.getData(), (int) saved.getSize());
    juce::MemoryBlock again;
    q2.getStateInformation (again);
    MeleeProcessor q3;
    q3.setStateInformation (again.getData(), (int) again.getSize());
    check (q3.missingFiles (Jab, Impact).size() == 1, "a missing file is reported and survives saving again");

    makeSample (dir.getChildFile ("lib/Jab/whoosh 1.wav"));
    makeSample (dir.getChildFile ("lib/Jab/whoosh 2.wav"));
    makeSample (dir.getChildFile ("lib/notes.wav"));
    dir.getChildFile ("lib/block_bad.wav").replaceWithText ("not audio");
    const auto r = q.loadFolder (dir.getChildFile ("lib"));
    check (r.loaded == 3 && r.unmatched.size() == 1 && r.failed.size() == 1 && q.sampleFiles (Jab, Whoosh).size() == 2, "a folder fills the right slots and reports the rest");

    std::cout << "Fight" << std::endl;
    Fight f;
    int steps = 0, knockouts = 0;
    f.onStep = [&] { ++steps; };
    f.onKnockout = [&] { ++knockouts; f.strike (Fall, Outcome::Hit, 1, 0.4f); };
    check (f.outcomeOf (Jab, false) == Outcome::Hit && f.outcomeOf (Jab, true) == Outcome::Block, "in range: hit, or block when guarding");
    for (int i = 0; i < 60; ++i) f.update (1 / 60.0f, -0.5f, true);
    check (f.outcomeOf (Jab, false) == Outcome::Miss && f.outcomeOf (SpinKick, false) == Outcome::Hit && steps > 0, "stepping back takes punches out of range, with footsteps");
    f.distance = 0.3f;
    int hits = 0;
    while (knockouts == 0 && hits < 100) { f.strike (Cross, f.outcomeOf (Cross, false), 0.6f, 0.13f); ++hits; for (int i = 0; i < 12; ++i) f.update (1 / 60.0f, 0, true); }
    check (knockouts == 1 && hits == 10 && f.outcomeOf (Jab, false) == Outcome::Miss, "stamina runs out after " + juce::String (hits) + " crosses, and strikes miss while down");
    for (int i = 0; i < 120; ++i) f.update (1 / 60.0f, 0, true);
    check (! f.isDown() && f.stamina == 100, "the opponent gets back up");

    {
        Fight o;
        int tells = 0, defended = 0, landed = 0, downs = 0, last = -1;
        std::set<int> directions;
        int answerWith = -2;      // -2 answers correctly, -1 not at all
        o.onTell = [&] (int m) { ++tells; last = m; directions.insert (m); return 0.5f; };
        o.onLanding = [&] (int, bool d) { ++(d ? defended : landed); };
        o.onPlayerDown = [&] { ++downs; };
        juce::Random dice (5);
        const auto fight = [&] (float seconds, bool active)
        {
            for (int i = 0; i < (int) (seconds * 60); ++i)
            {
                if (active) o.playerActed();
                const int before = tells;
                o.updateOpponent (1 / 60.0f, 1.0f, dice.nextFloat(), dice.nextFloat());
                if (tells > before && answerWith == -2) { o.defend (last); o.defend (last == FromUp ? FromDown : FromUp); }
            }
        };
        fight (20, false);
        check (tells == 0, "the opponent waits until you act");
        fight (40, true);
        check (directions.size() == 4 && landed == 0 && defended > 10 && o.playerStamina == 100, "the right answer always defends: " + juce::String (defended) + " attacks from all four sides");
        o.beginAttack (FromLeft); o.defend (FromLeft); fight (0.6f, false);
        o.distance = 0.3f;
        check (o.outcomeOf (Jab, true) == Outcome::Hit, "defending opens the opponent's guard");
        answerWith = -1;
        fight (30, true);
        check (landed > 8 && downs > 0, "unanswered attacks land, and put you down");
    }

    std::cout << "Gamepad" << std::endl;
    Gamepad pad;
    std::vector<int> pressed;
    int records = 0;
    std::vector<int> defends;
    pad.onDefend = [&] (int m) { defends.push_back (m); };
    pad.onMove = [&] (int m) { pressed.push_back (m); };
    pad.onRecord = [&] { ++records; };
    SDL_VirtualJoystickDesc desc;
    SDL_INIT_INTERFACE (&desc);
    desc.type = SDL_JOYSTICK_TYPE_GAMEPAD;
    desc.naxes = SDL_GAMEPAD_AXIS_COUNT;
    desc.nbuttons = SDL_GAMEPAD_BUTTON_COUNT;
    desc.name = "Test pad";
    const auto id = SDL_AttachVirtualJoystick (&desc);
    auto* joystick = SDL_OpenJoystick (id);
    SDL_SetJoystickVirtualAxis (joystick, SDL_GAMEPAD_AXIS_RIGHT_TRIGGER, -32768);
    SDL_SetJoystickVirtualAxis (joystick, SDL_GAMEPAD_AXIS_LEFT_TRIGGER, -32768);
    for (int i = 0; i < 130; ++i) pad.poll();
    check (pad.name.isNotEmpty(), "connects: " + pad.name);
    for (int b : { SDL_GAMEPAD_BUTTON_WEST, SDL_GAMEPAD_BUTTON_NORTH, SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER, SDL_GAMEPAD_BUTTON_SOUTH, SDL_GAMEPAD_BUTTON_EAST, SDL_GAMEPAD_BUTTON_BACK, SDL_GAMEPAD_BUTTON_START,
                   SDL_GAMEPAD_BUTTON_DPAD_UP, SDL_GAMEPAD_BUTTON_DPAD_DOWN, SDL_GAMEPAD_BUTTON_DPAD_LEFT, SDL_GAMEPAD_BUTTON_DPAD_RIGHT })
    {
        SDL_SetJoystickVirtualButton (joystick, b, true);
        pad.poll(); pad.poll();
        SDL_SetJoystickVirtualButton (joystick, b, false);
        pad.poll();
    }
    SDL_SetJoystickVirtualAxis (joystick, SDL_GAMEPAD_AXIS_RIGHT_TRIGGER, 32767);
    pad.poll(); pad.poll();
    check (pressed == std::vector<int> { Jab, Cross, Uppercut, FrontKick, Roundhouse, Fall, SpinKick } && records == 1, "each button plays its move once per press");
    check (defends == std::vector<int> { FromUp, FromDown, FromLeft, FromRight }, "the D-pad defends in four directions");
    SDL_SetJoystickVirtualAxis (joystick, SDL_GAMEPAD_AXIS_LEFTX, -32768);
    SDL_SetJoystickVirtualAxis (joystick, SDL_GAMEPAD_AXIS_LEFT_TRIGGER, 32767);
    SDL_SetJoystickVirtualButton (joystick, SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, true);
    pad.poll();
    check (pad.walk < -0.9f && pad.power > 0.9f && pad.guard, "stick, power trigger and guard are read");
    SDL_CloseJoystick (joystick);
    SDL_DetachVirtualJoystick (id);
    pad.poll();
    check (pad.name.isEmpty() && pad.walk == 0 && ! pad.guard, "unplugging clears held controls");

    p.reset();
    dir.deleteRecursively();
    std::cout << (failures == 0 ? "All passed" : juce::String (failures) + " failed") << std::endl;
    return failures == 0 ? 0 : 1;
}
