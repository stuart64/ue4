#pragma once
#include <juce_audio_basics/juce_audio_basics.h>
#include <juce_audio_formats/juce_audio_formats.h>
#include "Moves.h"

// The recordings in one slot. Each hit picks one at random, never the same one twice running.
struct SampleSet : juce::ReferenceCountedObject
{
    using Ptr = juce::ReferenceCountedObjectPtr<SampleSet>;

    struct Sample
    {
        juce::AudioBuffer<float> audio;   // mono or stereo
        double rate = 48000.0;
        int onset = 0;                    // first clearly audible sample
        int peak = 0;
    };

    juce::OwnedArray<Sample> samples;
    juce::StringArray files;

    static Ptr load (const juce::StringArray& paths, juce::StringArray& failed);   // null if nothing loaded
};

struct LayerParams { float level = 0.7f, pitch = 0, length = 1, timingMs = 0, random = 0.3f, chance = 1; };

// What a move needs to sound, copied when it is triggered.
struct EventPatch
{
    std::array<LayerParams, numLayers> params;
    std::array<SampleSet::Ptr, numLayers> samples;
    float contactMs = 100.0f;
    bool guideSounds = false;   // nothing is loaded yet: play plain noise so the controls can be heard working
};

struct Hit
{
    int move = Jab;
    Outcome outcome = Outcome::Hit;
    float power = 0.6f;       // 0..1
    float bend = 0.0f;        // semitones
    bool contactOnly = false; // just the landing, now: the swing has already been heard
};

class Voice
{
public:
    void start (const LayerParams&, int layer, SampleSet::Ptr, int sampleIndex, const Hit&,
                double startSeconds, double contactSeconds, double sampleRate, int offset, juce::Random&);
    void render (float* left, float* right, int numSamples);
    void stop() { active = false; set = nullptr; sample = nullptr; }
    bool isActive() const { return active; }
    juce::uint32 age = 0;

private:
    bool active = false;
    SampleSet::Ptr set;
    SampleSet::Sample* sample = nullptr;   // null plays the guide sound
    double position = 0, increment = 1;
    int delay = 0, n = 0, length = 0, fadeIn = 0, fadeOut = 1;
    float gain = 0, panL = 1, panR = 1;
    float guidePole = 0, guideCoefficient = 0.1f;
    bool guideSwells = false;
    juce::Random noise;
};

class Engine
{
public:
    void prepare (double sampleRate);
    void trigger (const EventPatch&, const Hit&, int offset);
    void render (juce::AudioBuffer<float>&, float room, float outputGain);
    int activeVoices() const;

private:
    std::array<Voice, 64> voices;
    std::array<std::array<int, numLayers>, numMoves> lastPick {};
    juce::Random random;
    juce::Reverb reverb;
    juce::AudioBuffer<float> wet;
    juce::SmoothedValue<float> smoothRoom, smoothGain;
    juce::uint32 counter = 0;
    double sr = 48000;
};
